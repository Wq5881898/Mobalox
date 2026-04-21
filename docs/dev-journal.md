# Mobalox Dev Journal

## Topic Index

### Team And Identity

- `MatchService / Unit Identity Slice`
  - Centralized unit identity, AI slot identity, and team ownership as the source of truth.
- `Neutral Spawn And Team-Aware Aggro Hotfix`
  - Spawn routing and team-aware combat filtering after side selection.
- `Team Debugging Lesson`
  - Practical method for tracing team write points, read points, and requester-team bugs.
- `High-Impact Bugfix: Red Tower Requester Team Was Reversed`
  - Example of how one reversed team parameter can corrupt all downstream enemy/friendly checks.

### Match Flow And Selection UI

- `Pre-Match Team Selection Slice`
  - Pre-match room layer, team assignment, roster display, and lock timing.
- `MatchService / Unit Identity Slice`
  - Team lock and role identity foundation for later PvP and AI behavior.
- `Respawn Timer Consistency Hotfix`
  - Fixed double-respawn race between Roblox auto-respawn and custom countdown pipeline.

### PvP And Multi-Side Combat

- `Neutral Spawn And Team-Aware Aggro Hotfix`
  - First pass of making real two-side player combat viable.
- `Combat / Base Targeting Hotfix`
  - Target-type validation and correct damage routing in mixed combat situations.
- `Minion Aggro System Establishment`
  - Important for hero-vs-wave behavior once both teams are real players.

### AI

- `AI Siege Edge-Distance Lesson`
  - Tower/base edge distance should use structure edge, not structure center.
- `EnemyHero Lane-Risk And Siege Optimization`
  - Covers enemy hero retreat, tower respect, siege entry, and wave-follow behavior.
- `EnemyHero Minion Skill Hotfix`
  - AI minion-skill failures caused by missing injected `MinionService`.
- `Team Debugging Lesson`
  - Multi-layer debugging method for AI team identity, behavior reads, and tower aggro requests.
- `High-Impact Bugfix: Red Tower Requester Team Was Reversed`
  - Small requester-team mismatch can poison the whole enemy/friendly logic chain.
- `2026-03-26 Room Multi-AI Inheritance Patch`
  - Multi-AI behavior inheritance from original lane/tower-risk logic, with per-unit state isolation and multi-target lock fixes.

### Combat

- `Minion Aggro System Establishment`
  - Formal minion aggro model with lock duration, recency, and hero priority.
- `Neutral Spawn And Team-Aware Aggro Hotfix`
  - Team-aware combat filtering for towers, bases, minions, and AI after side selection.
- `MatchService / Unit Identity Slice`
  - Centralized unit identity and team ownership as the source of truth.
- `Combat / Base Targeting Hotfix`
  - Explicit target-type validation in combat and base damage logic.
- `Structure Push Contribution (Destroy) Slice`
  - Track per-unit tower/base damage dealt and surface it in end-of-match stats as push contribution.
- `CombatService Forward-Reference Nil Hotfix`
  - Fixed Q/E structure-hit path calling a nil helper due to declaration order; added defensive fallback path.

### UI And UX

- `Pre-Match Team Selection Slice`
  - Hero/team selection flow and roster presentation.
- `Mobile UI And Lock Retention Lesson`
  - Mobile control-zone filtering and lock preservation.
- `Mobile Touch Hit-Area Lesson`
  - Touch hit-area tolerance and selection feel.

### Mobile

- `Mobile Touch Targeting Lesson`
  - Touch targeting reliability depends on fallback screen-space search.
- `Mobile UI And Lock Retention Lesson`
  - Separate world touch from control-zone touch; do not clear valid lock on failed touch.
- `Mobile Touch Hit-Area Lesson`
  - Finger input needs larger hit tolerance than mouse input.

### Client Architecture

- `Luau Forward-Declaration Lesson`
  - Forward-declare helper symbols before earlier code paths call them.
- `ClientMain Modularization Campaign (Room + Combat Input Era)`
  - Root cause, phased split process, regressions encountered, stabilization strategy, and final architecture baseline.
- `ClientMain Optional-Instance TypeWarning Cleanup`
  - Unified module loading to remove repeated `Instance? could be nil` warnings without changing gameplay behavior.

### Usage

- `How To Use This File`
  - Slice template and logging convention for future entries.

## Luau Forward-Declaration Lesson

- Symptom:
  - Shared client logic such as target cycling, auto basic attack, or lockable target filtering suddenly throws `attempt to call a nil value`.

- Root cause:
  - In Luau, helpers declared later as `local function ...` are not safe to call from earlier code unless the symbol is forward-declared first.
  - This happened after adding team-aware helpers below `isLockableTarget(...)`, while the earlier code already called them.

- Fix:
  - Add forward declarations first:
    - `local getLocalTeamName`
    - `local getEnemyMinionName`
    - `local getEnemyTowerNames`
    - `local getEnemyBaseName`
    - `local isEnemyVisionHero`
  - Then define them later with `function helperName(...)`.

- Rule going forward:
  - If a helper may be called by earlier code, do not rely on a later `local function` definition.
  - Either move the helper above its first use, or forward-declare it explicitly.
  - Treat this as a standard Luau safety rule, not a one-off patch.

## ClientMain Modularization Campaign (Room + Combat Input Era)

Date:

- 2026-03-24 to 2026-03-25

Background / Origin:

- `StarterPlayerScripts/Client/ClientMain.local.luau` grew to 3000+ lines.
- Room system, touch input, target lock, ability casting, HUD refresh, and match loop were all coupled in one file.
- Symptoms started to appear repeatedly:
  - Luau compile failure: `Out of local registers ... exceeded limit 200`
  - init-order nil crashes after edits
  - frequent regressions during UI/layout changes
  - debugging cost kept rising because one file owned too many responsibilities.

Goal:

- Keep behavior unchanged for players.
- Split by responsibility into existing client modules (no new architectural sprawl).
- Reduce compile-pressure and local-register pressure in `ClientMain`.
- Establish a stable pattern so future feature work does not push `ClientMain` back to monolith state.

Execution Strategy (Phased):

- Phase A: extract high-frequency binding logic first.
  - input bindings
  - room panel interaction handlers
  - hero selection bindings
  - match loop / attribute watch bindings
- Phase B: extract helper clusters next.
  - targeting helpers
  - ground-targeting helpers
  - FX helpers
  - HUD helpers
  - vision helpers
- Phase C: extract UI construction fragments that were safe to isolate.
  - hero select button construction
  - skill button construction
  - FX event binding
- Phase D: stabilize initialization order and remove type-noise.
  - fix forward-declare hazards
  - remove global function leakage
  - patch nil-safe guards for startup order.

What Was Moved Out Of ClientMain:

- `UserInputBindings.luau`
  - movement helpers
  - UI state helpers
  - target acquisition / lock synchronization helpers
  - HUD button binding
  - keyboard/mouse/touch input routing
- `SkillInputBindings.luau`
  - ground-targeting state machine
  - skill button binding
  - combat FX helpers
  - FX remote event binding
  - skill button creation helper
- `HeroSelectionBindings.luau`
  - hero/team selection binding
  - hero select button creation helper
  - hero ability/cooldown/local gating helpers
- `RoomPanelBindings.luau`
  - room panel controller/state refresh
  - mode/room list rendering and selection behavior
  - close/open/manual-hide behavior
- `MatchAndLoopBindings.luau`
  - HUD periodic refresh loop
  - match end handling
  - room polling loop
  - attribute watch wiring

Major Issues Encountered During Split:

- Register limit regressions reappeared intermittently while split was in progress.
  - Cause: temporary partial states where old and new logic coexisted.
  - Resolution: each extracted block was fully cut over in the same iteration (no dual ownership).
- `Infinite yield` during module wait.
  - Cause: sync naming mismatch and module availability timing.
  - Resolution: enforced stable module names and strict `WaitForChild` path discipline.
- `attempt to index nil` during startup (UI references).
  - Cause: helpers captured UI refs before UI instances were created.
  - Resolution: reorder creation and add nil guards in binding helpers.
- Mage `R` input regressions after split.
  - Cause: ground-target initialization/position acquisition could fail on first trigger path.
  - Resolution: added fallback ground position path and confirm-time reacquire.
- Mage `R` stun behavior mismatch (minion not stunned, hero stunned).
  - Cause: server-side `GroundTargetDelayedAoeStun` branch missed minion stun call.
  - Resolution: restored `MinionService.ApplyStun` in AoE delayed branch.
- Room lifecycle corner cases (`owner_has_room`, stale mapping).
  - Cause: player-room mapping not fully cleaned on certain leave/create timing.
  - Resolution: stale-owner cleanup + destroy scheduling hardening + state refresh consistency.

Stabilization Decisions That Worked:

- Never trust "it compiles once"; require repeated create/leave/close/open loops.
- For each split step:
  - move code
  - immediately rebind call sites
  - run smoke test
  - only then continue
- Prefer small compatible wrappers over deep rewrites during migration.
- Keep runtime traces for room/targeting until regression rate drops.

Final Result:

- `ClientMain.local.luau` reduced from 3000+ to about 1400 lines.
- Main file now acts primarily as composition/orchestration layer.
- Behavioral areas are isolated by module responsibility.
- No remaining global function declarations in `ClientMain`.
- Mobile and desktop smoke paths were revalidated after stabilization passes.

Reflection / Lessons Learned:

- Splitting a live gameplay script is not only a "code movement" task; it is a state-machine migration task.
- Most high-cost bugs were sequencing bugs, not algorithm bugs.
- "Forward-declare + later assign" can silence one problem but create type noise; prefer deterministic construction order.
- Avoid mixed ownership during migration: one behavior must have one owner at any given commit.
- For Roblox + sync workflow, prioritize behavior evidence and logs first; do not over-index on sync suspicion.
- Keep a permanent migration rule:
  - new client feature goes to a focused module first
  - `ClientMain` only wires dependencies and lifecycle.

Next Guardrails:

- Keep `ClientMain` below 1500 lines.
- New logic must enter through module API (`Create*`, `Bind*`, `Build*`) not inline blocks.
- Add a lightweight pre-merge checklist:
  - startup nil-safety
  - room create/leave loop
  - `Q/E/R` cast + cooldown + targeting
  - mobile touch cast path.

## ClientMain Optional-Instance TypeWarning Cleanup

Date:

- 2026-03-25

Symptom:

- `ClientMain.local.luau` showed many Luau static warnings:
  - `TypeError: Value of type 'Instance?' could be nil`
- Typical trigger pattern:
  - `require(script.Parent:WaitForChild("SomeModule"))`

Root cause:

- Luau type checker treats `script.Parent` as `Instance?` (nullable) in this context.
- Even when runtime behavior is correct, repeated chained calls from a nullable root produce noisy warnings.
- One-line local fixes were insufficient because the same pattern existed in many places.

Fix strategy:

- Introduced a centralized, type-safe module loader in `ClientMain`:
  - cache `clientFolder = script.Parent`
  - assert non-nil parent
  - load module via `WaitForChild`
  - assert `ModuleScript`
  - require and return typed module reference
- Replaced all repeated inline requires with cached module references:
  - `UserInputBindings`
  - `SkillInputBindings`
  - `HeroSelectionBindings`
  - `RoomPanelBindings`
  - `MatchAndLoopBindings`
  - `BattleRoomEventBindings`

What changed (behavior impact):

- No gameplay logic changed.
- No remote flow changed.
- No UI interaction rules changed.
- This is a static-type hygiene and maintainability cleanup only.

Outcome:

- Removed the root repeated warning source in `ClientMain`.
- Future module calls now share one consistent, typed loading path.
- Reduced diagnostic noise so real warnings are easier to spot.

Lessons learned:

- For Roblox Luau, warning cleanup must be pattern-level, not line-level, when root nullability is shared.
- A local helper with assertions is better than dozens of ad-hoc requires.
- Keep type-hygiene fixes separate from feature changes to reduce regression risk and debugging ambiguity.

Rule going forward:

- In `ClientMain`, do not add new `require(script.Parent:WaitForChild(...))` inline calls.
- Always load client modules through the centralized type-safe loader.

## AI Siege Edge-Distance Lesson

- Symptom:
  - AI enters tower siege but gets stuck near the tower edge.
  - In game it looks like the hero is rubbing against the tower attack boundary, moving back and forth, and missing several free tower hits.

- Root cause:
  - Structure attack checks were using distance to the tower/base center, not distance to the structure edge.
  - For large structures, the center-point distance can still look slightly out of range even when the hero visually appears close enough to attack.
  - This creates the classic "tower edge oscillation" bug.

- Fix:
  - Compute edge-aware planar distance for structures:
    - center distance
    - minus half structure footprint
    - minus half hero footprint
  - Use that same edge distance consistently for:
    - siege skill checks
    - siege basic attacks
    - move-closer decisions

- Rule going forward:
  - When AI is stuck near one place, especially near a tower/base edge, and keeps nudging forward without stable attacks, check structure edge-distance logic before changing higher-level behavior rules.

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
- once aggro exists, most "targeting feels messy" problems become parameter tuning instead of structural rewrites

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

- Symptom:
  - The intended behavior was "spawn two melee minions first, then spawn two ranged minions after a delay", but in practice it kept feeling like all four minions appeared at the same time.
  - Even when the delay logic worked, the two minions within the same wave could still appear front-to-back instead of side-by-side.

- Root cause:
  - The issue had two separate layers and they could not be debugged as one mixed problem:
  - The first layer was wave scheduling: whether melee and ranged sub-waves were actually split into two separate spawn calls.
  - The second layer was spawn orientation: if the lateral expansion axis for two minions in the same wave was chosen incorrectly, they would not look parallel even when the timing was correct.

- Final fix applied in this pass:
  - Wave spawning was converted into a two-phase sequence:
    - spawn the two melee minions first
    - spawn the two ranged minions `1s` later
  - The side-by-side expansion axis for the two minions in the same wave was changed to follow `spawnPart.CFrame.LookVector`.

- Lesson:
- Do not change formation math, spawn order, orientation axis, and delay timing all at once when debugging lane spacing.
- First verify whether the delay is really working, then fix the expansion axis separately.
- If Red looks correct but Blue does not, suspect a mismatch between `Spawn` orientation and offset axis before suspecting minion count or minion-type logic.

## Combat / Base Targeting Hotfix

- A focused post-review pass tightened two real issues that were worth fixing immediately.

- `BaseService`
  - Symptom:
    - In the base attack target branch, after excluding enemy heroes and player heroes, the remaining object would be sent directly to `MinionService.ApplyDamage(...)`.
  - Risk:
    - That made the branch too broad and effectively treated any other `BasePart` as a minion.
  - Fix:
    - The base now calls `MinionService.ApplyDamage(...)` only when `target.Name` clearly matches a minion target name.

- `CombatService`
  - Symptom:
    - `isLockedTargetOnAbilityPath()` was hardcoded to use the `Q` entry in `AbilityVisuals` to calculate skill path length.
  - Risk:
    - This might not fail immediately, but it was not suitable for a multi-skill system and depended on a hardcoded `Q` path.
  - Fix:
    - It now reads the matching `AbilityVisuals[abilityKey]` entry based on the incoming `abilityKey`.
    - If the skill has no `StepDistance / StepCount` configuration, it now returns `false` directly instead of assuming `Q` always exists.

## EnemyHero Minion Skill Hotfix

- Symptom:
  - Enemy AI heroes could cast skills on player targets normally.
  - But while pushing lanes they would not cast skills on Red minions, and logs also showed no `EnemyHero used Q/E on minion ...` entries.

- Easy false leads:
  - At first it looked like a simple "skill range too short", "lane push state never entered", or "basic attacks kept stealing priority from abilities" issue.
  - Those could affect feel, but they were not the real cause this time.

- Real root cause:
  - `EnemyHeroService` was directly using `MinionService` in the logic for minion basic attacks and minion-targeted skills.
  - But the module did not actually hold a valid `MinionService` reference internally.
  - As a result:
    - minion basic attack branches were unstable
    - `tryUseAbilityAgainstMinion()` returned `false` immediately because `MinionService` was missing
    - the AI therefore looked like it would never cast skills on minions

- Fix:
  - Do not `require(MinionService)` directly at the top of `EnemyHeroService`, to avoid circular dependency.
  - Inject it through `BindDependencies()` instead:
    - `HeroService`
    - `TowerService`
    - `MinionService`
  - Use `minionServiceRef` consistently inside the module:
    - for minion basic attacks
    - for minion skill damage

- Lesson:
  - When AI can hit one target class but completely fails against another, first verify whether the target service reference was actually wired in.

## Pre-Match Team Selection Slice

- Added the first multiplayer-prep slice as a server-authoritative pre-match room layer.
- The existing 10-second hero-selection timer is now reused as the shared pre-match window for all players.
- During this window:
  - players can choose `Red` or `Blue`
  - players can also leave team choice empty
  - the UI only shows real players and empty slots
  - AI is intentionally not shown yet
- Team choice is synchronized through `RequestSetTeam`, and every client renders the roster from replicated player attributes.
- At timeout:
  - any unassigned players are auto-balanced to the side with fewer players
  - current tie-break behavior defaults to `Red` when both sides are equal
  - team selection and hero selection are both locked
- Player spawn routing now reads `TeamSide`:
  - `Red` -> `RedSpawn`
  - `Blue` -> `BlueSpawn`
- This slice is intentionally only the foundation:
  - no AI slot fill yet
  - no mode-selection UI yet
  - no full red/blue combat-rule refactor yet
  - do not focus only on behavior state machines and cooldowns; a missing service dependency can also look like "the AI decision logic is wrong"

## Neutral Spawn And Team-Aware Aggro Hotfix

- During the team-selection phase, character spawn was changed to `Workspace.Spawns.NeutralSpawn`.
- When a player clicks `Join Red / Join Blue`, the system now records only `SelectedTeam / TeamSide` and no longer teleports immediately to the faction spawn.
- After the 10-second selection window ends and teams lock, players are teleported together to:
  - `Red -> RedSpawn`
  - `Blue -> BlueSpawn`
- Minion, tower, base, and Blue-side AI target filtering for players now checks `TeamSide` instead of assuming all real players are on Red.
- The direct purpose of this fix was to prevent cases where:
  - a player selected Blue
  - but was still attacked as an enemy by Blue minions, Blue towers, the Blue base, or Blue-side AI
- This was still only a compatibility layer before full two-side real-player combat:
  - first fix enemy/friendly recognition and spawn routing
  - full two-side combat rule refactoring remains a later slice

## MatchService / Unit Identity Slice

- Added `MatchService` to centralize pre-match team selection, team lock, player roster state, and AI slot identity into one layer.
- Every real player now has stable identity fields:
  - `UnitId`
  - `ControllerType = Player`
  - `UnitTeam`
  - `UnitHeroArchetype`
- AI was also moved to fixed slots:
  - `UnitId = AI_1`
  - `ControllerType = AI`
  - `Team`
  - `HeroArchetype`
- Core rule updated to:
  - team and AI identity are finalized after pre-match lock
  - later spawn routing, respawn, AI team reads, and enemy/friendly checks all prefer `MatchService`
- The goal of this step was not to rewrite the entire combat system in one pass. It was to establish a unified identity source so the project could stop scattering `SelectedTeam / TeamSide / default Red-Blue` patch logic across services.

## Team Debugging Lesson

- Symptom:
  - AI spawn routing had already been corrected by faction, but behavior and tower aggro still looked as if they were running under the opposite team.

- What actually worked in this pass:
  - Stop guessing from surface behavior.
  - Add server-side logs directly along the critical chain:
    - final `TeamSide` written when AI spawns or respawns
    - team, enemy minion, and followed minion values read during AI lane push
    - requester team / AI team values used when towers decide whether AI should enter the aggro list

- Result:
  - During log preparation, one real bug surfaced immediately:
    - when Red tower queried AI, `requestingTeamName` was mistakenly passed as `Blue`
    - that directly corrupted the "does Red tower treat Blue AI as an enemy" decision

- Lesson:
  - Once enemy/friendly bugs span multiple chains such as spawn, behavior, and aggro, stop staring at a single symptom.
  - Log all three layers first:
    - identity write points
    - behavior read points
    - attack / aggro read points
  - Many times the real bug is not in the main chain you suspect, but in a nearby parameter flip such as a reversed requester team.

## High-Impact Bugfix: Red Tower Requester Team Was Reversed

- Actual issue:
  - When Red tower called `EnemyHeroService.GetClosestEnemyHero(...)`,
  - `requestingTeamName` was incorrectly passed as `Blue`,
  - instead of `Red`.

- Why the impact was large:
  - This was not a local display issue. It directly polluted the root decision for "who Red tower considers an enemy".
  - It could cause:
    - incorrect enemy/friendly recognition for AI from Red tower
    - downstream aggro, attack, and behavior observations to all become misleading
    - debugging to falsely focus on AI faction, spawn logic, or lane push logic

