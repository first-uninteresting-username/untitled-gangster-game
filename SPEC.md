# untitled-gangster-game: specification

Placeholder name. Status: design approved up to the open items in section 17; nothing built.

This spec is for the agents that build the game. **Decided** items come from the owner and change only
with the owner's approval. Numbers marked *(tune)* are starting points: change them freely when a
playtest calls for it. Everything else is a design default that an agent may improve if it records why
in `docs/decisions.md`.

## 1. Pitch

A single-player, open-world FPS/TPS in a dense low-poly city. You move like an Ultrakill character with
a Just Cause grappling hook and Krunker slides. You cause chaos, the law escalates from beat cops to a
literal army, and you die or cool off. There is no plot, no win state and no required objective.

The player should feel **powerful, fast and agile**.

### Pillars, in priority order

1. **Movement is fun by itself.** An empty gray box must be enjoyable to move through.
2. **Mindful or mindless destruction.** Charging in works. Planning works better.
3. **The city answers.** Every action gets a visible reaction: panic, cops, explosions, army.
4. **Always something nearby.** GTA 4/San Andreas is the reference for variety of activities, density
   and open-world freedom, not for map area or production value.

When two features compete, the higher pillar wins.

### Non-goals

- Story, cutscenes, dialogue trees, morality systems
- Multiplayer, accounts, leaderboards, telemetry, or anything that needs a server
- Difficulty settings (make a mod)
- Collapsing whole buildings
- Tethering two objects together with the hook
- Browser, mobile and console builds
- Realistic graphics or realistic gore

## 2. Rules for agents

### Art is restricted to Opus 5.6 (Decided)

**Only Claude Opus 5.6 (`claude-opus-5-6`) may do anything related to art.** Other models must not
create, edit, choose or approve art.

Art means: models, Blender scripts, textures, materials, palette, visual shaders, animations, VFX,
lighting, skyboxes, UI visual design, icons, fonts, the look of landmarks and buildings, and screenshots
or promotional images.

An agent on any other model that needs art must:

1. Use a gray-box primitive from `assets/placeholder/` (box, capsule, cylinder, flat color).
2. Add an entry to `docs/art-requests.md`: asset ID, purpose, dimensions, pivot, attachment points,
   collision needs, animation states and where it is used.
3. Continue. Missing art never blocks gameplay work.

Gameplay code refers to art only by asset ID, so replacing a placeholder needs no code change.
Collision shapes, hitboxes, sockets and gameplay timing are gameplay, not art. If a change touches
both, split it.

An orchestrator must check which model a subagent runs on before giving it an art task.

### General

- Check current Godot docs before using an engine API. Do not rely on memory.
- No imperative installs. All tools come from the repo's `flake.nix` dev shell.
- Every feature lands with its debug controls, tests and tunable data.
- Never report that something "feels good". Agents measure; the owner judges feel.
- Report failing tests and skipped work plainly.
- Work in small branches. Do not add `Co-Authored-By` trailers.
- Do not start a milestone before the previous gate passes (section 15).

## 3. Player movement

The most important system in the game. Use a custom kinematic controller, not a rigid body.

**Inherited rule: momentum is never silently deleted.** Changing state keeps velocity unless this
section says otherwise. Speed above the ground-run maximum decays gradually; it is never clamped.

| Move | Behavior | Starting values *(tune)* |
|---|---|---|
| Run | Default speed, no sprint button, near-instant acceleration | 11 m/s |
| Air control | Strong steering that preserves total speed | 60% of ground acceleration |
| Jump | Variable height, coyote time, input buffer | 2.2 m; 0.10 s; 0.12 s |
| Wall jump | Off any steep surface; resets on landing or hooking | 3 before landing |
| Dash | Any horizontal direction, ground or air; brief invulnerability | 3 charges, 30 m/s for 0.18 s, 1.2 s per charge |
| Slide | See below | |
| Slam | Crouch in the air at height; shockwave scales with fall distance | 45 m/s down |
| Hook | See below | 90 m range |
| Wingsuit | Unlockable; trades height for speed | See below |
| Mantle | Automatic on low ledges; keeps horizontal speed | up to 1.4 m |

There is no fall damage.

### Slide (Decided: must feel like Krunker.io)

- Holding crouch while moving, or landing with crouch held, starts a slide immediately.
- Start gives a small boost, then low friction for a short time, then a quick falloff to crouch speed.
- Jumping out keeps all speed. Landing back into a slide gives another boost: this **slide-hop chain**
  is the main ground-speed technique.
