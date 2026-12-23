# untitled-gangster-game

A single-player, open-world FPS/TPS in a dense low-poly city, with fast movement, a grappling hook and escalating
chaos. The name is a placeholder.

**Status:** a gray-box playground with the movement (dash, slide, slam, wall jump, hook, slow motion) and a first fight:
three weapons, melee, cops, death, and souls to win back. The full design is in [SPEC.md](SPEC.md).

## Development

You need Linux (x86_64) and [Nix](https://nixos.org/download/) with flakes enabled. The dev shell provides Godot,
export templates, Blender and the linters.

```bash
git clone https://github.com/first-uninteresting-username/untitled-gangster-game
cd untitled-gangster-game
nix develop      # or `direnv allow`, to enter the shell automatically
just run         # play
just check       # lint and test
just export      # build Linux and Windows releases into build/
```

Run `just` to list every command.

### Controls

| Action | Keyboard and mouse | Controller |
| --- | --- | --- |
| Jump, dash | Space, Shift | A, B |
| Slide; slam in the air | Ctrl | RB |
| Hook | E (hold) | LB (hold) |
| Slow motion | Q | L3 |
| Fire, trick shot | LMB, RMB | RT, LT |
| Melee; deflects bullets | V | R3 |
| Heal | F | D-pad up |
| Reload; press again in the bright window | R | X |
| Pistol, shotgun; next | 1, 3; wheel | Y |
| Enter or leave a craft | G | X (hold) |
| First or third person | C | D-pad down |
| Pause, options, key bindings | Esc | Menu |

### Debug tools

On in development builds. For a release build, add `-- --debug-tools` to its command line.

| Key | Tool |
| --- | --- |
| `` ` `` | Console; type `help` for the commands |
| F1, F2, F3 | State overlay, live tuning, speed graph |
| F4 | Noclip |
| F5, F6 | Record input, replay it |

## Built with

- [Godot 4.7](https://godotengine.org) and typed GDScript
- [Blender](https://www.blender.org), scripted with Python, for assets
- [GUT](https://github.com/bitwes/Gut) for tests (MIT, vendored in `addons/gut`)

## AI usage

AI agents write the code and make the assets, following the owner's specification. The initial project setup was
written by Claude.

## License

[GPL-3.0-or-later](LICENSE). Third-party code keeps its own license.