- Fix:
  - Change the requester team back to `Red` when Red tower queries AI targets.

- Lesson:
  - In a team system, reversing a requester team / target team parameter can have outsized impact.
  - The damage is comparable to breaking primary gameplay logic, because it quietly bends the entire enemy/friendly decision chain.

## 2026-03-21 Work Summary

- Scope:
  - This work block focused on four large areas:
    - team-aware combat correctness
    - enemy hero AI behavior stabilization
    - minion aggro system establishment
    - mobile control and targeting usability

- Team-aware combat correctness:
  - Hardened combat rules so same-team targets should not be damaged by towers, bases, minions, or hero combat paths.
  - Extended enemy-target validation across real-player heroes, AI heroes, minions, towers, and bases.
  - Brought red/blue team identity into more combat entry points instead of relying on older one-sided assumptions.

- Enemy hero AI optimization:
  - Added stronger tower-respect and retreat behavior.
  - Reduced unnecessary tower dives for minions.
  - Split lane behavior more clearly into push, retreat, and siege-style decisions.
  - Improved siege commitment when allied minions are tanking objectives.
  - Fixed several tower-edge oscillation and post-recall lane-rejoin problems.

- Minion aggro system establishment:
  - Replaced shallow nearest-target behavior with a more stateful aggro model.
  - Added target lock persistence, recent-attacker memory, and hero-priority logic.
  - Reduced over-frequent target rescans and made target switching more intentional.
  - Improved hero-vs-wave reactions so minions can respond more coherently when heroes enter lane combat.

- Match flow / team selection / PvP readiness:
  - Reused the selection window as a proper pre-match team-selection stage.
  - Team choice, roster display, lock timing, and spawn routing were aligned more cleanly with multiplayer needs.
  - Match identity moved closer to a single source of truth through MatchService-oriented logic.

- Mobile input and targeting UX:
  - Separated world-touch selection from control-zone touches.
  - Fixed cases where mobile UI interaction could accidentally clear or overwrite current lock state.
  - Added screen-space tolerance to mobile target selection so taps near a unit can still resolve to the intended target.
  - Improved touch selection reliability for enemy minions and heroes.

- Targeting design clarification:
  - `T` is for important-target lock rotation.
  - `A` is for nearby practical attack behavior and should not necessarily overwrite the conceptual lock model the same way.
  - Mobile touch selection should not destroy an existing valid lock just because no new target was found.

- Documentation status:
  - The major themes from this work block are now represented in the journal under:
    - team and identity
    - PvP and combat
    - AI
    - mobile
    - UI/UX
  - A topic index was added so later lookup is faster.


## Mobile Touch Targeting Lesson

- Symptom:
  - Mobile touch selection for towers, minions, and heroes feels unreliable even when desktop mouse targeting works.

- Root cause:
  - Direct 3D raycast hitboxes are too unforgiving for finger input.
  - On mobile, the tap often lands near the unit rather than exactly on the target's raycastable part.

- Effective fix:
  - Keep the original direct raycast first.
  - If the raycast misses, run a screen-space fallback search around the tap point.
  - Use a tolerance radius of about `80` pixels.
  - Search nearby enemy minions and enemy heroes, including real-player heroes and AI heroes.

- Rule going forward:
  - When mobile targeting feels broken but desktop targeting is fine, check touch hit-area tolerance before changing lock logic or server validation.

## Mobile UI And Lock Retention Lesson

- Symptom:
  - On mobile, `T` target lock worked for a moment and then disappeared after touching movement controls or skill buttons.
  - Another version fixed `T`, but then world touch selection stopped working almost entirely.

- Root cause:
  - The first issue came from treating any touch as a world-selection input, so UI touches could overwrite or clear the current lock.
  - The second issue came from over-correcting with a blanket "any GUI hit blocks world touch" rule, which also blocked normal world taps.
  - A separate UX mistake was clearing the current lock when a touch raycast failed to find a new target.

- Effective fix:
  - Only block touch world-selection inside explicit control zones:
    - left-side movement area
    - right-side action/button area
  - Do not use a blanket "any GUI under touch" filter on mobile.
  - If a touch does not find a new valid target, keep the existing lock instead of clearing it.
  - Let world touches select targets; let control-zone touches operate UI without affecting lock state.

- Rule going forward:
  - For mobile controls, distinguish between control-zone touches and world-selection touches explicitly.
  - Never let failed target acquisition silently clear an otherwise valid current lock.

## Mobile Touch Hit-Area Lesson

- Symptom:
  - Mobile players tap near a tower, minion, or hero, but selection still fails even though the intended target is visually obvious.

- Root cause:
  - Finger input is much less precise than mouse input.
  - A pure raycast-only selection model makes the effective touch hit-area too small for normal mobile play.

- Effective fix:
  - Keep direct raycast as the first attempt.
  - If direct hit fails, expand selection with a screen-space tolerance search around the tap point.
  - A practical radius like `80px` materially improves touch selection feel.
  - Apply that fallback to the important combat targets, especially:
    - enemy minions
    - enemy heroes
    - towers when needed

- Rule going forward:
  - When mobile touch targeting feels unreliable, check hit-area tolerance before changing camera, lock, or combat logic.

## EnemyHero Lane-Risk And Siege Optimization

- Goal:
  - Stop the enemy AI hero from behaving like a reckless script that mindlessly chases into towers, hard-tanks minion waves, or misses obvious safe siege windows.

- Problems that were addressed:
  - AI could overextend under enemy tower just to hit minions.
  - AI could keep walking in and out at the tower edge instead of cleanly committing to siege.
  - AI could retreat in odd diagonal paths and feel like it was pathing through walls.
  - AI could leave lane after recall and drift the wrong direction instead of rejoining the wave.
  - AI would sometimes fail to siege even when allied minions were already tanking the tower.

- Structural changes:
  - Added an explicit lane-risk evaluation layer in `EnemyHeroService`.
  - Split behavior more cleanly into:
    - wave fight / clear
    - soft retreat
    - hard retreat
    - siege
  - Stopped treating push logic as one flat loop with ad-hoc conditions.

- Core rules introduced:
  - No allied minion tanking tower:
    - AI should not step in just to hit minions or structures.
  - Tower starts targeting AI:
    - AI should immediately retreat.
  - Minion pressure gets too high:
    - AI should soft-retreat instead of brute-forcing the wave.
  - Allied minions are already tanking tower:
    - AI may enter siege and attack tower/base.

- Important implementation details:
  - Added a siege branch instead of trying to fake siege inside generic push movement.
  - Allowed siege attacks against structures with both:
    - basic attacks
    - abilities (`Q / E`) when applicable
  - Added short support grace logic so a one-frame support fluctuation would not instantly cancel siege.
  - Switched structure attack-range logic from center-distance to edge-aware distance.
  - Removed the extra too-tight hold-range requirement that caused edge rubbing.
  - Changed retreat direction to a much cleaner allied-side retreat vector instead of unstable diagonal anti-tower nudges.
  - After recall / reset, AI now looks to rejoin allied wave flow instead of retreating further away from lane.

- Key debugging lessons from this slice:
  - If AI reaches the tower but refuses to attack, check siege-entry conditions and structure edge-distance before touching high-level strategy.
  - If AI is oscillating at tower edge, do not immediately blame state priority; first verify whether movement and attack ranges are measured against structure center or structure edge.
  - If AI seems to "disappear", confirm whether it actually died or simply retreated beyond player view and resumed wave logic off-screen.

- Outcome:
  - AI now shows much more reasonable tower respect.
  - AI can siege when wave support exists.
  - AI retreats more cleanly when punished.
  - Remaining future tuning, if needed, should be parameter work rather than redesign:
    - retreat thresholds
    - siege grace timing
    - minion-pressure sensitivity

## Minion Aggro System Establishment

- Goal:
  - Replace the old shallow nearest-target behavior with an actual aggro model so minions stop making obviously wrong decisions such as:
    - ignoring nearby enemy heroes
    - instantly switching targets every short tick
    - failing to react when heroes attack into the wave

- Old problem pattern:
  - Minions re-scanned too frequently.
  - They had almost no target stickiness.
  - They could prefer enemy minions even when an enemy hero was right in front of them.
  - They lacked a proper "recent attacker" response model.

- System changes:
  - Reduced target re-scan cadence from the old high-frequency loop to a slower decision interval.
  - Introduced per-minion targeting state:
    - current target
    - target lock timing
    - recent aggro memory
  - Added score-based target selection instead of only nearest-target logic.

- Aggro model principles:
  - Enemy heroes have higher base priority than enemy minions.
  - Recent attackers gain a strong aggro bonus.
  - Current locked target gets persistence bonus.
  - Targets already inside practical combat range gain extra value.
  - A target switch now needs a real score advantage instead of happening for free.

- Important behaviors introduced:
  - If an enemy hero enters the wave and is a valid threat, minions are much more willing to attack that hero.
  - If a hero attacks a minion or allied hero, nearby minions can elevate aggro toward that attacker.
  - Minions keep current targets longer instead of jittering between candidates every short frame.
  - Same-team validation is enforced before damage is applied, so accidental friendly target drift is less likely to cause nonsense combat.

- Important configuration work:
  - Added aggro tuning parameters in shared constants for:
    - target scan interval
    - lock duration
    - target switch score delta
    - aggro assist range
    - hero / minion / objective base scores
    - recent aggro bonuses
    - distance weighting

- Design lesson:
  - "Hero should be higher priority than minion" is not enough by itself.
  - A usable lane aggro system also needs:
    - lock duration
    - switch cost
    - recent attacker memory
    - explicit enemy-team validation

- Outcome:
  - This moved minion behavior from ad-hoc nearest-target checks toward an actual combat-targeting system.
  - Future adjustments should mostly be tuning work, not structural rewrites, unless wave combat goals change significantly.

## Match Result Panel Team-Aware Hotfix

- Symptom:
  - Match end UI could show the wrong local result.
  - Example:
    - local player is on `Blue`
    - `Red` wins
    - panel still shows `Victory`

- Root cause:
  - The client result panel was not computing result from:
    - `winner`
    - versus local player's actual team
  - It was effectively hard-wired to a one-sided assumption like:
    - `winner == "Red" -> Victory`

- Fix:
  - The result panel now compares:
    - replicated `winner`
    - local player's `TeamSide / SelectedTeam`
  - `Victory` / `Defeat` is now local-team-relative instead of hard-coded by color.
  - The end panel was also expanded from a single local KDA line into a proper two-side result panel:
    - `Winner: Red/Blue`
    - `Red Team` roster K / D / A
    - `Blue Team` roster K / D / A

- Lesson:
  - Match-end UI must always be rendered from the player's perspective, not from a globally hard-coded team color rule.
  - If a result panel says the wrong thing, verify the last local interpretation step before touching server winner logic.

## Structure Edge-Range Consistency Hotfix

- Symptom:
  - After making hero `Q` more reliable against towers at edge range, a new mismatch appeared:
    - hero could hit the tower
    - but tower would not aggro or retaliate correctly

- Root cause:
  - Hero combat range and structure retaliation range were using different distance models.
  - One side had already moved to edge-aware structure distance.
  - The other side was still checking distance to structure center.

- Fix:
  - Unified structure interaction checks around edge-aware distance:
    - locked-target ability cast range against tower/base
    - locked-target basic attack range against tower/base
    - tower aggro notification after hero attacks tower
    - tower/base aggro cleanup and target retention
    - base retaliation notification

- Lesson:
  - When one combat interaction becomes reliable but the return interaction breaks, suspect distance-model mismatch before suspecting aggro state.
  - For large structures, center-distance and edge-distance cannot be mixed safely across attacker and defender rules.

## Recall Movement Cancel Hotfix

- Goal:
  - Make recall behave like a true channel:
    - taking damage cancels it
    - moving also cancels it

- Fix:
  - Added server-side recall channel monitoring in `HeroService.StartRecall(...)`.
  - During the recall window, the server now watches:
    - `Humanoid.MoveDirection`
    - actual root-part displacement from recall start position
  - Any meaningful movement now triggers `CancelRecall(player)`.

- Lesson:
  - Recall cancel rules should live on the server as authoritative channel-state checks.
  - Do not rely on client feel alone for channel break logic.

## Hero Overhead UI Size Tuning

- Symptom:
  - Hero overhead information was visually too large:
    - profession / name + level label
    - health bar width
    - overall vertical footprint

- Fix:
  - Reduced player-hero and enemy-hero health-bar width and height.
  - Reduced top label height and switched it to a smaller fixed text size.
  - Slightly tightened billboard offset so the whole stack feels lighter on screen.

- Lesson:
  - Overhead combat UI should be tuned as one unit:
    - label text size
    - bar width
    - bar height
    - vertical offset
  - Shrinking only the font or only the bar usually leaves the stack visually unbalanced.

## Pre-Match Combat HUD Visibility Hotfix

- Symptom:
  - During team / hero selection, combat buttons could overlap the selection panel.

- Fix:
  - During pre-match selection, combat action buttons are hidden:
    - ability buttons
    - `A`
    - `T`
    - `Recall`
  - Top informational controls were left in their original place after testing, while the combat controls remain hidden until selection ends.

- Lesson:
  - Pre-match UI should not be solved by endlessly nudging combat HUD positions.
  - If a control is irrelevant during selection, hiding it is cleaner than layout collision workarounds.

## 2026-03-24 Review Bugfix Batch (AI State Param + AI Startup Race + Debug Default)

- Scope:
  - `ServerScriptService/game/EnemyHeroService.luau`
  - `ServerScriptService/game/Main.legacy.luau`

- Change 1: Fix `determineState` missing `heroPart` context
  - Problem:
    - `determineState(Constants)` internally called `getClosestThreatNearDefense(Constants, heroPart)` while `heroPart` was not passed in.
    - This made defense-state evaluation depend on an out-of-scope symbol and could degrade AI state decisions.
  - Implementation:
    - Function signature changed to `determineState(Constants, heroPart)`.
    - Call site in behavior loop updated to pass the live `heroPart`.
  - Expected result:
    - Defend / Retreat / Fight transitions evaluate with the actual hero instance context.

- Change 2: Remove fixed 3-second AI startup polling window in `Main.legacy`
  - Problem:
    - Startup logic used `for _ = 1, 30 do task.wait(0.1)`, so AI start detection could be missed if enablement landed later than ~3s.
  - Implementation:
    - Replaced fixed retry loop with:
      - immediate `tryStartEnemyHero()` after selection phase wait
      - fallback watchers on `workspace` attributes:
        - `AiActive`
        - `AiTeam`
      - auto disconnect once start succeeds.
  - Expected result:
    - AI start no longer depends on a short polling window.
    - Late roster/attribute updates can still trigger spawn.

- Change 3: Disable siege debug logging by default
  - Problem:
    - `ENABLE_SIEGE_DEBUG` defaulted to `true`, which is noisy and risky for production/server perf.
  - Implementation:
    - `ENABLE_SIEGE_DEBUG = false`.
  - Expected result:
    - Reduced log spam in normal runtime.

- Risks checked:
  - `determineState` call chain now has a single call site and matches new signature.
  - AI watcher disconnect path is explicit (`stopWatchers`) after successful start.
  - Existing `EnemyHeroService.Start` idempotency guard remains in place.

- Manual verification checklist:
  1. Start match, finish selection, confirm AI hero still spawns in normal timing.
  2. Delay/alter team lock flow so AI enablement happens later; confirm AI still eventually spawns.
  3. Observe behavior around home-defense states; AI should still switch into `Defend` when threats enter defend range.
  4. Confirm no continuous `[EnemyHeroSiegeDebug]` logs under normal run.

## 2026-03-24 Target Lock Consistency Patch (Mage Q Intermittent No-Cast)

- Symptom:
  - Mage had intermittent `Q` no-cast after a target looked locked on client.
  - Pressing `T` to cycle target often made `Q` work again.

- Root cause:
  - Client lock state and server lock state could diverge.
  - Some client target changes only updated local highlight and did not always push lock state to server immediately.
  - `Q` (targeted single) is server-authoritative and requires a valid server-side locked target.
  - This created a window where:
    - client UI shows target locked
    - server has nil/stale lock
    - `Q` gets rejected by server validation

- Patch strategy:
  - Use event-driven lock sync instead of periodic polling:
    - any local target change now synchronizes to server immediately
    - ability cast path adds a pre-cast sync for targeted-single skills
  - No timer-based lock reconciliation was added (to avoid noisy traffic and jitter).

- Implementation details:
  - Added unified helpers in client:
    - `syncTargetToServer(target)`
    - `setTargetAndSync(target)`
    - `clearTargetAndSync()`
    - `syncCurrentTargetForAbilityCast(abilityKey)` (only for `targeted_single`)
  - Replaced scattered direct calls so lock updates now use unified sync path.
  - Updated skill cast entry points (button + keyboard `Q/E`) to pre-sync target for targeted-single casts.

- Why this is better than previous attempts:
  - Earlier iterations improved lock UX and touch hit-area tolerance, but this issue was specifically a client/server state consistency gap.
  - This patch moves from "UI-side lock feel fixes" to "authoritative state alignment at write points + cast points."

- Progress reflection:
  - Iteration quality improved:
    - Previous: mostly target acquisition feel and selection tolerance.
    - Current: explicit consistency contract between local lock and server lock.
  - Root-cause coverage:
    - Covered: stale/nil server lock while client appears locked.
    - Not fully covered yet: cross-remote ordering race under extreme rapid input (`SetTarget` and `Cast` are different remotes).
  - Next hardening candidate if issue still appears:
    - include explicit target payload in cast request for targeted-single path, then validate server-side in one transaction.

- Validation checklist:
  1. Lock target via mouse/touch; cast `Q` repeatedly without pressing `T`; verify no intermittent no-cast.
  2. Use auto-target/basic-attack flow, then immediately press `Q`; verify cast still succeeds without requiring `T`.
  3. Rapidly alternate `T` then `Q`; verify failure rate drops and no persistent desync state remains.
  4. Clear target by clicking empty space; verify server lock also clears and `Q` is rejected consistently until new lock is set.

## 2026-03-24 Mage R Touch Drag Stability Patch (Ground Indicator Reset During Drag)

- Symptom:
  - On touch devices, while holding and dragging `R` ground targeting, indicator could jump/reset near the hero and become non-draggable.
  - Player had to tap `R` again to cancel and re-enter targeting.

- Root cause:
  - Ground targeting drag did not strictly bind to the original skill touch input.
  - Any other touch `InputChanged` could overwrite `activeSkillTouchInput`.
  - Any other touch `InputEnded` could accidentally trigger confirm/cancel path for ground targeting.

- Fix:
  - Bind drag updates to the active skill touch only.
  - Ignore non-owner touches during touch ground-targeting:
    - `InputChanged`: if not the active skill touch, ignore.
    - `InputEnded`: if not the active skill touch, ignore.
  - Clear stale touch input when entering non-touch ground targeting mode.

- Why this avoids repeated ineffective fixes:
  - Prior mobile lessons focused on touch control-zone filtering and selection tolerance.
  - This issue is different: it is a multi-touch ownership bug in input state machine.
  - Patch is state-machine level, not UI feel tuning.

- Regression checklist:
  1. Single-finger hold-drag-release on `R` should continuously move indicator and cast at release point.
  2. While dragging `R`, operate movement with another finger; indicator should still follow skill finger only.
  3. Releasing the non-skill finger should not cancel/confirm `R`.
  4. Releasing the skill finger near `R` button center should cancel; releasing away should confirm cast.

## 2026-03-25 Room System Roadmap (Lobby + Independent Battle Rooms)

- Confirmed product goals:
  - Players spawn into shared lobby (`NeutralSpawn`).
  - `StartPoint` triggers room panel (create/join).
  - Modes: `1v1`, `3v3`, `5v5`.
  - Room states: `waiting`, `playing`.
  - Waiting room supports free team/hero selection until start.
  - Full room auto-starts after 5s; owner can force-start.
  - Start fills empty slots with AI.
  - In `playing`, new players can only claim AI slots (first-come-first-served), otherwise spectate.
  - Player leave immediately replaced by AI inheriting slot state.
  - Friend join should be routed by lobby orchestration into the correct room flow.

- Architecture direction:
  - Prefer Roblox standard split:
    - Lobby place/service for room directory and orchestration.
    - Independent battle room servers for active matches.
  - For this repository, phase 1 starts with room-domain model and remotes to unblock UI and game-flow integration.

- Slot model (server-authoritative):
  - Slot fields:
    - `SlotId`, `Team`, `SlotIndex`
    - `ControllerType` (`Empty|Player|AI`)
    - `PlayerUserId`, `PlayerName`
    - `HeroArchetype`
    - `Level`, `Experience`, `SkillLevels`
    - `Joinable` (AI claimable during playing)
  - Rule:
    - Waiting: player occupies empty slot by team+hero selection.
    - Playing: empty/left slots become AI and are claimable.

