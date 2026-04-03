local Players = game:GetService("Players")

local MatchStatsService = {}

local started = false
local statsByUserId = {}

local function ensureEntry(userId, teamName)
	local entry = statsByUserId[userId]
	if entry then
		if teamName and not entry.Team then
			entry.Team = teamName
		end
		return entry
	end

	entry = {
		Kills = 0,
		Deaths = 0,
		Assists = 0,
		DamageToHeroes = 0,
		DamageToTowers = 0,
		HealingDone = 0,
		DamageTaken = 0,
		Destroy = 0,
		ControlTime = 0,
		ShieldAbsorb = 0,
		Level = 1,
		Team = teamName,
	}
	statsByUserId[userId] = entry
	return entry
end

local function getPlayerFromActor(actor)
	if typeof(actor) == "Instance" then
		if actor:IsA("Player") then
			return actor
		end
		if actor.Name == "HumanoidRootPart" then
			return Players:GetPlayerFromCharacter(actor.Parent)
		end
		if actor:IsA("Model") then
			return Players:GetPlayerFromCharacter(actor)
		end
	end
	return nil
end

function MatchStatsService.RecordDamage(_Constants, sourceActor, targetActor, amount, context)
	local value = math.max(tonumber(amount) or 0, 0)
	if value <= 0 then
		return
	end

	local sourcePlayer = getPlayerFromActor(sourceActor)
	if sourcePlayer then
		local entry = ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam"))
		if context == "tower" then
			entry.DamageToTowers += value
		else
			entry.DamageToHeroes += value
		end
	end

	local targetPlayer = getPlayerFromActor(targetActor)
	if targetPlayer then
		local entry = ensureEntry(targetPlayer.UserId, targetPlayer:GetAttribute("TeamSide") or targetPlayer:GetAttribute("SelectedTeam"))
		entry.DamageTaken += value
	end
end

function MatchStatsService.RecordHeal(_Constants, sourceActor, amount)
	local value = math.max(tonumber(amount) or 0, 0)
	if value <= 0 then
		return
	end

	local sourcePlayer = getPlayerFromActor(sourceActor)
	if sourcePlayer then
		local entry = ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam"))
		entry.HealingDone += value
		sourcePlayer:SetAttribute("HeroHealingDone", (sourcePlayer:GetAttribute("HeroHealingDone") or 0) + value)
	end
end

function MatchStatsService.RecordKill(_Constants, player)
	local sourcePlayer = getPlayerFromActor(player)
	if not sourcePlayer then
		return
	end
	ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam")).Kills += 1
end

function MatchStatsService.RecordDeath(_Constants, player)
	local sourcePlayer = getPlayerFromActor(player)
	if not sourcePlayer then
		return
	end
	ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam")).Deaths += 1
end

function MatchStatsService.RecordAssist(_Constants, player)
	local sourcePlayer = getPlayerFromActor(player)
	if not sourcePlayer then
		return
	end
	ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam")).Assists += 1
end

function MatchStatsService.RecordDestroy(_Constants, player, amount)
	local sourcePlayer = getPlayerFromActor(player)
	if not sourcePlayer then
		return
	end
	local value = math.max(tonumber(amount) or 0, 0)
	ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam")).Destroy += value
end

function MatchStatsService.SetLevel(_Constants, player, level)
	local sourcePlayer = getPlayerFromActor(player)
	if not sourcePlayer then
		return
	end
	local entry = ensureEntry(sourcePlayer.UserId, sourcePlayer:GetAttribute("TeamSide") or sourcePlayer:GetAttribute("SelectedTeam"))
	entry.Level = math.max(tonumber(level) or entry.Level or 1, 1)
end

function MatchStatsService.GetPlayerStats(_Constants, playerOrUserId)
	local userId = nil
	if type(playerOrUserId) == "number" then
		userId = playerOrUserId
	else
		local player = getPlayerFromActor(playerOrUserId)
		userId = player and player.UserId or nil
	end
	if not userId then
		return nil
	end
	return statsByUserId[userId]
end

function MatchStatsService.GetSnapshot(_Constants)
	local snapshot = {}
	for userId, entry in statsByUserId do
		snapshot[userId] = {
			Kills = entry.Kills,
			Deaths = entry.Deaths,
			Assists = entry.Assists,
			DamageToHeroes = entry.DamageToHeroes,
			DamageToTowers = entry.DamageToTowers,
			HealingDone = entry.HealingDone,
			DamageTaken = entry.DamageTaken,
			Destroy = entry.Destroy,
			ControlTime = entry.ControlTime,
			ShieldAbsorb = entry.ShieldAbsorb,
			Level = entry.Level,
			Team = entry.Team,
		}
	end
	return snapshot
end

function MatchStatsService.Reset()
	table.clear(statsByUserId)
end

function MatchStatsService.Start(Constants)
	if started then
		return
	end
	started = true

	for _, player in Players:GetPlayers() do
		ensureEntry(player.UserId, player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam"))
	end

	Players.PlayerAdded:Connect(function(player)
		ensureEntry(player.UserId, player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam"))
	end)

	Players.PlayerRemoving:Connect(function(player)
		if Constants and Constants.Rooms and Constants.Rooms.Enabled ~= true then
			statsByUserId[player.UserId] = nil
		end
	end)
end

return MatchStatsService
