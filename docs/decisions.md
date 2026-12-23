# Decisions

Changes to design defaults in `SPEC.md`, and technical choices it leaves open. Newest first.

## 2026-12-23: aiming, after the owner's second playtest

- **The right mouse button takes aim** (owner). It zooms in, narrows the spread to 40% and slows the view. The
  alternative fire moved to the middle mouse button and D-pad right.
- **The Typewriter fills the SMG slot,** because the owner missed an automatic weapon. The other two fire once per press.
  Its alternative fire doubles the rate for a much wider spread.
- **Aim assist helps with shooting, on every device** (owner: "should be better"). A shot within 2.5 degrees of a body
  bends onto it, and corners on the screen show whom it will hit. Taking aim pulls the view to someone within
  9 degrees. On a controller, the view also follows them and turns slower. It never picks the head. The option is now a
  strength, and 0 turns all of it off.
- **A kill refills 35% of the slow-motion meter** instead of 15%, and the meter shows it. The owner had not noticed it.
- **In third person, the body holds the weapon and turns to where it runs.** It faces the crosshair only while it fights.
- **Named keys follow the system, letters follow their position.** Someone who swapped Caps Lock and Esc gets that in the
  game too.

## 2026-12-23: the fight after the owner's first playtest

The owner: "Weapons are weak and ugly and unfun, police is dumb and ugly."

- **Real low-poly models now, not in M6.** M2 was planned as gray-box, but a fight between boxes cannot be judged.
  A Blender script builds them, and code animates their joints. The level itself stays gray-box.
- **Fewer, heavier hits.** The pistol is a revolver: two body shots or one headshot kill a cop. The charged shot goes
  through people and explodes where it stops. The shotgun kills at close range and throws the body.
- **Hits interrupt.** 20 damage or more staggers a cop and breaks its attack. A thrown body knocks over others.
- **A kill gives back one dash,** so killing keeps the player moving.
- **Red barrels** explode, chain, and throw the player too, for a fifth of their damage. A kicked one explodes where it
  lands.
- **Two kinds of cops.** Gunners run between low walls, duck, and aim along a visible laser before a burst. They fire
  wild shots on the way. Baton cops sprint in, raise the baton as a warning and lunge; they throw things at a player
  above them. At most three gunners aim precisely and two batons attack at once.
- **Cops notice being aimed at and roll away,** except while they attack. That is the moment to shoot them.
- **They share what they see,** spread out around the player, search where the player was heading, and sometimes panic
  when a colleague dies next to them.

## 2026-12-23: the smallest fight (M2)

Tests check these rules. The numbers are first guesses, live-tunable with F2.

- **The alert stands in for heat until M3.** Hurting a person alerts the law for 20 s. Killing cops brings more, up to
  14. `heat 0` keeps the law away, and any higher level keeps it alert.
- **Cops fire visible bullets at 52 m/s,** not instant hits, so moving, dashing and deflecting work. In one test run,
  four gunners took 240 HP in 6 s from a standing player, 40 at running speed and 30 at 25 m/s.
- **People are rigid bodies with locked rotation.** The hook, slams, blasts and fast players throw them with the rules
  that already moved props. Hitting something at over 10 m/s hurts them, and whoever threw them gets the credit.
- **Shots leave from the eye,** in both views, to the point under the crosshair. Only the tracer starts at the muzzle.
  In third person, a red cross shows where something blocks the way.
- **Recoil moves the weapon and shakes the view but never turns the aim,** like all other camera effects.
- **Each reload allows one timed press.** A miss costs no time, but unlimited tries would make mashing the best play.
- **An empty weapon reloads by itself,** and so does a holstered one, at half speed.
- **Weapon slots follow the class order in section 6,** so the pistol is 1 and the shotgun is 3. Both are carried from
  the start, because there is no shop yet. The weapon wheel waits until there are more than two.