- Delivery plan:
  - Phase 1 (current): Room domain foundation
    - Add room constants/remotes.
    - Add `RoomService` with in-memory room + slot management and RPC contract.
    - Keep existing combat loop intact to avoid broad regression.
  - Phase 2: Lobby UX and StartPoint flow
    - Build create/join panel and waiting room roster UI.
    - Hook room list polling and create/join/select/start actions.
  - Phase 3: Battle-room transfer flow
    - Add teleport orchestration and room state handoff.
    - Enforce join-playing AI-claim path.
  - Phase 4: Runtime replacement and end-of-match return
    - On leave -> AI takeover with inherited state.
    - Base destroyed + 30s -> return to lobby spawn flow.

- Phase 1 implementation notes:
  - Added `Constants.Rooms` for mode and room behavior config.
  - Added room RPC names under `Constants.Remotes`.
  - Added `ServerScriptService/game/RoomService.luau`:
    - create/list/join/leave room
    - waiting slot selection
    - force start with AI fill
    - claim AI slot during playing
    - player leave fallback handling
  - Wired `RoomService.Start(Constants)` in main bootstrap (optional load, non-breaking).

- Reflection:
  - This phase intentionally avoids mixing room orchestration into old single-match service in one step.
  - Priority is to freeze server-side room contract first, then iterate client UI and teleport safely on top.

## 2026-03-25 Room System Phase 2+ (Lobby Panel + Slot Actions + Auto-Start)

- Scope:
  - `ReplicatedStorage/Shared/Constants.luau`
  - `ServerScriptService/game/RoomService.luau`
  - `StarterPlayerScripts/Client/ClientMain.local.luau`

- Delivered in this pass:
  - Added room remotes for battle-room workflow:
    - create/list/join/leave/select/start/claim/get-state
    - room event broadcast channel
  - Upgraded `RoomService` payloads from summary-only to detailed room state:
    - summary + full slot list
  - Added waiting-room full-capacity auto-start:
    - when all human slots are filled, 5-second countdown starts
    - countdown cancels if room becomes unfilled before timeout
  - Added manual start path (owner) that fills empty slots with AI and transitions room to `playing`.
  - Added client room panel and StartPoint-driven visibility:
    - near `Spawns/StartPoint` show create/join panel
    - outside StartPoint hide panel unless player is in a room
  - Added client waiting/playing actions:
    - create room (`1v1/3v3/5v5`)
    - room list refresh/select/join
    - leave room
    - waiting slot pick (`Red/Blue` + `Mage/OrcWarrior`)
    - owner start
    - playing AI claim (`first joinable AI slot`)
  - Added periodic room poll + event-driven refresh so UI reflects live room updates.

- Known gap (explicit):
  - Teleport orchestration to dedicated reserved servers has not been wired yet.
  - Current room flow runs in-server and is intended as interaction + state foundation before teleport split.

- Why this sequencing:
  - It validates room contract, slot ownership rules, and player UX first.
  - Teleport flow can then be integrated with lower risk because room semantics are already stabilized.

## 2026-03-25 Debug Reflection: Room Panel Close/Reopen Deadlock

- Context:
  - First panel (near `StartPoint`) behaved correctly.
  - Problem occurred on second panel (`inRoom=true`, `status=waiting`) after `Create Battle`.
  - Clicking `X` could leave player in a state where stepping on `StartPoint` no longer reopened the entry panel.

- Root cause (confirmed):
  - Close state and room waiting state interacted incorrectly.
  - UI close action did not fully align with room state transition expectations.

- Effective fix direction:
  - On `X` in waiting-room state, trigger `LeaveRoom` before applying local panel close.
  - Reset close state when leaving `StartPoint` (except `playing` state).
  - Keep reopen condition tied to proximity + room status, not stale local flag.

- Process lesson:
  - Priority should be scenario alignment before technical branching.
  - We should first lock: which page, which room state, which click path.
  - Then patch and validate with branch-specific logs.

- Team operating rule (agreed):
  - Do not prioritize "script sync mismatch" as default hypothesis.
  - Prioritize transmission/understanding alignment and state-machine correctness first.
  - Use sync check as fallback only when evidence points there.

## 2026-03-25 Regression Note: Combat HUD shown before room start

- Symptom:
  - In room flow (`waiting` / pre-start), right-bottom combat buttons (Q/E/R + basic attack + recall) were visible.
  - They overlapped the room UI and blocked create/join information.

- Root cause:
  - `isPreMatchSelectionOpen()` was forced false in room mode, so skill visibility logic considered combat HUD always available.
  - Room state (`waiting` vs `playing`) was not used in combat HUD visibility gate.

- Fix:
  - In `refreshSkillButtons()` add room-state gate:
    - `blockCombatHudByRoomState = roomModeEnabled and roomStatus ~= "playing"`
  - Hide `basicAttackButton`, `cycleTargetButton`, `recallButton`, and all skill buttons while blocked.

- Rule reinforced:
  - In room-based flow, combat HUD visibility must be controlled by room status, not by legacy hero-selection timer only.

## 2026-03-25 Room Lifecycle Update: Empty-Room Delayed Destroy (60s, cancellable)

- Requirement aligned:
  - A room should not stay forever after all human players leave.
  - Whether `waiting` or `playing`, if no real players remain in the room, destroy it after 60 seconds.
  - If any player joins before timeout, cancel destroy.

- Server rules implemented:
  - Added room config:
    - `Constants.Rooms.EmptyRoomDestroyDelay = 60` (seconds, configurable).
  - Added empty-room destroy scheduler in `RoomService`:
    - Detects connected human members by `playerRoomByUserId`.
    - Schedules `task.delay(delay)` only when human count reaches `0`.
    - Re-checks human count at timeout before actual destroy.
  - Added cancel path:
    - On create/join/select slot/start/claim AI, destroy schedule is canceled for that room.
  - Added cross-room transition handling:
    - When player moves from room A to room B, room A now triggers waiting-countdown refresh + empty-room schedule evaluation + room update broadcast.
  - Unified room destroy behavior:
    - Clears room maps (`roomsById`, owner mapping, player-room mapping, countdown token, destroy token).
    - Broadcasts `room_removed`.
    - Updates global room attributes (`RoomMatchActive`, `RoomAiSlots`).

- Why previous behavior felt wrong:
  - Old logic only destroyed immediately when `waiting` and active member count hit zero.
  - `playing` rooms with only AI could remain indefinitely.
  - Cross-room moves did not always trigger cleanup evaluation on the old room.

## 2026-03-25 Owner Lock Recovery: `owner_has_room` no longer dead-ends client

- Symptom observed:
  - Client showed `Create failed: owner_has_room`.
  - User could get stuck repeatedly pressing create without recovering room context.

- Root cause:
  - Server owner guard (`roomByOwnerUserId`) rejected create as designed.
  - Client only displayed error text, but did not recover to the existing owned room state.

- Fix:
  - Server `CreateRoom` now returns existing room details as 3rd return value when rejecting with `owner_has_room`.
  - `RequestCreateBattle` forwards this 3rd value to client.
  - Client `Create Battle` handler:
    - on `owner_has_room` + room payload, restores `currentBattleRoomState` directly
    - switches panel into that room context instead of staying in dead-end error loop.

- Result:
  - `owner_has_room` remains a valid guard.
  - User flow becomes recoverable: create-click can self-navigate back to owned room for `Leave`/`Start` actions.

## 2026-03-25 Validation Closed: Empty-room destroy flow stable in runtime logs

- Validation source:
  - Real runtime logs at `2026-03-25 16:15~16:19`.

- What logs confirmed:
  - `create_result ok true` on client for room creation.
  - Server logs `remove player ... status=waiting` when user leaves/creates next room transition.
  - Server logs `scheduled destroy roomId=X after 60s (no humans)`.
  - Server logs `room destroyed roomId=X reason=empty_timeout` at expected timeout.
  - Client room list falls back step-by-step and finally reaches:
    - `room_list waiting 0 playing 0 ...`

- Conclusion:
  - Empty-room delayed destroy (60s) is functioning end-to-end.
  - Previously observed "rooms not destroyed" issue is closed for this build.

- Practical experience:
  - To judge destroy correctness, always verify this chain in order:
    1. `create_result ok true`
    2. `remove player ...`
    3. `scheduled destroy ...`
    4. `room destroyed ...`
    5. client `room_list waiting 0`
  - If step 2 is missing, investigate room membership cleanup first (`slot/spectator/map sync`), not timer logic.

## 2026-03-25 Client Refactor Progress: register-limit mitigation via module split

- Trigger:
  - `ClientMain.local.luau` exceeded Luau local-register limit (200) during iterative room UI/input updates.
  - Multiple startup compile errors appeared as:
    - `Out of local registers ...`

- Refactor actions completed:
  - Added `StarterPlayerScripts/Client/HeroSelectionBindings.luau`
    - Team select + hero select button binding extracted.
  - Added `StarterPlayerScripts/Client/SkillInputBindings.luau`
    - Skill button click/touch-ground-target binding extracted.
  - Added `StarterPlayerScripts/Client/BattleRoomEventBindings.luau`
    - `BattleRoomEvent` message handling extracted.
  - Added `StarterPlayerScripts/Client/MatchAndLoopBindings.luau`
    - `match_end` handling + periodic refresh loop extracted.
  - Added `StarterPlayerScripts/Client/UserInputBindings.luau`
    - Keyboard/mouse/touch input bridge extracted.

- Compatibility notes:
  - Under runtime hierarchy, new modules are siblings of `ClientMain`; require path uses:
    - `require(script.Parent:WaitForChild("<ModuleName>"))`
  - This resolved prior `Infinite yield ... WaitForChild("HeroSelectionBindings")` on wrong lookup scope.

- Result:
  - Recent runtime logs show no register-limit compile error.
  - Room create/list/update flow remained functional after split.

## 2026-03-26 Recall Label Two-Line Display Fix

- Symptom:
  - Attempted to change the on-screen Recalling text to two lines:
    - Line 1: Recalling
    - Line 2: Xs (countdown seconds)
  - But the second line did not display, and the seconds were also missing.

- Root cause:
  - The newline character `\n` was already correctly used in `MatchAndLoopBindings`:
    - `respawnLabel.Text = ("Recalling\n%ds"):format(recallCountdown)`
  - The real issue was insufficient `respawnLabel` height:
    - Original size `UDef2.fromOffset(420, 48)` had only 48 pixels height
    - After newline, two lines with 26pt font + line spacing requires ~56+ pixels
    - 48 pixels was not enough to fit both lines, so the second line was clipped

- Fix:
  - Changed `respawnLabel` height from 48 to 60:
    - `respawnLabel.Size = UDim2.fromOffset(420, 60)`

- Result:
  - Both lines now display correctly:
    - Line 1: Recalling
    - Line 2: Xs (remaining countdown seconds)

- Lesson:
  - When multi-line text does not display, besides checking newline characters, also verify the container has sufficient height to fit all lines.
  - Especially when using smaller `TextSize` but the container itself is small, prioritize checking container height constraints first.

- Problem:
  - `RequestGetBattleState` polling generated repetitive:
    - `[RoomService] get_state not_in_room userId=...`
  - Noise obscured meaningful state transitions.

- Fix:
  - Added per-user state cache in `RoomService`:
    - `lastGetStateInRoomByUserId[userId]`
  - `not_in_room` log now prints only on transition into not-in-room state.
  - Cache is cleared on `PlayerRemoving`.

- Outcome:
  - Runtime logs stay readable while preserving important transition visibility.

## 2026-03-26 Room Multi-AI Inheritance Patch (Behavior + Targeting + State Isolation)

- Trigger:
  - Room mode moved from single-AI assumptions to multi-AI slots (`3v3/5v5`), then exposed behavior regressions:
    - same-team AI occasionally stacked at spawn
    - AI color/team presentation occasionally looked inconsistent
    - AI tower respect weakened (felt more like brute-force push than prior lane-risk model)
    - client target cycle/lock still behaved like single-enemy mode

- Symptom timeline:
  - Runtime behavior:
    - AI overlap and rush tendency in room matches
    - mixed team-color perception during combat transitions
  - Client targeting:
    - only one enemy AI reliably lockable/cyclable in some paths
  - Refactor regression:
    - `UserInputBindings:338 attempt to call a nil value`
    - stack pointed to `getNearbyScreenLockableTarget`

- Root causes (confirmed):
  1. Hidden single-instance targeting assumptions on client:
     - several flows still used `FindFirstChild(constants.EnemyHero.Name)`.
  2. Multi-AI behavior loop still carried single-AI state style:
     - key runtime state was effectively shared instead of unit-owned.
  3. `determineState` path had global-single-hero dependence:
     - room units could degrade to wrong/default push behavior.
  4. Scope mistake during modular move:
     - `getAllEnemyVisionHeroes` declared in wrong factory (`Movement`), called from `Targeting`.

- Refactor + fix set:
  - Client targeting generalized to multi-AI pool:
    - enumerate all enemy heroes by:
      - folder scan
      - `IsEnemyHero == true`
      - alive health
      - vision-valid check
    - removed practical dependence on single `FindFirstChild(...)` in cycle/nearby targeting paths.
  - Runtime nil regression fixed:
    - moved `getAllEnemyVisionHeroes` into `CreateTargetingHelpers` scope.
  - Spawn anti-stack:
    - deterministic slot-offset placement (`ROOM_AI_<Team>_<Index>`)
    - spawn-time same-team separation push.
  - In-motion anti-overlap:
    - light same-team repulsion each AI step (similar intent to minion separation).
  - Per-unit state isolation (critical):
    - per-hero attributes for:
      - state tracking
      - recall token
      - minion pressure
      - tower damage timestamp
      - siege support timestamp
    - prevents one AI's pressure/recall/state from polluting others.
  - State-machine correctness restored:
    - state evaluation now anchored to current `heroPart`, not global singleton assumptions.
  - Damage-notify precision:
    - tower/base/minion notify calls pass concrete target hero part, so lane-risk pressure updates apply to the right AI.

- Files touched in this wave:
  - `ServerScriptService/game/EnemyHeroService.luau`
  - `ServerScriptService/game/TowerService.luau`
  - `ServerScriptService/game/BaseService.luau`
  - `ServerScriptService/game/MinionService.luau`
  - `StarterPlayerScripts/Client/MatchAndLoopBindings.luau`
  - `StarterPlayerScripts/Client/UserInputBindings.luau`

- Verification outcomes:
  - Blocking error fixed:
    - `UserInputBindings:338 attempt to call a nil value` resolved after scope correction.
  - Targeting model fixed structurally:
    - lock/cycle now uses multi-hero target set, not single object lookup.
  - AI inheritance direction corrected structurally:
    - room AI now follows original tower-risk/wave-support logic with per-unit state, not shared-state cross-talk.

- Engineering lessons:
  1. Multi-entity rollout is a state-ownership migration, not only a spawn-count change.
  2. Any global runtime variable used by AI decision loops is suspect when scaling from 1 -> N units.
  3. `FindFirstChild(Name)` is a common multi-unit trap; prefer filtered enumeration.
 4. During modularization, scope/factory mismatches can create runtime nils without obvious static breakage.
 5. Preserve original behavior model first (risk, siege, retreat), then tune spacing and visuals.

## Structure Push Contribution (Destroy) Slice

Date:

- 2026-03-27

Requirement:

- Add a new push contribution stat (`Destroy`) for each hero/unit.
- Rule:
  - count cumulative damage dealt to enemy towers and enemy base
  - do not count hero or minion damage
- Show `Destroy` together with Kills/Deaths/Assists in end-of-match panel.

Design (End-to-End Data Path):

- Player path:
  - combat hit tower/base -> calculate effective structure damage -> `HeroService.RecordDestroy(player, dealt)`
  - persisted on player attribute `HeroDestroy`
- AI path:
  - AI hit tower/base -> calculate effective structure damage
  - room multi-AI mode:
    - accumulate into per-unit combat map `roomAiCombatStatsByUnitId[unitId].Destroy`
    - sync to workspace JSON `RoomAiCombatStatsJson`
  - legacy single-AI fallback:
    - accumulate on `Workspace.AiHeroDestroy`
- UI path:
  - match-end renderer reads:
    - players: `HeroDestroy`
    - room AI: `RoomAiCombatStatsJson[*].Destroy`
    - single AI fallback: `AiHeroDestroy`
  - panel line now includes `Kills / Deaths / Assists / Destroy`

Implementation Focus:

- Server player stat API:
  - `HeroService.RecordDestroy(player, amount)` with numeric/positive guard.
  - initialize `HeroDestroy` attribute in progression init.
- Combat routing correctness:
  - wrapped tower/base damage application with contribution helper:
    - capture `healthBefore`
    - apply damage through existing service (`TowerService.ApplyDamage` / `BaseService.ApplyDamage`)
    - record `dealt = min(rawDamage, healthBefore)` only on successful apply.
  - this avoids counting overflow above remaining structure HP.
- AI routing correctness:
  - added `recordRoomAiDestroyDamage(...)` and wired into:
    - `tryUseBasicAttackAgainstStructure`
    - `tryUseAbilityAgainstStructure`
  - per-unit room AI stat map includes `Destroy`.
  - workspace sync payload includes `Destroy`.

Correctness Checks And Scope Safety:

- Target type isolation:
  - `Destroy` increments only in tower/base branches.
  - hero/minion branches do not touch `Destroy`.
- Enemy-side safety:
  - existing team/target validation still gates tower/base hit branches.
  - no cross-team extra counting path was added.
- Backward compatibility:
  - room multi-AI and single-AI legacy both covered.
  - match-end UI already has fallback logic for both stat sources.

Risks / Lessons:

- Current effective-damage formula is tied to `healthBefore` and raw hit value.
- If future tower/base systems add shield/reduction/mitigation layers inside `ApplyDamage`, contribution may overcount unless switched to:
  - `actualDealt = healthBefore - healthAfter`.
- Keep this as a follow-up rule whenever structure damage pipeline changes.

Files Involved:

- `ServerScriptService/game/HeroService.luau`
- `ServerScriptService/game/CombatService.luau`
- `ServerScriptService/game/EnemyHeroService.luau`
- `StarterPlayerScripts/Client/HeroSelectionBindings.luau`

## Respawn Timer Consistency Hotfix

Date:

- 2026-03-27

Problem:

- After setting respawn duration to 10s, runtime showed:
  - player could respawn before 10s
  - `RespawnCountdown` still continued
  - when countdown finished, player was forced/teleported again unexpectedly

Root cause:

- Two respawn pipelines were active at the same time:
  - Roblox engine auto-respawn (`CharacterAutoLoads` path)
  - custom delayed respawn path in `HeroService.onHeroDied`
- The custom timer did not stop when engine already replaced the character.

Fix:

- Bound engine respawn timer to game config:
  - `Players.RespawnTime = Constants.Heroes.RespawnDelay`
- In custom countdown and delayed callback, detect whether character was already replaced:
  - if replaced, clear `RespawnCountdown`, clear dead-state flag, and exit.
- Respect engine auto-load mode:
  - only call `player:LoadCharacter()` when `Players.CharacterAutoLoads == false`.

Result:

- Respawn timing and countdown behavior are now consistent.
- No second forced teleport after countdown completes.

Files:

- `ServerScriptService/game/HeroService.luau`

## 2026-03-27 AI Recall Safety Gate Restore (Retreat Safety Before Channel)

Date:

- 2026-03-27

Problem:

- Room multi-AI battle runtime showed a retreat regression:
  - AI sometimes started recall while still in practical enemy threat area
  - then got interrupted/killed during channel
- User-facing symptom:
  - "still in enemy vision and standing to recall instead of retreating to safety first."

Root Cause:

- `executeRetreatBehavior(...)` used an overly weak recall gate:
  - primarily checked nearest enemy-player distance (`RecallSafeDistance`)
  - did not require lane-risk to be safe (`tower pressure / hard-retreat context`)
  - did not require AI to be near retreat anchor before channel start
- In multi-AI room mode, this produced "premature recall channel" behavior under tower/frontline pressure.

Fix:

- Strengthened recall start condition in `EnemyHeroService`:
  - AI can start recall only when all conditions are true:
    - enemy player is outside `RecallSafeDistance`
    - `evaluateLaneRisk(...) == "Safe"`
    - AI is near retreat anchor (`RecallAnchorDistance`, default fallback `12`)
- While recall is channeling:
  - if safety condition breaks again, recall is canceled immediately and AI continues retreat movement.
- Also hardened player-distance query helpers for multi-AI context:
  - `getClosestLivingPlayer(...)`
  - `getClosestLivingPlayerWithinRange(...)`
  - now accept `heroPart` observer input and avoid hidden single-global-hero assumptions.

