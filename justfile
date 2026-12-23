# All project commands. Run them inside the dev shell: `nix develop -c just <recipe>`.

set shell := ["bash", "-euo", "pipefail", "-c"]

gd_sources := "src tests"

# Headless runs use their own data directory, so they never touch real saves or editor settings.
sandbox := justfile_directory() / ".cache/godot"
headless := "XDG_DATA_HOME=" + quote(sandbox / "data") + " XDG_CONFIG_HOME=" + quote(sandbox / "config") + " XDG_CACHE_HOME=" + quote(sandbox / "cache") + " godot --headless --path ."

# List the recipes
default:
    @just --list

# Play the game
run *args: import
    godot --path . {{ args }}

# Open the Godot editor
edit:
    godot --path . --editor

# Everything CI checks, except the exports
[parallel]
check: lint test

# Format all code in place
fmt:
    gdscript-formatter {{ gd_sources }}
    alejandra --quiet flake.nix
    just --fmt --unstable

# Check formatting and style without changing files
lint:
    gdscript-formatter --check {{ gd_sources }}
    gdscript-formatter lint {{ gd_sources }}
    alejandra --quiet --check flake.nix
    just --fmt --check --unstable
    actionlint

# Rebuild the Blender models (art: only Claude Opus 5.6 may change them)
models:
    blender --background --factory-startup --python-exit-code 1 --python tools/blender/build_models.py -- {{ quote(justfile_directory() / "assets/models") }}

# Import assets and refresh the global class cache
import:
    @mkdir -p {{ quote(sandbox) }}/{data,config,cache}
    @{{ headless }} --import > {{ quote(sandbox / "import.log") }} 2>&1 || { cat {{ quote(sandbox / "import.log") }}; exit 1; }

# Run all tests, or pass GUT options: `just test -gselect=test_tags.gd`
test *args: import
    @{{ headless }} --no-header --script res://addons/gut/gut_cmdln.gd -gdisable_colors {{ args }}

# Build both release targets into build/
export: export-linux export-windows

# Build the Linux release
export-linux: (_export "Linux" "linux/untitled-gangster-game.x86_64")

# Build the Windows release
export-windows: (_export "Windows" "windows/untitled-gangster-game.exe")

# Start the exported Linux build headless and fail on any engine or script error
smoke:
    #!/usr/bin/env bash
    set -euo pipefail
    log=$(XDG_DATA_HOME={{ quote(sandbox / "data") }} timeout 60 build/linux/untitled-gangster-game.x86_64 --headless --quit-after 60 2>&1) || { echo "$log"; exit 1; }
    echo "$log"
    grep -q '^Started ' <<< "$log"
    ! grep -q 'ERROR' <<< "$log"

_export preset path: import
    #!/usr/bin/env bash
    set -euo pipefail
    : "${GODOT_EXPORT_TEMPLATES:?run this inside the dev shell}"
    out="build/{{ path }}"
    templates={{ quote(sandbox / "data/godot/export_templates") }}
    mkdir -p "$(dirname "$out")" "$templates"
    touch build/.gdignore
    # Link the version directory: Godot creates the parent itself during import.
    ln -sfn -t "$templates" "$GODOT_EXPORT_TEMPLATES"/*
    rm -f "$out"
    {{ headless }} --export-release "{{ preset }}" "$out"
    # Godot can report an export error and still exit with 0.
    test -s "$out" || { echo "export produced no file: $out" >&2; exit 1; }
    ls -lh "$out"