- Boosts shrink as speed rises, giving a soft ceiling near 28 m/s on flat ground *(tune)*.
- Downhill slides gain speed past that ceiling. Uphill slides lose it.
- Steering bends the slide without stopping it.
- The camera drops fast, with slight tilt and FOV increase. Input latency matters more than animation.
- Mashing crouch must be weaker than timing it.

### Hook

- **On world geometry or heavy objects:** pulls you in while allowing swing. Holding keeps the rope
  taut; releasing or jumping keeps all momentum. It should allow continuous swinging between buildings.
- **On people and light objects:** yanks them to you. They can be shot, meleed or slammed mid-air.
- **On vehicles:** pulls you to them. On arrival, press interact to hijack, including aircraft in flight.
- No cooldown on geometry, only a short refire delay *(0.25 s, tune)*.
- Generous aim assist, with a crosshair marker showing the target and the result: pull self or yank.
- The rope breaks if its line is blocked for more than 0.3 s *(tune)*. No rope wrapping around corners.

### Wingsuit

Found in the open world, not bought: at a landmark that takes skilled movement to reach. Diving builds
speed, pulling up trades it for height. The hook works while gliding and can restore speed.

### Combining moves

All of these must work and have automated tests: dash into slide, slide into jump into slide, dash jump,
slam into slide, hook release into wingsuit, wingsuit into slam, hook out of a vehicle.

## 4. Camera, controls and slow motion

- FPS and TPS toggle instantly at any time, on foot and in vehicles.
- TPS uses an over-the-shoulder camera with collision avoidance. Shots aim from the camera center, then
  fire from the muzzle to that point; show a marker if the muzzle is blocked.
- Both views have identical movement and weapon stats.
- Keyboard and mouse, and controller, are equal. All inputs are rebindable; prompts follow the last used
  device. Both get aim assist, with one strength option. Controllers also get a response curve and vibration.
- Options: FOV, sensitivity, invert look, screen shake amount, camera tilt, flashing effects, master,
  music and effects volume, toggle or hold for crouch and slow motion.

| Action | Keyboard and mouse | Controller (Xbox names) |
|---|---|---|
| Move / look | WASD / mouse | Left / right stick |
| Jump | Space | A |
| Dash | Shift | B |
| Slide, slam | Ctrl | RB |
| Fire / aim | LMB / RMB | RT / LT |
| Alt-fire | Middle mouse | D-pad right |
| Hook | E | LB |
| Slow motion | Q | L3 |
| Heal ability | F | D-pad up |
| Reload / interact | R / G | X tap / X hold |
| Weapon change | 1-9, wheel | Y tap; Y hold opens wheel |
| Melee | V | R3 |
| Camera toggle | C | D-pad down |
| Map / pause | M / Esc | View / Menu |

**Slow motion (Decided):** toggled by a button, using a generous meter refilled passively and by kills.

- World and player slow together to 30% *(tune)*; looking and aiming stay at real speed.
- Full meter lasts 6 real seconds, refills from empty in 10 s, and gains 35% per kill *(tune)*.
- Works on foot and in vehicles. Audio pitch and filtering follow the time scale.
- UI, menus and input buffers use unscaled time.

## 5. Health, death, checkpoints and souls

**Health (Decided):** passive regeneration plus an active, recharging ability with unlimited uses.

- 100 HP. Regeneration starts 4 s after the last hit at 12 HP/s *(tune)*.
- Active heal: 50 HP instantly with a small shockwave, 12 s cooldown *(tune)*. No items or charges.
- Incoming fire is less accurate against fast targets. **Speed is armor.**
- No single hit from full health kills, except clearly telegraphed heavy attacks.

**Souls (Decided):** the only currency, working like Dark Souls souls.

- Everyone who dies by your actions pays souls: civilians, criminals, cops, soldiers.
- Tougher targets pay more. Combos do **not** change the amount.
- Souls arrive automatically as a visual stream; there is nothing to pick up.
- On death you drop every carried soul where you died. Return and touch them to recover all of them.
  Dying again first destroys them permanently.
- If you die in the air, in water or somewhere unreachable, they appear at the last safe ground position.
- The drop is saved and shown on the map. Purchases and unlocks are never lost.

**Checkpoints:** fixed safehouses, about 8-12, each found by visiting it.