Design Notes:

- This preserves original behavior intent:
  - retreat first, recall second.
- Added fallback tuning constant:
  - `Constants.EnemyHero.AI.RecallAnchorDistance` (optional)
  - if not configured, default keeps behavior safe without forcing a config migration.

Files:

- `ServerScriptService/Game/EnemyHeroService.luau`

Verification Focus:

- Low-health AI should move to safe retreat zone first, then channel recall.
- If enemy hero re-enters pressure range during channel, recall should cancel and AI should keep retreating.
- In `3v3/5v5`, each AI unit should evaluate safety using its own `heroPart` position (no cross-unit bleed).

Lessons:

- Recall logic is a safety-state decision, not only a distance decision.
- Multi-unit AI migration must remove hidden singleton reads in target/range helpers.
- For retreat/recall behaviors, always gate with:
  - threat distance
  - lane risk
  - anchor proximity
  instead of any single signal.

## CombatService Forward-Reference Nil Hotfix

Date:

- 2026-03-27

Problem:

- Ability hits on tower/base (Q/E path) triggered:
  - `attempt to call a nil value` at `CombatService.applyAbilityHit` structure branch
- Basic attack on structure remained normal.

Root cause:

- `applyStructureDamageWithContribution` was referenced by ability branch before a safe local binding was guaranteed in that code path.
- This is a Luau declaration-order/forward-reference hazard under the current function layout.

Fix:

- Added explicit forward declaration:
  - `local applyStructureDamageWithContribution`
- Assigned function later with:
  - `applyStructureDamageWithContribution = function(...) ... end`
- Added defensive fallback in ability structure branch:
  - if helper is unavailable, directly call `TowerService.ApplyDamage` / `BaseService.ApplyDamage` so gameplay does not hard-fail.

Result:

- Q/E tower/base hit no longer crashes due to nil-call.
- Structure damage path remains available even under partial helper regression.

Lesson:

- Any helper used by earlier hot combat path must be forward-declared explicitly.
- For critical hit pipelines, keep a defensive degradation path instead of hard failure.

Files:

- `ServerScriptService/game/CombatService.luau`

## 2026-03-27 Accepted Review Fixes (Critical-Only Batch)

Date:

- 2026-03-27

Scope:

- This batch only implements items that were marked as fully accepted in review triage.
- Partial-accepted items were intentionally left unchanged for follow-up discussion.

---

### 1) EnemyHeroService.Start repeated trigger in room mode

Problem:

- `EnemyHeroService.Start(...)` was called once during server boot and then called again in room-mode listeners:
  - `RoomMatchActive` attribute changed
  - `RoomAiSlots` attribute changed
  - deferred bootstrap callback
- In room mode, `Start` is mostly idempotent but repeated calls still re-enter initialization paths and increase timing/race surface.

Root Cause:

- `Main.legacy.luau` had duplicate startup pathways for room AI service.
- The room-mode listener callback executed the same `Start(...)` call in both branches.

Change:

- Removed the extra room-mode watcher block in `Main.legacy.luau`:
  - removed `tryStartRoomAiHero()`
  - removed room attribute listeners
  - removed deferred room-mode re-trigger
- Kept the single bootstrap call:
  - `EnemyHeroService.Start(Constants, HeroService, TowerService)`

Why this is safe:

- `EnemyHeroService.Start` already starts the room sync loop internally in room mode.
- One bootstrap call is sufficient to activate room AI synchronization.
- Non-room AI delayed start logic remains unchanged.

Files:

- `ServerScriptService/Game/Main.legacy.luau`

---

### 2) Remove hard Mage binding from AbilityRules / AbilityVisuals fallback path

Problem:

- Legacy aliases in `Constants` were hard-coded to Mage:
  - `Constants.AbilityRules = Constants.HeroArchetypes.Mage.Abilities`
  - `Constants.AbilityVisuals` copied from Mage Q/E
- Several runtime fallbacks (server/client) still read these aliases.
- With multiple archetypes, this can silently apply Mage-oriented fallback behavior.

Root Cause:

- Legacy compatibility fields were never generalized after multi-archetype architecture landed.

Changes:

1. `Constants` alias generalized:
- Added default-archetype resolution:
  - use `Constants.Heroes.DefaultArchetype`
  - fallback to Mage only if default archetype is missing
- `Constants.AbilityRules` now points to default archetype abilities (not hard-coded Mage).
- `Constants.AbilityVisuals` now auto-builds from default archetype abilities that actually contain `Visual` config.

2. `CombatService` fallback generalized:
- Replaced direct `Constants.AbilityRules[abilityKey]` fallback with:
  - first try `HeroService.GetAbilityRules(...)`
  - if unavailable, resolve default archetype abilities dynamically
- Applied this to:
  - cooldown read path (`getRemainingCooldown`)
  - generic ability rules resolver (`getAbilityRules`)

3. Client `SkillInputBindings` fallback generalized:
- Added `getDefaultAbilityRules(abilityKey)` helper.
- `playProjectileFx` now resolves visuals by current hero rules first, then default-archetype fallback.
- `playGroundImpactFx` removed hard-coded `HeroArchetypes.Mage` fallback and uses default-archetype resolver.

Why this is safe:

- Keeps compatibility for modules still referencing legacy aliases.
- Avoids hard-coded Mage assumption while preserving fallback behavior.
- Does not change primary per-hero resolution path where hero config is already available.

Files:

- `ReplicatedStorage/Shared/Constants.luau`
- `ServerScriptService/Game/CombatService.luau`
- `StarterPlayerScripts/Client/SkillInputBindings.luau`

---

### 3) Recall movement threshold too strict (false cancel risk)

Problem:

- Recall movement cancel check used `movedDistance > 0.75`.
- Under server-side replication jitter / tiny physics drift, standing players could be canceled unexpectedly.

Change:

- Increased cancel threshold from `0.75` to `1.5` in `HeroService.StartRecall`.

Why this is safe:

- Maintains anti-movement interruption behavior.
- Reduces false positives caused by tiny positional drift.
- Does not change recall duration/timer logic.

Files:

- `ServerScriptService/Game/HeroService.luau`

---

Verification Checklist (recommended):

- Room mode:
  - Confirm enemy AI room sync starts once after server boot.
  - Confirm no repeated room-mode start spam on `RoomMatchActive` / `RoomAiSlots` toggles.
- Multi-archetype fallback:
  - Confirm ability cooldown/read paths still work for default archetype and non-default archetypes.
  - Confirm no hard-coded Mage-only fallback remains in modified files.
- Recall:
  - Stand still and start recall repeatedly; verify no random cancel from tiny drift.
  - Move intentionally > 1.5 studs during recall; verify cancel still triggers.

## 2026-03-28 Dependency Injection Migration (Stage: Deferred Fallback Require)

Date:

- 2026-03-28

Goal:

- Continue #1 migration without breaking runtime behavior.
- Reduce module-load-time circular require risk by removing cross-service require execution from module top-level.

Changes:

1. `CombatService`:
- Replaced top-level cross-service `require(...)` bindings with nil placeholders.
- Added `ensureDependencyFallbacks()`:
  - resolves service modules via `require(...)` only at `CombatService.Start(...)` time if dependencies were not injected.
- Existing `CombatService.BindDependencies(...)` remains the primary path.

2. `MinionService`:
- Replaced top-level cross-service `require(...)` bindings with nil placeholders.
- Added `ensureDependencyFallbacks()`:
  - resolves service modules via `require(...)` only at `MinionService.Start(...)` time if dependencies were not injected.
- Existing `MinionService.BindDependencies(...)` remains the primary path.

Why this is safe:

- Main bootstrap already injects dependencies before starting services.
- If any non-standard bootstrap path skips injection, Start-time fallback still preserves old behavior.
- This keeps runtime behavior compatible while reducing top-level load coupling.

Files:

- `ServerScriptService/game/CombatService.luau`
- `ServerScriptService/game/MinionService.luau`

Next stage suggestion:

- After stability verification, remove Start-time fallback `require(...)` and enforce explicit injection with startup assertions.

## 2026-03-28 Dependency Injection Migration (Stage: Enforced Injection)

Date:

- 2026-03-28

Goal:

- Move from compatibility mode to explicit dependency injection mode.
- Remove deferred fallback `require(...)` path and fail-fast on missing wiring.

Changes:

1. `CombatService`:
- Removed all cross-service module lookup/require fallback state from top-level.
- Kept only injected references (`MinionService`, `TowerService`, `HeroService`, `EnemyHeroService`, `BaseService`).
- Added `Start(...)` assertions for all required injected dependencies.

2. `MinionService`:
- Removed all cross-service module lookup/require fallback state from top-level.
- Kept only injected references (`TowerService`, `HeroService`, `EnemyHeroService`, `BaseService`).
- Added `Start(...)` assertions for all required injected dependencies.

3. `Main.legacy` bootstrap:
- Replaced optional `if service.BindDependencies then ... end` with hard assertions.
- Enforced explicit injection calls before service `Start(...)`.

Why this is safe:

- Bootstrap already wires dependencies from `Main.legacy` before start calls.
- Missing wiring now fails immediately with clear errors, preventing hidden nil-behavior at runtime.

Files:

- `ServerScriptService/game/Main.legacy.luau`
- `ServerScriptService/game/CombatService.luau`
- `ServerScriptService/game/MinionService.luau`

Follow-up:

- If desired, apply the same enforced-injection pattern to other services that still contain optional/fallback dependency wiring.

## 2026-03-28 DI Hardening (Bind Type Guards + Wiring Log)

Date:

- 2026-03-28

Changes:

- Added dependency type guards in:
  - `CombatService.BindDependencies(...)`
  - `MinionService.BindDependencies(...)`
- Guard rule:
  - each dependency must be `table` (service module) or `nil`.
  - invalid injected type now fails fast with explicit error.
- Added explicit bootstrap log in `Main.legacy` after DI wiring:
  - `[Main] DI wired: MinionService + CombatService`

Why:

- Catch mis-wiring early and reduce time-to-diagnosis for startup integration issues.
- Make startup path observability clearer in server logs.

Files:

- `ServerScriptService/game/CombatService.luau`
- `ServerScriptService/game/MinionService.luau`
- `ServerScriptService/game/Main.legacy.luau`

## 2026-03-28 Health/Mana Bar Visibility Rules + 3v3 Multi-AI HealthBar Fix

Date:

- 2026-03-28

Goal:

- Unify relation recognition by overhead bars from the local player perspective.
- Ensure all units follow one rule: enemy health bar = red, friendly health bar = green, mana bar = blue.
- Fix 3v3 case where only one AI hero showed health bar.

Changes:

1. Overhead health/mana bar model:
- Player hero overhead bar now includes:
  - health bar
  - mana bar (under health bar)
- Enemy AI hero overhead bar now includes:
  - health bar
  - mana bar (under health bar)
- AI hero mana attributes are initialized (`MaxMana`, `Mana`) and restored on heal/retreat flows.

2. Client-side relation colorization (local-view):
- Added a local relation coloring layer in `ClientMain.local`:
  - Friendly health bar color: green
  - Enemy health bar color: red
  - Mana bar color: blue for both sides
- Scope includes all overhead billboards:
  - Hero (`HeroHealthBillboard`)
  - AI hero (`EnemyHeroHealthBillboard`)
  - Minion (`MinionHealthBillboard`)
  - Tower (`TowerHealthBillboard`)
  - Base (`BaseHealthBillboard`)
- Team inference path:
  - Prefer `TeamSide` attribute
  - Fallback by known unit naming where needed
- Refresh triggers:
  - billboard created (`Workspace.DescendantAdded`)
  - local team attributes changed (`TeamSide`, `SelectedTeam`)
  - low-frequency safety refresh (`0.5s`)

3. 3v3 AI health bar missing bug fix:
- Root cause:
  - `EnemyHeroService` used singleton `healthGui`.
  - In multi-AI room mode, new AI health bar creation overwrote or destroyed previous one.
- Fix:
  - replaced singleton with per-hero map: `healthGuiByHero[heroPart]`
  - `ensureHealthBar/updateEnemyHeroStunLabel/removeHealthBar` now operate per AI hero part
  - death cleanup removes only the dead hero's billboard

Files:

- `ServerScriptService/game/HeroService.luau`
- `ServerScriptService/game/EnemyHeroService.luau`
- `StarterPlayerScripts/Client/ClientMain.local.luau`

## 2026-03-28 ClientMain Split Completion + Current Defect Cleanup Closure

Date:

- 2026-03-28

Goal:

- Reduce the Luau local register pressure caused by the size of `ClientMain.local.luau` (`exceeded limit 200`).
- Lower the number of top-level client locals, reduce coupling, and improve maintainability without changing gameplay behavior.
- Close recent combat and guidance-related defects so later Phase 5 work can continue on a stable base.

Client split sequence (in execution order):

1. HUD view responsibility extraction
- Added `ClientHudViewBindings.luau`, which creates the `CombatHud ScreenGui` inside the module, while `ClientMain` only receives the view.
- Removed direct HUD root construction responsibility from `ClientMain`, reducing UI construction noise.

2. HUD submodule split
- Added `HudBarsBindings.luau` to centralize HP/MP and match timer bar creation and references.
- Added `CombatActionButtonsBindings.luau` to centralize combat button creation such as A/T/Recall.
- Added `HeroHealthWatcherBindings.luau` to centralize local hero HP/MP attribute watch bindings.
- Added `BillboardBindings.luau` to modularize overhead HP/MP bars and status text control.

3. Room panel system split
- Added `RoomPanelViewBindings.luau` for room panel UI construction.
- Added `RoomPanelRuntimeBindings.luau` for button and remote-event binding.
- Added `RoomRuntimeContext.luau` to aggregate room state and controller context (`state/controller/refresh/bind`).
- `ClientMain` now accesses room `state` and refresh interfaces through `roomRuntime`, reducing scattered state variables.

4. Remote reference consolidation
- Added `ClientRemotes.luau` to load all client-side `RemoteEvent` / `RemoteFunction` references in one place.
- `ClientMain` no longer maintains a large number of top-level scattered `WaitForChild(...)` references.

5. Top-level local reduction (register-risk mitigation)
- Reclaimed many destructured locals from `heroHelpers/targetingHelpers/groundTargetingHelpers/visionHelpers/hudHelpers` back into table-based access.
- Top-level local count in `ClientMain` dropped further into a safer range, lowering the chance of hitting the 200-register limit again.

Defect fixes in this pass:

1. BOM encoding caused module load failure (`U+FEFF`)
- Symptom: `Expected identifier ... got Unicode character U+feff`
- Impact: `StatusService` or `ClientHudViewBindings` failed to load, which also caused `RequestCastAbility` infinite yield.
- Fix: remove BOM and save consistently as UTF-8 without BOM; document byte-level inspection as a troubleshooting method.

2. DeadMage channeling was incorrectly interrupted by passive pushing
- Cause: channel movement interruption was based on displacement distance from the initial point.
- Fix: change interruption to depend on active movement input (`Humanoid.MoveDirection`); being pushed by minions or unit collisions no longer causes a false interrupt.
- Unchanged: stun, excessive distance, death, or target loss still interrupt correctly.

3. Basic attack A and target-cycling T overlapped and confused target behavior
- Symptom: A could implicitly switch target pathing and conflict with manual target-cycling logic.
- Fix: the server now treats this as "target selection for this attack only" and does not automatically modify the locked target.
- New rule now in production:
  - If the locked target is in range, attack the locked target directly.
  - If the locked target is out of range, prioritize an in-range hero; if none exists, attack an in-range defensive structure (tower/base); if none exists, attack the nearest in-range minion.

Files:

- `StarterPlayerScripts/Client/ClientMain.local.luau`
- `StarterPlayerScripts/Client/ClientHudViewBindings.luau`
- `StarterPlayerScripts/Client/HudBarsBindings.luau`
- `StarterPlayerScripts/Client/CombatActionButtonsBindings.luau`
- `StarterPlayerScripts/Client/HeroHealthWatcherBindings.luau`
- `StarterPlayerScripts/Client/BillboardBindings.luau`
- `StarterPlayerScripts/Client/RoomPanelViewBindings.luau`
- `StarterPlayerScripts/Client/RoomPanelRuntimeBindings.luau`
- `StarterPlayerScripts/Client/RoomRuntimeContext.luau`
- `StarterPlayerScripts/Client/ClientRemotes.luau`
- `ServerScriptService/Game/CombatService.luau`
- `ServerScriptService/Game/StatusService.luau`

Verification focus:

- Client startup no longer reports `Out of local registers` in `ClientMain`.
- Room panel flow remains healthy across create/join/leave/start/refresh chains.
- DeadMage channel interruption now responds to active movement only; passive pushing no longer interrupts, while distance/stun/death still do.
- Basic attack A target priority follows the defined rule and does not trigger implicit locked-target switching.

## 2026-03-29 Bugfix: Corpse State Could Still Trigger Basic Attacks / Skill Requests

Date:

- 2026-03-29

Issue:

- After player death, the corpse state could still trigger basic attacks (`Attack`) and skill requests (`Q/E/R`).
- Symptoms included "corpse attack swing" behavior and potential skill-request penetration after death.

Root cause:

- The server request entry points in `CombatService` only validated `Character` and `HumanoidRootPart` existence.
- There was no hard gate on `Humanoid.Health > 0`, so death-state requests could still reach later handling stages.

Fix:

1. Added a unified living-body validation helper:
- `getLivingHumanoidAndRootPart(character)`
- It returns a valid result only when `Humanoid` exists, `Health > 0`, and `HumanoidRootPart` also exists.

2. Added hard rejection at basic attack / skill entry points:
- `requestCastAbility.OnServerEvent` now validates living state first and rejects immediately on death.
- `requestBasicAttack.OnServerEvent` now validates living state first and rejects immediately on death.

3. Synchronized both directory variants:
- Applied the same fix to both `ServerScriptService/Game/CombatService.luau` and `ServerScriptService/game/CombatService.luau` to avoid regressions caused by path-case divergence.

Files:

- `ServerScriptService/Game/CombatService.luau`
- `ServerScriptService/game/CombatService.luau`

Regression checks:

- Repeated click/hold on Attack while dead no longer triggers valid basic attacks.
- Q/E/R requests are rejected by the server while dead.
- Basic attacks and skills work normally again after respawn.

## 2026-03-29 Development Lesson: UI Initialization Value Was Overwritten By Runtime Refresh

Symptoms:

- `RecallButton` was created with `B\nRecall`, but during runtime it always showed only `B`.
- `TargetButton` (`T\nTarget`) displayed normally, which made the issue look like a button-style problem specific to Recall.

Root cause:

- `MatchAndLoopBindings.refreshHud/refreshSkillButtons` rewrote `recallButton.Text` back to `"B"` during repeated refresh.
- This kind of conflict between "set during creation" and "overwrite during refresh" is easy to misdiagnose as a font, newline, or layout issue.

Fix:

- Unified the refresh-time `recallButton.Text` assignment to `B\nRecall` so it matches the creation-time logic.

Rule going forward:

1. Any UI text or style change must be checked across the full chain:
- initial assignment in `Create(...)`
- runtime assignment points in `refresh...(...)`
- trigger points such as `OnAttributeChanged` and loop refreshes

2. When only one control behaves incorrectly, prioritize checking whether its value is being overwritten before investigating font, newline, or layout issues.

3. For critical button labels, prefer a single source of truth:
- for example, centralize them in one `ApplyActionButtonLabels(...)` helper instead of assigning `Text` in multiple places.

Files involved:

- `StarterPlayerScripts/Client/CombatActionButtonsBindings.luau`
- `StarterPlayerScripts/Client/MatchAndLoopBindings.luau`

## 2026-03-29 Hero Production Mode Shift (Logic -> Asset-Driven)

Summary:
- Starting from ElfArcher, hero implementation is no longer treated as logic-only completion.
- We now use a unified production baseline that includes model contract, animation contract, VFX contract, and gameplay/visual timing alignment.

Why this shift:
- Feature-complete skills were playable, but visual readability and hero identity were inconsistent.
- Rework risk grows if models/animations/VFX are integrated late.

New baseline adopted:
1. Stable hero asset contract (attach points, animation set, VFX keys).
2. Gameplay authority remains server-side.
3. Visual authority remains client-side and can be iterated quickly.
4. Explicit interrupt/cleanup path is mandatory for channel and loop skills.
5. Projectile and cast visuals are hero-specific, not globally tied to ability key only.

ElfArcher immediate implications:
- Arrow-like projectile style across basic attack and skill travel.
- E uses fan-shot readability pattern (60 deg, 5 arrows).
- R completion emits explicit release flash for readability.
- Slow debuff text is part of unified status label pipeline.

