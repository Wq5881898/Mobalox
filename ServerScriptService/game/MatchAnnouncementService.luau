local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchAnnouncementService = {}

local function getOrCreateRemotesFolder(folderName)
	local remotes = ReplicatedStorage:FindFirstChild(folderName)
	if remotes then
		return remotes
	end

	remotes = Instance.new("Folder")
	remotes.Name = folderName
	remotes.Parent = ReplicatedStorage
	return remotes
end

local function getOrCreateRemoteEvent(remotes, remoteName)
	local remote = remotes:FindFirstChild(remoteName)
	if remote then
		return remote
	end

	remote = Instance.new("RemoteEvent")
	remote.Name = remoteName
	remote.Parent = remotes
	return remote
end

local function getTeamLabel(Constants, teamName)
	if teamName == Constants.Teams.Red then
		return "Red Team"
	elseif teamName == Constants.Teams.Blue then
		return "Blue Team"
	end
	return "Neutral"
end

local function getPlayerFromActor(actor)
	if typeof(actor) ~= "Instance" then
		return nil
	end
	if actor:IsA("Player") then
		return actor
	end
	if actor:IsA("Model") then
		return Players:GetPlayerFromCharacter(actor)
	end
	if actor:IsA("BasePart") and actor.Name == "HumanoidRootPart" then
		return Players:GetPlayerFromCharacter(actor.Parent)
	end
	return nil
end

function MatchAnnouncementService.DescribeActor(Constants, actor)
	if typeof(actor) ~= "Instance" then
		return nil
	end

	local player = getPlayerFromActor(actor)
	if player then
		local teamName = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
		return {
			TeamName = teamName,
			Label = ("%s %s"):format(getTeamLabel(Constants, teamName), player.Name),
		}
	end

	if actor:IsA("BasePart") then
		if actor:GetAttribute("IsEnemyHero") == true then
			local teamName = actor:GetAttribute("TeamSide")
			local archetypeName = actor:GetAttribute("UnitHeroArchetype") or actor.Name
			return {
				TeamName = teamName,
				Label = ("%s %s AI"):format(getTeamLabel(Constants, teamName), tostring(archetypeName)),
			}
		end

		local teamName = actor:GetAttribute("TeamName")
		if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
			return {
				TeamName = teamName,
				Label = ("%s Minion"):format(getTeamLabel(Constants, teamName)),
			}
		end

		if actor:GetAttribute("IsTower") == true then
			local towerTeamName = nil
			for _, towerName in Constants.Towers.RedTowerNames or {} do
				if actor.Name == towerName then
					towerTeamName = Constants.Teams.Red
					break
				end
			end
			if not towerTeamName then
				for _, towerName in Constants.Towers.BlueTowerNames or {} do
					if actor.Name == towerName then
						towerTeamName = Constants.Teams.Blue
						break
					end
				end
			end
			if not towerTeamName then
				if string.find(actor.Name, "Red", 1, true) == 1 then
					towerTeamName = Constants.Teams.Red
				elseif string.find(actor.Name, "Blue", 1, true) == 1 then
					towerTeamName = Constants.Teams.Blue
				end
			end

			return {
				TeamName = towerTeamName,
				Label = ("%s Tower"):format(getTeamLabel(Constants, towerTeamName)),
			}
		end

		if actor:GetAttribute("IsBase") == true then
			local baseTeamName = nil
			if actor.Name == Constants.Bases.RedBaseName then
				baseTeamName = Constants.Teams.Red
			elseif actor.Name == Constants.Bases.BlueBaseName then
				baseTeamName = Constants.Teams.Blue
			end
			return {
				TeamName = baseTeamName,
				Label = ("%s Base"):format(getTeamLabel(Constants, baseTeamName)),
			}
		end
	end

	return nil
end

function MatchAnnouncementService.FireAnnouncement(Constants, message)
	if type(message) ~= "string" or message == "" then
		return false
	end

	local remotes = getOrCreateRemotesFolder(Constants.Remotes.FolderName)
	local matchEvent = getOrCreateRemoteEvent(remotes, Constants.Remotes.MatchEvent)
	matchEvent:FireAllClients("combat_announcement", {
		Message = message,
	})
	return true
end

function MatchAnnouncementService.AnnounceHeroKill(Constants, killerActor, victimActor)
	local killer = MatchAnnouncementService.DescribeActor(Constants, killerActor)
	local victim = MatchAnnouncementService.DescribeActor(Constants, victimActor)
	if not killer or not victim then
		return false
	end

	return MatchAnnouncementService.FireAnnouncement(Constants, ("%s killed %s"):format(killer.Label, victim.Label))
end

function MatchAnnouncementService.AnnounceTowerDestroyed(Constants, killerActor, tower)
	local killer = MatchAnnouncementService.DescribeActor(Constants, killerActor)
	if not killer or not tower or not tower:IsA("BasePart") then
		return false
	end

	return MatchAnnouncementService.FireAnnouncement(Constants, ("%s destroyed a defense tower"):format(killer.Label))
end

return MatchAnnouncementService