- Dying returns you to the last one activated, with full health and zero heat, within 3 s.
- Safehouses save the game, change loadout, spawn owned vehicles and allow fast travel at zero heat.
- Nothing is refunded and no world progress is lost.

## 6. Combat

**Decided:** ammunition is unlimited; you only reload. Losing should follow from bad decisions, and every
situation must be survivable or escapable with the starting kit.

- Every weapon has a magazine and reload. Weapons keep reloading at half speed while holstered *(tune)*.
- A well-timed second reload press finishes early. A mistimed press costs nothing.
- Eight weapon slots, one per class. Switching is fast and can cancel recovery.
- Melee is quick, launches light enemies and can deflect slow projectiles.
- Headshots and weak points deal more damage.

| Class | Example | Role | Alt-fire idea |
|---|---|---|---|
| Pistol | Starter | Accurate, always useful | Charged piercing shot |
| SMG | Dual option | Fire at full speed | Trade accuracy for rate |
| Shotgun | Pump | Close burst, knockback | Blast that propels you |
| Rifle | Assault | Mid range | Under-barrel grenade |
| Precision | Rail rifle | Anti-vehicle, long range | Shoot through walls |
| Launcher | Rockets | Area, vehicles | Remote-detonated or ridable rocket |
| Thrown | Sticky charges | Planning, traps | Detonate all |
| Weird | Gravity or trombone gun | Comedy | One surprise each |

Ship at least 16 weapons, at least 2 per class. Each must change *how* you fight, not only its numbers.

**Combo (Decided: just a score).** No soul, damage or meter bonus.

- Kills, destruction, stunts and movement tricks add points; variety raises the multiplier, repetition
  lowers it.
- A timer drains the combo and taking damage shortens it.
- Named ranks, big on-screen callouts and a saved personal best. Callouts can be funny.

**Gore (Decided: cartoonish):** bodies break into chunky low-poly pieces. No realistic wounds. Pieces are
pooled and short-lived.

**Feedback:** hit stop, screen shake, particles, tracers, recoil, impact sounds and controller vibration
on every weapon. Each effect must be readable at full speed and controlled by options.

## 7. Heat and law enforcement

**Decided:** high heat is fun, not a punishment. It clears by dying or by doing nothing.

- Crimes add heat. Witnessed crimes add more.
- Heat decays only when you stop committing crimes. It starts after 20 s and drops one level about every
  15 s *(tune)*. Hiding is not required, but surviving while doing nothing is hard.
- Escaping police sight doubles the decay *(tune)*.
- No bribes and no heat-clearing items.

| Heat | Name | Response |
|---|---|---|
| 0 | Nobody cares | Patrols only |
| 1 | Nuisance | Beat cops with pistols |
| 2 | Wanted | Patrol cars, shotguns, roadblocks |
| 3 | Dangerous | SWAT vans, shields, snipers, police helicopter |
| 4 | Emergency | Armored trucks, gunships, rappelling squads |
| 5 | Military | Soldiers, APCs, **tanks**, attack helicopters |
| 6 | War | Full **army**: several tanks, **fighter jets**, missile strikes, elite squads |

- Level 6 never ends by itself and has no win state.
- Jets attack in passes with a loud cue and ground marker. You can shoot down, hook and hijack them.
- A director controls the number and mix of enemies within a budget, spawns them out of view and brings
  them in by road or air. No visible pop-in.
- At most 3-5 enemies fire precisely at once *(tune)*; the rest move, suppress or miss visibly.
- Every enemy type has a readable silhouette, a distinct job, an attack cue and at least one movement
  counter.
- Enemies fight criminals and make mistakes that can be exploited: friendly fire, crashes, explosions.

## 8. Vehicles

**Decided:** drivable, arcade handling, several types with different feel and some unique features, and
at least a few that fly.

- Any vehicle in the world can be entered. Hijacking is fast and never locks you in a long animation.
- Exiting at speed keeps the vehicle's momentum, so jumping out into a slide or hook is a real move.
- Handling is arcade: easy drifting, air control, self-righting. Do not simulate tires or gearboxes.
- Vehicles take staged visible damage, catch fire, then explode. You can always bail out.
- You can fire weapons while driving. The hook works from any vehicle.