Execution rule going forward:
- Every new hero slice must pass both:
  - gameplay acceptance
  - presentation acceptance
- Do not mark hero slice complete if either side is missing.

## 2026-03-30 Documentation Encoding Repair And Model Integration Preparation

Date:

- 2026-03-30

Summary:

- Repaired Chinese-garbled sections in `phase_5_work_guide.md` by rewriting the damaged paragraphs into readable content.
- Rewrote the A/T target-logic appendix and the key parts of the "Hero Asset And VFX Spec" into clearer human-readable documentation while preserving necessary English identifiers such as field names, class names, and skill keys.
- Standardized future hero model directory naming on `Heroes` and explicitly ruled out `hero` / `heros`.
- Finalized the pre-integration decision for `ElfArcher_Model`: use R6 first to stabilize gameplay and presentation flow, then evaluate R15 migration later as a pilot.

Details:

1. Documentation encoding and content repair
- Rewrote damaged sections of `docs/phase_5_work_guide.md` and standardized them to UTF-8 without BOM.
- Completed and verified the "tower construction specification: logic tower + visualization layer" section, including:
  - directory naming conventions
  - logic-tower / visualization-layer attribute rules
  - single-tower integration script template
  - fog-of-war integration notes and common troubleshooting guidance

2. Documentation language alignment
- Reworked the following two sections into clearer, team-aligned documentation:
  - `Appendix - Basic Attack Priority (A)`
  - `Appendix - Targeting Logic (T + A)`
- Rewrote the main explanation in `Hero Asset And VFX Spec v1` while preserving necessary English terminology and code identifiers.

3. Pre-integration model conclusion (communication record)
- Verified by script that `ElfArcher_Model` currently has `HumanoidRigType = R6`.
- Final conclusion:
  - Short term: prioritize R6 first and stabilize gameplay and presentation integration.
  - Mid term: after the hero pipeline is stable, run an R15 pilot migration and animation-asset upgrade.

Files:

- `docs/phase_5_work_guide.md`
- `docs/dev-journal.md`
## 2026-03-31 Formal Hero Replacement And R15 Movement Acceptance

Date:

- 2026-03-31

Goal:

- This slice had one explicit acceptance target:
  - design one R15 hero model with skeleton and animation
  - after selecting the specified hero and entering the game, the role is correctly replaced
  - the camera follows into battle
  - the player can control movement
  - the role can display normal locomotion (`Idle`, `Walk/Run`)
- If those conditions are met, this round is considered passed.

What changed formally in this round:

1. Formal hero-model mapping was introduced.
- `ReplicatedStorage/Shared/Constants.luau`
- Added `Constants.HeroModels` as the formal mapping from `HeroArchetype` to model template name.
- Added `Constants.HeroAnimations` as a forward-looking configuration entry for later animation asset hookup.

2. Formal runtime replacement pipeline was introduced in `HeroService`.
- `ServerScriptService/game/HeroService.luau`
- After hero selection, `player:LoadCharacter()` is still the unified trigger point.
- In `CharacterAdded -> setupCharacter(...)`, the service now:
  - reads `player:GetAttribute("HeroArchetype")`
  - reads `Constants.HeroModels[archetype]`
  - loads the template from fixed directory `ServerStorage.Heroes`
  - clones the template and assigns it as the new live character
  - runs the normal hero initialization on the replaced role
- This is now the formal replacement path under test.

3. Camera follow protection was added on client startup and character replacement.
- `StarterPlayerScripts/Client/ClientMain.local.luau`
- On `CharacterAdded`, the client explicitly rebinds:
  - `CurrentCamera.CameraType = Custom`
  - `CurrentCamera.CameraSubject = character.Humanoid`
- Purpose: avoid the common failure where the role is replaced successfully on server, but camera still tracks the old character or stays outside the battlefield.

Problems encountered, root causes, and current handling:

### 1. Selected hero was not actually replaced

Symptom:
- Player selected the target hero, but entered the game still using the default Roblox role.

Common causes discovered in this round:
- The replacement logic was not triggered from the actual respawn path.
- Hero archetype was not yet written or not read in the `CharacterAdded` chain.
- Template resolution was unstable because temporary test logic searched multiple places.

What we changed:
- Standardized the entry point to `player:LoadCharacter()`.
- Standardized replacement inside `HeroService.setupCharacter(...)`.
- Removed template scanning and fixed template source to `ServerStorage.Heroes` only.

Practical lesson:
- Future debugging should first verify this chain in order:
  1. Was `HeroArchetype` written on the player?
  2. Did `player:LoadCharacter()` run?
  3. Did `CharacterAdded` reach `setupCharacter(...)`?
  4. Did `Constants.HeroModels[archetype]` resolve?
  5. Does `ServerStorage.Heroes.<TemplateName>` exist as a valid `Model`?

### 2. Role was replaced, but camera did not follow into battle

Symptom:
- Server-side replacement succeeded, but the client camera remained outside the battlefield or stayed on the old role.

Root cause:
- Runtime character replacement is more fragile than Roblox's default first-spawn path.
- After `player.Character = newChar`, the client camera may not automatically retarget the new humanoid reliably.

What we changed:
- Added explicit client-side camera rebinding in `ClientMain` on `CharacterAdded`.

Practical lesson:
- If replacement visually succeeded but player perspective is wrong, do not start by suspecting movement or combat logic.
- First confirm whether `CurrentCamera.CameraSubject` is the new character's `Humanoid`.

### 3. Camera followed, but role could not be controlled normally

Symptom:
- After replacement, the camera entered battle, but the player could not move correctly or movement behavior was unstable.

Root causes discovered in this round:
- Replacement re-entry created repeated `CharacterAdded -> replace -> CharacterAdded` loops.
- Runtime replacement could leave physical settings in a bad state if the cloned model still contained anchored or collidable visual parts.
- Old-character destruction and new-character assignment timing could interfere with stable control.

What we changed:
- Added template re-entry guard using `HeroTemplateName`.
- Added `HeroSetupDone` initialization guard to reduce duplicate setup.
- Normalized cloned character physics:
  - all parts unanchored
  - `HumanoidRootPart` kept as root
  - non-root parts made non-collidable / massless for the current replacement path
- Explicitly set network ownership on the new root part.

Practical lesson:
- If camera is correct but movement control is broken, check these in order:
  1. Is replacement looping?
  2. Does the new model have `Humanoid` and `HumanoidRootPart`?
  3. Are any visual parts still anchored?
  4. Is the root part physically valid and owned by the player?

### 4. Role could move, but joints did not animate

Symptom:
- The hero could move across the map, but the body stayed stiff and did not play locomotion.

This was the longest debugging branch in this round.

Root causes discovered:
- Replacing a character at runtime is not equivalent to spawning through `StarterCharacter`.
- Even when the model, skeleton, and `Animator` existed, locomotion could still fail if the role did not have a working animation driver.
- For custom rigs, several sub-causes were observed during testing:
  - missing `Animate`
  - non-standard R6 joint naming during earlier experiments
  - model structure looked correct but was not initialized the same way as Roblox's default spawn path

What we learned clearly:
- A model being movable does not prove that the animation pipeline is valid.
- A model working under `StarterCharacter` does not prove it will behave the same after runtime replacement.
- The safest baseline is still Roblox-standard character initialization behavior.

Current code response:
- The formal code now ensures the replaced role has:
  - `Humanoid`
  - `HumanoidRootPart`
  - `Animator`
- The current replacement path also attempts to preserve locomotion startup by copying `Animate` from the source character when needed.

Important engineering conclusion from this round:
- Copying `Animate` from the temporary source character is a transitional compatibility measure, not the final best practice.
- The stable long-term direction is:
  - use a standard Roblox-compatible character skeleton baseline
  - avoid relying on ad-hoc runtime whole-character replacement as the final production pattern
  - prefer a standard base character plus hero appearance / weapon / animation package layering

Current acceptance boundary for this round:
- This round is considered successful if the specified hero can:
  - be selected
  - be replaced correctly on battle entry
  - be viewed through the correct camera
  - be controlled normally
  - play normal locomotion (`Idle`, `Walk/Run`)
- Full hero production pipeline (weapon mount, custom attack/cast animation, full asset layering, final best-practice character architecture) is intentionally left for later slices.

Fast debug checklist for future "hero not replaced / not moving / not animating" issues:

1. Replacement
- Check `HeroArchetype` on player.
- Check `Constants.HeroModels` entry.
- Check `ServerStorage.Heroes.<TemplateName>`.
- Check whether `player:LoadCharacter()` was called.
- Check whether `setupCharacter(...)` executed.

2. Camera
- Check whether the client rebound `CurrentCamera.CameraSubject` to the new humanoid.

3. Control
- Check `Humanoid`, `HumanoidRootPart`, anchoring, collisions, and root ownership.
- Check that replacement is not happening repeatedly.

4. Locomotion animation
- Check `Animator`.
- Check `Animate`.
- Check whether the model is using a Roblox-standard rig path.
- If the same model works in `StarterCharacter` but not after runtime replacement, focus on initialization path differences first, not on combat logic.

Bottom-line lessons:

- Runtime role replacement is easy to make "look successful" while still breaking camera, control, or locomotion.
- "Can move" and "can animate" are separate acceptance criteria and must be tested separately.
- For future hero work, always verify in this order:
  - replacement
  - camera
  - movement control
  - locomotion animation
  - combat/skill presentation

## 2026-03-31 Formal Hero Animation Binding Closure: Stiff Character On Battle Entry

Date:

- 2026-03-31

Problem:

- The hero template was correctly replaced when entering battle.
- The camera followed correctly, and the character could move.
- But after battle entry the character remained stiff: no `Idle`, no `Walk/Run`, visually sliding with rigid legs.

Why this happened:

1. Successful character replacement did not mean the animation system was formally connected.
- The formal runtime path already solved:
  - `HeroArchetype -> template selection`
  - `ServerStorage.Heroes -> template clone`
  - `player.Character = newChar`
  - camera follow and movement control
- But the animation layer still did not have a stable, hero-specific locomotion binding.

2. The old path still depended on the default character's `Animate` as a compatibility fallback.
- `HeroService.ensureAnimateScript(...)` copied `Animate` from the default source character when the new role did not already contain one.
- That was only a fallback, not a stable production animation pipeline for runtime hero replacement.

3. The first formal animation binding pass used incomplete lookup rules.
- The initial `HeroAnimationBindings` implementation searched only by direct names:
  - `Idle`
  - `Walk`
  - `Run`
- But the real hero template used the more standard Roblox-style organization:
  - `Animate > idle > Animation`
  - `Animate > walk > Animation`
  - `Animate > run > Animation`
- Because the binding layer did not recognize that structure, it failed to find valid locomotion animations, so the role stayed stiff after entering battle.

What fixed it:

- Added a formal client locomotion module: `StarterPlayerScripts/Client/HeroAnimationBindings.luau`
- Bound formal locomotion in `ClientMain.local.luau` on `CharacterAdded`
- Wrote hero identity onto the live replaced character in `HeroService`:
  - `HeroTemplateName`
  - `HeroArchetype`
- Updated animation lookup order to:
  1. Prefer `Constants.HeroAnimations[HeroArchetype]`
  2. If config is still placeholder-only, fall back to embedded character `Animation` objects
- Expanded embedded animation lookup to support:
  - `HeroAnimations`
  - `Animations`
  - `Animate`
- Added compatibility for standard Roblox node names:
  - `idle`
  - `walk`
  - `run`

Result:

- The formal in-battle hero now correctly plays:
  - `Idle`
  - `Walk`
  - `Run`
- This means the current formal path has now been proven through first-pass acceptance for:
  - template replacement
  - camera follow
  - movement control
  - basic locomotion animation

Engineering lesson:

1. "Can replace" and "can move" are not the same as "animation is formally connected".
2. Formal hero animation binding must not assume only one naming scheme; it must support the real directory structure used by the template.
3. Template animation organization must be part of the production contract, otherwise the same hero may look correct in Studio preview but enter battle stiff.
4. At the current stage, `HeroAnimationBindings` can serve as the formal `Idle/Walk/Run` binding layer; later it should extend to:
- `BasicAttack`
- `Cast_Q`
- `Cast_E`
- `Cast_R`
- `Death`
- `Recall`

Fast future check:

- If a future hero enters battle stiff:
  1. Confirm character replacement actually succeeded
  2. Confirm `HeroArchetype` was written onto the new live character
  3. Confirm the template contains valid `Animation` objects
  4. Confirm the animation lookup rules cover the real template structure:
     - `HeroAnimations`
     - `Animations`
     - `Animate > idle/walk/run`

Supplemental lesson:

- This issue looked like "the role was replaced but could not animate", but the real cause was that animation lookup rules did not match the template's actual naming structure.
- The first formal binding searched by direct names `Idle / Walk / Run`, while the template followed the more standard Roblox structure `Animate > idle / walk / run`.
- The result was not a broken model and not broken movement logic; the program simply failed to find playable animations using the correct names and hierarchy.
- Lesson: future hero animation integration must validate not only that animations exist, but also that program lookup rules cover the template's real naming and directory structure.
- Short memory rule: many "stiff on battle entry" bugs are not movement bugs; they are animation lookup bugs.

## 2026-04-01 Embedded Weapon Convention For Phase 5

Decision:
- Do not maintain per-hero weapon template names such as `HumMage_Weapon` or `ElfArcher_Weapon` during the current Phase 5 stage.
- Treat the weapon as part of the hero model for now.
- Use one shared convention instead:
  - embedded weapon object name: `Weapon`
  - shared attach point name: `WeaponSocket`

Why this changed:
- `Constants.HeroWeapons` was only a declaration layer and was not yet driving a real runtime weapon mounting pipeline.
- Keeping per-hero weapon template names increased naming and maintenance cost without providing real system value at the current stage.
- The actual workflow in Studio is still to place or weld the hero weapon directly onto the model hand/socket.

What changed in config:
- Replaced hero-specific weapon config entries with a shared convention block:
  - `EmbeddedWeaponName = "Weapon"`
  - `DefaultAttachPoint = "WeaponSocket"`

Current practical rule:
- Each hero model should contain its own embedded weapon if needed.
- The weapon object should be named `Weapon`.
- The hero model should expose `WeaponSocket` as the shared socket name.

Future note:
- If later development requires swappable weapons, skins, upgrades, or a real equipment pipeline, then weapon templates can be split back into a separate runtime system.
- Until that requirement is real, embedded weapons are the lower-cost and more stable production choice.

## 2026-04-01 Action Timing Integration Follow-Up

This pass closed several design gaps that were not fully covered in the first implementation of the action timing system.

What was missing:

1. Client pre-checks did not yet cover all obvious invalid-cast cases.
- The initial local gating handled cooldown and target/range in some paths, but it still allowed animations to play in cases where the server would immediately reject the action.
- The clearest example was `ElfArcher R`: with insufficient mana, the action animation still played locally even though the skill could not actually start.

2. Basic attack and ability validation were being treated too similarly.
- Basic attack needs to preserve server-side auto-target behavior.
- Abilities should not rely on server-side target substitution in the same way.
- That distinction was not explicit enough in the earlier iteration.

3. Channeling animation stop conditions were incomplete on the client.
- The server correctly updated `IsChanneling` and `ChannelingEndsAt`.
- But the client-side `Cast_R` track did not stop when the server ended the channel early.
- Result: the skill was already interrupted, but the animation visually kept playing.

4. Basic attack local gating was first too strict, then too permissive.
- The strict version blocked attacks when there was no locked target, which unintentionally removed the older "auto attack nearby valid target" behavior.
- The permissive version restored server auto-targeting, but then allowed empty swings when there were no nearby valid targets at all.

What was implemented:

1. Formal local ability-readiness now includes mana.
- `HeroSelectionBindings.isAbilityReadyLocally()` now checks:
  - ability exists
  - ability is unlocked
  - mana is sufficient
  - cooldown is finished
- Result: if a skill is clearly invalid locally, the client no longer plays the animation first.

2. Basic attack local gating now preserves server auto-targeting without allowing empty swings.
- If the locked target is valid and in range, the client allows the attack.
- If the locked target is invalid or out of range, the client now checks whether there is another nearby valid basic-attack target before allowing the request.
- If there is no nearby valid target at all, the client blocks the action and does not play the attack animation.

3. Channeling action playback now watches real server state.
- For channeling abilities, client action playback records that the server channel has actually started.
- Once the channel had been observed, if `IsChanneling` later becomes false, the client immediately stops the matching channel animation track.
- This fixed the mismatch where interrupted channeling still visually persisted.

4. Server-side windup logic stayed authoritative.
- We did not move authority to "client waits until windup finishes and then sends the request".
- The final model remains:
  - client does light validation and starts predicted visuals
  - server accepts or rejects
  - server owns authoritative windup lock
  - client aligns to server state

Design conclusions that should be preserved:

1. "No animation if the action is obviously invalid" is now a hard client rule.
- This includes:
  - no mana
  - cooldown active
  - no valid target for target-required skills
  - out of cast range
  - no nearby valid target for basic attack auto-targeting

2. Basic attack and abilities must keep different local validation policies.
- Basic attack may still rely on server auto-target selection.
- Abilities should remain strict and explicit.

3. Channeling requires an extra synchronization layer beyond normal startup/commit/recovery logic.
- Normal action timing is not enough for channeling.
- The client must also stop visuals when the server ends the channel.

4. Recall and channeling are separate interrupt systems.
- Recall should be interrupted by enemy damage.
- Channeling should only be interrupted by its own intended rules.
- Those systems must not be conflated.

## 2026-04-01 StatusService Tick Optimization Gate

`StatusService.Tick` does not need immediate optimization in the current project scale because it only performs expired-status cleanup and does not own DoT ticking.

Revisit this loop only if at least one of the following becomes true:

1. Three-lane minion waves are enabled and server frame time rises noticeably.
2. Total active status counts increase substantially.
3. Profiler data shows visible `StatusService.Tick` cost.
4. High-frequency status cleanup starts causing measurable hitching or jitter.

When that threshold is reached, prefer a lightweight optimization first:

1. Lower cleanup frequency.
2. Skip work when there are no tracked statuses.
3. Schedule cleanup closer to the nearest expiration time.

## 2026-04-01 Review Follow-Up: Status, UI Cleanup, Team Size, and Animation Diagnostics

This review pass identified a mix of real bugs, misleading naming, dead fields, and deferred optimization items. The important outcome is that several low-level systems are now more explicit and less fragile.

Confirmed and fixed:

1. Refresh-vs-stack semantics in `StatusService.ApplyStatus()` were wrong.
- The refresh path was incrementing `StackCount` even though the intended rule was "refresh duration only, do not stack".
- That branch now refreshes expiry/duration only.

2. `StatusService` carried dead periodic-tick fields that were never consumed.
- `TickInterval` and `NextTickAt` were present in status records even though actual DoT ticking already lives in `CombatService`.
- Those unused fields were removed to avoid misleading future maintenance.

3. `shouldRefreshInsteadOfStack()` had a `SourceId` matching bug.
- When `normalized.SourceId` was `nil`, the old comparison effectively became always true for same-key records.
- That incorrectly merged unrelated same-key statuses into a refresh path.
- The function now refuses refresh matching when the incoming status has no explicit `SourceId`.

4. Transient-status cleanup naming was misleading.
- `TRANSIENT_STATUS_WHITELIST` was behaving as a "remove these on cleanup/death" set, not a preserve list.
- It was renamed to `CLEAR_ON_DEATH_STATUS_TYPES` to match behavior.

5. Hero health bar cleanup was incomplete on character replacement/removal.
- `heroHealthGuiByRoot` entries were cleared on death but not reliably on `CharacterRemoving`.
- Character-removal cleanup now also removes the matching health billboard entry.

6. Team-size resolution was still split between old global constants and room mode config.
- A unified resolution path was added:
  - `Constants.ResolveRoomModeConfig(modeKey)`
  - `Constants.ResolveTeamSize(modeKey)`
- Direct reads of `Constants.Teams.TeamSize` in gameplay/UI code were replaced with the resolver so room modes do not accidentally inherit the legacy `1v1` default.

7. Missing action animation resources now warn once instead of spamming.
- `HeroAnimationBindings` now emits one-time warnings for:
  - missing action animations
  - animation load failures
- This keeps diagnostics visible without flooding output.

Reviewed and intentionally not changed:

1. `HeroService.RecordKill()` and `MatchStatsService.RecordKill()` are not duplicate kill accounting.
- They update different data layers:
  - player attributes
  - match stats aggregation

2. `StatusService.Tick` is not currently a DoT bug.
- DoT damage still happens through `CombatService.startDotEffect()`.
- The current concern is architectural split, not broken tick damage.

3. `pendingBasicAttackStateByPlayer` / `pendingCastStateByPlayer` do not currently leak just because they use `player` as the key.
- `Players.PlayerRemoving` explicitly clears both tables.

