# Mobalox Dev Journal

## How To Use This File

After each completed slice, append one new section using the template below.

---

## Slice Template

### Slice Name

Date:

Goal:

What was implemented:

How it works:

What was verified:

Problems found:

Lessons learned:

Next step:

---

## Initial Record

### Slice 0 - Base Combat Link

Date:

- 2026-03-18

Goal:

- verify the minimum combat path from client input to server hit result

What was implemented:

- client listens for `Q`
- client sends `UseSkill:FireServer("Q")`
- server receives skill intent
- server creates a forward-moving skill part
- server checks distance against `DummyTarget`
- hit changes target color

How it works:

- the client is only responsible for input and intent sending
- the server decides whether the cast can proceed
- projectile movement and hit check are both server-side

What was verified:

- input chain works
- remote communication works
- server-side combat result path works
- placeholder hit feedback works

Problems found:

- combat logic is still packed inside `Main.legacy.luau`
- `Q` is still hard-coded as a one-off test path
- target is only a placeholder part, not a real combat unit
- no cooldown or repeat-cast restriction yet

Lessons learned:

- using a plain `Part` as a target is effective for the first combat validation
- starting with the simplest server-authoritative loop was the right move
- prototype simplification is acceptable as long as layering is not broken

Next step:

- standardize the skill request path
- add cooldown rules
- prepare for combat logic extraction

### Slice 1 - Skill Request Standardization

Date:

- 2026-03-18

Goal:

- replace one-off test naming with a reusable ability request entry point

What was implemented:

- added shared constants for remote names and ability keys
- standardized the remote name to `RequestCastAbility`
- server now creates the remote folder and remote event if missing
- server validates whether the incoming ability key is supported
- client now sends ability intent through shared constants

How it works:

- shared constants define the names both sides rely on
- server bootstraps the remote instance during startup
- client waits for the standardized remote and sends only the ability key
- server rejects unsupported ability keys before entering cast logic

What was verified:

- request path is no longer tied to the old `UseSkill` naming
- remote and ability naming are now centralized
- the transport path is ready to support more than one ability

Problems found:

- combat execution is still inside `Main.legacy.luau`
- there is still only one actual ability implementation
- cooldown, cast gating, and combat state rules are still missing

Lessons learned:

- naming cleanup is not cosmetic here; it directly affects future expansion
- shared constants are a simple way to reduce client/server drift
- letting the server create required remotes reduces Studio-side setup fragility

Next step:

- add server-side cooldown tracking for the first ability
- keep the client as intent sender only
- prepare to move cast logic toward a combat module

### Hotfix - Constants Module Lookup

Date:

- 2026-03-18

Goal:

- fix Studio runtime errors caused by module instance name mismatch

What was implemented:

- updated server and client scripts to accept either `Constants` or `Constants.legacy`

How it works:

- both scripts first look for `ReplicatedStorage.Shared.Constants`
- if that does not exist, they fall back to `ReplicatedStorage.Shared.Constants.legacy`
- if neither exists, they now throw an explicit error instead of infinite waiting

What was verified:

- the previous infinite-yield path is removed in code
- module lookup is now compatible with common Studio naming

Problems found:

- local file naming and Studio instance naming are not guaranteed to match

Lessons learned:

- Roblox instance lookup should use Studio object names, not assume filesystem suffixes
- explicit failure is better than hidden infinite waiting during bootstrap

Next step:

- keep module naming conventions consistent between local files and Studio objects

### Hotfix - Reduce Projectile Replication

Date:

- 2026-03-18

Goal:

- reduce unnecessary server-to-client replication during prototype skill casts

What was implemented:

- removed the server-created moving projectile part from the `Q` skill prototype
- kept hit detection as pure server-side position simulation
- removed per-step distance logging

How it works:

- client still sends exactly one cast request
- server simulates projectile travel with a local position variable
- only the hit result changes shared world state

What was verified:

- the cast path no longer depends on replicating a moving `Part`
- high-frequency debug log spam was removed

Problems found:

- without client FX, the projectile is now logic-only and less visible

Lessons learned:

- current network pressure was mostly state replication, not repeated remote calls
- combat authority can stay server-side while visuals move client-side later

Next step:

- add a proper cooldown rule
- later introduce client-side cast VFX with server-side hit authority

### Hotfix - Basic Attack Readability

Date:

- 2026-03-20

Goal:

- make normal attacks readable without introducing a full animation pipeline

What was implemented:

- added a dedicated `PlayCombatFx` remote for non-skill combat feedback
- player and enemy hero basic attacks now broadcast a short attack tracer
- target point now gets a small hit flash on basic attack

How it works:

- server validates the basic attack and applies damage as before
- server also sends one lightweight combat FX event with attack start and hit position
- client renders a very short neon beam plus impact orb

What was verified:

- normal attacks are now visible even without custom character animations
- the FX path is separate from skill FX, so future attack polish can evolve independently

Lessons learned:

- a small, dedicated combat feedback layer is enough for prototype readability
- attack readability did not require changing damage or target selection rules

### Hotfix - Hero Basic Attack Style

Date:

- 2026-03-20

Goal:

- separate hero archetypes into melee vs ranged for normal attacks

What was implemented:

- added `AttackStyle` to hero archetypes
- ranged heroes now use `Q.CastRange` as their normal attack range
- melee heroes keep their short basic attack range
- enemy AI heroes now follow the same archetype attack-style rule

Current result:

- `Hum Mage` is ranged
- `Orc Warrior` is melee

### Hotfix - Client-side Ability FX

Date:

- 2026-03-18

Goal:

- restore visible projectile feedback without bringing back heavy server replication

What was implemented:

- added a `PlayAbilityFx` remote
- server now broadcasts one FX event when a cast is accepted
- client creates and animates the projectile locally
- server still keeps hit detection authority

How it works:

- client sends one cast request
- server validates and simulates the projectile for hit logic
- server sends one FX broadcast with ability key, start position, and direction
- each client renders the projectile locally using shared visual config

What was verified:

- network-heavy server-side moving part replication is still avoided
- visible projectile feedback path is restored in code structure

Problems found:

- visual path and logical path are now separate, so later they must stay numerically aligned

Lessons learned:

- the right split is intent on client, authority on server, visuals on client
- perceived "too much communication" was really a replication pattern problem

Next step:

- add cooldown rules on the server
- later move combat and FX handling into separate modules

### Hotfix - Normalize Shared Constants File

Date:

- 2026-03-18

Goal:

- align the local workspace with the Studio module name `Constants`

What was implemented:

- added a canonical shared file at `ReplicatedStorage/Shared/Constants.luau`

How it works:

