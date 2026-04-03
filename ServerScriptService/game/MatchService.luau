local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local MatchService = {}

local started = false
local selectionEndsAt = nil
local selectionFinalized = false
local selectionFinalizeScheduled = false
local rosterByUserId = {}
local aiRosterEntry = {
	UnitId = "AI_1",
	ControllerType = "AI",
	Team = nil,
	HeroArchetype = nil,
	Active = false,
}

local function getPlayerUnitId(player)
	return "PLAYER_" .. tostring(player.UserId)
end

local function getEnemyTeam(Constants, teamName)
	if teamName == Constants.Teams.Red then
		return Constants.Teams.Blue
	end

	if teamName == Constants.Teams.Blue then
		return Constants.Teams.Red
	end

	return nil
end

local function syncPlayerIdentity(player)
	local rosterEntry = rosterByUserId[player.UserId]
	if not rosterEntry then
		return
	end

	player:SetAttribute("UnitId", rosterEntry.UnitId)
	player:SetAttribute("ControllerType", rosterEntry.ControllerType)
	player:SetAttribute("SelectedTeam", rosterEntry.Team)
	player:SetAttribute("TeamSide", rosterEntry.Team)
	player:SetAttribute("UnitTeam", rosterEntry.Team)
	player:SetAttribute("UnitHeroArchetype", rosterEntry.HeroArchetype)
end

local function ensurePlayerRoster(player, Constants)
	local rosterEntry = rosterByUserId[player.UserId]
	if rosterEntry then
		if rosterEntry.HeroArchetype == nil then
			local selectedArchetype = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
			if selectedArchetype and Constants.HeroArchetypes[selectedArchetype] then
				rosterEntry.HeroArchetype = selectedArchetype
			end
		end
		rosterEntry.HeroArchetype = Constants.ResolveHeroArchetypeName(rosterEntry.HeroArchetype) or rosterEntry.HeroArchetype
		return rosterEntry
	end

	rosterEntry = {
		UnitId = getPlayerUnitId(player),
		ControllerType = "Player",
		Player = player,
		Team = player:GetAttribute("SelectedTeam"),
		HeroArchetype = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype")),
	}
	rosterByUserId[player.UserId] = rosterEntry
	syncPlayerIdentity(player)
	return rosterEntry
end

local function countPlayersOnTeam(teamName, excludePlayer)
	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= excludePlayer then
			local rosterEntry = rosterByUserId[player.UserId]
			local assignedTeam = rosterEntry and rosterEntry.Team or player:GetAttribute("SelectedTeam")
			if assignedTeam == teamName then
				count += 1
			end
		end
	end

	return count
end

local function getAutoBalancedTeam(Constants, redCount, blueCount)
	if redCount < blueCount then
		return Constants.Teams.Red
	end

	if blueCount < redCount then
		return Constants.Teams.Blue
	end

	return Constants.Teams.Red
end

local function syncAiRoster(Constants)
	if not selectionFinalized then
		aiRosterEntry.Active = false
		aiRosterEntry.Team = nil
		aiRosterEntry.HeroArchetype = Constants.EnemyHero.ArchetypeName or Constants.Heroes.DefaultArchetype
		Workspace:SetAttribute("AiUnitId", aiRosterEntry.UnitId)
		Workspace:SetAttribute("AiTeam", aiRosterEntry.Team)
		Workspace:SetAttribute("AiHeroArchetype", aiRosterEntry.HeroArchetype)
		Workspace:SetAttribute("AiActive", false)
		return
	end

	local teamSize = (type(Constants.ResolveTeamSize) == "function" and Constants.ResolveTeamSize()) or 1
	local redCount = countPlayersOnTeam(Constants.Teams.Red)
	local blueCount = countPlayersOnTeam(Constants.Teams.Blue)
	local redVacancy = math.max(teamSize - redCount, 0)
	local blueVacancy = math.max(teamSize - blueCount, 0)

	if redVacancy <= 0 and blueVacancy <= 0 then
		aiRosterEntry.Active = false
		aiRosterEntry.Team = nil
	else
		aiRosterEntry.Active = true
		if redVacancy > blueVacancy then
			aiRosterEntry.Team = Constants.Teams.Red
		elseif blueVacancy > redVacancy then
			aiRosterEntry.Team = Constants.Teams.Blue
		else
			aiRosterEntry.Team = Constants.Teams.Blue
		end
	end

	aiRosterEntry.HeroArchetype = Constants.EnemyHero.ArchetypeName or Constants.Heroes.DefaultArchetype
	Workspace:SetAttribute("AiUnitId", aiRosterEntry.UnitId)
	Workspace:SetAttribute("AiTeam", aiRosterEntry.Team)
	Workspace:SetAttribute("AiHeroArchetype", aiRosterEntry.HeroArchetype)
	Workspace:SetAttribute("AiActive", aiRosterEntry.Active)