Deferred optimization reminder:

- Keep `StatusService.Tick` under observation as the match scale grows.
- Revisit only if one of the following becomes true:
  1. Three-lane minion waves increase server frame cost noticeably.
  2. Active status counts grow substantially.
  3. Profiler output shows visible `StatusService.Tick` cost.
  4. Frequent status cleanup introduces hitching or jitter.

## 2026-04-02 Friendly Target Locking And Target-Type Enforcement

We expanded the target locking model so friendly units can now be selected, but we did not relax ability legality. The key design decision is that "lockable" and "valid to cast on" are no longer the same concept.

What changed:

- Friendly units are now lockable targets on the client.
- This includes friendly heroes, friendly minions, friendly towers, and the friendly base.
- Basic attack logic still treats only enemy units as legal attack targets.
- Auto basic attack behavior remains intact when the current locked target is friendly.

Ability legality is now split by target type:

- Targeted damage abilities can only be cast on enemy targets.
- Blink-to-target offensive abilities can only be cast on enemy targets.
- Targeted ally-support abilities can only be cast on friendly heroes.
- Target-required channeling abilities currently still require enemy targets unless the ability explicitly sets `RequireTarget = false`.

This distinction matters because selection UX and gameplay legality serve different purposes:

- Selection should be permissive enough to support support gameplay and future ally-targeted skills.
- Execution must remain strict so offensive targeted abilities cannot be cast on allied heroes, minions, towers, or the allied base.

Implementation notes:

- Client target locking was widened to accept friendly combat units and structures.
- Client local action validation now enforces target-side rules by ability type.
- Server-side ability execution was tightened so targeted offensive skills still require enemy targets even if the locked target is friendly.

Current intended behavior:

- Friendly heroes can be selected and are valid targets for ally-support targeted skills.
- Friendly minions can be selected, but ally-support targeted skills do not currently target them.
- Friendly towers and base can be selected, but cannot be targeted by offensive or ally-support targeted skills.
- Locking a friendly target does not let basic attack hit allies.

## 2026-04-03 Three-Lane Minion Development, Route Debugging, And Lane Structure Registration

We started the transition from a single-lane prototype to a formal three-lane minion system. The main goal was to support top and bottom lane waves that do not walk in a straight line, but instead follow a simple right-angle lane shape with a 90-degree turn before continuing toward enemy structures.

Core implementation decision:

- We did not move lane minions to runtime pathfinding.
- We adopted the standard MOBA-style fixed route approach instead.
- Each lane now has explicit spawn points and optional waypoint parts.
- Minions use an ordered route chain for navigation and only fall back to combat targets and final objectives when appropriate.

Why this approach was chosen:

- It is predictable and easy to debug.
- It is cheaper than full per-unit pathfinding.
- It lets level design control lane shape directly.
- A 90-degree lane turn is trivial to express as one route point.

What was added:

- `Constants.Minions.Lanes` now defines `Mid`, `Top`, and `Bottom`.
- Each lane has per-team spawn point names.
- Top and bottom lanes each support explicit turn waypoint names.
- Minions now carry a `LaneKey` attribute.
- Minion navigation was split from combat target selection.
- Minions can move along route points even when no valid tower objective is currently resolved.

Expected lane marker objects in `Workspace.Spawns`:

- `BlueTopSpawn`
- `RedTopSpawn`
- `BlueBottomSpawn`
- `RedBottomSpawn`
- `BlueTopTurn`
- `RedTopTurn`
- `BlueBottomTurn`
- `RedBottomTurn`

These are logic markers, not gameplay actors:

- Simple anchored `Part` instances are sufficient.
- `Neon` material and colored debug markers are acceptable during development.
- They do not need hero or tower models.

Important debugging lesson:

- Explorer visibility alone is not enough.
- We added spawn-folder diagnostics because the server only sees the runtime contents of `Workspace.Spawns`.
- That immediately exposed a naming issue where some spawn parts had trailing spaces in the actual instance name.
- Exact-name matching matters for route registration.

What was discovered during lane-route debugging:

1. Top and bottom lanes initially failed to register because the spawn part names did not match exactly.
2. After lane registration was fixed, side-lane minions could spawn and reach the turn point.
3. They then stopped because the old logic required a resolved combat objective before entering the movement branch.
4. We corrected that by allowing route progression to continue even before a final tower objective is resolved.

Next structure issue discovered:

- Side-lane towers existed visually, but were not registered as formal logical towers.
- As a result they had no health bars, no tower attack behavior, and minions could not promote them to real lane objectives after the turn point.

Root cause:

- `TowerService` was still only initializing the original mid-lane tower name sets.
- `MinionService` had already been updated to look for lane-specific tower names, but the tower system had not yet been expanded accordingly.

What was changed:

- `Constants.Towers.RedTowerNames` and `Constants.Towers.BlueTowerNames` were expanded to include:
  - Mid lane tower names
  - Top lane tower names
  - Bottom lane tower names
- The lists still allow missing entries safely, so the current two-tower-per-lane map works without requiring a third tower today.
- Future `Tower3` entries can be added later without another structural code change.

Compatibility rule:

- Current maps with only two towers per lane remain valid.
- Future maps with a third tower per lane are already supported by name list expansion.

Side-lane tower setup rule:

- Visual tower models are not enough.
- Each lane tower still needs a logical `BasePart` under `Workspace.Towers`.
- That logical part must use the exact registered name.
- The visual model can remain a separate `_Visual` layer as before.

We also fixed a UI regression in minion debuff display:

- Minion debuffs such as `Dizzy`, `Root`, `DoT`, and `Slow` were still being applied correctly.
- However, after adding a separate `BuffLabel`, the existing minion health billboard was no longer tall enough.
- The debuff text was being clipped rather than missing logically.
- We fixed this by increasing the billboard height budget to support all status rows.

Key lessons from this work:

- Lane movement and combat target selection must be separate systems.
- Runtime route registration should always log exact object names during map bring-up.
- Exact part naming is a hard dependency for route markers and lane tower registration.
- Visual structures must not be mistaken for logical combat structures.
- Status display regressions are often layout-space problems, not gameplay-state problems.

Open follow-up:

- If side-lane minions still pause after clearing the clash at the turn, the next check should be the exact logical tower names present under `Workspace.Towers`, not path distance or waypoint geometry.

## 2026-04-04 Minion Visual Model Replacement And Template Rules

We completed the first formal pass of minion visual-model replacement and separated minion logic from minion presentation.

The previous stopgap approach attached full visual models on the server to anchored logical minion parts. That was useful for fast bring-up, but it created obvious quality problems:

- visual models could lag behind or remain at the original position
- facing looked mechanical
- animation playback was brittle
- selection and highlight had to be retrofitted around a hidden logical part
- overhead UI stayed tied to the old logical placeholder instead of the real visible head position

We replaced that with a cleaner split:

- the server keeps authoritative logical minions in `Workspace.Minions`
- the client creates and manages the visible minion models locally

Server responsibilities remain:

- lane spawning
- lane routing and turn progression
- aggro and target selection
- combat timing
- health and death
- status attributes and objective progression

Client responsibilities now include:

- cloning the visible minion template from `ReplicatedStorage/Assets/Minions`
- following the logical minion transform
- playing `Idle`, `Walk`, and `Attack`
- applying slight local presentation offsets to avoid overly synchronized motion
- mapping click selection from visible body parts back to the logical minion via `LogicMinionRef`
- placing highlight and overhead UI on the visible model rather than the hidden logical placeholder

Template naming rules were formalized:

- `BlueMeleeMinionVisual`
- `RedMeleeMinionVisual`
- `BlueRangedMinionVisual`
- `RedRangedMinionVisual`

Fallback names remain supported:

- `MeleeMinionVisual`
- `RangedMinionVisual`

The required template structure was also clarified:

- `PrimaryPart` should be `HumanoidRootPart`
- `Head` should contain `OverheadAnchor`
- `Animations` should contain `Idle`, `Walk`, and `Attack`
- `ProjectileOrigin` is optional for now and deferred until ranged-projectile presentation is revisited

Implementation lessons from this pass:

- do not use `GetDebugId()` for runtime animation variation in normal client code, because it requires plugin capability
- selection must resolve from visible minion body parts back to the logical minion root
- the highlight must adorn the visible minion model, not the invisible server logic part
- `OverheadAnchor` only becomes useful after the health billboard is explicitly re-adorneed to the client visual model
- repeated missing-animation logs should be downgraded to warn-once behavior to keep output readable

Result:

- minion visuals are now client-driven
- selection and highlight work through the visible model
- overhead minion UI can follow the real head position
- lane logic remains server-authoritative

## 2026-04-04 Minimap Coordinate Mapping, Orientation Rules, And HUD Integration

We completed the first usable minimap pass for the room-match build and clarified the mapping rules needed to make it readable for both teams.

The first minimap attempt used a generic square canvas plus automatically inferred world bounds. That was fast to prototype, but it was not stable enough for this project because the battlefield had already gone through orientation adjustments and the player expectation was lane-relative readability rather than raw world-axis fidelity. The result was compressed placement, mirrored lateral orientation, and confusion about whether red or blue should appear in the lower-left corner.

We corrected that by formalizing the minimap around real world-space X/Z coordinates instead of inventing a detached minimap-only coordinate system.

The minimap now depends on explicit anchor points:

- Blue spawn world coordinate: Vector2.new(19.307, -128.798)
- Red spawn world coordinate: Vector2.new(361.221, 213.116)
- Red top-turn world coordinate: Vector2.new(61.958, 168.787)
- Red bottom-turn world coordinate: Vector2.new(320.054, -87.362)

These anchors serve different purposes:

- red and blue spawn define the mid-lane diagonal and world square extent
- top-turn and bottom-turn disambiguate left/right orientation for lane interpretation

A key UX rule was also adopted:

- regardless of local team, the local spawn should appear in the minimap lower-left corner

This means the minimap is not shown as a pure neutral world projection. Instead, it is oriented for player readability:

- red team keeps the base projection
- blue team receives a 180-degree local minimap reorientation so their own spawn also reads from lower-left

That choice removes the need for players to mentally swap top and bottom lane labels depending on which team they joined.

Display rules were also finalized for the current phase:

- self hero uses a gold circular marker
- allied heroes use green circular markers
- visible enemy heroes use red circular markers
- towers use brown triangle markers
- bases use brown circular markers
- minions are intentionally hidden for now
- no fog-of-war mask is drawn on the minimap in this phase, but enemy hero marker visibility still follows current visibility rules

HUD integration was updated at the same time:

- minimap stays in the top-right corner
- self HP/MP bars were moved to the top-left to avoid overlap
- a target HP/MP block was added below the self bars

Implementation lessons from this pass:

- two-point square mapping is enough to place units roughly, but not enough to disambiguate mirrored lane orientation
- once player-facing lane readability matters, at least one top-side and one bottom-side orientation anchor should be explicit
- it is better to rotate the minimap for local readability than to force players to mentally invert lane interpretation every match
- minimap icon language must avoid team-color ambiguity between heroes and structures, which is why towers were moved to brown triangle markers
## 2026-04-04 Phase 5 Completion Summary Update

Phase 5 can now be treated as functionally complete for the current project scope.

Completed core items now include:

- room-based match flow
- hero selection and custom hero model integration
- authoritative combat flow for basic attacks and abilities
- validated complex ability framework including stun, root, DoT, channeling, and cone-based logic
- three-lane minion spawning, turning, objective routing, and side-lane tower integration
- client-driven minion visual replacement with template rules, selection, highlight, and overhead UI support
- player-readable minimap with world-space coordinate mapping, structure markers, team-relative orientation rules, and HUD coexistence

The following items are intentionally not part of the current Phase 5 closure:

- ping / signal system
- scoreboard expansion beyond the currently necessary battle HUD
- full minimap fog rendering layer
- minimap minion markers

The important boundary for this summary is that those omissions are now scope decisions, not incomplete core-combat blockers.

The remaining work after this point should be treated as polish, additional UX, or next-phase expansion rather than unfinished Phase 5 combat closure.

## 2026-04-04 Target HUD And Info Panel Consolidation

We completed a UI cleanup pass around target display and the top-left information panel.

The first part of this pass was the target resource block. The original target HUD repeated the target name inside both the HP bar and the MP bar, which wasted limited space and made the block feel noisier than necessary. The display rule was simplified:

- the title line now reads `Target: <name>`
- the HP bar now shows only `HP current / max`
- the MP bar now shows only `MP current / max`

This kept the important name context visible while making the bars themselves easier to scan.

The second part was the `Info` panel. The previous text block still reflected an older combat-debug style summary and duplicated information that already had dedicated HUD widgets. It was restructured so that the panel now combines:

- a compact personal summary
- the full scoreboard for both teams

The personal section was intentionally reduced to only:

- hero name
- level
- XP progress

The following fields were removed from the `Info` panel because they are either obsolete or already represented elsewhere:

- K / D / A from the personal block
- HP / MP from the personal block
- skill points
- Q / E / R level display
- recall hint

Both team score blocks are now rendered directly inside the same `Info` panel, using the existing player and AI combat stat sources so the scoreboard stays aligned with match-end reporting. The local player row is highlighted with stronger emphasis so it can be found quickly in larger rosters.

Because this panel now needs to support larger match sizes such as 5v5, the container was upgraded from a fixed `TextLabel` into a `ScrollingFrame` with an auto-sized text body. This prevents truncation as roster size or scoreboard fields grow.

The `Info` and `Fog` buttons were also realigned for cleaner HUD structure:

- they now sit on one horizontal row
- their combined width matches the self HP/MP bar width
- this keeps the left HUD column visually consistent

One fog-of-war edge case was corrected during the same pass. Hidden enemy units could briefly appear in the target HUD because the click-selection path only checked target type, not current local visibility. The lockable-target check now rejects fog-hidden enemy minions, heroes, towers, and bases on the client side, so hidden enemies no longer flash into the target panel before being cleared by the next visibility refresh.

## 2026-04-04 OrcWarrior Q Terrain Stop Rule

We tightened the server-side landing rule for dash-style movement after terrain was introduced as a real world obstacle.

The original OrcWarrior `Q` logic already respected explicit wall parts marked with `BlocksDash = true`, but that rule was not sufficient once terrain volumes became part of the battlefield. A dash could clear the custom wall check and still place the hero inside terrain, which created stuck states after the teleport finished.

The movement helper used by dash-style abilities now treats terrain as a blocking obstacle during the forward raycast. When the dash path hits terrain, the server clamps the landing point to a small safety gap in front of the hit position instead of allowing the actor to finish inside the terrain body.

The formal rule is now:

- `BlocksDash = true` still blocks dash traversal for authored walls and special blockers
- terrain also blocks dash landing even without a custom attribute
- the dash resolves to the nearest safe point before the obstacle rather than entering the obstacle volume

This keeps the original OrcWarrior `Q` behavior intact as a short forward blink/dash, while preventing terrain-assisted soft-locks and reducing the need for map-specific per-part tagging.

## 2026-04-04 Slice 8 Result Panel Upgrade And Play Again Flow

We upgraded the end-of-match panel from a single large text block into a structured result card.

The previous implementation was functional but visually flat: one monolithic text label rendered victory or defeat, winner text, and both team score sections in a single surface. That was enough for early validation, but it did not scale well to fuller rosters and it did not give the local player enough visual emphasis.

The result UI is now split into explicit layers:

- a dedicated result frame
- a title line for `Victory` / `Defeat`
- a subtitle line for the winning team
- a scrollable score body for both rosters
- a `Play Again` button for room-mode rematches

We also upgraded the team sections to use richer formatting:

- team headers are color-coded by side
- the local player row is highlighted in gold and bolded
- the score columns now use the shorter `K / D / A / Obj / Heal` format for faster scanning

This made the panel both easier to read and easier to extend.

For rematches, we added a dedicated room-system flow behind `Play Again`. The button no longer acts as a local UI reset. Instead, it calls the server to:

- leave the finished room
- reset the player back to waiting-room state
- respawn the player at the neutral spawn
- create a fresh room using the previous room mode
- restore the previous team and hero selection as the waiting-room default when possible

On the client side, a successful `Play Again` response:

- closes the result frame
- clears the match-ended lock
- re-enables HUD controls
- reopens the battle-room panel flow for the new waiting room

This keeps Slice 8 aligned with the actual room system instead of inventing a separate restart path just for the result screen.
## 2026-04-05 Restart Button Replaced Local Fake Exit With Real Server Leave

The top-center restart button is no longer a local fake-defeat shortcut. It now performs a real server-side room leave while the match keeps running.

The previous temporary version only opened a local `Defeat` panel for testing. That was useful for UI iteration, but it was semantically wrong for long-term use because the player had not actually left the room and the room state on the server did not change.

The final `Restart` flow now works like this:

- the client shows a restart confirmation prompt
- confirming calls a dedicated server remote instead of forcing a local match result
- the server removes the player from the active room through the normal room-leave path
- if the room was already playing, the player slot is converted into AI ownership through the existing leave-room logic
- the player is reset back to neutral-spawn waiting state without settling the match
- if no human players remain in the room, the existing empty-room destroy schedule continues to apply unchanged

This keeps the restart button aligned with the room system instead of inventing a second pseudo-leave path.

Because this is not a win/loss result, the result panel shown after restart is now a separate neutral state:

- title: `Unfinished`
- no winner subtitle
- yellow-highlighted result frame instead of the normal victory green or defeat red
- no `Play Again` button on this path

An important implementation detail is that the panel data is snapshotted before the server leave is invoked. Otherwise the local player stats and room ownership data could already be reset by the time the result card is rendered, which would make the unfinished scoreboard inaccurate.
## 2026-04-05 Lobby-To-Battle Teleport Split And Battle Instance Bootstrap
The room system now follows the original place-split architecture instead of sharing one global battle Workspace across many logical rooms.
- mobalox is the lobby/start place (138711255543061).
- Battle is the combat-instance place (83056801455272).
- Waiting rooms remain a lobby concern.
- Starting a room now reserves a Battle server and teleports all human room members with room/slot handoff data.
- The lobby room is destroyed after successful teleport dispatch so lobby state no longer pretends to own an active battlefield.
- Battle-side RoomService rebuilds a local playing room from teleport data and reapplies hero/team/level state to arriving players.
- PlayAgain and RestartBattle now return the player from Battle back to Lobby instead of rebuilding inside the same battle server.
- Battle-only services are no longer started in the lobby place.
This is the first real decoupling step between logical room orchestration and physical battle instances.

## 2026-04-05 To 2026-04-06 Battle Place Split Debugging, Join Semantics, And Cross-Server Room Directory

This block records the full process used to get the lobby/battle split into a working state, including the mistakes, the operational constraints in Studio/Roblox publishing, and the final service semantics that now exist in code.

### 1. The actual root problem

The original room system could create many logical rooms, but all of them still pointed at one shared battle Workspace in the same server.

That meant:

- new room ids were real and different
- the actual battlefield was still shared
- AI level, minions, towers, and bases were all global
- leaving one room and creating another could still land the player back on the same progressed battlefield

This was not a small room-mapping bug. It was the missing `Lobby place -> Battle place` split that had already been described in the March room-system roadmap.

### 2. The place split that was finally wired

The final place structure is now:

- `mobalox`
  - role: lobby / default entry place
  - place id: `138711255543061`
- `battle_place`
  - role: battle instance place
  - place id: `120123526610139`

Important clarification:

- `mobalox` remains the top-level experience
- `battle_place` is a place under that same experience
- old standalone `Battle`/backup places should not be used as runtime targets

### 3. The practical Studio/Creator workflow that actually worked

The working sequence was:

1. Keep the original `mobalox` battlefield as the local/source project.
2. Create a new empty place under the same experience.
3. Rename that new place to `battle_place`.
4. Verify the new place from Creator Dashboard using the breadcrumb:
   - `Creations / mobalox / Places / battle_place / Basic Settings`
5. Record the real place id from the URL:
   - `https://create.roblox.com/dashboard/creations/experiences/9899784096/places/120123526610139/configure`
6. Open `battle_place` in Studio.
7. Publish the full current project into `battle_place`, not just the map shell.

This last point was critical.

An empty place with only map geometry is not a valid battle runtime place. A usable battle place must contain:

- Workspace battle map and terrain
- ReplicatedStorage shared constants/remotes/assets
- ServerScriptService battle services
- StarterPlayer client scripts
- StarterGui / HUD / UI support

The failure mode before this full publish was:

- teleport succeeded
- the player landed in `battle_place`
- no minions spawned
- no battle bootstrap logs appeared

That was caused by publishing a place with map content but without the full gameplay/service runtime.

### 4. Teleport/handoff implementation that now exists

The transport path now works like this:

1. Lobby owner creates a waiting room in `mobalox`.
2. Human owner picks team and hero.
3. `StartRoom` validates the owner slot.
4. Empty slots are converted into AI slots before battle launch.
5. Lobby reserves a `battle_place` server.
6. All human room members are teleported with room/slot handoff data.
7. Lobby destroys the waiting-room copy after successful dispatch.
8. `battle_place` rebuilds a local `playing` room from teleport data.
9. `battle_place` reapplies team/hero/level/skill state to arriving players.
10. Battle-only services start on the battle place and the match proceeds there.

This is the point where the room system stopped pretending that one server could host many isolated battlefields inside one shared Workspace.

### 5. Major bugs found while bringing the split online

#### 5.1 Wrong battle place id

An older battle place id was still used during early testing. That produced:

- `CrossExperience` / `Cannot find executable`
- `HTTP 400 (Bad Request)`

The fix was not another code rewrite; it was correcting the actual runtime target to:

- `BattlePlaceId = 120123526610139`

#### 5.2 Battle place had no current code

The newly created battle place did not automatically inherit the latest scripts/resources.

Symptoms:

- teleport worked
- no minions
- no battle bootstrap logs

Fix:

- publish the full current project into `battle_place`

#### 5.3 Bootstrap nil call on battle entry

`updateGlobalRoomMatchActive()` called `getConnectedHumanMemberCount(...)` before that helper had been made safely available to earlier code.

Fix:

- forward-declare `getConnectedHumanMemberCount`
- assign the helper later instead of relying on a too-late local function definition

#### 5.4 Remote join path crashed on second entry

When joining an already running remote battle, the join teleport payload used `RoomBattleJoinV1`, which does not carry the full `teleportData.Room` table.

The old battle init path still attempted to read:

- `teleportData.Room.RoomId`

Fix:

- split bootstrap semantics:
  - `RoomBattleV1` bootstraps a new local battle room
  - `RoomBattleJoinV1` joins an existing battle room
- safely resolve room ids from either:
  - `teleportData.Room.RoomId`
  - or `teleportData.RoomId`

#### 5.5 Teleport path forgot to fill AI before dispatch

The in-server battle start path converted empty slots to AI before starting the match.

The lobby-to-battle teleport path originally did not.

Symptoms:

- battle UI showed `AI --`
- players who joined as spectator could not correctly claim a live AI slot

Fix:

- `teleportRoomToBattle(...)` now fills all empty slots with AI before building teleport payload

#### 5.6 Re-opening the battle panel from inside battle

If a spectator joined a running battle, closed the panel, and later stepped on `StartPoint` again, the panel could fall back to lobby-like create/join UI.

That was wrong for battle-place semantics.

Fix:

- on `battle_place`, `GetBattleState` now returns the active local `playing` room as spectator fallback when appropriate
- this restores the AI-claim panel instead of dropping the player into lobby-style room creation UI

### 6. Global battle room directory

The original local room list could only see waiting rooms in the current lobby server.

That was insufficient once matches moved into separate battle instances.

The current implementation now adds a cross-server battle directory using `MemoryStoreService`.

Current behavior:

- Lobby lists local waiting rooms.
- Lobby also reads remote active battle summaries.
- Battle servers heartbeat their room summary into the directory.
- Room entries carry battle join information, including reserved-server access code.
- Lobby can use that summary to join an already running remote battle.

This directory is not an optional polish layer. It is the minimum needed to make split battle instances visible from lobby.

### 7. Current remote-join semantics

Current intended semantics are:

1. A player in lobby can see active `playing` battle entries.
2. Selecting one and clicking `Join Selected Room` teleports the player into that battle server.
3. On arrival, the player is treated as spectator if they do not yet own a player slot.
4. The battle UI then lets them select an available AI slot and click `Join Battle`.

Important note:

- this semantic applies to the in-game lobby room system
- it is distinct from Roblox external friend-join behavior

External friend-join directly into a running reserved battle server is still considered a separate, riskier platform-facing problem and is not yet treated as the primary supported flow.

### 8. Empty-room destroy and directory lifetime

The directory and destroy logic were aligned so that the room system is not maintained by two unrelated timing knobs.

The intended rule is:

- `Constants.Rooms.EmptyRoomDestroyDelay` is the single duration to maintain
- room destroy schedule and directory lifetime both derive from that one value

This avoids the earlier problem where:

- battle room destroy might be set to one timeout
- global directory TTL might remain much longer
- lobby would show stale active battle rows that were no longer meaningfully rejoinable

### 9. Logging added during bring-up

To support real published-environment debugging, the room system now has two server log families:

- `[RoomTeleport]`
  - cross-place dispatch
  - reserve server
  - teleport start/failure
  - battle bootstrap
- `[RoomFlow]`
  - create/join/leave/claim
  - room destroy
  - empty-room scheduling
  - directory fetch/set/remove
  - battle-state fallback

These logs were necessary because many failures only reproduced in published environments, not in Studio fallback.

### 10. Important operational rule going forward

After the split, place publishing must be treated explicitly.

If a change touches:

- lobby UI
- room creation/join/list behavior
- teleport dispatch from lobby

publish:

- `mobalox`

If a change touches:

- battle bootstrap
- room runtime on battle place
- minions/towers/bases/AI runtime
- spectator/claim AI behavior

publish:

- `battle_place`

If a change touches both transport and battle runtime semantics, publish both places.

This is now a permanent part of the workflow.

## 2026-04-06 Spectator Fallback Consistency, Remote Join Safety, And Log Noise Reduction

Three follow-up corrections were applied to the split `mobalox` / `battle_place` room system after the first round of published-environment validation.

### 1. Spectator fallback is now real membership, not UI-only state

Previously, when a player in `battle_place` was not found in the room mapping table but there was still a local `playing` room, `RequestGetBattleState` would return that room as a spectator fallback for UI recovery. That fixed the panel UX, but it did not formally register the player as a spectator server-side.

This created a state-consistency gap:

- connected human counts could be wrong
- empty-room destroy could trigger too early
- active battle directory visibility could disappear too early
- `LeaveRoom` could return `not_in_room`

The fix was to make fallback registration explicit. Battle-side fallback now writes the player into `playerRoomByUserId`, adds them to `room.Spectators`, cancels empty-room destroy, refreshes global room match state, and broadcasts a room update.

### 2. Remote join no longer destroys the player's current room state before teleport dispatch

Previously, lobby-side remote join into a running `playing` battle removed the player from their current room before `TeleportAsync` was attempted. If teleport dispatch failed, the player would already have been stripped out of their previous room with no rollback.

This was changed so that remote active-battle join keeps the player's current room state intact until teleport dispatch succeeds. Actual cleanup is then naturally handled by the normal leave path when the player leaves the server.

This removes the worst failure mode where a remote-join error silently dropped the player into a no-room state.

### 3. Directory fetch logging was reduced to signal-bearing transitions

The cross-server active battle directory fetch path was previously logging every polling cycle. That made real error traces much harder to read.

The logging was reduced so that directory fetch count is only logged when the observed count changes. This keeps enough visibility for room-list debugging while preventing the previous log spam.

### Operational consequence

These fixes improve correctness but do not change the larger product semantics that were already chosen:

- lobby can list active remote battles
- active battle rows are still driven by connected-human presence
- battle-side spectator recovery remains supported through `StartPoint`

### Validation focus after this patch

The next validation should confirm three things in published environments:

1. Closing the battle panel and stepping on `StartPoint` again restores the battle AI-claim panel and the player can also leave cleanly.
2. A failed remote join attempt does not destroy the player's previous room membership.
3. Server logs remain readable and no longer print directory fetch count every refresh tick.

## 2026-04-06 Second Minimap Calibration After Studio Coordinate Rotation

We had to recalibrate the minimap a second time after the physical red/blue battlefield orientation in Studio was rotated. This is worth recording because the failure mode was subtle: the old minimap system was not "randomly wrong"; it was still internally consistent with the first anchor set, but the underlying world-space relationship had changed.

### 1. First-pass minimap mapping

The first stable minimap mapping used these world anchors:

- `CornerA = (19.307, -128.798)`
- `CornerB = (361.221, 213.116)`
- `OrientationTop = (61.958, 168.787)`
- `OrientationBottom = (320.054, -87.362)`

At that stage, the working rule was:

- project the real battlefield `X/Z` into a diagonal square
- keep red-side mapping as the base truth
- rotate the blue local minimap view so each side still reads its own spawn from the lower-left

That mapping was valid for the original Studio battlefield orientation.

### 2. What changed in the second pass

Later, the red/blue battlefield coordinates in Studio were rotated. After that change, the old minimap anchor basis was no longer aligned with the world.

The new authoritative anchor set became:

- `RedSpawn = (19.346, -128.836)`
- `BlueSpawn = (361.838, 212.5)`
- `RedTopTurn = (62.521, 174.373)`
- `RedBottomTurn = (62.521, 174.373)`

Notes:

- `Y` was intentionally ignored; minimap mapping continues to use world `X/Z`
- the supplied second-pass `RedBottomTurn` matched `RedTopTurn` numerically, so it was not a strong independent side-reference

### 3. Why replacing the coordinates alone was not enough

After the world anchors changed, simply swapping in the new `CornerA / CornerB / OrientationTop / OrientationBottom` values was not sufficient.

Observed failure sequence:

1. Red side could be made correct while blue still mirrored incorrectly.
2. Then both sides could be made left/right correct, but spawn points moved to the upper-left instead of the lower-left.
3. The final correct state required both:
   - new world anchors
   - a display-layer orientation correction

This was the key lesson:

- when the battlefield is rotated in Studio, the minimap problem is not only an anchor problem
- it can also become a "anchor basis + display rotation" problem

### 4. Final second-pass fix that worked

The final working combination was:

1. Replace the minimap world anchors with the new rotated battlefield coordinates.
2. Keep the blue-side local-team correction so blue still reads its own spawn from the lower-left.
3. Apply an additional display-layer counter-clockwise 90 degree rotation after the world projection and after local-team orientation.

In code terms, the minimap now reaches the final marker position in this order:

1. world `X/Z` -> diagonal-square projection
2. blue-side local orientation correction
3. final display-layer `90 degree CCW` rotation

This was the combination that restored:

- red spawn in the lower-left
- blue spawn in the lower-left
- correct left/right reading on both sides

### 5. Practical rule for future minimap fixes

If the battlefield layout is changed again later, the adjustment order should be:

1. Re-record the real world anchors first.
2. Verify whether red-side base projection is still internally consistent.
3. Verify whether blue-side local orientation still preserves "own spawn at lower-left".
4. If spawn corners are correct but the whole map still appears rotated or mirrored, fix the display layer before rewriting the projection math.

The practical heuristic is:

- if only points drift, re-anchor
- if sides mirror, inspect local-team orientation
- if both sides are internally consistent but the whole map appears quarter-turned, apply a display-layer rotation correction

This gives us two concrete historical reference states now:

1. original battlefield orientation -> anchor replacement was enough
2. rotated battlefield orientation -> anchor replacement plus display-layer rotation was required

That should make future minimap recalibration much faster and far less guess-driven.

## 2026-04-06 Global Combat Announcements, Studio-Only Test Hero, And Base-Destroy Result Closure

Three practical systems were closed in the same pass.

### 1. Global kill / tower-destroy announcement channel

We added a server-authored global announcement path for two events:

- hero kill announcements
- defense-tower destroy announcements

The key rule is that the announcement owner is always the last-hit owner. We do not reinterpret that client-side.

That means all of the following are now valid and intentional:
- heroes can kill heroes
- minions can kill heroes
- towers can kill heroes
- heroes can destroy towers
- minions can destroy towers

The implementation was intentionally kept server-authoritative. Damage provenance already existed in the combat pipeline, so the correct way to do this was not to infer kills from UI state but to reuse final server-side damage ownership and then format one shared English message.

The data path is now:
- combat resolution identifies final damage source
- hero death or tower destroy path resolves the final owner
- `MatchAnnouncementService` formats the message
- server broadcasts through `MatchEvent`
- client shows a centered yellow fade-in/fade-out announcement

This was validated for hero, minion, and tower last-hit ownership.

### 2. Studio-only fast-test hero

The previous attempt to add explicit debug win buttons was removed. That path was too artificial and risked testing the wrong semantics.

The replacement is better: a Studio-only test hero whose purpose is to end a match quickly while still using the real combat and base-destroy path.

The final test-hero rules are:
- Studio only
- not visible in production selection lists
- server rejects it outside Studio
- very high health, damage, and basic-attack range

This preserves realistic match flow while making base-destroy, result, and room-cleanup verification much faster.

### 3. Base destroy now closes the room correctly and still shows the result UI

We also fixed the gap between base destruction and room/result closure.

There were two separate issues:

1. server-side finished-room cleanup had to be enforced so that a destroyed match could not remain joinable
2. client-side result display could be blocked if `room_updated(finished)` arrived before `match_end`

The final correction was:
- mark the active room finished when a base dies
- make finished rooms non-joinable and remove them from active listings
- immediately clean up finished empty rooms
- on the client, prevent `finished` room-state updates from suppressing the real `match_end` result popup
- clear battle room state when the match result arrives so the result panel is not overwritten by a stale finished-room panel

After this pass, base destruction correctly leads to:
- proper result popup
- no `Battle Rooms (finished)` overlay stealing focus
- room no longer being reused as if it were still active

## 2026-04-06 Ability Commit Ordering Fix For Dash / Stun / Ultimate

We identified and fixed a class of combat bugs caused by executing gameplay side effects before `commitAbilityManaAndCooldown(...)` succeeded in `CombatService`.

Problem pattern:
- A handler would apply a real gameplay effect first, such as moving the caster, firing the effect, or activating an ultimate state.
- Only after that side effect had already happened would it call `commitAbilityManaAndCooldown(...)`.
- If mana or cooldown commit failed, the ability would still partially execute, producing invalid world state.

The concrete bug that exposed this was `handleDashAbility(...)`:
- The code teleported the caster with `rootPart.CFrame = ...` first.
- Mana / cooldown commit happened after the teleport.
- Result: a low-mana cast could still move the player even though the ability should fail.

Fix applied:
- `handleDashAbility(...)`
  - Now commits mana/cooldown first.
  - Only teleports after commit succeeds.
- `handleAoeStunAbility(...)`
  - Now commits first.
  - Visual FX, damage, and stun application happen only after commit succeeds.
- `handleSelfBuffUltimate(...)`
  - Now performs legality checks first, then commits mana/cooldown, then activates the ultimate.

A review pass was also done on the other main ability handlers in `CombatService` to verify that they already followed the correct order.

Rule captured from this fix:
1. Validate target / state preconditions.
2. Commit mana and cooldown.
3. Apply gameplay side effects.
4. Broadcast visuals after the commit if they represent a successfully cast ability.

This rule now serves as the implementation standard for future dash, blink, stun, heal, buff, and ultimate handlers.

## 2026-04-07 HumMage VFX Hookup, Studio Asset Pathing, And Timing Rules

We started the real Slice 5 VFX pass by wiring `HumMage` into a resource-driven VFX path instead of relying only on code-generated temporary parts.

### 1. Final asset path used for HumMage VFX

The working Studio path is now:

- `ReplicatedStorage/Assets/VFX/HumMage/HumMageBasicAttack`
- `ReplicatedStorage/Assets/VFX/HumMage/QSkillFx`
- `ReplicatedStorage/Assets/VFX/HumMage/QSkillHit`
- `ReplicatedStorage/Assets/VFX/HumMage/ESkillFx`
- `ReplicatedStorage/Assets/VFX/HumMage/RSkillIndicator`
- `ReplicatedStorage/Assets/VFX/HumMage/RSkillImpact`

This matters because the client VFX loader now treats this as the authoritative resource layout for HumMage. The system clones from `ReplicatedStorage` at runtime and still falls back to built-in temporary visuals if a template is missing.

### 2. What was actually hooked up

The following HumMage visuals were wired into the gameplay path:

- basic attack projectile -> `HumMageBasicAttack`
- Q flight -> `QSkillFx`
- Q hit -> `QSkillHit`
- E flight -> `ESkillFx`
- R indicator -> `RSkillIndicator`
- R impact -> `RSkillImpact`

This means Slice 5 is no longer only a design placeholder; HumMage is now the first real resource-backed VFX implementation.

### 3. Important timing lesson from Q hit FX

A real bug appeared during hookup:

- the Q hit effect could appear at cast time instead of impact time
- visually this looked wrong because the projectile was still in flight while the target already showed a hit burst

The fix was not a Studio asset change. It was a timing correction in the server/client event path:

- the server still resolves the hit immediately for gameplay
- but the hit visual is delayed to match projectile travel time

This established an important Slice 5 rule:

- impact FX timing must follow the visual projectile arrival, not only the instant gameplay resolution tick

### 4. Important range lesson from R indicator and R impact

Another practical lesson came from R tuning:

- R is a two-stage effect
- the indicator and the impact are not just decorative; they must help the player read the true area of effect

For HumMage R, the real gameplay radius is `16`, which means the visual diameter that represents range should be `32`.

The key lesson is:

- do not guess VFX scale by eye only
- first confirm the real gameplay radius in `Constants`
- then make the range-related visual layer match that numeric truth

A central burst orb may be smaller for readability, but the ground ring / range layer should be aligned with the real AOE diameter.

### 5. Studio workflow that proved stable

The stable workflow for this VFX pass was:

1. Build the template object in `ReplicatedStorage/Assets/VFX/HumMage`.
2. Keep runtime logic cloning from `ReplicatedStorage`; do not author final runtime effects directly in `Workspace`.
3. Test one skill at a time.
4. Validate three things each time:
   - template is found
   - timing is correct
   - effect auto-cleans after playback

This is now the recommended pattern for the rest of Slice 5.

## 2026-04-07 DeadMage VFX Hookup, Studio Asset Debugging, And Persistent Effect Finalization

Today completed the first resource-driven VFX hookup pass for `DeadMage`, and pushed this workflow from "code-default temporary visuals" into the more formal "Studio resource template + code hookup" stage.

### 1. Final Studio asset path used for DeadMage

The formal runtime resource layout is:

- `ReplicatedStorage/Assets/VFX/DeadMage/DeadMageBasicAttack`
- `ReplicatedStorage/Assets/VFX/DeadMage/QSkillFx`
- `ReplicatedStorage/Assets/VFX/DeadMage/ESkillFx`
- `ReplicatedStorage/Assets/VFX/DeadMage/RSkillFx`

This follows the same structure already proven by HumMage:

- resources live under `ReplicatedStorage/Assets/VFX/...`
- the client clones them into the scene at runtime
- if a template is missing, the system may still fall back to default temporary visuals

### 2. First real issue exposed: not missing code hookup, but missing runtime assets

During the first failed DeadMage hookup pass, the client did not throw script errors, but all skills fell back to default visuals. After adding `[VFX]` debug logs, the real cause became explicit:

- the client could resolve `ReplicatedStorage/Assets/VFX`
- but at runtime it only saw `HumMage`
- and did not see `DeadMage`

The log made it explicit:

- `Missing template archetype=DeadMage template=... reason=missing_archetype_folder available=HumMage`

That means the problem was not in skill code, but in Studio assets not actually existing in the currently running place. This is an important rule:

- if runtime logs only show `HumMage`, then `DeadMage` assets were not really present in the test place
- this usually means the assets were created in another place, were not saved, or the currently running place is not the one that was just edited

This pass cleanly separated "code hookup failure" from "Studio assets never reached runtime".

### 3. DeadMage skill visuals actually connected in this pass

Current visual hookup:

- basic attack: `DeadMageBasicAttack`
  - purple orb projectile template
- Q: `QSkillFx`
  - purple flight effect
  - continues as an attached persistent effect after hit
- E: `ESkillFx`
  - deep-purple ground circle under the target
- R: `RSkillFx`
  - channel / drain style effect

This was not just naming alignment. These assets were actually connected into the gameplay path.

### 4. Final semantic rule for DeadMage Q

This pass established two final rules for Q:

1. Q visual behavior is not "disappear immediately on hit"; it should attach to the target and remain for the full debuff duration.
2. If the target dies, the attached effect must be destroyed immediately instead of lingering until the debuff timer would have ended.

Implemented behavior:

- flight stage uses `QSkillFx`
- after hit, the effect attaches above the target
- duration follows the real Q debuff duration
- if the target dies or disappears, the effect is removed immediately

Attachment height was also corrected:

- humanoid targets prefer `Head` / `HumanoidRootPart` as the vertical anchor
- `EnemyHero`-style `BasePart` targets are also lifted explicitly so the effect does not sit too low on the body

### 5. Final semantic rule for DeadMage E

E is not a one-shot impact circle. It is a persistent root-state visual.

Final rule set:

- show a deep-purple circle centered under the target's feet
- circle lifetime matches the root debuff duration
- remove it when root ends
- remove it immediately if the target dies
- if the target moves or is displaced, the circle must keep following the foot-center instead of staying at the old position