- **Alternative fires:** a charged pistol shot that goes through people, and a shotgun blast that throws the player.
- **Moves extend a combo but never start one,** otherwise plain running would score.
- **Safehouses only save for now.** Loadouts, vehicles and fast travel need things that do not exist yet.
- **Quitting saves too,** besides the moments in section 13. Otherwise, souls earned since the last checkpoint are lost.
- **Dying always replaces the old soul drop,** even if there are no souls to drop.
- **Health belongs to a `Health` child node,** and every hit is a `Damage` applied to it, usually through `Damage.deal`.
- **Navigation is baked at startup** from the playground's colliders. M3 needs its own solution for streamed chunks.
- **Recordings do not hold weapons, health or cops,** so a replay of a fight can drift.

## 2026-12-23: M1 gate passed

The owner played the playground and called the movement fun. M2 may start.

## 2026-12-23: movement extras before M2

Proposed by the agent and approved by the owner.

- **A dash on the rope keeps the rope** and redirects the swing.
- **Slam bounce:** a jump within 0.2 s of a slam rises 2.2 m plus 60% of the fall, up to 18 m. Repeating it on flat
  ground settles near 5.5 m, so it cannot climb without limit.
- **A quick wall jump gives back all the speed the wall took,** instead of 70%.
- **Standing on a vehicle or heavy object carries the player,** and leaving it keeps its velocity.
- **A dim ring with a distance** marks surfaces that are too far for the hook.
- **The timed course uses real time,** so slow motion costs time. Best time: `user://records.json`; `course reset`
  clears it. Noclip and teleporting cancel a run. Changed tuning does not, so compare times with that in mind.
- **Speed lines, slide sparks and landing dust** scale with the "Speed effects" option; 0 turns them off.

## 2026-12-23: movement after the owner's first playtest

- **The dash follows the camera, up and down** (owner's request; section 3 said horizontal only). From the ground it
  lifts off only above 12 degrees. It keeps 40% of its climb speed, so it does not replace the hook.
- **No move stops at 30 m/s** (owner: the cap "feels forced"). The rope's pull fades toward 50 m/s, a dash always adds
  speed, and slide boosts fade out at 40 m/s instead of 28.
- **The hook's refire delay uses real time,** and a press during it waits. In slow motion, presses used to get lost.

## 2026-12-23: movement (M1)

Tests check these rules. Whether they are fun is the owner's call; every number is live-tunable with F2.

- **The body is a cylinder, not a capsule,** so it leaves ledges cleanly and steps are not ramps.
- **The simulation is one function,** `PlayerBody.simulate(input, real_delta)`. Tests run it in a loop at 60, 120 and
  240 Hz. It splits a tick where a dash, slide phase or mantle ends, so timing does not depend on the tick rate.
- **A plain dash fades** toward the speed before it, or running speed. A jump, slide or hook during the fade keeps the
  speed. A level dash cancels a fall, but continues a rise afterward.
- **Slide boosts recharge over 0.7 s,** about one full jump. This is what makes mashing crouch weak.
- **Slam needs a crouch press at least 3 m up.** Below that, held crouch means "slide on landing".
- **The rope turns the player instead of taking speed.** It always shortens a little. Its pull fades with speed, so
  chained swings cannot gain speed without limit.
- **Aim assist for the hook skips floors.** Otherwise, looking at the horizon targets the street.
- **A fast player knocks light objects away** instead of stopping dead. The tag `hook.yank` marks them.
- **Coyote time and the blocked-rope delay use game time;** jump, hook and interact buffers use real time.
- **Camera effects roll and move the view but never turn it,** so the crosshair is always the true aim.
- **`TestCraft` stands in for vehicles,** which arrive in M3. It exists to test hooking, hijacking and leaving.
- **Recordings are format 2** and hold the full movement state. They do not hold the rope, vehicles or props.
- **Sounds are synthesized at startup** in `PlayerFeedback`. They are placeholders until M6.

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