end

local function ensureSelectionWindow(Constants)
	if selectionEndsAt ~= nil then
		return selectionEndsAt
	end

	selectionEndsAt = Workspace:GetServerTimeNow() + Constants.Heroes.HeroSelectionDuration
	Workspace:SetAttribute("HeroSelectionEndsAt", selectionEndsAt)
	return selectionEndsAt
end

local function finalizeSelections(Constants)
	if selectionFinalized then
		return
	end

	selectionFinalized = true

	local redCount = countPlayersOnTeam(Constants.Teams.Red)
	local blueCount = countPlayersOnTeam(Constants.Teams.Blue)
	local unassignedPlayers = {}

	for _, player in Players:GetPlayers() do
		local rosterEntry = ensurePlayerRoster(player, Constants)
		if rosterEntry.Team ~= Constants.Teams.Red and rosterEntry.Team ~= Constants.Teams.Blue then
			table.insert(unassignedPlayers, player)
		end
	end

	table.sort(unassignedPlayers, function(a, b)
		return a.UserId < b.UserId
	end)

	for _, player in unassignedPlayers do
		local assignedTeam = getAutoBalancedTeam(Constants, redCount, blueCount)
		local rosterEntry = ensurePlayerRoster(player, Constants)
		rosterEntry.Team = assignedTeam
		rosterEntry.HeroArchetype = Constants.ResolveHeroArchetypeName(rosterEntry.HeroArchetype)
		if rosterEntry.HeroArchetype == nil or not Constants.HeroArchetypes[rosterEntry.HeroArchetype] then
			rosterEntry.HeroArchetype = Constants.Heroes.DefaultArchetype
			player:SetAttribute("HeroArchetype", rosterEntry.HeroArchetype)
		end
		syncPlayerIdentity(player)
		if assignedTeam == Constants.Teams.Red then
			redCount += 1
		else
			blueCount += 1
		end
	end

	for _, player in Players:GetPlayers() do
		local rosterEntry = ensurePlayerRoster(player, Constants)
		rosterEntry.HeroArchetype = Constants.ResolveHeroArchetypeName(rosterEntry.HeroArchetype)
		if rosterEntry.HeroArchetype == nil or not Constants.HeroArchetypes[rosterEntry.HeroArchetype] then
			rosterEntry.HeroArchetype = Constants.Heroes.DefaultArchetype
			player:SetAttribute("HeroArchetype", rosterEntry.HeroArchetype)
		end
		syncPlayerIdentity(player)
	end

	for _, player in Players:GetPlayers() do
		player:SetAttribute("TeamSelectionLocked", true)
		player:SetAttribute("HeroSelectionLocked", true)
	end

	syncAiRoster(Constants)
end

local function scheduleFinalize(Constants)
	if selectionFinalizeScheduled then
		return
	end

	selectionFinalizeScheduled = true
	local endsAt = ensureSelectionWindow(Constants)
	task.delay(math.max(endsAt - Workspace:GetServerTimeNow(), 0), function()
		finalizeSelections(Constants)
	end)
end

local function initializePlayer(Constants, player)
	ensureSelectionWindow(Constants)
	ensurePlayerRoster(player, Constants)
	player:SetAttribute("HeroSelectionEndsAt", selectionEndsAt)
	if player:GetAttribute("HeroSelectionLocked") == nil then
		player:SetAttribute("HeroSelectionLocked", false)
	end
	if player:GetAttribute("TeamSelectionLocked") == nil then
		player:SetAttribute("TeamSelectionLocked", false)
	end

	if selectionFinalized then
		player:SetAttribute("TeamSelectionLocked", true)
		player:SetAttribute("HeroSelectionLocked", true)
	end
