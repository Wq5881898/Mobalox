# Sync Migration Notes

## Goal

Keep local filenames aligned with Roblox Studio instance names to reduce sync ambiguity.

## Canonical Files

- `ServerScriptService/game/Main.luau`
- `StarterPlayerScripts/Client/ClientMain.local.luau`
- `ReplicatedStorage/Shared/Constants.luau`

These should become the long-term sources of truth because their names match the Studio-side objects more closely.

## Legacy Files Kept Temporarily

- `ServerScriptService/game/Main.legacy.luau`
- `ServerScriptService/game/Main_bak.legacy.luau`
- `ReplicatedStorage/Shared/Constants_rename.legacy.luau`
- `ReplicatedStorage/Shared/ModuleScript.luau`

These files are not deleted yet because the current Studio sync mapping may still reference them or they may still be useful as backup during migration.

## Recommended Next Step In Studio

1. Confirm the active server script in Studio is named `Main`.
2. Point the sync target to `ServerScriptService/game/Main.luau`.
3. Confirm the active shared module in Studio is named `Constants`.
4. Point the sync target to `ReplicatedStorage/Shared/Constants.luau`.
5. After both directions are stable, archive or remove the legacy-named files.
