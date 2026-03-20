# Mobalox Implementation Roadmap

## 1. Project Understanding

Mobalox is a Roblox third-person MOBA project.

Current confirmed direction:

- First playable target is `3v3`, not `5v5`
- Formal launch target is a compact three-lane map
- Prototype phase should start from a `single-lane` vertical slice
- Core loop is:
  `move -> cast abilities -> fight units/heroes -> push lane -> destroy towers/base -> win`
- Prototype allows simplification, but should not destroy:
  - client / shared / server separation
  - server-authoritative combat result
  - modular expansion path toward MVP

## 2. Current Status

The repository currently has the first combat chain running:

- client detects `Q`
- client sends skill intent through `RemoteEvent`
- server receives request
- server creates a temporary skill part
- skill flies forward
- server checks hit against `DummyTarget`
- hit feedback changes target color

This means Phase 4 first-step validation is already started successfully.

## 3. Delivery Method

From now on, development will proceed in small vertical slices.

For each slice, we will do all of the following:

1. clarify the goal and boundary
2. implement the code
3. verify what is actually working
4. summarize experience, mistakes, and next risks
5. append the result into documentation

## 4. Slice Breakdown

### Slice 0: Base Combat Link

Status: done

Goal:

- verify client input to server combat chain
- verify basic projectile and hit test

Current result:

- `Q` skill request works
- `DummyTarget` can be hit

### Slice 1: Skill Request Standardization

Status: done

Goal:

- stop treating `Q` as a one-off test path
- establish a stable request format for ability casting

Expected output:

- rename or standardize remote naming toward request semantics
- centralize shared constants for ability keys / remote names
- keep server-authoritative validation

Acceptance:

- client only sends intent
- server validates player, character, and ability key
- code structure is ready for more than one ability

Result:

- shared constants now define remote and ability names
- server creates or reuses a standardized `RequestCastAbility` remote
- client no longer hard-codes remote names or raw ability strings

### Slice 2: Cooldown and Cast Rules

Status: done

Goal:

- add the first real combat rule layer

Expected output:

- per-player cooldown tracking for `Q`
- illegal repeated casts rejected on server
- optional client-side cooldown feedback hook

Acceptance:

- spam pressing `Q` no longer bypasses cooldown
- cooldown logic lives in reusable combat-side code

Result:

- cooldown duration is now shared-config driven
- server tracks cooldown per player and ability key
- repeated `Q` requests during cooldown are rejected server-side

### Slice 3: Target Unit and Damage Feedback

Status: done

Goal:

- upgrade `DummyTarget` from pure placeholder to minimal combat unit

Expected output:

- target health
- damage application
- hit reaction / destroy / reset behavior

Acceptance:

- hit produces explicit combat feedback
- target can enter a dead/removed/reset state

Result:

- `DummyTarget` now has health tracked through attributes
- `Q` applies fixed damage on hit
- target enters a death state and respawns after a delay

### Slice 4: Combat Module Extraction

Status: done

Goal:

- move combat logic out of `Main`

Expected output:

- `CombatService` or equivalent module
- `Main` becomes bootstrap / wiring script
- ability handling separated from transport code

Acceptance:

- server main file is no longer the place for detailed combat logic
- adding another skill does not require piling logic into one file

Result:

- combat handling now lives in `CombatService`
- `Main` only resolves constants and starts the service
- the server entry script is reduced to bootstrap responsibility

### Slice 5: Minion Prototype

Status: done

Goal:

- replace static target testing with moving lane entities

Expected output:

- one minion type
- lane movement
- simple target acquisition and attack

Acceptance:

- minions can spawn, move, and interact on the lane

Result:

- a basic blue minion now spawns from `BlueSpawn`
- the minion moves toward `DummyTarget`
- the minion attacks the target on a fixed interval once in range

### Slice 6: Tower Prototype

Status: done

Goal:

- establish push-objective pressure

Expected output:

- one simplified tower
- range check
- attack cadence
- simplified aggro rule

Acceptance:

- tower can punish hostile unit entry
- lane progress is no longer just free walking

Result:

- `RedTower` now watches for `BlueMinion` in range
- the tower attacks on a fixed interval
- minions can now die from tower damage

### Slice 7: Lane Push Loop

Status: done

Goal:

- connect hero, minion, and tower into one playable prototype loop

Expected output:

- hero can clear minions
- minions can reach tower
- tower can be damaged or conceptually contested

Acceptance:

- the single-lane prototype has a meaningful push flow

Result:

- `Q` can now hit lane minions as well as the dummy target
- minion spawn timing is faster for clearer lane-pressure testing
- player actions can now directly change the lane state
- minions now push toward `RedTower`
- `RedTower` has health and a visible world-space health bar
- minions now retarget from `RedTower` to `RedTower2` after the first tower dies
- minions now apply basic separation steering so waves are easier to read around the tower

### Slice 8: Hero Expansion and Early Match Structure

Status: in progress

Goal:

- start bridging prototype into MVP direction

Expected output:

- second hero prototype
- respawn/base return baseline
- early win/lose structure

Acceptance:

- project is no longer just a mechanic demo
- it starts resembling a minimal MOBA round

Current implementation:

- added `HeroService` to initialize hero max health and respawn handling
- added world-space hero health bars
- added forced respawn placement at `RedSpawn`
- `BlueTower` / `BlueTower2` can now attack heroes while red towers continue defending against blue minions
- tower aggro is now table-driven instead of fixed nearest-target logic
- added a minimal cylinder-based `EnemyHero` prototype for hero-vs-hero testing
- added minimal target locking so clicks can highlight a target and basic attacks can prioritize it
- added a minimal ranged ability for `EnemyHero` so PvP testing is no longer limited to basic attacks only
- `Q` now behaves as a directed skill when a valid target is locked, while unlocked casts still preserve free directional release
- ability handling is now split by skill type so targeted single-target casts and free-direction projectile casts can evolve separately
- added a second hero skill on `E` as a free-direction piercing AoE projectile to validate the new ability type split
- added a minimal auto-level progression loop so hero max health, basic attack damage, and skill damage now scale upward through play
- added a lightweight HUD for hero level, XP, skill points, skill levels, respawn countdown, and match-end messaging
- added ability upgrades for `Q` and `E`
- minion waves now clash with each other before resuming push objectives
- bases now exist as final lane objectives and can end the match when destroyed
- enemy hero AI now runs on a small state machine with `Push`, `Fight`, `Retreat`, and `Defend` states instead of a single chase loop
- player hero now has a minimal recall action on `B`, returning to `RedSpawn` and fully healing after a short channel unless interrupted by damage
- client-side vision filtering now hides enemy units outside allied hero / minion / structure vision, with a HUD toggle for debugging
- brush zones under `Workspace.Brush` now override normal vision so enemy units inside brush only show when an allied source is inside the same brush
- after match end, client combat input is now frozen and the HUD shows a clearer `Victory` / `Defeat` result panel
- the HUD and end panel now also surface player `K / D / A`, with kills and assists tracked against enemy hero deaths
- hero logic is now split by archetype, with `Mage` and `OrcWarrior` both supported through shared services
- hero archetype selection is now limited to an opening `10s` pre-match window instead of a permanent runtime toggle
- `OrcWarrior` now has `Q` dash, `E` stomp AoE damage plus stun, and `R` size-and-cleave ultimate
- `Mage` now also has an `R` ground-target delayed AoE ultimate, using a shared targeting-state flow instead of instant cast
- the client HUD now includes bottom-right clickable `Q / E / R` skill buttons with live cooldown display for keyboard and touch use

## 5. Recommended Immediate Order

The next implementation order should be:

1. Slice 1: Skill Request Standardization
2. Slice 2: Cooldown and Cast Rules
3. Slice 3: Target Unit and Damage Feedback
4. Slice 4: Combat Module Extraction
5. Slice 5: Minion Prototype
6. Slice 6: Tower Prototype
7. Slice 7: Lane Push Loop

Reason:

- this matches your existing Phase 4 notes
- it keeps momentum from current code
- it avoids jumping into minions and towers before combat basics are stable

## 6. Definition Of Done For Each Slice

Each slice is only considered complete when all four are present:

- code implemented
- local behavior verified in Studio
- short written explanation added
- lessons learned and next risk recorded

## 7. Current Working Rule

For now, we stay inside `Prototype Phase 4`.

That means:

- no full three-lane map yet
- no full lobby/matchmaking yet
- no large hero roster yet
- no deep economy/shop system yet

The correct strategy is:

`single-lane prototype -> stable combat slice -> lane entities -> push loop -> expand toward MVP`