| Vehicle | Feel | Unique feature |
|---|---|---|
| Compact car | Light, bouncy | Tiny; fits alleys |
| Muscle car | Heavy drift | Nitro |
| Sports car | Fast, grippy | Drift charges a boost |
| Van | Slow, tall | Rear opens; usable as a ramp |
| Motorbike | Twitchy | Wheelies, launches rider on impact |
| Garbage truck | Unstoppable | Swallows props and people, fires them out |
| Police car | Balanced | Siren clears traffic |
| APC | Heavy | Mounted gun |
| Tank | Slow, crushing | Cannon whose recoil can launch it |
| **News helicopter** | Forgiving | Winch picks up vehicles |
| **Attack helicopter** | Agile | Guns and rockets |
| **Stunt plane** | Loose, fast | Lands almost anywhere |
| **Fighter jet** | Extremely fast | Missiles, vertical takeoff |
| **Jetbike** | Hovering bike | Weak lift; unlocked in the world |

Ship all 14 types. Jets must stay controllable at map scale: use vertical takeoff, tight turns at low
speed and a gentle turn-back at the edge.

Owned vehicles are bought with souls and spawned at safehouses. Stolen ones are free but not kept.

## 9. World

**Decided:** a modern city with suburbs, endless play, procedural and AI-made content mixed.

- Playable area about 2 x 2 km *(tune)*: small enough to be dense, large enough for aircraft. Prove
  density in one district before generating the rest.
- One fixed world seed ships with the game, so everyone learns the same city. Players may enter another
  seed for a new save.
- The generator makes roads, lots, building shells, props and traffic routes. Landmarks and activity
  spaces are authored and stamped in.
- Edges: water on some sides, hills on others. Leaving turns you around; no invisible walls.
- Day and night cycle of 24 minutes *(tune)*. Rain is optional.

| District | Movement character | Landmark |
|---|---|---|
| Downtown | Towers, long swings | Skyscraper with an open atrium |
| Old town | Rooftops, alleys, wall jumps | Market square |
| Industrial docks | Cranes, containers, ramps | Huge crane |
| Suburbs | Low roofs, pools, downhill slides | Mall |
| Airfield and base | Open, vehicle combat | Hangars, control tower |

**Density rules**

- From any street point, something to do is within 100 m, and something hookable is within 60 m.
- Every district has at least one uninterrupted 500 m movement route.
- Streets have pedestrians and traffic; both react to danger.
- At least 40 enterable interiors, mostly from reusable kits: shops, banks, offices, garages, apartments.

**Destruction (Decided):** cars, props, glass and *some* walls. Marked walls break into pre-made pieces;
they have a consistent visual tell. Buildings never collapse. Fuel tanks, gas lines and transformers
allow planned chain reactions. Damage resets when an area unloads for long enough.

## 10. NPCs and activities

**NPCs:** pedestrians, drivers, shopkeepers, robbers, robbery victims, bank staff and guards, gang
members, all law enforcement types. Distant ones use cheaper behavior.

Tone is slightly funny through looks and behavior, not scripted jokes: overreacting, filming disasters,
petty arguments, terrible driving, absurd priorities under fire. Short text barks are enough; there is
no voice acting.

**Activities (Decided: small events, including in banks and shops).** They start in the world without a
mission screen, and can be ignored, joined, robbed or ruined.

| Type | Examples |
|---|---|
| Robbery in progress | Mugging, shop robbery, bank heist: help either side or take everything |
| Your own robbery | Threaten a clerk, crack or explode a safe, grab bags of souls, leave |
| Street chaos | Gang shootout, car chase, armored truck, prisoner transport |
| Movement | Rooftop race, wingsuit rings, slide course, longest jump |
| Destruction | Timed rampage, vehicle derby, chain-reaction spot |
| Discovery | Hidden weapons, vehicles, cosmetic items, wingsuit |

Ship at least 12 event types, each with 3 or more variations. Bank and shop events need at least one loud
and one smart route: roof entry, vault wall, disabling the alarm, hooking the loot out of a window.

**Progression:** souls buy weapons, alt-fires, vehicles, modest movement upgrades and cosmetics.
Exploration unlocks the wingsuit and unique items. Core movement (dash, slide, wall jump, slam, hook,
slow motion, heal) is available from the first minute. Upgrades add options and must not fix a
deliberately bad starting feel.

**Learning:** no tutorial level. The first safehouse opens onto a street and rooftop route that invites
each move, with short contextual prompts that vanish once used.

## 11. Audio

- The owner's soundtrack is *Santa VS the IDF* OST by Raven Vector:
  <https://www.youtube.com/watch?v=CInALp4d-YI&list=PLSsRRSC7JJJQ>