end

function MatchService.Start(Constants)
	if started then
		return
	end

	started = true
	if Constants.Rooms and Constants.Rooms.Enabled == true then
		Workspace:SetAttribute("HeroSelectionEndsAt", 0)
		Workspace:SetAttribute("AiActive", false)
		Workspace:SetAttribute("AiTeam", nil)
		for _, player in Players:GetPlayers() do
			player:SetAttribute("HeroSelectionEndsAt", 0)
			player:SetAttribute("HeroSelectionLocked", true)
			player:SetAttribute("TeamSelectionLocked", true)
		end
		Players.PlayerAdded:Connect(function(player)
			player:SetAttribute("HeroSelectionEndsAt", 0)
			player:SetAttribute("HeroSelectionLocked", true)
			player:SetAttribute("TeamSelectionLocked", true)
		end)
		return
	end

	ensureSelectionWindow(Constants)
	scheduleFinalize(Constants)
	syncAiRoster(Constants)

	Players.PlayerAdded:Connect(function(player)
		initializePlayer(Constants, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		rosterByUserId[player.UserId] = nil
		syncAiRoster(Constants)
	end)

	for _, player in Players:GetPlayers() do
		initializePlayer(Constants, player)
	end
end

function MatchService.EnsureSelectionWindow(Constants)
	local endsAt = ensureSelectionWindow(Constants)
	scheduleFinalize(Constants)
	return endsAt
end

function MatchService.IsSelectionFinalized()
	return selectionFinalized
end

function MatchService.FinalizeSelections(Constants)
	finalizeSelections(Constants)
end

function MatchService.GetSelectionEndsAt(Constants)
	return ensureSelectionWindow(Constants)
end

function MatchService.GetPlayerTeam(Constants, player)
	if not player then
		return nil
	end

	local rosterEntry = ensurePlayerRoster(player, Constants)
	return rosterEntry.Team
end

function MatchService.SetPlayerHeroArchetype(Constants, player, archetypeName)
	if not player then
		return
	end

	archetypeName = Constants.ResolveHeroArchetypeName(archetypeName)
	local rosterEntry = ensurePlayerRoster(player, Constants)
	rosterEntry.HeroArchetype = archetypeName
	player:SetAttribute("UnitHeroArchetype", archetypeName)
	syncAiRoster(Constants)
end

function MatchService.GetPlayerHeroArchetype(Constants, player)
	local rosterEntry = player and ensurePlayerRoster(player, Constants) or nil
	return rosterEntry and rosterEntry.HeroArchetype or nil
end

function MatchService.SetSelectedTeam(Constants, player, teamName)
	if not player then
		return false, "invalid_player"
	end

	if teamName ~= Constants.Teams.Red and teamName ~= Constants.Teams.Blue then
		return false, "invalid_team"
	end

	if selectionFinalized or ensureSelectionWindow(Constants) <= Workspace:GetServerTimeNow() then
		return false, "selection_locked"
	end

	local rosterEntry = ensurePlayerRoster(player, Constants)
	if rosterEntry.Team ~= teamName
		and countPlayersOnTeam(teamName, player) >= ((type(Constants.ResolveTeamSize) == "function" and Constants.ResolveTeamSize()) or math.huge)
	then
		return false, "team_full"
	end

	rosterEntry.Team = teamName
	syncPlayerIdentity(player)
	syncAiRoster(Constants)
	return true, "ok"
end

function MatchService.CountSelectedPlayers(Constants, teamName, excludePlayer)
	return countPlayersOnTeam(teamName, excludePlayer)
end

function MatchService.GetEnemyTeam(Constants, teamName)
	return getEnemyTeam(Constants, teamName)
end

function MatchService.AreEnemies(Constants, teamA, teamB)
	if not teamA or not teamB then
		return false
	end

	return getEnemyTeam(Constants, teamA) == teamB
end

function MatchService.GetAiEntry(Constants)
	syncAiRoster(Constants)
	return aiRosterEntry
end

function MatchService.GetAiTeam(Constants)
	syncAiRoster(Constants)
	return aiRosterEntry.Active and aiRosterEntry.Team or nil
end

function MatchService.IsAiEnabled(Constants)
	syncAiRoster(Constants)
	return aiRosterEntry.Active == true
end

return MatchService