- the local workspace now has a file whose name matches the Studio-side module name
- this reduces sync ambiguity between local files and Studio instances

What was verified:

- the repository now contains a correctly named constants source file

Problems found:

- the local `Shared` folder still contains older placeholder/renamed files

Lessons learned:

- if Studio object names and local filenames drift apart, debugging becomes much harder
- shared modules should use one stable canonical name early

Next step:

- use `Constants` as the single source of truth

### Slice 2 - Cooldown and Cast Rules

Date:

- 2026-03-18

Goal:

- stop repeated `Q` spam from producing unrestricted casts

What was implemented:

- added shared cooldown config for `Q`
- added per-player, per-ability cooldown tracking on the server
- rejected requests that arrive before cooldown expiry
- cleaned up cooldown state when players leave

How it works:

- server reads cooldown duration from shared constants
- when a valid cast starts, the server stores the current `os.clock()` time
- later requests check remaining cooldown before any cast logic runs
- requests still come from the client as intent only

What was verified:

- cooldown enforcement now happens on the server
- repeated key spam during the cooldown window is rejected
- the cooldown path is generic enough to reuse for future abilities

Problems found:

- client still has no cooldown UI, so rejection feedback is currently server-side only

Lessons learned:

- cooldown belongs on the server even for prototype combat
- using shared config for cooldown values avoids hard-coding rules in transport logic

Next step:

- upgrade `DummyTarget` into a minimal damageable combat unit
- later expose cooldown state to the client if needed

### Hotfix - Canonical Main Filename

Date:

- 2026-03-18

Goal:

- create a local server main file whose name matches the Studio instance name more closely

What was implemented:

- added `ServerScriptService/game/Main.luau` as the canonical server script source
- kept `Main.legacy.luau` in place for sync safety during migration
- added sync migration notes documentation

How it works:

- the project now has a standard non-legacy main script filename
- Studio sync can be redirected to the canonical file without deleting backups first

What was verified:

- canonical local path now exists for the server main script

Problems found:

- the workspace still contains multiple historical files, so sync cleanup is not finished yet

Lessons learned:

- filename normalization should be done by adding a canonical path first, then retiring legacy paths later
- deleting old files too early would create unnecessary sync risk

Next step:

- point Studio sync to `Main.luau`
- after confirming stability, retire unused legacy files

### Slice 3 - Target Unit and Damage Feedback

Date:

- 2026-03-18

Goal:

- upgrade `DummyTarget` from color-only placeholder into a minimal damageable unit

What was implemented:

- added shared damage config for `Q`
- added shared dummy target config for max health, colors, and respawn delay
- initialized `DummyTarget` health through attributes
- applied damage on hit and printed health changes
- added death state and timed respawn

How it works:

- `DummyTarget` stores `MaxHealth` and `Health` as attributes
- each `Q` hit applies fixed damage from shared constants
- non-lethal hits flash red and then return to alive color
- lethal hits switch the target into a dead visual state and respawn it later

What was verified:

- hit results are now actual combat state changes, not only cosmetic color swaps
- `DummyTarget` can be damaged multiple times until death
- a dead target can return automatically without manual Studio reset

Problems found:

- there is still no floating damage text or visible health bar

Lessons learned:

- using attributes is a clean prototype-friendly way to attach combat state to world objects
- once units have health, later minion and tower logic can reuse the same mental model

Next step:

- start extracting combat logic out of `Main`
- later add visible health UI or simple world-space feedback if needed

### Slice 4 - Combat Module Extraction

Date:

- 2026-03-18

Goal:

- separate bootstrap logic from combat implementation

What was implemented:

- added `ServerScriptService/game/CombatService.luau`
- moved remote setup, cooldown checks, Q handling, and dummy target damage logic into the service
- reduced `Main.legacy.luau` to constants resolution plus service startup

How it works:

- `Main` loads shared constants and starts `CombatService`
- `CombatService` owns remotes, validation, cooldowns, hit resolution, and dummy target lifecycle

What was verified:

- combat-specific code no longer lives directly in the server entry script
- future abilities can be added in the service instead of growing `Main`

Problems found:

- constants resolution is still duplicated between server and client bootstrap code

Lessons learned:

- extracting the first service early reduces risk before minions and towers increase complexity
- bootstrap scripts should stay thin and avoid owning gameplay state

Next step:

- begin designing the next unit-facing expansion without growing `Main` again
- later consider extracting shared module resolution helpers if duplication becomes noisy

### Slice 5 - Minion Prototype

Date:

- 2026-03-18

Goal:

- create the first moving lane unit so the prototype is no longer only hero-versus-target

What was implemented:

- added shared minion config
- added `ServerScriptService/game/MinionService.luau`
- minions now spawn from `BlueSpawn`
- a basic minion moves toward `DummyTarget`
- the minion attacks on a fixed interval when in range

How it works:

- `Main` now starts `MinionService` alongside `CombatService`
- `MinionService` spawns up to one active prototype minion at a time
- the minion walks until it reaches attack range
- once in range, it repeatedly damages `DummyTarget`

What was verified:

- the project now has a non-player unit participating in the lane
- movement and attack loops exist for a basic minion
- `DummyTarget` can now be pressured by both hero abilities and lane units

Problems found:

- minion and dummy target damage code are still partially duplicated between services
- this prototype assumes `Workspace.Spawns.BlueSpawn` exists

Lessons learned:

- adding one autonomous unit quickly exposes where future shared unit logic should live
- keeping the first minion intentionally simple is the right tradeoff before tower logic

Next step:

- add a minimal tower prototype that can respond to lane pressure
- later unify shared damageable-unit logic across services

### Hotfix - Free Cast Independent Of Target State

Date:

- 2026-03-18

Goal:

- ensure directional ability casting is not blocked by target death state

What was implemented:

- removed the early cast rejection that depended on `DummyTarget` being alive
- moved target liveness checks into the per-step hit resolution path

How it works:

- `Q` can now always be cast when player state and cooldown allow it
- the projectile simulation still runs even if the dummy target is dead or missing
- only live targets can receive hit results

What was verified:

- target death no longer prevents skill release
- cast gating is now separated from hit validation

Problems found:

- current prototype still assumes only one primary lane target for the skill test

Lessons learned:

- cast permission and hit permission are different rules and should not be mixed
- even in a prototype, target state should not block free-direction ability release

Next step:

- keep this rule when expanding toward more units and towers

### Slice 6 - Tower Prototype

Date:

- 2026-03-18

Goal:

- add a first defensive structure that can contest lane pressure

What was implemented:

- added shared tower config
- added `ServerScriptService/game/TowerService.luau`
- `RedTower` now looks for nearby `BlueMinion` targets
- tower damage now kills minions through `MinionService`

How it works:

- `Main` now starts `TowerService`
- `TowerService` scans for the nearest valid minion within range
- when its attack interval is ready, the tower damages that minion
- `MinionService` now exposes minion damage handling for tower use

What was verified:

- lane units are no longer free to walk forward forever
- the prototype now has a basic defensive response layer
- minion death can now come from both attrition and tower fire

Problems found:

- tower targeting is still intentionally simple and does not include full aggro rules

Lessons learned:

- adding one simple tower changes the lane from passive movement into contested space
- minion health logic needed a reusable entry point as soon as a second attacker type appeared

Next step:

- validate the full single-lane push loop with hero, minion, and tower together
- later add more realistic tower aggro behavior

### Slice 7 - Lane Push Loop

Date:

- 2026-03-18

Goal:

- connect player action to lane pressure instead of leaving hero combat isolated from lane units

What was implemented:

- increased minion spawn frequency for faster validation
- updated `Q` hit resolution so it can damage `BlueMinion`
- kept `DummyTarget` as a fallback lane test target

How it works:

- projectile steps now scan the lane for valid live targets
- if a minion is the first target in range, `Q` damages the minion
- if no minion is hit, the same projectile can still hit `DummyTarget`

What was verified:

- player skill use can now directly change the minion state
- the lane is no longer only minion-versus-tower or hero-versus-dummy

Problems found:

- target selection is still primitive and based on nearest overlap during projectile stepping

Lessons learned:

- the push loop starts to feel real as soon as hero actions can alter the lane population
- even a simple prototype benefits from faster spawn cadence during iteration

Next step:

- observe whether hero clear speed, minion pressure, and tower damage feel roughly proportional
- later upgrade lane targeting rules and introduce broader wave logic

### Hotfix - Push Toward Tower

Date:

- 2026-03-18

Goal:

- shift the lane test from dummy-target pressure into actual tower pressure

What was implemented:

- changed minion target from `DummyTarget` to `RedTower`
- increased lane spawn frequency and wave size for faster observation
- added tower health attributes and a visible health billboard

How it works:

- minions now spawn in groups of four
- each minion walks toward `RedTower` and attacks it in range
- tower health updates through attributes and a billboard fill bar
- destroyed towers stop attacking

What was verified:

- the lane can now demonstrate direct push pressure against a structure
- tower state is now visible without relying only on logs

Problems found:

- the project still mixes structure damage logic and unit damage logic across services

Lessons learned:

- once units push a structure instead of a dummy target, the lane starts to resemble a real objective flow
- visible health bars are important as soon as structures become targets

Next step:

- validate whether four-minion waves plus hero clearing produce a readable push cycle

### Hotfix - Tower Chain And Minion Separation

Date:

- 2026-03-18

Goal:

- stop minions from collapsing into one unreadable stack at the tower
- allow the lane push to continue after `RedTower` is destroyed

What was implemented:

- changed minion targeting from one tower name to an ordered list: `RedTower`, then `RedTower2`
- added basic minion separation steering while moving
- enabled minion collision on the prototype parts
- updated `TowerService` to initialize and run multiple red towers in one lane

How it works:

- each minion now looks for the first alive tower in the configured target list
- when `RedTower` dies, surviving minions reacquire `RedTower2`
- movement now combines forward motion with a simple repulsion vector from nearby minions
- each live tower keeps its own attack timer and continues defending independently

What was verified:

- code now supports sequential lane objectives instead of stalling after the first tower
- tower-side logic is no longer hard-coded to a single `RedTower`
- minion movement now has a built-in anti-overlap rule

Problems found:

- minions are still anchored parts, so this is steering-based separation, not full humanoid crowd physics
- hero-to-minion interference is still prototype-level and depends on part collision rather than pathfinding

Lessons learned:

- a single missing fallback objective breaks the whole lane loop once the first tower falls
- even a small separation force makes prototype waves much easier to read and debug

Next step:

- verify in Studio that minions really switch from `RedTower` to `RedTower2`
- observe whether the current separation strength is enough or needs tuning

### Hotfix - Tower Cleanup And Compact Waves

Date:

- 2026-03-18

Goal:

- stop minions from pushing against destroyed tower corpses
- shorten the wave footprint so repeated spawns stay readable

What was implemented:

- destroyed towers now become non-collidable, invisible, and are removed from the world
- minion spawning now uses a compact two-column formation instead of one long horizontal line
- added separate row and column spacing controls for wave layout

How it works:

- when a tower reaches zero health, its billboard is removed and the part is destroyed shortly after
- each wave now spawns as a short block, with two minions side-by-side and the rest behind them
- spawn offsets are based on the spawn part orientation so the formation stays aligned with lane direction

What was verified:

- code no longer leaves dead tower geometry behind as an obstacle
- wave layout is now configurable without rewriting the spawn loop

Problems found:

- compact waves still rely on simple steering rather than full group movement

Lessons learned:

- removing dead objective geometry is necessary once lane targets are sequential
- wave readability depends as much on formation shape as on spawn timing

### Hotfix - Fixed Wave Spawning

Date:

- 2026-03-18

Goal:

- switch minion spawning from refill logic to real fixed waves

What was implemented:

- removed the active-cap refill gate from `MinionService`
- each spawn tick now creates a full wave using `SpawnCount`

How it works:

- the service no longer checks how many old minions are still alive before spawning
- every `SpawnInterval`, it spawns a complete wave in the configured formation

What was verified:

- later waves are now allowed to overlap in time with earlier surviving waves
- wave shape is no longer distorted by partial refill behavior

Problems found:

- without a total unit cap, very long unattended tests can accumulate many active minions

Lessons learned:

- MOBA lane behavior needs true wave cadence, not occupancy-based refill spawning

### Slice 8 - Hero Health, Respawn, And Tower Threat

Date:

- 2026-03-18

Goal:

- turn the player character into a real lane unit with health, death, respawn, and tower risk

What was implemented:

- added `HeroService` for hero health initialization and respawn flow
- heroes now get a world-space health bar attached to `HumanoidRootPart`
- hero respawn now places the character back at `RedSpawn`
- `BlueTower` and `BlueTower2` now scan for living heroes and attack them
- `Main` now boots `HeroService` before the other gameplay services

How it works:

- on character spawn, the server sets hero max health and current health
- when the hero dies, the service waits for the configured respawn delay and reloads the character
- blue towers use the same beam attack style as lane towers, but target player characters instead of minions

What still needs Studio verification:

- confirm the hero health bar appears correctly on spawn
- confirm entering `BlueTower` range causes tower damage to the hero
- confirm hero death triggers respawn at `RedSpawn`

Problems found:

- this slice currently uses built-in Humanoid health while lane units and towers still use custom attribute health
- hero-side combat is now connected to tower damage, but hero-vs-hero combat does not exist yet

Lessons learned:

- once heroes can actually die to map structures, the lane starts to feel less like a sandbox
- hero lifecycle is important enough to justify its own service before adding more combat rules

### Hotfix - Tower Aggro Table

Date:

- 2026-03-18

Goal:

- replace simple tower target priority with a reusable aggro model

What was implemented:

- towers now maintain per-target aggro tables
- blue minions entering red tower range get base aggro `100`
- heroes entering blue tower range get base aggro `0`
- when a hero attacks a tower, that tower adds `20` aggro to that hero
- added a hook for future hero-vs-hero combat to add `120` aggro when a hero attacks an enemy hero under tower
- targets that die or leave tower range are removed from the aggro table immediately

How it works:

- each tower refreshes valid targets inside its attack range
- the tower selects the target with the highest aggro value
- if two targets have the same aggro, the closer one wins
- no aggro decay exists yet; leaving range clears the target naturally

What was verified in code:

- tower attack choice is now driven by aggro scores instead of only nearest-target scanning
- hero attacks on towers now feed aggro back into `TowerService`

Problems found:

- the `+120` hero-under-tower rule is prepared through a service hook, but current prototype still lacks hero-vs-hero combat to trigger it naturally

Lessons learned:

- building aggro as explicit tower state is cleaner than encoding more special cases into attack order checks
- range-exit cleanup is enough for the current prototype; decay can wait until the combat space gets denser

### Slice 9 - Enemy Hero Prototype

Date:

- 2026-03-18

Goal:

- create a minimal enemy hero so hero-vs-hero combat and tower aggro escalation can be tested without a second real player

What was implemented:

- added `EnemyHeroService`
- the enemy hero now spawns as a blue cylinder at `BlueSpawn`
- the AI enemy hero moves toward the closest player and basic-attacks in range
- the enemy hero has health, death, respawn, and a world-space health bar
- player `Q` and basic attacks can now damage the enemy hero
- attacking the enemy hero under blue tower now feeds the `+120` tower aggro rule
- enemy hero attacking the player under red tower now feeds the mirrored aggro rule for red towers

How it works:

- the enemy hero is a server-driven anchored part, not a Humanoid NPC
- its behavior loop repeatedly finds the nearest living player, moves closer, and attacks on cooldown
- combat services treat the enemy hero as another valid hit target alongside minions and towers
- tower aggro notifications now work for both player-on-enemy-hero and enemy-hero-on-player cases

What still needs Studio verification:

- confirm the blue cylinder spawns correctly and respawns after death
- confirm `Q` and basic attack both damage the enemy hero
- confirm hitting the enemy hero under blue tower pulls blue tower aggro as intended
- confirm enemy hero attacking the player under red tower pulls red tower aggro as intended

Problems found:

- the enemy hero is still a pure prototype unit and does not use Humanoid movement or pathfinding
- current AI is intentionally simple and will not handle complex map geometry intelligently

Lessons learned:

- a fake enemy hero is enough to unlock meaningful tower-aggro and PvP validation before multiplayer exists
- keeping the enemy hero as a simple server-owned shape avoids rigging overhead during prototype combat iteration

### Hotfix - Minimal Target Lock

Date:

- 2026-03-19

Goal:

- make hero basic attacks testable against a chosen unit instead of always relying on nearest-target fallback

What was implemented:

- added a `RequestSetTarget` remote
- clicking a valid target now highlights it locally
- the server stores one locked target per player
- basic attacks now prefer the locked target when it is still valid and in range

How it works:

- left-clicking a valid enemy target both updates the lock and triggers a basic attack
- valid targets currently include blue minions, the enemy hero cylinder, and blue towers
- if the locked target dies, disappears, or becomes invalid, the server clears it and falls back to nearest-target logic

What still needs Studio verification:

- confirm clicking a target shows a highlight consistently
- confirm repeated basic attacks stay on the locked target while it remains in range
- confirm losing the target falls back cleanly to nearest-target selection

Lessons learned:

- even a very small targeting layer improves combat testing quality without needing a full target UI
- target lock should stay subordinate to combat validity rules, not bypass them

### Slice 10 - Enemy Hero Skill Combat

Date:

- 2026-03-19

Goal:

- move hero-vs-hero testing beyond basic attacks by giving the enemy hero one simple skill

What was implemented:

- added enemy hero ability config to shared constants
- the enemy hero can now cast a simple ranged beam attack on the player
- the skill has its own cooldown, range, damage, and flash color
- skill hits also notify tower aggro just like enemy basic attacks do

How it works:

- the enemy hero behavior loop now checks skill range before deciding whether to move or basic-attack
- if the skill cooldown is ready and the player is in range, the enemy hero fires a short-lived beam and applies damage
- if the skill is not ready, the AI falls back to its existing movement and basic-attack loop

What still needs Studio verification:

- confirm the enemy hero beam is visible enough during combat
- confirm the skill damage lands at the expected cadence
- confirm red tower aggro still reacts correctly when the enemy hero uses the skill under tower

Lessons learned:

- adding one clean ability to the AI is enough to turn PvP testing from stat trading into actual combat interaction
- ability tuning should stay in shared constants from the start, because attack speed and skill cadence will later vary by hero type

### Slice 11 - Locked Target Priority For Q

Date:

- 2026-03-19

Goal:

- let the minimal target lock system affect hero skill testing, not only basic attacks

What was implemented:

- `Q` now checks the player's locked target during projectile travel
- if the locked target is valid and actually intersects the current projectile step, it is chosen before fallback targets
- if the locked target is not on the path, the old hit logic still runs unchanged

How it works:

- the player still chooses the cast direction manually
- `Q` does not auto-turn toward the locked target
- each projectile step first checks whether the locked target is close enough to that step position
- only then does it override the normal minion / hero / tower overlap scan

What still needs Studio verification:

- confirm that a locked enemy hero gets hit first when standing on the projectile path
- confirm that a locked target off to the side does not get auto-hit
- confirm that minions can still block `Q` when the locked target is not actually on the path

Lessons learned:

- target lock improves skill testing without changing the game's free-aim identity
- keeping lock priority subordinate to projectile geometry avoids accidentally turning `Q` into an auto-target skill

### Hotfix - Q Directed Cast On Locked Target

Date:

- 2026-03-19

Goal:

- convert `Q` into a practical directed skill for locked-target testing without removing the existing free-cast fallback