- The description of the linked "Main Menu" track says "Free to use under MIT License". **Other tracks
  are not checked.** Before adding any track, record its URL, author, license text and check date in
  `assets/music/LICENSES.md`. Without an explicit license, do not commit it.
- Use the music only. Do not import that project's imagery, characters or themes.
- **Decided:** music plays in tense moments. Low heat uses city ambience; music fades in with fights and
  intensifies with heat using separate tracks or filtering. It fades out after calm returns.
- Sound effects are procedurally generated or CC0, with a source recorded for each. Priority: weapons,
  hook, slide, dash, impacts, engines, crowd.

## 12. UI

Minimal HUD: health and heal cooldown, slow-motion meter, dash charges, magazine, carried souls, heat,
combo, crosshair with hook state, compass with souls marker. Most elements fade when not needed.

Menus: main, pause, settings, map, weapon wheel, shop, garage, mods, credits. All work with a controller.
Layout and logic may be built by any agent; visual design falls under the art rule.

## 13. Technical design

| Area | Choice |
|---|---|
| Engine | Godot 4.7.x standard build, pinned by `flake.lock` |
| Language | Typed GDScript. Move a hot path to a GDExtension only with profiler evidence |
| Physics | Jolt, selected explicitly; fixed 120 Hz tick *(tune)*, physics interpolation on |
| Renderer | Forward+ |
| Platforms | Linux x86_64 first, Windows x86_64 second; fully offline |
| Assets | Blender 5.x Python scripts exporting glTF; scripts are the source of truth |
| License | **GPL-3.0-or-later** for code and original assets (Decided: GPL). Third-party code and assets must be GPL-compatible and keep their own notices |

### Repository layout

```text
flake.nix            dev shell: Godot, export templates, Blender, linters
project.godot
SPEC.md
src/core/            events, registry, tags, save, time, pooling
src/player/          controller, movement states, camera, hook, abilities
src/combat/          damage, weapons, projectiles, combo
src/ai/              perception, behaviors, squads, heat director
src/vehicles/        shared vehicle base and handling models
src/world/           generator, streaming, destruction, traffic, events
src/ui/
content/base/        the base game's data, loaded as a mod
assets/              models, music, sfx, placeholder
tools/blender/       art scripts (Opus 5.6 only)
tests/               unit, scenario, performance
docs/                decisions.md, art-requests.md, modding.md, playtests/
```

### Architecture

- Systems communicate through typed events and public interfaces. No reaching into another system's nodes.
- One damage pipeline for everything: source, amount, type, tags, position, impulse.
- One owner for time scale. Nothing else may change it.
- The player controller separates input, simulation and presentation, so tests can replay inputs.
- World generation is deterministic: same seed and generator version, same city.
- Stream the world in chunks with distance levels. No loading screens after startup.
- Pool projectiles, debris, effects and NPCs.
- Saves are versioned JSON, written atomically with one backup. One save slot, autosaved at checkpoints,
  purchases, unlocks and soul drops. Store world changes by ID, not as scene dumps.

### Tag-based content (Decided)

Weapons, NPCs, vehicles, events, props, upgrades and heat tables are JSON validated against schemas. IDs
are namespaced. **Rules query tags, never specific IDs.**

```json
{
  "id": "base:pump_shotgun",
  "type": "weapon",
  "tags": ["weapon.shotgun", "damage.ballistic", "effect.knockback"],
  "asset": "base:model/pump_shotgun",
  "stats": { "damage": 9, "pellets": 10, "magazine": 6, "reload_s": 0.9 },
  "price": 2500
}
```

Tags are hierarchical: a query for `weapon` matches `weapon.shotgun`.

### Mods

- `content/base` uses the same loader and format as mods. If the base game needs a private shortcut,
  improve the mod API instead.
- Mods live in `user://mods/`. Each has a manifest with ID, version, game version, dependencies, load
  order and a **full file list**. The list is necessary because Godot's `DirAccess` does not show
  changes to `res://` after a pack is loaded.
- Data-only mods are plain folders. Mods with scenes or scripts use PCK/ZIP packs.
- Mods can add, patch by ID, or remove content. Conflicts are logged; a broken mod is disabled and must
  not crash the game.
- Script mods are **not sandboxed** and can run any code. They are off until enabled individually, with
  a clear warning.