This pass also added an entrance motion layer:

- the circle rises from roughly `-5` below ground
- then settles onto the ground plane
- producing a "coming up from underground" effect

A Studio-side lesson also came out of this:

- `ESkillFx` should not rely on runtime code to correct its orientation
- the stable approach is to build it in Studio already aligned flat to the ground
- runtime code should only follow position, not compensate orientation

### 6. Final semantic rule for DeadMage R

DeadMage R is a channel / drain visual. The key issue here was not a missing template, but visual duplication:

- code already created a default `Beam`
- custom `RSkillFx` was also attached
- runtime then showed both a default beam and a custom channel effect at the same time

Final rule:

- if `DeadMage/RSkillFx` exists, do not create the default `Beam`
- keep only the custom channel effect

That keeps DeadMage R visually clean and unambiguous.

### 7. Why the `[VFX]` logs mattered

One of the most reusable lessons from this pass is that VFX hookup debugging should not rely on visual guessing alone.

The `[VFX]` logs were necessary because they let us distinguish four separate failure classes:

1. whether the server sent the VFX event
2. whether the client received the VFX event
3. whether the client found the template
4. whether runtime silently fell back to the default effect

That avoids the common false diagnosis of "code hookup failed" when the real problem is that Studio assets never reached the live runtime place.

### 8. What this advanced in Slice 5

HumMage already proved the first resource-backed VFX path, including Q timing and R range alignment.

DeadMage pushed Slice 5 further by validating:

- resource-driven basic attack projectiles
- post-hit attached debuff visuals
- persistent root visuals that follow target foot position
- custom channel templates replacing default `Beam`
- log-based debugging for Studio asset vs runtime mismatches

This means Slice 5 is no longer only about "making effects appear". It now has a more complete implementation workflow:

- build the template in Studio
- wire it through `Constants` and runtime code
- use `[VFX]` logs to confirm runtime resolution
- then tune timing, attachment points, cleanup, and follow behavior

## 2026-04-09 Spawn camera reset investigation baseline

We investigated a spawn-camera issue after hero spawn facing was corrected on the server side.

Current observed behavior:

- Default Roblox `Custom` camera is still wrong after spawn.
- Our temporary camera takeover is correct while it is active.
- When takeover ends, control returns to the default camera module and the camera becomes wrong again.
- This confirms the immediate problem is not hero facing. The hero/root facing can be correct while the default camera yaw state is still wrong.

Current status kept in code on purpose:

- Keep the temporary reference implementation in `StarterPlayerScripts/Client/ClientMain.local.luau`.
- The current experiment waits `1` second after `CharacterAdded`.
- Then it takes over the camera for `2` seconds using `RunService:BindToRenderStep(...)`.
- During those `2` seconds, the camera direction is correct.
- After takeover ends, the camera falls back to the default Roblox camera and becomes wrong again.

Reference baseline that produced the correct temporary camera direction:

```luau
cameraAlignToken += 1
local alignToken = cameraAlignToken
task.delay(1, function()
    if localPlayer.Character ~= character then
        return
    end

    local stepName = "SpawnCameraAlign_" .. tostring(localPlayer.UserId)
    local alignUntil = os.clock() + 2
    pcall(function()
        RunService:UnbindFromRenderStep(stepName)
    end)
    RunService:BindToRenderStep(stepName, Enum.RenderPriority.Camera.Value + 1, function()
        if alignToken ~= cameraAlignToken or os.clock() >= alignUntil then
            RunService:UnbindFromRenderStep(stepName)
            return
        end
        if localPlayer.Character ~= character then
            RunService:UnbindFromRenderStep(stepName)
            return
        end

        local activeCamera = Workspace.CurrentCamera
        local rootPart = character:FindFirstChild("HumanoidRootPart")
        if not activeCamera or not rootPart then
            RunService:UnbindFromRenderStep(stepName)
            return
        end

        local forward = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
        if forward.Magnitude <= 0.01 then
            forward = Vector3.new(0, 0, -1)
        else
            forward = forward.Unit
        end

        local focusPosition = rootPart.Position + Vector3.new(0, 3, 0)
        local cameraPosition = focusPosition - forward * 14 + Vector3.new(0, 5, 0)
        activeCamera.CFrame = CFrame.lookAt(cameraPosition, focusPosition)
        activeCamera.Focus = CFrame.new(focusPosition)
    end)
end)
```

Why this matters:

- It is now proven that "camera direction calculation" is not the blocker.
- The blocker is the handoff back to Roblox default camera behavior.

TODO:

- Revisit spawn camera behavior after higher-priority gameplay work.
- Decide whether to:
  - keep default `Custom` camera and override its spawn handoff behavior, or
  - replace spawn initialization with a more explicit battle-direction camera policy, or
  - customize Roblox `PlayerModule/CameraModule` if the default handoff cannot be corrected cleanly.
- Do not remove the current temporary baseline until the replacement behavior is validated against both Red and Blue spawns.

## 2026-04-12 Minion template system and super minion rollout

This work started from a simple visual issue: regular minions looked too large. Instead of treating that as a one-off asset tweak, the implementation was upgraded into a template-driven minion system so the upcoming super minion behavior would have a clean foundation.

### 1. Why this was not solved only at the model level

Shrinking the model asset alone would have fixed the immediate visual problem, but it would not scale once super minions were introduced.

The next gameplay requirement was already clear:

- when all target towers on one lane are destroyed,
- minions spawned on that lane should become stronger,
- and their size should also change.

If size stayed as a manual model-only adjustment, the project would immediately run into two maintenance problems:

1. Regular minions and super minions would drift into separate hand-maintained asset variants.
2. Size, health, and attack would be configured in different places instead of one tuning surface.

Because of that, the system was intentionally converted into a template-driven setup.

### 2. Current template design

`ReplicatedStorage/Shared/Constants.luau` now defines minion templates under `Constants.Minions`:

- `Templates.Normal`
- `Templates.Super`

Each template owns the following multipliers:

- `SizeMultiplier`
- `VisualScaleMultiplier`
- `MaxHealthMultiplier`
- `AttackDamageMultiplier`

Current baseline values:

- `Normal`
  - `SizeMultiplier = 0.7`
  - `VisualScaleMultiplier = 0.7`
  - `MaxHealthMultiplier = 1.0`
  - `AttackDamageMultiplier = 1.0`
- `Super`
  - `SizeMultiplier = 1.0`
  - `VisualScaleMultiplier = 1.0`
  - `MaxHealthMultiplier = 1.2`
  - `AttackDamageMultiplier = 1.2`

The intended behavior is now explicit:

- regular minions are smaller than the old baseline,
- regular minion combat stats remain unchanged,
- super minions return to the previous baseline body size,
- super minion health and attack scale to `1.2x` of the current base values.

### 3. Server-side implementation

The server-side logic is centered in `ServerScriptService/Game/MinionService.luau`.

Three pieces were added:

1. Template lookup helpers so a minion can resolve its live multipliers from `MinionTemplateName`.
2. Stat calculation hooks so max health and attack damage both apply the template multipliers.
3. Spawn-time template selection so the minion is classified as `Normal` or `Super` the moment it is created.

Spawned minions now carry these attributes:

- `MinionTemplateName`
- `SizeMultiplier`
- `VisualScaleMultiplier`
- `MaxHealth`
- `Health`

That keeps the authority on the server:

- the server decides whether a minion is regular or super,
- the client does not need to infer or duplicate that decision.

### 4. Three-lane super minion rule

The rule is lane-specific, not map-wide.

Formal behavior:

1. Each lane owns its own target tower list.
2. At spawn time, the server checks whether any target tower on that lane is still alive.
3. If all target towers for that lane are destroyed, future minions on that lane use the `Super` template.
4. If any target tower on that lane is still alive, that lane continues to spawn `Normal` minions.

This gives the intended result:

- Top, Mid, and Bottom can enter the super minion state independently.
- One broken lane does not affect the other two.
- Super minions naturally align with the state where that lane has transitioned into base pressure.

### 5. Client visual handling

Client-side visual scaling is implemented in `StarterPlayerScripts/Client/MinionVisualBindings.luau`.

The client does one thing:

- after cloning the minion visual model, it reads `VisualScaleMultiplier`,
- then applies `ScaleTo(...)` to the visual model.

This keeps responsibilities clean:

- the client does not decide who is a super minion,
- the client only renders what the server has already declared.

That also makes future extension safer. If more minion tiers are added later, the client should not need new classification logic.

### 6. Tuning workflow going forward

After this template pass, tuning entry points are much cleaner:

1. To change regular minion size:
   update `Templates.Normal.SizeMultiplier` and `Templates.Normal.VisualScaleMultiplier`.
2. To change super minion strength:
   update `Templates.Super.MaxHealthMultiplier` and `Templates.Super.AttackDamageMultiplier`.
3. To change melee/ranged class baselines:
   update `Constants.Minions.Classes`.

That means future balance passes should not require scattered edits across multiple gameplay and visual scripts.

### 7. Outcome

What looked like a minor minion size cleanup turned into a useful systems baseline:

- regular and super minions now share one template framework,
- super minion spawning is lane-specific,
- gameplay state is still server-authoritative,
- the client remains presentation-only.

This is now a reasonable base version for further lane-system expansion.

## 2026-04-19 Waiting room Select Hero flow and tutorial guide expansion

### 1. Waiting room flow was restructured around team-first hero selection

The waiting room no longer treats team and hero as one combined pick.

The room flow was refactored to support:

1. pick a team first,
2. then pick a hero under that team context,
3. then start the room only after joined players have locked a hero.

This change was not only cosmetic. It was required so hero availability could be computed against the current team and room rule set instead of against a single flat picker state.

### 2. Hero uniqueness rules were formalized as room-level state

The waiting room now supports three rule modes:

- `none`
- `team_unique`
- `global_unique`

Two owner-only buttons expose the rule in the UI:

- `Hero Unique`
- `Team Unique`

They behave as mutually exclusive toggles rather than independent booleans.

Important rule behavior finalized in this pass:

- only the owner may change the rule,
- the server rejects non-owner mutation attempts,
- the rule locks as soon as any player has selected a hero,
- the rule unlocks again if the room no longer contains any selected player hero,
- uniqueness checks only consider player selections during the waiting phase, not AI slots.

### 3. Team switching now releases the old hero cleanly

The team-first flow introduced a critical state transition:

- if a player had already selected a hero on Red,
- then switches to Blue,
- the Red hero must be released immediately,
- the player must reselect a hero under the Blue constraints.

That release-and-repick behavior is now part of the room flow instead of being left as an implicit UI side effect.

### 4. Start requirements were tightened to match the new model

Once the room allowed a player to join a team before choosing a hero, the previous start behavior became invalid.

This pass updated start validation so the room cannot start while a joined player is still in the intermediate state:

- team selected,
- hero not selected.

That check now applies to both manual room start and auto-start countdown paths.

### 5. The waiting room UI was reorganized around the new logic

The waiting room header now changes from `Battle Rooms` to `Select Hero` only inside the waiting-room state.

The layout was reworked so the page reads in the same order as the intended player flow:

1. rule definition,
2. team selection,
3. team roster context,
4. hero selection,
5. start action.

Key layout changes made in this pass:

- `Select Hero` title repositioning,
- owner-only rule toggles narrowed and aligned beside the title,
- team buttons moved upward,
- team roster columns pulled closer to the team buttons,
- hero list moved into the lower selection band,
- the full battle room popup was shifted slightly downward for overall balance.

### 6. The hero picker grid was expanded and made scroll-safe

The hero list was changed from a smaller grid to a wider, denser layout:

- visible area now presents 4 rows by 5 columns,
- button pool size was increased so more heroes can be displayed,
- overflow now continues vertically inside the existing scrolling frame.

The scroll behavior was also hardened:

- horizontal scrolling was disabled,
- elastic drift was disabled,
- the hero list now behaves as a vertical-only picker.

This made the selector stable on smaller screens and mobile simulation.

### 7. Game Guide was extended from the entry flow into the waiting room flow

The guide no longer stops after opening the room panel.

The tutorial now continues through the full waiting-room onboarding sequence:

1. move to the start point,
2. tap `Create Battle`,
3. select a team,
4. select a hero,
5. click `Start`.

The second page steps were intentionally implemented as state-aware guidance rather than hard-coded button scripts.

Examples:

- `Select Team` completes when the local player has any selected team,
- `Select Hero` completes when the local player has any selected hero,
- `Click Start` remains a direct target on the start button.

This makes the guide robust against either Red or Blue selection and against any valid hero choice.

### 8. Guide rendering was generalized for non-button UI targets

One real bug surfaced during this work:

- `Select Hero` was targeting the hero scroll frame,
- but inline guide layout was only initialized for `GuiButton`,
- so the guide text did not position or animate correctly.

That was corrected by separating two concerns:

- `Activated` binding remains button-only,
- inline target layout and motion now work for any `GuiObject`.

This matters because future guide steps will not always point at clickable buttons. Some will point at containers, lists, or panels.

### 9. Guide completion timing and guide stability were tuned

Several tutorial flow issues were cleaned up in this pass:

- the `Create Battle` step no longer waits for the full default bubble duration before advancing,
- inline warning text is hidden immediately when the next step begins,
- target lookup waits briefly for replicated objects,
- viewport clamping was fixed so very small mobile viewports do not crash `math.clamp`.

That last fix was important because a narrow viewport could produce `max < min` during screen-edge clamping and break the render step.

### 10. Outcome

This pass converted the waiting room from a basic room-management overlay into a real pre-match selection flow.

The room now has:

- explicit hero selection rules,
- owner-controlled rule governance,
- team-first hero selection,
- cleaner waiting-room layout,
- a hero grid that scales better,
- and a tutorial path that teaches the actual room flow instead of only the entry point.

This is now a stable base for the next iteration of the guide and for future unique-hero draft constraints.

### 11. Battle guide continuation debugging: why it failed repeatedly, and what finally made it work

This section documents the follow-up debugging work after the waiting-room guide itself was already correct.

The key point is that the lobby guide and the battle guide are not the same failure domain.

The lobby-side tutorial was functioning correctly. The repeated failures were concentrated around continuation into the battle phase.

#### 11.1 The first incorrect assumption

The first implementation assumed:

1. the player clicks `Start`,
2. the room teleports into the battle place,
3. the client enters `BattlePlaceId`,
4. the battle tutorial starts there.

That assumption is only valid when the room is actually using cross-place teleport.

In Studio and in any fallback flow where the room starts in the current server, that assumption is false. The player remains in the lobby place while the room transitions into combat state.

This distinction matters because the original battle guide startup logic only checked whether:

- `game.PlaceId == Constants.Rooms.BattlePlaceId`

If the room was using in-server fallback, the battle guide could never start under that condition.

#### 11.2 The second issue: tutorial handoff timing

Even after adding a fallback startup path, the guide still failed once more because the handoff timing was wrong.

The sequence looked like this:

1. the player clicked `Start`,
2. the room already entered combat,
3. the current tutorial was still running on step `click_start`,
4. the fallback starter saw `tutorialRunning == true` and did nothing,
5. when the current tutorial finally stopped, the earlier room-state changes had already passed.

This created a timing hole.

The fix was not another condition change. The correct fix was:

- when the lobby tutorial finishes on `click_start`,
- stop the current tutorial first,
- then immediately schedule one more fallback check on the next task tick.

That closed the handoff gap between the lobby flow and the battle flow.

#### 11.3 A real Lua bug also appeared during the fix

One debugging branch introduced:

- `task.defer(tryStartBattleFallbackGuide)`

inside `finishCurrentTutorial()`.

That later crashed with:

- `invalid argument #1 to 'defer'`

The cause was not tutorial logic. It was local function declaration order:

- `finishCurrentTutorial()` referenced `tryStartBattleFallbackGuide`,
- but `tryStartBattleFallbackGuide` had not yet been assigned as a function value in that scope.

The fix was:

1. forward-declare the local,
2. assign the function later,
3. keep a nil guard before passing it into `task.defer`.

This is a good reminder that transition bugs are often mixed with unrelated but real implementation bugs.

#### 11.4 Why arrow debugging was misleading at first

At several points, the battle guide was tested together with:

- multi-target arrows,
- lane target resolution,
- inline text layout,
- and completion timing.

That made failure diagnosis noisy because there were too many moving parts.

The better debugging move was to reduce the battle guide to the smallest possible verification:

- one plain text line,
- no arrows,
- no dynamic targets,
- visible for 5 seconds.

That reduced the question to one binary fact:

- did the battle guide start or not?

Only after that was confirmed did it make sense to restore:

- multi-target arrows,
- lane target resolution,
- and the final instructional text.

#### 11.5 One more UI-layer lesson: not every guide target is a button

The waiting-room `Select Hero` step exposed another issue that is worth recording here because it is the same class of mistake.

Originally, inline-target guide layout was only initialized for `GuiButton`.

That failed for targets like:

- scrolling frames,
- lists,
- generic panels,
- or any `GuiObject` that is not directly clickable.

The correct split is:

- click completion handlers may stay button-only,
- but inline target positioning and animation must support any `GuiObject`.

Without this separation, the guide appears to "ignore" a target even though the target path itself is valid.

#### 11.6 Studio fallback versus real battle place: how to tell immediately

When battle-guide continuation fails, the first question should always be:

- is this a real battle-place transition, or a same-server fallback start?

Use these signals:

1. Server log contains `studioFallback=true`
   - then the room is using in-server fallback.
2. Server log contains `start using in-server flow`
   - then the player did not change place.
3. Server log contains `placeRole=battle` and the battle place id
   - then the player is in the real battle place.

Do not guess from visuals alone.

This distinction should be checked before debugging any tutorial continuation code.

#### 11.7 Client versus server console matters

Another debugging mistake worth recording:

- tutorial logs were added in `StarterPlayerScripts/Client/TutorialGuideBindings.luau`,
- but the first verification attempt looked only at the `Server` tab in the developer console.

That produces a false negative.

Rule:

1. if the log originates from a LocalScript, inspect the `Client` tab,
2. if the log originates from a server script, inspect the `Server` tab.

This sounds obvious, but in multi-place tutorial debugging it is easy to lose time by reading the wrong side.

#### 11.8 The final stable design

The final working design is intentionally redundant in the right places.

Battle tutorial startup is now supported by two paths:

1. real battle place startup
   - if the client is actually in `BattlePlaceId`, use `BattleSteps`
2. same-server fallback startup
   - if the room entered combat in the current place and the player is already in a locked combat state, force `BattleSteps`

This redundancy is not accidental. It is what makes the guide resilient across:

- Studio testing,
- teleport fallback,
- and real cross-place battle sessions.

#### 11.9 Fast checklist for future tutorial continuation bugs

If a future guide step fails after room start or teleport, debug in this order:

1. Confirm which environment path is active.
   - Real battle place?
   - Or same-server fallback?
2. Confirm which side you are inspecting.
   - Client or Server console?
3. Reduce the failing step to the simplest visible proof.
   - Prefer one text line before debugging arrows or dynamic targets.
4. Verify the guide startup condition before verifying the rendering.
   - Did the step list start at all?
5. Verify timing handoff around the previous step finishing.
   - Did the previous tutorial stop before the next environment attempted to start?
6. Verify target type assumptions.
   - Is the guide pointing to a `GuiButton`, or merely a `GuiObject`?

This order avoids wasting time on arrow math when the guide never started, and avoids wasting time on startup conditions when the actual bug is a UI target-type mismatch.

### 12. How to reset tutorial state in production

Tutorial completion is not tracked by generic play history. It is tracked by a dedicated DataStore entry:

- DataStore name: `TutorialGuideState_v1`
- key shape: `tutorial:<UserId>:v<StateVersion>`

This means there are two reset scopes:

#### 12.1 Reset one player only

If only one tester should replay the tutorial:

1. reset that player's tutorial key only, or
2. add a temporary admin-only tutorial reset command.

This is the safest approach for QA.

#### 12.2 Force every player to replay the tutorial exactly once

If all players should replay the tutorial after a major redesign:

1. increase `Constants.Tutorial.StateVersion`

Example:

- old key: `tutorial:7340260391:v1`
- new key after version bump: `tutorial:7340260391:v2`

Because `v2` does not exist yet, the player is treated as unfinished for the new tutorial version.

Important behavior:

- each player will replay the tutorial once for the new version,
- not on every join,
- and once they complete `v2`, future joins will not replay it again unless the version changes again.

This is the correct production-wide reset method when the tutorial has materially changed.

#### 12.3 When to use a version bump

Use a tutorial version bump only when:

- the onboarding flow changed in a meaningful way,
- the new tutorial should be seen by all returning players,
- and replaying once is desired product behavior.

Do not use a version bump for single-user testing unless global replay is intentional.

