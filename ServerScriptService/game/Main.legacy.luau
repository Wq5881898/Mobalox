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
local heroServiceModule = gameFolder:FindFirstChild("HeroService")
	or gameFolder:FindFirstChild("HeroService.legacy")

if not heroServiceModule or not heroServiceModule:IsA("ModuleScript") then
	error("Missing HeroService ModuleScript under ServerScriptService.Game.")
end

local HeroService = require(heroServiceModule)
local enemyHeroServiceModule = gameFolder:FindFirstChild("EnemyHeroService")
	or gameFolder:FindFirstChild("EnemyHeroService.legacy")

if not enemyHeroServiceModule or not enemyHeroServiceModule:IsA("ModuleScript") then
	error("Missing EnemyHeroService ModuleScript under ServerScriptService.Game.")
end

local EnemyHeroService = require(enemyHeroServiceModule)
EnemyHeroService.BindDependencies(HeroService, TowerService, MinionService)
local baseServiceModule = gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")

if not baseServiceModule or not baseServiceModule:IsA("ModuleScript") then
	error("Missing BaseService ModuleScript under ServerScriptService.Game.")
end

local BaseService = require(baseServiceModule)

HeroService.Start(Constants)
BaseService.Start(Constants, MinionService, HeroService, EnemyHeroService)
TowerService.Start(Constants, MinionService, HeroService, EnemyHeroService)
EnemyHeroService.Start(Constants, HeroService, TowerService)
CombatService.Start(Constants)
MinionService.Start(Constants)