- Ship `docs/modding.md` and two examples: a data-only weapon and a scripted activity.

### Performance

Target at 1080p: 60 fps minimum and 120+ typical on a Ryzen 5 7500F desktop. The owner's GPU was not
identified, so record it in M0 and set the graphics presets then.

- Stress scene: heat 6, 40 active enemies, 60 pedestrians, 30 vehicles, continuous explosions.
- 99th-percentile frame time in that scene at or below 16.7 ms. No repeated streaming hitch above 25 ms.
- Budgets are enforced by the director and pools, not by hoping.

## 14. Testing and CI

- **Unit:** damage, tags, schemas, save migration, souls, heat, combo.
- **Movement scenarios:** recorded inputs with asserted speed, distance and height ranges, including every
  combination in section 3. Run at several frame rates; results must agree within 2%.
- **World validation:** connected roads, reachable checkpoints and events, density rules, no spawns inside
  geometry.
- **Soak:** a bot moves, fights and drives for 30 minutes without errors, leaks or falling out of the world.
- **Performance:** the stress scene runs on real hardware, since hosted CI has no representative GPU.

GitHub Actions on every push: format, lint, schema checks, headless tests, Linux and Windows builds.
Version tags publish both builds as a GitHub release. The Linux build must also run on NixOS through the
flake.

**Debug tools, from M0:** noclip, teleport, spawn anything, set heat, god mode, time scale, live tuning of
movement values with export to JSON, speed graph, input recording and replay, state overlay.

## 15. Milestones

Each milestone ends in a playable build. A gate passes only when its criteria are met **and** the owner
accepts it.

### M0: foundation

Flake, project, CI, layout, event bus, tag registry, input map, debug tools, test runner.

- [ ] One command enters the dev shell; one runs the game; one runs all tests
- [ ] CI produces Linux and Windows builds that start

### M1: movement. Hard gate

Everything in sections 3 and 4 except the wingsuit, in a gray-box playground with towers, slopes, gaps,
walls and yankable dummies.

- [x] All movement scenarios pass
- [x] Movement values can be tuned live
- [x] **The owner plays it and says the movement is fun.** Until then, no other milestone starts

### M2: smallest fun version

Pistol and shotgun, melee, beat cops, damage, health, heal, slow-motion refill, combo, death,
checkpoint, soul drop and recovery. Still gray-box.

- [x] The full fight, die, recover loop works and survives a restart
- [ ] The owner wants another round after dying

### M3: one real district

Generator, streaming, Downtown at target density, pedestrians, traffic, two cars, a motorbike, news
helicopter, heat 0-3, destruction, first art pass by Opus 5.6.

- [ ] Density rules and performance targets pass in this district
- [ ] The owner accepts the art direction before it is applied elsewhere

### M4: whole city and war

All districts, safehouses, all vehicles, wingsuit, heat 4-6 with tanks and jets.

- [ ] You can cross the city by any movement style without loading screens
- [ ] Heat 6 meets the performance target and is escapable with the starting kit

### M5: things to do

All weapons, shops, upgrades, interiors, robberies, heists, activities, discoveries.

- [ ] Content minimums in sections 6, 8, 9 and 10 are met
- [ ] Each bank and shop event can be completed by a loud and a smart route

### M6: finish

Final art, music, sound, UI, mod support and docs, options, optimization, bug fixing.

- [ ] Both example mods work without changes to the game
- [ ] The soak test passes; every asset has a recorded license or generator
- [ ] A friend can download, start and enjoy it without help

**Cut order if scope must shrink:** rain, extra seeds, cosmetics, old town, jetbike, scripted mods, half of
the interiors. Never cut: movement quality, hook, heat 6, flying vehicles, soul recovery.

## 16. Splitting work

After M1, these can run in parallel through their public interfaces: combat, AI and heat, vehicles,
world, UI, mods and tools, and art (Opus 5.6 only). One agent owns each `src/` folder at a time. Changes
to `src/core/` or to a content schema merge first, by themselves.

Do not parallelize M1. One agent should own the entire movement feel.

## 17. Open items

Defaults apply until the owner says otherwise.

1. "Do nothing" is read as: heat decays once you stop committing crimes, even in view of the police.
2. The 2 x 2 km area replaces the earlier 1 km² suggestion because the game now has jets.
3. Licenses for the rest of the soundtrack are unchecked.
4. The owner chose GPL; version 3 "or later" is the assumed variant.
5. The final name.
