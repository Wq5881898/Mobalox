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
local matchServiceModule = gameFolder:FindFirstChild("MatchService")
	or gameFolder:FindFirstChild("MatchService.legacy")

if not matchServiceModule or not matchServiceModule:IsA("ModuleScript") then
	error("Missing MatchService ModuleScript under ServerScriptService.Game.")
end

local MatchService = require(matchServiceModule)
local statusServiceModule = gameFolder:FindFirstChild("StatusService")
	or gameFolder:FindFirstChild("StatusService.legacy")
local StatusService = nil
if statusServiceModule and statusServiceModule:IsA("ModuleScript") then
	StatusService = require(statusServiceModule)
end

local matchStatsServiceModule = gameFolder:FindFirstChild("MatchStatsService")
	or gameFolder:FindFirstChild("MatchStatsService.legacy")
local MatchStatsService = nil
if matchStatsServiceModule and matchStatsServiceModule:IsA("ModuleScript") then
	MatchStatsService = require(matchStatsServiceModule)
end

local roomServiceModule = gameFolder:FindFirstChild("RoomService")
	or gameFolder:FindFirstChild("RoomService.legacy")
local RoomService = nil
if roomServiceModule and roomServiceModule:IsA("ModuleScript") then
	RoomService = require(roomServiceModule)
end
local tutorialServiceModule = gameFolder:FindFirstChild("TutorialService")
	or gameFolder:FindFirstChild("TutorialService.legacy")
local TutorialService = nil
if tutorialServiceModule and tutorialServiceModule:IsA("ModuleScript") then
	TutorialService = require(tutorialServiceModule)
end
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
HeroService.BindDependencies(MatchService)
EnemyHeroService.BindDependencies(HeroService, TowerService, MinionService, MatchService)
local baseServiceModule = gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")

if not baseServiceModule or not baseServiceModule:IsA("ModuleScript") then
	error("Missing BaseService ModuleScript under ServerScriptService.Game.")
end

local BaseService = require(baseServiceModule)
assert(
	type(MinionService.BindDependencies) == "function",
	"[Main] MinionService.BindDependencies is required for explicit dependency injection."
)
assert(
	type(CombatService.BindDependencies) == "function",
	"[Main] CombatService.BindDependencies is required for explicit dependency injection."
)
MinionService.BindDependencies(TowerService, HeroService, EnemyHeroService, BaseService)
CombatService.BindDependencies(
	MinionService,
	TowerService,
	HeroService,
	EnemyHeroService,
	BaseService,
	StatusService,
	MatchStatsService
)
local roomModeEnabled = Constants.Rooms and Constants.Rooms.Enabled == true
local placeRole = RoomService and RoomService.GetPlaceRole and RoomService.GetPlaceRole(Constants) or "shared"
local studioTeleportFallbackEnabled = game:GetService("RunService"):IsStudio()
	and Constants.Rooms
	and Constants.Rooms.AllowStudioTeleportFallback == true
local shouldStartBattleServices = not roomModeEnabled or placeRole ~= "lobby" or studioTeleportFallbackEnabled

if RoomService and RoomService.Start then
	RoomService.Start(Constants)
else
end
if not roomModeEnabled then
	MatchService.Start(Constants)
end
if StatusService and StatusService.Start then
	StatusService.Start(Constants)
else
end
if MatchStatsService and MatchStatsService.Start then
	MatchStatsService.Start(Constants)
else
end
if TutorialService and TutorialService.Start then
	TutorialService.Start(Constants)
end
HeroService.Start(Constants)
CombatService.Start(Constants)

if shouldStartBattleServices then
	BaseService.Start(Constants, MinionService, HeroService, EnemyHeroService)
	TowerService.Start(Constants, MinionService, HeroService, EnemyHeroService)
	EnemyHeroService.Start(Constants, HeroService, TowerService)
	MinionService.Start(Constants)
end

if not roomModeEnabled then
	task.spawn(function()
		local selectionEndsAt = workspace:GetAttribute("HeroSelectionEndsAt")
		if selectionEndsAt then
			local waitTime = math.max(selectionEndsAt - workspace:GetServerTimeNow(), 0)
			if waitTime > 0 then
				task.wait(waitTime + 0.1)
			end
		else
			task.wait(Constants.Heroes.HeroSelectionDuration + 0.1)
		end

		local function tryStartEnemyHero()
			if MatchService.IsAiEnabled(Constants) then
				EnemyHeroService.Start(Constants, HeroService, TowerService)
				return true
			end

			return false
		end

		if tryStartEnemyHero() then
			return
		end

		local aiWatcherConnection = nil
		local aiTeamWatcherConnection = nil
		local function stopWatchers()
			if aiWatcherConnection then
				aiWatcherConnection:Disconnect()
				aiWatcherConnection = nil
			end
			if aiTeamWatcherConnection then
				aiTeamWatcherConnection:Disconnect()
				aiTeamWatcherConnection = nil
			end
		end

		local function onAiStateChanged()
			if tryStartEnemyHero() then
				stopWatchers()
			end
		end

		aiWatcherConnection = workspace:GetAttributeChangedSignal("AiActive"):Connect(onAiStateChanged)
		aiTeamWatcherConnection = workspace:GetAttributeChangedSignal("AiTeam"):Connect(onAiStateChanged)
	end)
end