What was implemented:

- when a valid target is locked, `Q` now computes its travel direction from the player to that target instead of using character facing
- the skill keeps its projectile travel and FX, but the direction is target-driven
- the locked target is treated as the intended hit target rather than something that still has to win against path blockers first

How it works:

- if the player has a valid locked target, the server points `Q` at that target automatically
- if there is no locked target, `Q` still uses the old forward-facing release path
- directed casts still reuse the same damage resolution for minions, enemy heroes, towers, and the old dummy target fallback

What still needs Studio verification:

- confirm a locked tower can be hit by `Q` even when the hero is not facing it
- confirm a locked enemy hero can be hit by `Q` even while the hero body is facing elsewhere
- confirm unlocked `Q` casts still work like the original free-direction skill

Lessons learned:

- once a lock system exists, directed skills feel more coherent than trying to preserve free aim and lock priority at the same time
- keeping the free-cast fallback avoids breaking current controls while moving toward more explicit skill types

### Slice 12 - Ability Type Split

Date:

- 2026-03-19

Goal:

- stop treating all hero skills as one mixed behavior and formally separate targeted single-target casts from free-direction projectile casts

What was implemented:

- added explicit ability type constants
- `Q` is now configured as a `targeted_single` skill
- targeted single-target handling now requires a valid locked target in cast range
- projectile handling was separated into its own path for future piercing AoE skills

How it works:

- `CombatService` now dispatches skill execution by ability type instead of keeping all behavior under one ad hoc `Q` path
- targeted skills use the player's locked target and do not depend on character facing
- projectile skills keep the old forward-direction movement and path-based hit logic

What still needs Studio verification:

- confirm `Q` still works correctly as a locked-target single-target spell
- confirm `Q` now cleanly rejects casting when no valid target is locked
- confirm the split is ready for a future free-aim projectile skill without touching targeted spell logic again

Lessons learned:

- skill taxonomy needs to exist before the second or third real spell, not after
- separating targeted and projectile behavior early reduces future rework when AoE and piercing rules arrive

### Slice 13 - Second Skill Prototype

Date:

- 2026-03-19

Goal:

- add a real second hero skill so the new targeted-vs-projectile split is exercised by actual gameplay

What was implemented:

- added `E` as a second hero ability key
- configured `E` as a `projectile_pierce_aoe` skill
- `E` now fires in the hero's facing direction and can hit multiple targets along its path
- `Q` remains a targeted single-target spell, while `E` validates the free-direction projectile branch

How it works:

- pressing `E` sends a normal ability request to the server
- `CombatService` routes the cast by ability type
- the projectile branch now tracks already-hit targets and keeps traveling instead of stopping on the first one
- valid targets along the path can each be damaged once per cast

What still needs Studio verification:

- confirm `E` can hit multiple minions in one cast
- confirm `E` still damages enemy heroes and towers if they are inside the projectile path
- confirm `Q` and `E` use independent cooldown timers and remain behaviorally distinct

Lessons learned:

- the ability type split becomes much more trustworthy once both branches are exercised by real skills
- piercing AoE behavior should be implemented as multi-hit path processing, not as a renamed single-hit projectile

### Slice 14 - Minimal Hero Progression

Date:

- 2026-03-19

Goal:

- add the smallest useful level-up loop so lane fighting produces visible stat growth

What was implemented:

- heroes now track level, current experience, and experience needed for the next level
- killing minions grants experience
- killing the enemy hero grants more experience
- leveling up now increases max health, basic attack damage, and skill damage automatically

How it works:

- progression state is stored on the player as attributes
- `HeroService` computes scaled health and damage from the current level
- combat code now asks `HeroService` for scaled basic attack and ability damage instead of only reading raw constants
- lethal hits on minions and the enemy hero now award experience back to the attacking player

What still needs Studio verification:

- confirm killing minions actually levels the player after enough last hits
- confirm max health increases on level up and the health bar updates correctly
- confirm both `Q` and `E` damage increase after leveling up

Lessons learned:

- progression is much easier to add cleanly once combat damage is routed through service-level helpers instead of hard-coded numbers everywhere
- storing level state on the player is enough for a prototype and keeps future UI work straightforward

### Hotfix - Nearby XP Instead Of Last-Hit XP

Date:

- 2026-03-19

Goal:

- align progression with the project rule that nearby participation grants experience instead of strict last-hit ownership

What was implemented:

- minion death XP is now granted to living nearby heroes instead of only the last damage source
- enemy hero death XP is also granted by nearby range
- added a shared experience-share radius config

How it works:

- when a blue minion or the enemy hero dies, `HeroService` scans for living heroes inside the configured share radius
- every nearby valid hero gets the configured experience reward
- towers, allied units, or non-player sources no longer block experience as long as the player stayed close enough

Lessons learned:

- if the design does not include a last-hit rule, progression should be proximity-based from the start
- nearby XP is easier to reason about during prototype combat than kill-credit ownership

### Hotfix - Enemy Hero Level Display And Growth

Date:

- 2026-03-19

Goal:

- make enemy hero progression visible and keep it participating in the same basic growth loop as the player hero

What was implemented:

- enemy hero now shows `Lv.X` above its health bar
- enemy hero now tracks its own level and experience
- nearby red minion deaths can grant XP to the enemy hero
- killing the player hero also grants XP to the enemy hero
- leveling up now increases enemy hero max health, attack damage, and ability damage

How it works:

- enemy hero progression is stored inside `EnemyHeroService`
- when valid nearby events happen, the service adds XP and checks for level-up thresholds
- on level up, the enemy hero refreshes its max health and updates the billboard level text

Lessons learned:

- if both sides are meant to feel like heroes, both sides need visible progression cues
- for the prototype, mirrored growth behavior is more useful than making the AI side economically special too early

### Hotfix - Minions Attack Heroes And Level-Up No Longer Full-Heals

Date:

- 2026-03-19

Goal:

- align lane combat with expected MOBA behavior by letting minions pressure enemy heroes
- stop level-up from acting like a hidden full-heal button

What was implemented:

- blue minions can now target nearby player heroes
- red minions can now target the nearby enemy hero
- hero and enemy hero level-up logic now preserves current health instead of resetting to full

How it works:

- minions now scan nearby hostile heroes in addition to hostile minions
- if a hostile hero is the nearest valid combat target in aggro range, the minion can attack that hero
- on level up, max health increases but current health is clamped instead of restored to max

Lessons learned:

- lane units feel much more believable once they threaten heroes instead of acting like structure-only drones
- level gain should improve survivability over time, not silently erase combat risk by restoring all missing health

