# Agent instructions

`SPEC.md` is the source of truth. Read sections 1, 2 and 15 first, then the section for your task. **Decided** items
change only with the owner's approval.

## Commands

Everything runs through `just` inside the Nix dev shell. If `just` is not on `PATH`, prefix commands with
`nix develop -c`.

| Command | Use |
| --- | --- |
| `just check` | Lint and test. Must pass before every commit |
| `just test -gselect=test_tags.gd` | Run one test script; add `-gunit_test_name=<text>` for one test |
| `just fmt` | Fix formatting |
| `just run` | Play the game (opens a window) |
| `just export` | Build Linux and Windows releases into `build/` |

- Need a tool? Add it to `flake.nix`. Never install one another way.
- New files must be `git add`ed before Nix can see them, if `flake.nix` refers to them.
- Do not run two `just` commands that start Godot in the same checkout at once: they share `.godot/`. Use a
  `git worktree` for parallel work.
- `just test` uses isolated data in `.cache/godot/`, not the owner's saves. Starting `godot` directly does touch them.

## Layout

The target layout is in `SPEC.md` section 13. Create a directory when its first real file lands.

- `src/core/`: shared systems. Autoloads: `Events` (cross-system signals), `Clock` (the only owner of time scale),
  `Content` (entries by ID and tag), `Tuning` (live-editable numbers, also weapon and NPC `stats`),
  `Settings` (options and bindings), `Save` (the save slot), `Audio`.
- `src/player/`: `PlayerInput` (autoload) samples, records and replays input. `PlayerBody` is the movement simulation;
  camera, visuals and sound only read it. Add a movement number to both `player_movement.json` and `MovementValues`.
- `src/player/player_combat.gd`: health, healing, weapons and melee of the player. `WeaponView` only draws.
- `src/combat/`: hurt things only with a `Damage`, normally through `Damage.deal`. `Health`, `Weapon`, `Projectiles`,
  `Combo`; effects and audio only listen to `Events`.
- `src/ai/`: `Npc` is the body of a person and `PersonVisual` animates its model. `Cop` holds what all cops do,
  `GunCop` and `BatonCop` how they attack. `Law` spawns them and limits who attacks at once.
- `tools/blender/build_models.py` builds `assets/models/`. Change the script and run `just models`, never the files.
- `src/core/session.gd`: souls, death, checkpoints. To change the save format, edit
  `content/schemas/save.json`, raise `VERSION` in `Save` and extend `migrate`.
- `src/ui/`: HUD, pause menu, signs. `src/world/playground.gd` builds the M1 test level.
- `src/debug/`: the `Debug` autoload. Add a console command with `Debug.commands.register`.
- `content/`: `base/` is the base game's pack, `schemas/` has one schema per content type. List every new file in
  `base/mod.json`.
- `tests/unit/`: GUT tests named `test_*.gd`, extending `GutTest`.
- `tests/scenario/`: movement tests extending `MovementScenario`; use `play_all` to compare tick rates. Fights extend
  `CombatScenario`, and tests of the whole game extend `GameScenario`. Those run in real time.
- `addons/gut/`: vendored GUT 9.7.1. Do not edit it; replace the whole directory to upgrade.
- `docs/decisions.md`: record any change to a design default here, with the reason.
- `docs/art-requests.md`: request art here if you are not Claude Opus 5.6.

## Conventions

- Simulation code reads `PlayerInput.current`, never `Input`. Otherwise replays break.
- Untyped GDScript declarations are errors. Type everything, including loop variables.
- Commit the `.uid` and `.import` files that Godot generates next to sources. Never commit `.godot/`.
- Prefer small text scenes and code over large scenes, so diffs stay reviewable.
- Work on a branch and open a pull request against `main`. Do not add `Co-Authored-By` trailers.
- Never say something "feels good". Report measurements; the owner judges feel.
