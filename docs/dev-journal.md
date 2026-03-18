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
