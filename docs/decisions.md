# Decisions

Changes to design defaults in `SPEC.md`, and technical choices it leaves open. Newest first.

## 2026-12-23: foundation systems

- **The input map is code** (`src/core/controls.gd`), because the form in `project.godot` is unreadable in a diff.
- **The simulation reads one `InputFrame` per physics tick,** never `Input`. This makes recordings replayable.
- **Weapon keys are 1-8, not 1-9,** because section 6 defines eight weapon slots.
- **Controller tap or hold splits at 250 ms** *(tune)*. A tap therefore acts on release, not on press.
- **Time scale requests multiply,** so slow motion and a debug speed can be active together.
- **Content packs are all or nothing.** One invalid file rejects its pack, so a broken mod cannot load in part.
- **Schemas use a small subset of JSON Schema,** checked by `JsonSchema`. Unsupported keywords are errors.
- **Debug tools are off in release builds** unless the game is started with `-- --debug-tools`.

## 2026-12-23: reference hardware

The owner's desktop has a Ryzen 5 7500F, a Radeon RX 7800 XT (16 GB) and 32 GB of RAM. The performance target in
section 13 applies to it. There are no graphics presets yet: there is nothing to scale until real scenes exist.

## 2026-12-23: development tooling

- **`just` is the only command surface.** People, agents and CI run the same recipes.
- **GUT 9.7.1 is the test runner,** vendored so a clone works offline. It fails tests on engine and script errors.
- **`gdscript-formatter` handles formatting and linting,** so there is one GDScript tool instead of two.
- **Headless runs use isolated Godot data** in `.cache/godot/`, so tests cannot touch real saves.
