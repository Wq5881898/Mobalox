print("Server Main started")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")

local function resolveConstantsModule()
	local candidates = {
		sharedFolder:FindFirstChild("Constants"),
		sharedFolder:FindFirstChild("Constants.legacy"),
	}

	for _, candidate in candidates do
		if candidate and candidate:IsA("ModuleScript") then
			return candidate
		end
	end

	for _, candidate in candidates do
		if candidate then
			error(
				("Shared constants object must be a ModuleScript, but '%s' is a %s.")
					:format(candidate.Name, candidate.ClassName)
			)
		end
	end

	error("Missing Shared Constants module. Expected ModuleScript 'Constants' or 'Constants.legacy' under ReplicatedStorage.Shared.")
end

local constantsModule = resolveConstantsModule()
local Constants = require(constantsModule)

local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")

if not gameFolder then
	error("Missing Game folder under ServerScriptService. Expected 'Game' or 'game'.")
end

local combatServiceModule = gameFolder:FindFirstChild("CombatService")
	or gameFolder:FindFirstChild("CombatService.legacy")

if not combatServiceModule or not combatServiceModule:IsA("ModuleScript") then
	error("Missing CombatService ModuleScript under ServerScriptService.Game.")
end

local CombatService = require(combatServiceModule)
local minionServiceModule = gameFolder:FindFirstChild("MinionService")
	or gameFolder:FindFirstChild("MinionService.legacy")

if not minionServiceModule or not minionServiceModule:IsA("ModuleScript") then
	error("Missing MinionService ModuleScript under ServerScriptService.Game.")
end

local MinionService = require(minionServiceModule)
local towerServiceModule = gameFolder:FindFirstChild("TowerService")
	or gameFolder:FindFirstChild("TowerService.legacy")

if not towerServiceModule or not towerServiceModule:IsA("ModuleScript") then
	error("Missing TowerService ModuleScript under ServerScriptService.Game.")
end

local TowerService = require(towerServiceModule)

CombatService.Start(Constants)
MinionService.Start(Constants)
TowerService.Start(Constants, MinionService)