### Hotfix - Stop Hero Respawn And AI After Match End

Date:

- 2026-03-19

Goal:

- make the end-of-match state actually stop ongoing hero lifecycle loops instead of only showing a win message

What was implemented:

- player hero respawn now aborts if the match is already over
- enemy hero respawn now aborts if the match is already over
- enemy hero behavior loop now stops acting once the base win condition has been reached

Lessons learned:

- a win banner alone is not enough; match-end state must also shut down autonomous lifecycle systems
- respawn timers and AI loops need the same match-state guard as objective damage

### Hotfix - Bases Now Fight Back

Date:

- 2026-03-19

Goal:

- make the base feel like the final defensive objective instead of a passive health sponge

What was implemented:

- bases now fire a heavier laser attack
- base beam is thicker than tower beam and does more damage
- red base attacks blue minions first, then the enemy hero
- blue base attacks red minions first, then the player hero

Lessons learned:

- the last objective should create immediate pressure instead of only waiting to be destroyed
- reusing the same beam language as towers keeps the prototype readable while still making bases feel stronger

### Hotfix - Base Aggro Aligned With Tower Aggro

Date:

- 2026-03-19

Goal:

- stop base targeting from feeling inconsistent relative to tower behavior

What was implemented:

- bases now maintain aggro tables just like towers
- minions get base aggro when inside range
- heroes start at low aggro and gain more by attacking the base or fighting heroes under the base
- base target selection now resolves by highest aggro, then nearest distance

Lessons learned:

- if towers and bases are both defensive structures, they need the same aggro language or the combat space feels arbitrary
- once aggro exists, most “targeting feels messy” problems become parameter tuning instead of structural rewrites

### Milestone - HUD, Skill Upgrades, Lane Clash, And Base Win State

Date:

- 2026-03-19

Goal:

- complete the next playable layer after basic progression by adding readable player feedback, skill growth, lane unit interaction, and an actual end condition

What was implemented:

- added a lightweight player HUD showing level, XP, skill points, and `Q` / `E` levels
- added skill upgrade input: `1` upgrades `Q`, `2` upgrades `E`
- added respawn countdown text on the client
- added minion-versus-minion combat so waves fight before continuing to structures
- added `BaseService` with `RedBase` and `BlueBase` as final objectives
- added match-end messaging when a base is destroyed

How it works:

- hero progression state now also tracks skill points and per-ability levels
- upgrading `Q` and `E` increases their damage through the shared combat damage path
- minions now prioritize nearby enemy minions before retargeting towers and bases
- once all lane towers are gone, minions move to the enemy base
- destroying a base fires a match-end event to all clients and stops the lane from continuing normally

What still needs Studio verification:

- confirm the HUD updates live when leveling, gaining XP, and spending skill points
- confirm `1` and `2` actually increase `Q` and `E` damage
- confirm blue and red minions now stop to fight each other on contact
- confirm a base appears, takes damage, and ends the match when destroyed
- confirm death now shows a countdown until respawn

Lessons learned:

- once multiple progression variables exist, a simple HUD becomes mandatory for useful testing
- wave-vs-wave interaction and a real base objective are what turn a lane prototype into an actual round structure

### Slice 15 - Enemy Hero AI State Machine

Date:

- 2026-03-19

Goal:

- move the enemy hero from a single chase loop into a more readable lane-aware behavior model

What was implemented:

- added AI state config under `Constants.EnemyHero.AI`
- replaced the enemy hero's old one-mode behavior with four states: `Push`, `Fight`, `Retreat`, and `Defend`
- enemy hero now follows nearby blue minions while pushing
- enemy hero now retreats toward blue towers / blue base when health is low
- enemy hero now regenerates while safely retreating near a blue defensive anchor
- enemy hero now defends blue structures when a player enters their defense radius

How it works:

- `Push`: move up the lane with nearby blue minions, otherwise advance toward the next red objective
- `Fight`: engage the player when the player is close enough in open lane space
- `Retreat`: disengage at low health, run back to the nearest living blue tower or blue base, and recover health there
- `Defend`: when the player threatens a blue tower or base, the enemy hero moves to intercept and uses normal attack / skill logic

What should be verified:

- enemy hero should no longer blindly chase the player across the whole lane
- low-health enemy hero should fall back toward blue defenses instead of suiciding forward
- if the player approaches blue towers or blue base, the enemy hero should move into a defensive response
- when no immediate fight exists, the enemy hero should feel like it is rejoining the blue push rather than standing idle

Lessons learned:

- a small state machine gives much better readability than stacking more conditions onto one chase loop
- retreat behavior only makes sense once the AI can heal at a meaningful safe anchor

### Slice 16 - Player Recall

Date:

- 2026-03-19

Goal:

- give the player hero a simple return-to-base action so lane sustain and reset timing are no longer AI-only

What was implemented:

- added a `RequestRecall` remote
- pressing `B` now starts a recall channel
- successful recall returns the hero to `RedSpawn` and fully restores health
- taking damage cancels recall immediately
- the client HUD now shows recall status and countdown

How it works:

- the client sends a recall request on `B`
- `HeroService` starts a timed recall token for that player
- if the player is damaged during the channel, the token is cleared and recall stops
- if the timer completes, the hero is teleported to spawn and healed to max

What should be verified:

- pressing `B` should show a recall countdown on screen
- if the countdown completes, the hero should appear at `RedSpawn` with full health
- if the hero is hit during recall, the recall countdown should disappear and the teleport should not happen

Lessons learned:

- once AI can reset to base, the player needs the same core affordance or lane pacing feels asymmetric
- for the prototype, damage interruption is enough; movement cancellation can wait until movement controls become more formal

### Slice 17 - Client-side Vision Filter

Date:

- 2026-03-19

Goal:

- add a prototype-friendly MOBA vision layer without building full map fog

What was implemented:

- added shared vision config for radius, update interval, and default toggle state
- enemy units now hide on the client when outside allied vision
- allied vision currently comes from the player hero, red minions, red towers, and red base
- added a HUD button to toggle the system on and off for debugging

How it works:

- the server still keeps all gameplay state and combat authority
- the client periodically gathers allied vision source positions
- enemy units are only rendered when within the configured vision radius of at least one allied source
- disabling the toggle restores all enemy units immediately

What should be verified:

- with fog on, enemy minions / enemy hero / blue towers / blue base should disappear when outside vision
- walking forward with the player hero should reveal nearby enemy units again
- red minions pushing the lane should reveal enemy units even when the player hero is farther back
- turning the debug toggle off should immediately show all enemy units again

Lessons learned:

- for prototype combat, hiding enemy units is much cheaper and clearer than building a full visual fog layer
- keeping fog client-only preserves current server combat logic and avoids unnecessary authority changes

### Slice 18 - Brush Visibility Zones

Date:

- 2026-03-19

Goal:

- add a simple MOBA-style brush rule on top of the existing client-only vision filter

What was implemented:

- added `Workspace.Brush` support in the client vision system
- brush parts such as `Brush1` to `Brush4` are now treated as special hidden zones
- enemy units inside a brush no longer use normal vision-radius reveal
- enemy units in brush become visible only when an allied vision source is inside that same brush

How it works:

- the client checks whether each allied vision source and each enemy unit is inside a brush part
- if the enemy unit is not in brush, the old radius-based vision rule still applies
- if the enemy unit is in brush, the unit is hidden unless at least one allied source is also inside that same brush part

What should be verified:

- an enemy hero or enemy minion entering `Brush1` should disappear if no allied unit is inside `Brush1`
- if the player hero steps into the same brush, the hidden enemy should become visible again
- enemies outside brush should continue using the normal vision-radius rule
- the fog debug toggle should still override and reveal everything when turned off

Lessons learned:

- brush works best as a visibility override layered on top of normal vision, not as a replacement for the whole system
- using plain `Part` zones keeps the prototype editable in Studio and easy to expand later

### Slice 19 - Match-end Client Freeze And Result Panel

Date:

- 2026-03-19

Goal:

- make the end of the match feel final on the client instead of leaving the player in a still-interactive combat screen

What was implemented:

- all player combat input now stops after `match_end`
- the fog debug toggle is disabled after match end
- the old single-line winner text was replaced by a clearer centered result panel
- the result panel now shows `Victory` for red-side win and `Defeat` for blue-side win

How it works:

- the client already receives `match_end` from `BaseService`
- once that event arrives, the client stores a local `matchEnded` flag
- input handling exits immediately while that flag is set
- the HUD reveals a larger result panel and disables the fog toggle button

What should be verified:

- after a base is destroyed, the player should no longer be able to cast, attack, upgrade skills, or recall
- the result panel should say `Victory` when red wins and `Defeat` when blue wins
- the fog toggle button should stop responding after the match is over

Lessons learned:

- stopping respawns and AI is not enough; client input also has to be frozen for a clean end state
- a dedicated end panel communicates outcome much better than reusing a small status label

### Hotfix - End Panel KDA

Date:

- 2026-03-19

Goal:

- make the final result panel more informative by showing the player's combat record

What was implemented:

- added persistent player attributes for `HeroKills`, `HeroDeaths`, and `HeroAssists`
- player deaths now increment on hero death
- enemy hero deaths now award kill credit to the killer and assist credit to other recent contributors
- the top-left HUD now shows live `K / D / A`
- the end panel now prints `K / D / A` under `Victory` or `Defeat`

How it works:

- `HeroService` owns the player KDA attributes
- `EnemyHeroService` keeps a short recent-contributor table for player damage on the enemy hero
- when the enemy hero dies, the killer gets a kill and other recent contributors get assists

What should be verified:

- killing the enemy hero should increase `K`
- dying should increase `D`
- the end panel should show the same `K / D / A` values visible in the live HUD

Lessons learned:

- end-of-match feedback feels much better once the player can immediately connect the outcome to their own combat contribution

### Slice 20 - Second Hero Archetype: Orc Warrior

Date:

- 2026-03-19

Goal:

- prove the current combat framework can support a second hero with clearly different skill behavior instead of only a single mage prototype

What was implemented:

- introduced archetype-driven hero configuration with `Mage` and `OrcWarrior`
- added a short pre-match hero selection window so archetypes can only be chosen during the opening `10s`
- added `OrcWarrior Q` as a short fixed-distance forward dash with `15s` cooldown
- added `OrcWarrior E` as a local stomp that damages nearby enemy units and stuns the enemy hero for `1.5s`
- added `OrcWarrior R` as a `20s` self-buff that enlarges the hero and turns basic attacks into splash attacks
- added `Mage R` as a ground-target delayed AoE spell with heavy damage and short stun
- added bottom-right circular `Q / E / R` skill buttons with cooldown readout and click support for touch testing

How it works:

- `HeroService` now resolves per-player hero stats and ability rules from the selected archetype
- `CombatService` routes each cast by ability type instead of hard-coding all logic to the original mage
- `Mage R` now uses a client targeting state that sends a ground point to the server instead of a locked target
- cooldown end-times are mirrored to player attributes so the client can render live button countdowns
- `EnemyHeroService` now supports a stun state so the warrior stomp has visible control impact

What should be verified:

- switching from `Mage` to `OrcWarrior` should respawn the player into the new archetype cleanly
- after the opening `10s`, hero selection should disappear and further switch requests should be rejected
- `Q` should dash forward even without a target lock
- `E` should damage nearby enemy units and stop the enemy hero briefly
- `R` should enlarge the hero and make basic attacks hit multiple nearby enemies
- `Mage R` should enter targeting, allow confirmation on a ground circle, and land after `1s` on the selected area
- bottom-right skill buttons should match keyboard `Q / E / R` and show cooldown changes

Lessons learned:

- the prototype now benefits from a real hero-archetype layer instead of continuing to special-case everything in one hero definition
- mirroring cooldown state to player attributes makes keyboard and touch controls share the same authoritative timing without extra client prediction

### Hotfix - Spawn Heal Zone Regression

Date:

- 2026-03-20

Goal:

- fix the case where walking back onto `RedSpawn` did not restore the player to full health even though `recall` still did

What went wrong:

- the player-side spawn heal logic in `HeroService` was changed from a simple center-distance check to a helper called `isWithinSpawnHealZone`
- during that refactor, `isWithinSpawnHealZone()` was placed before `getPlanarDistance()`
- `EnemyHeroService` did not have the same ordering issue, so blue-side spawn healing kept working while red-side walk-in healing became unreliable
- this created the misleading symptom that `recall` was fine and blue spawn was fine, but red spawn healing was not

How it was fixed:

- moved `getPlanarDistance()` above `isWithinSpawnHealZone()` in `HeroService`
- kept the spawn heal check on both sides as a planar-area check, not only a radius-from-center check
- made the heal behavior stricter so being inside the spawn heal zone continuously forces health back to max instead of only healing when a narrower condition passes once

What should be verified:

- walking into `RedSpawn` should immediately restore the player to full health
- walking into `BlueSpawn` should still immediately restore the enemy hero to full health
- both center and edge positions on the spawn pad should behave the same way

Lessons learned:

- if red-side and blue-side behavior diverge, compare helper function order and shared utility usage before retuning gameplay numbers
- spawn healing should be written as an explicit zone rule, not an implicit "close enough to center" rule, because level geometry and player expectation are area-based
## Wave Spawn Formation Note

- 现象：
  - 想要实现“先刷两个近战，延迟后再刷两个远程”，但体感上一直像四个兵同时刷出。
  - 即使延迟逻辑生效，两个同波次小兵也可能不是并排，而是前后错开。

- 根因：
  - 问题分成两层，不能混着改：
  - 第一层是波次调度：是否真的把近战波和远程波拆成两个独立调用。
  - 第二层是出生点朝向：同一波两个兵的“展开轴”如果取错，会看起来不是并排。

- 这次收口方式：
  - 刷兵改成两段式：
    - 先刷两个近战
    - `1s` 后再刷两个远程
  - 同波次两个兵的并排展开轴改为按 `spawnPart.CFrame.LookVector` 处理。

- 经验：
- 兵线排布问题不要同时改“队形算法、刷兵顺序、朝向轴、延迟时间”。
- 先确认延迟是否真的生效，再单独修展开轴。
- 如果红方对、蓝方不对，优先怀疑是 `Spawn` 朝向和偏移轴不匹配，而不是刷兵数量或兵种逻辑错误。

## Combat / Base Targeting Hotfix

- 审阅收口后修了两条真实值得收紧的问题。

- `BaseService`
  - 现象：
    - 基地攻击目标分支里，前面排除了敌方英雄和玩家英雄后，剩下的对象会直接走 `MinionService.ApplyDamage(...)`。
  - 风险：
    - 这会把“任何其他 BasePart”都当成小兵处理，分支过宽。
  - 修法：
    - 基地现在只会在 `target.Name` 明确是小兵名时，才调用 `MinionService.ApplyDamage(...)`。

- `CombatService`
  - 现象：
    - `isLockedTargetOnAbilityPath()` 原先写死使用 `Q` 的 `AbilityVisuals` 参数来算技能路径长度。
  - 风险：
    - 当前未必立刻报错，但对多技能系统不通用，而且依赖硬编码 `Q`。
  - 修法：
    - 现在改成按传入的 `abilityKey` 读取对应的 `AbilityVisuals[abilityKey]`。
    - 如果该技能没有 `StepDistance / StepCount` 配置，就直接返回 `false`，不再假设 `Q` 一定存在。

## EnemyHero Minion Skill Hotfix

- 现象：
  - 敌方 AI 英雄能正常对玩家放技能。
  - 但在推线时不会对红方小兵放技能，日志里也没有 `EnemyHero used Q/E on minion ...`。

- 容易误判的方向：
  - 一开始很像是“技能距离不够”“推线状态没进”“技能优先级被普攻抢掉”。
  - 这些都可能影响体感，但不是这次的真正根因。

- 真正根因：
  - `EnemyHeroService` 里对小兵普攻/技能的逻辑，一直在直接使用 `MinionService`。
  - 但模块内部实际上没有持有 `MinionService` 的引用。
  - 结果就是：
    - 普攻对兵分支不稳定
    - `tryUseAbilityAgainstMinion()` 一开始就因为没有 `MinionService` 直接返回 `false`
    - 所以 AI 看起来像“永远不会对小兵放技能”

- 修法：
  - 不在 `EnemyHeroService` 顶层直接 `require(MinionService)`，避免循环依赖。
  - 改成通过 `BindDependencies()` 注入：
    - `HeroService`
    - `TowerService`
    - `MinionService`
  - 模块内部统一改用 `minionServiceRef`
    - 对小兵普攻
    - 对小兵技能伤害

- 经验：
  - 当 AI “对一类目标能打、对另一类目标完全不生效”时，先查是不是目标服务引用没接上。
  - 不要只盯行为状态机和技能冷却，服务依赖未注入也会表现成“AI 决策错了”。

## Appendix - Clean Restatement Of Recent Notes

### Wave Spawn Formation Note (Clean Copy)

- 现象：
  - 想做成“先刷两个近战，延迟后再刷两个远程”，但体感上常常像四个兵同时刷出。
  - 即使延迟逻辑生效，同一波两个兵也可能不是并排，而是前后错开。

- 根因：
  - 这是两层问题，不能混着改。
  - 第一层是波次调度：是否真的把近战波和远程波拆成两个独立调用。
  - 第二层是出生点朝向：同一波两个兵的展开轴如果取错，会看起来不是并排。

- 收口方式：
  - 刷兵改成两段式：先刷两个近战，`1s` 后再刷两个远程。
  - 同波次两个兵的并排展开轴改成按 `spawnPart.CFrame.LookVector` 处理。

- 经验：
  - 兵线排布问题不要同时改“队形算法、刷兵顺序、朝向轴、延迟时间”。
  - 先确认延迟是否真的生效，再单独修展开轴。
  - 如果红方对、蓝方不对，优先怀疑是 `Spawn` 朝向和偏移轴不匹配，而不是刷兵数量或兵种逻辑错误。

### Combat / Base Targeting Hotfix (Clean Copy)

- `BaseService`
  - 风险：
    - 基地攻击在排除敌方英雄和玩家英雄后，原先会把剩余对象默认当成小兵处理。
  - 修法：
    - 现在只有当 `target.Name` 明确是小兵名时，才调用 `MinionService.ApplyDamage(...)`。

- `CombatService`
  - 风险：
    - `isLockedTargetOnAbilityPath()` 原先硬编码用 `Q` 的 `AbilityVisuals` 参数计算路径长度。
  - 修法：
    - 现在改成按传入的 `abilityKey` 读取 `AbilityVisuals[abilityKey]`。
    - 如果该技能没有 `StepDistance / StepCount` 配置，就直接返回 `false`。

### EnemyHero Minion Skill Hotfix (Clean Copy)

- 现象：
  - 敌方 AI 英雄能对玩家放技能，但不会对红方小兵放技能。

- 真正根因：
  - `EnemyHeroService` 里对小兵普攻/技能的逻辑一直直接使用 `MinionService`。
  - 但模块内部没有真正持有 `MinionService` 引用。
  - 结果就是：
    - 普攻对兵分支不稳定
    - `tryUseAbilityAgainstMinion()` 会因为没有 `MinionService` 直接返回 `false`

- 修法：
  - 不在 `EnemyHeroService` 顶层直接 `require(MinionService)`，避免循环依赖。
  - 改成通过 `BindDependencies()` 注入 `MinionService`。
  - 同时保留运行时懒加载兜底。

- 经验：
  - 当 AI “对一类目标能打、对另一类目标完全不生效”时，先查是不是目标服务引用没接上。
