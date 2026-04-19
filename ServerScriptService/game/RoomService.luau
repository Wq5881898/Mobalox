local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local RoomService = {}

local started = false
local roomCounter = 0
local roomsById = {}
local playerRoomByUserId = {}
local roomByOwnerUserId = {}
local remotesFolder = nil
local countdownTokenByRoomId = {}
local emptyRoomDestroyTokenByRoomId = {}
local lastGetStateInRoomByUserId = {}
local activeBattleMatchId = nil
local activeBattleRegistryKey = nil
local activeBattleReservedServerAccessCode = nil
local activeBattlePrivateServerId = nil
local directoryHeartbeatThreadStarted = false
local lastLoggedPlayingDirectoryFetchCount = nil
local broadcastRoomEvent
local isUserMemberOfRoom
local normalizeRoomOwnerMapping
local markSlotAsAi
local cancelCountdown
local syncActiveBattleDirectoryEntry
local getEmptyRoomDestroyDelay
local getConnectedHumanMemberCount
local findActivePlayingRoom

local function getConfiguredPlaceId(value)
	local placeId = tonumber(value)
	if not placeId or placeId <= 0 then
		return nil
	end
	return placeId
end

local function getLobbyPlaceId(Constants)
	return getConfiguredPlaceId(Constants.Rooms and Constants.Rooms.LobbyPlaceId)
end

local function getBattlePlaceId(Constants)
	return getConfiguredPlaceId(Constants.Rooms and Constants.Rooms.BattlePlaceId)
end

local function isBattlePlace(Constants)
	local battlePlaceId = getBattlePlaceId(Constants)
	return battlePlaceId ~= nil and game.PlaceId == battlePlaceId
end

local function isLobbyPlace(Constants)
	local lobbyPlaceId = getLobbyPlaceId(Constants)
	return lobbyPlaceId ~= nil and game.PlaceId == lobbyPlaceId
end

local function shouldUseBattlePlaceTeleport(Constants)
	return Constants.Rooms
		and Constants.Rooms.Enabled == true
		and Constants.Rooms.UseBattlePlaceTeleport == true
		and getLobbyPlaceId(Constants) ~= nil
		and getBattlePlaceId(Constants) ~= nil
end

local function shouldUseStudioTeleportFallback(Constants)
	return RunService:IsStudio() and Constants.Rooms and Constants.Rooms.AllowStudioTeleportFallback == true
end

local function logTeleport(message)
	print(("[RoomTeleport] %s"):format(message))
end

local function logRoom(message)
	print(("[RoomFlow] %s"):format(message))
end

local function getCurrentMatchId()
	return tostring(activeBattleMatchId or "-")
end

local function getGlobalBattleDirectoryEnabled(Constants)
	return Constants.Rooms and Constants.Rooms.UseGlobalBattleDirectory == true
end

local function getGlobalBattleDirectoryMapName(Constants)
	return tostring(Constants.Rooms and Constants.Rooms.GlobalBattleDirectoryMapName or "GlobalBattleRoomsV1")
end

local function getGlobalBattleDirectoryEntryTtl(Constants)
	local ttlSeconds = getEmptyRoomDestroyDelay(Constants)
	if ttlSeconds < 30 then
		ttlSeconds = 30
	end
	return ttlSeconds
end

local function getGlobalBattleDirectoryHeartbeat(Constants)
	local heartbeatSeconds = math.max(5, math.floor(getGlobalBattleDirectoryEntryTtl(Constants) / 3))
	if heartbeatSeconds < 5 then
		heartbeatSeconds = 5
	end
	return heartbeatSeconds
end

local function getGlobalBattleDirectoryFetchLimit(Constants)
	local limit = tonumber(Constants.Rooms and Constants.Rooms.BattleDirectoryFetchLimit) or 50
	if limit < 1 then
		limit = 1
	end
	return math.floor(limit)
end

local function getGlobalBattleDirectoryMap(Constants)
	if not getGlobalBattleDirectoryEnabled(Constants) then
		return nil
	end
	return MemoryStoreService:GetSortedMap(getGlobalBattleDirectoryMapName(Constants))
end

local function buildGlobalBattleDirectoryRoomId(matchId)
	return ("battle:%s"):format(tostring(matchId or "unknown"))
end

function RoomService.GetPlaceRole(Constants)
	if isBattlePlace(Constants) then
		return "battle"
	end
	if isLobbyPlace(Constants) then
		return "lobby"
	end
	return "shared"
end

local function updateGlobalRoomMatchActive(Constants)
	local isAnyPlaying = false
	local aiSlotCount = 0
	local aiRedSlotCount = 0
	local aiBlueSlotCount = 0
	for _, room in roomsById do
		if room.Status == "playing" then
			isAnyPlaying = true
			for _, slot in room.Slots do
				if slot.ControllerType == "AI" then
					aiSlotCount += 1
					if slot.Team == "Red" then
						aiRedSlotCount += 1
					elseif slot.Team == "Blue" then
						aiBlueSlotCount += 1
					end
				end
			end
		end
	end
	Workspace:SetAttribute("RoomMatchActive", isAnyPlaying)
	Workspace:SetAttribute("RoomAiSlots", aiSlotCount)
	Workspace:SetAttribute("RoomAiRedSlots", aiRedSlotCount)
	Workspace:SetAttribute("RoomAiBlueSlots", aiBlueSlotCount)
	syncActiveBattleDirectoryEntry(Constants)
end

local function registerPlayerAsRoomSpectator(Constants, room, player, reason)
	if not room or not player then
		return false
	end

	local userId = player.UserId
	local slot = findSlotByUserId(room, userId)
	local changed = false

	if playerRoomByUserId[userId] ~= room.RoomId then
		playerRoomByUserId[userId] = room.RoomId
		changed = true
	end

	if slot then
		if room.Spectators[userId] then
			room.Spectators[userId] = nil
			changed = true
		end
	else
		if room.Spectators[userId] ~= true then
			room.Spectators[userId] = true
			changed = true
		end
	end

	cancelEmptyRoomDestroy(room)

	if changed then
		normalizeRoomOwnerMapping(room)
		updateGlobalRoomMatchActive(Constants)
		if roomsById[room.RoomId] == room then
			broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
		end
		logRoom(
			("spectator register player=%s roomId=%s status=%s reason=%s"):format(
				tostring(userId),
				tostring(room.RoomId),
				tostring(room.Status),
				tostring(reason)
			)
		)
	end

	return true
end

getEmptyRoomDestroyDelay = function(Constants)
	local delaySeconds = Constants.Rooms and Constants.Rooms.EmptyRoomDestroyDelay
	delaySeconds = tonumber(delaySeconds) or 60
	if delaySeconds < 1 then
		delaySeconds = 1
	end
	return delaySeconds
end

local function getOrCreateFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if folder and folder:IsA("Folder") then
		return folder
	end

	folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function getOrCreateRemoteFunction(parent, name)
	local remote = parent:FindFirstChild(name)
	if remote and remote:IsA("RemoteFunction") then
		return remote
	end

	if remote then
		remote:Destroy()
	end

	remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function getOrCreateRemoteEvent(parent, name)
	local remote = parent:FindFirstChild(name)
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end

	if remote then
		remote:Destroy()
	end

	remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function makeSlotId(teamName, slotIndex)
	return ("%s_%d"):format(teamName, slotIndex)
end

local function buildEmptySlots(Constants, teamSize)
	local slots = {}
	for _, teamName in { Constants.Teams.Red, Constants.Teams.Blue } do
		for slotIndex = 1, teamSize do
			table.insert(slots, {
				SlotId = makeSlotId(teamName, slotIndex),
				Team = teamName,
				SlotIndex = slotIndex,
				ControllerType = "Empty",
				PlayerUserId = nil,
				PlayerName = nil,
				HeroArchetype = nil,
				Level = Constants.Heroes.StartingLevel or 1,
				Experience = Constants.Heroes.StartingExperience or 0,
				SkillLevels = {},
				Joinable = false,
			})
		end
	end
	return slots
end

local function cloneSkillLevels(slot)
	local cloned = {}
	for abilityKey, level in slot.SkillLevels do
		cloned[abilityKey] = level
	end
	return cloned
end

local function findRoomByPlayer(player)
	if not player then
		return nil
	end

	local roomId = playerRoomByUserId[player.UserId]
	local room = roomId and roomsById[roomId] or nil
	if room and isUserMemberOfRoom(room, player.UserId) then
		return room
	end
	if room then
		playerRoomByUserId[player.UserId] = nil
		if room.OwnerUserId == player.UserId then
			roomByOwnerUserId[player.UserId] = nil
			room.OwnerUserId = nil
			normalizeRoomOwnerMapping(room)
		end
	end

	-- Self-heal: fallback scan in case mapping table got out of sync.
	for _, candidateRoom in roomsById do
		if isUserMemberOfRoom(candidateRoom, player.UserId) then
			playerRoomByUserId[player.UserId] = candidateRoom.RoomId
			return candidateRoom
		end
	end

	playerRoomByUserId[player.UserId] = nil
	if roomByOwnerUserId[player.UserId] and not room then
		roomByOwnerUserId[player.UserId] = nil
	end
	return nil
end

local function findRoomById(roomId)
	return roomId and roomsById[roomId] or nil
end

local function findSlotByUserId(room, userId)
	if not room then
		return nil
	end

	for _, slot in room.Slots do
		if slot.PlayerUserId == userId then
			return slot
		end
	end

	return nil
end

isUserMemberOfRoom = function(room, userId)
	if not room or not userId then
		return false
	end
	if room.OwnerUserId == userId then
		return true
	end
	if room.Spectators and room.Spectators[userId] then
		return true
	end
	return findSlotByUserId(room, userId) ~= nil
end

normalizeRoomOwnerMapping = function(room)
	if not room then
		return
	end
	local ownerUserId = room.OwnerUserId
	if ownerUserId and not isUserMemberOfRoom(room, ownerUserId) then
		roomByOwnerUserId[ownerUserId] = nil
		room.OwnerUserId = nil
	end
	if room.OwnerUserId then
		return
	end
	for _, candidateSlot in room.Slots do
		if candidateSlot.ControllerType == "Player" and candidateSlot.PlayerUserId then
			room.OwnerUserId = candidateSlot.PlayerUserId
			roomByOwnerUserId[candidateSlot.PlayerUserId] = room.RoomId
			return
		end
	end

	-- Deterministic spectator fallback to avoid non-deterministic owner assignment.
	local chosenSpectatorUserId = nil
	for spectatorUserId in room.Spectators do
		local numericUserId = tonumber(spectatorUserId)
		if numericUserId then
			if not chosenSpectatorUserId or numericUserId < chosenSpectatorUserId then
				chosenSpectatorUserId = numericUserId
			end
		elseif not chosenSpectatorUserId then
			chosenSpectatorUserId = spectatorUserId
		end
	end
	if chosenSpectatorUserId then
		room.OwnerUserId = chosenSpectatorUserId
		roomByOwnerUserId[chosenSpectatorUserId] = room.RoomId
		return
	end
end

local function countHumanPlayersByTeam(room, teamName)
	local count = 0
	for _, slot in room.Slots do
		if slot.Team == teamName and slot.ControllerType == "Player" then
			count += 1
		end
	end
	return count
end

local function countOccupiedSlots(room)
	local count = 0
	for _, slot in room.Slots do
		if slot.ControllerType ~= "Empty" then
			count += 1
		end
	end
	return count
end

local function resolveHeroSelectionRule(Constants, ruleName)
	local rules = Constants.Rooms and Constants.Rooms.HeroSelectionRules or nil
	local defaultRule = rules and rules.None or "none"
	if type(ruleName) ~= "string" or ruleName == "" then
		return defaultRule
	end
	if rules then
		for _, candidateRule in rules do
			if candidateRule == ruleName then
				return candidateRule
			end
		end
	end
	return defaultRule
end

local function roomHasAnySelectedPlayerHero(room)
	if not room then
		return false
	end
	for _, slot in room.Slots do
		if slot.ControllerType == "Player"
			and type(slot.HeroArchetype) == "string"
			and slot.HeroArchetype ~= ""
		then
			return true
		end
	end
	return false
end

local function isHeroSelectionRuleLocked(room)
	return roomHasAnySelectedPlayerHero(room)
end

local function isHeroSelectableForTeam(Constants, room, teamName, heroArchetype, ignoreUserId)
	if not room then
		return false
	end

	local rules = Constants.Rooms and Constants.Rooms.HeroSelectionRules or nil
	local rule = resolveHeroSelectionRule(Constants, room.HeroSelectionRule)
	if not rules or rule == rules.None then
		return true
	end

	for _, slot in room.Slots do
		if slot.ControllerType == "Player"
			and slot.PlayerUserId ~= ignoreUserId
			and slot.HeroArchetype == heroArchetype
		then
			if rule == rules.GlobalUnique then
				return false
			end
			if rule == rules.TeamUnique and slot.Team == teamName then
				return false
			end
		end
	end

	return true
end

local function getRoomSummary(room)
	local waitingCount = 0
	local playerCount = 0
	local aiCount = 0
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" then
			playerCount += 1
			waitingCount += 1
		elseif slot.ControllerType == "AI" then
			aiCount += 1
			waitingCount += 1
		end
	end

	return {
		RoomId = room.RoomId,
		RoomName = room.RoomName,
		Status = room.Status,
		ModeKey = room.ModeKey,
		ModeLabel = room.ModeLabel,
		TeamSize = room.TeamSize,
		OwnerUserId = room.OwnerUserId,
		PlayerCount = playerCount,
		AiCount = aiCount,
		OccupiedCount = waitingCount,
		Capacity = room.TeamSize * 2,
		CountdownEndsAt = room.CountdownEndsAt,
		StartedAt = room.StartedAt,
		EndedAt = room.EndedAt,
		Winner = room.Winner,
		HeroSelectionRule = type(room.HeroSelectionRule) == "string" and room.HeroSelectionRule or "none",
		HeroSelectionRuleLocked = isHeroSelectionRuleLocked(room),
		Joinable = room.Status == "waiting" or room.Status == "playing",
		DirectorySource = "local",
	}
end

local function buildGlobalBattleDirectorySummary(room)
	local summary = getRoomSummary(room)
	local connectedHumanCount = getConnectedHumanMemberCount(room)
	summary.RoomId = buildGlobalBattleDirectoryRoomId(activeBattleMatchId)
	summary.LocalRoomId = room.RoomId
	summary.MatchId = activeBattleMatchId
	summary.ConnectedHumanCount = connectedHumanCount
	summary.Joinable = connectedHumanCount > 0 and type(activeBattleReservedServerAccessCode) == "string" and activeBattleReservedServerAccessCode ~= ""
	summary.DirectorySource = "battle_registry"
	summary.PlaceId = game.PlaceId
	summary.JobId = game.JobId
	summary.ReservedServerAccessCode = activeBattleReservedServerAccessCode
	summary.PrivateServerId = activeBattlePrivateServerId
	summary.LastHeartbeatAt = Workspace:GetServerTimeNow()
	return summary
end

syncActiveBattleDirectoryEntry = function(Constants)
	if not isBattlePlace(Constants) or not getGlobalBattleDirectoryEnabled(Constants) then
		return
	end

	local map = getGlobalBattleDirectoryMap(Constants)
	if not map then
		return
	end

	local activeRoom = nil
	for _, room in roomsById do
		if room.Status == "playing" then
			activeRoom = room
			break
		end
	end

	if activeRoom and activeBattleMatchId and getConnectedHumanMemberCount(activeRoom) > 0 then
		local key = buildGlobalBattleDirectoryRoomId(activeBattleMatchId)
		local summary = buildGlobalBattleDirectorySummary(activeRoom)
		local ok, err = pcall(function()
			map:SetAsync(
				key,
				summary,
				getGlobalBattleDirectoryEntryTtl(Constants),
				tonumber(summary.StartedAt) or Workspace:GetServerTimeNow()
			)
		end)
		if ok then
			activeBattleRegistryKey = key
			logRoom(
				("directory set key=%s roomId=%s matchId=%s humans=%s joinable=%s"):format(
					tostring(key),
					tostring(activeRoom.RoomId),
					getCurrentMatchId(),
					tostring(summary.ConnectedHumanCount),
					tostring(summary.Joinable)
				)
			)
		else
			logTeleport(("battle directory set failed key=%s err=%s"):format(tostring(key), tostring(err)))
		end
		return
	end

	if activeBattleRegistryKey then
		local key = activeBattleRegistryKey
		activeBattleRegistryKey = nil
		activeBattleReservedServerAccessCode = nil
		activeBattlePrivateServerId = nil
		logRoom(("directory remove key=%s matchId=%s"):format(tostring(key), getCurrentMatchId()))
		local ok, err = pcall(function()
			map:RemoveAsync(key)
		end)
		if not ok then
			logTeleport(("battle directory remove failed key=%s err=%s"):format(tostring(key), tostring(err)))
		end
	end
end

local function fetchGlobalBattleDirectorySummaries(Constants)
	if isBattlePlace(Constants) or not getGlobalBattleDirectoryEnabled(Constants) then
		return {}
	end

	local map = getGlobalBattleDirectoryMap(Constants)
	if not map then
		return {}
	end

	local ok, entriesOrErr = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Descending, getGlobalBattleDirectoryFetchLimit(Constants))
	end)
	if not ok then
		logTeleport(("battle directory fetch failed err=%s"):format(tostring(entriesOrErr)))
		return {}
	end

	local summaries = {}
	for _, entry in entriesOrErr do
		local value = entry.value
		if type(value) == "table" and value.Status == "playing" and (tonumber(value.ConnectedHumanCount) or 0) > 0 then
			value.Joinable = type(value.ReservedServerAccessCode) == "string" and value.ReservedServerAccessCode ~= ""
			value.DirectorySource = "battle_registry"
			if not value.RoomId then
				value.RoomId = tostring(entry.key)
			end
			table.insert(summaries, value)
		end
	end

	if lastLoggedPlayingDirectoryFetchCount ~= #summaries then
		lastLoggedPlayingDirectoryFetchCount = #summaries
		logRoom(("directory fetch count=%s status=playing placeRole=%s"):format(
			tostring(#summaries),
			tostring(RoomService.GetPlaceRole(Constants))
		))
	end

	return summaries
end

local function getGlobalBattleDirectorySummaryByRoomId(Constants, roomId)
	if isBattlePlace(Constants) or not getGlobalBattleDirectoryEnabled(Constants) then
		return nil
	end

	local map = getGlobalBattleDirectoryMap(Constants)
	if not map then
		return nil
	end

	local ok, valueOrErr = pcall(function()
		return map:GetAsync(tostring(roomId))
	end)
	if not ok then
		logTeleport(("battle directory get failed roomId=%s err=%s"):format(tostring(roomId), tostring(valueOrErr)))
		return nil
	end
	if type(valueOrErr) ~= "table" then
		return nil
	end

	valueOrErr.RoomId = tostring(valueOrErr.RoomId or roomId)
	if (tonumber(valueOrErr.ConnectedHumanCount) or 0) <= 0 then
		return nil
	end
	valueOrErr.Joinable = type(valueOrErr.ReservedServerAccessCode) == "string" and valueOrErr.ReservedServerAccessCode ~= ""
	valueOrErr.DirectorySource = "battle_registry"
	return valueOrErr
end

local function getRoomDetails(room)
	local slots = {}
	for _, slot in room.Slots do
		table.insert(slots, {
			SlotId = slot.SlotId,
			Team = slot.Team,
			SlotIndex = slot.SlotIndex,
			ControllerType = slot.ControllerType,
			PlayerUserId = slot.PlayerUserId,
			PlayerName = slot.PlayerName,
			HeroArchetype = slot.HeroArchetype,
			Level = slot.Level,
			Experience = slot.Experience,
			Joinable = slot.Joinable == true,
		})
	end

	table.sort(slots, function(a, b)
		if a.Team ~= b.Team then
			return a.Team < b.Team
		end
		return a.SlotIndex < b.SlotIndex
	end)

	return {
		Summary = getRoomSummary(room),
		Slots = slots,
		SpectatorUserIds = room.Spectators,
	}
end

broadcastRoomEvent = function(Constants, eventType, payload)
	local remote = remotesFolder and remotesFolder:FindFirstChild(Constants.Remotes.BattleRoomEvent)
	if remote and remote:IsA("RemoteEvent") then
		remote:FireAllClients(eventType, payload)
	end
end

getConnectedHumanMemberCount = function(room)
	if not room then
		return 0
	end

	local count = 0
	for _, player in Players:GetPlayers() do
		if isUserMemberOfRoom(room, player.UserId) then
			count += 1
		end
	end
	return count
end

local function cancelEmptyRoomDestroy(room)
	if not room then
		return
	end
	emptyRoomDestroyTokenByRoomId[room.RoomId] = nil
end

local function destroyRoom(Constants, room, reason)
	if not room or roomsById[room.RoomId] ~= room then
		return
	end
	logRoom(
		("destroy roomId=%s status=%s owner=%s reason=%s placeRole=%s matchId=%s"):format(
			tostring(room.RoomId),
			tostring(room.Status),
			tostring(room.OwnerUserId),
			tostring(reason),
			tostring(RoomService.GetPlaceRole(Constants)),
			getCurrentMatchId()
		)
	)

	cancelEmptyRoomDestroy(room)
	countdownTokenByRoomId[room.RoomId] = nil

	if room.OwnerUserId then
		roomByOwnerUserId[room.OwnerUserId] = nil
	end

	for _, slot in room.Slots do
		if slot.ControllerType == "Player" and slot.PlayerUserId then
			playerRoomByUserId[slot.PlayerUserId] = nil
		end
	end

	for spectatorUserId in room.Spectators do
		playerRoomByUserId[spectatorUserId] = nil
	end

	roomsById[room.RoomId] = nil
	updateGlobalRoomMatchActive(Constants)
	broadcastRoomEvent(Constants, "room_removed", {
		RoomId = room.RoomId,
		Reason = reason,
	})
end

local function ensureEmptyRoomDestroySchedule(Constants, room)
	if not room or roomsById[room.RoomId] ~= room then
		return
	end

	if getConnectedHumanMemberCount(room) > 0 then
		logRoom(
			("empty-destroy cancel roomId=%s connectedHumans=%s status=%s"):format(
				tostring(room.RoomId),
				tostring(getConnectedHumanMemberCount(room)),
				tostring(room.Status)
			)
		)
		cancelEmptyRoomDestroy(room)
		return
	end

	if room.Status == "finished" then
		logRoom(("empty-destroy immediate roomId=%s reason=finished_empty"):format(tostring(room.RoomId)))
		destroyRoom(Constants, room, "finished_empty")
		return
	end

	if emptyRoomDestroyTokenByRoomId[room.RoomId] then
		logRoom(("empty-destroy already_scheduled roomId=%s"):format(tostring(room.RoomId)))
		return
	end

	local delaySeconds = getEmptyRoomDestroyDelay(Constants)
	local token = ("%s:%s"):format(tostring(room.RoomId), tostring(os.clock()))
	emptyRoomDestroyTokenByRoomId[room.RoomId] = token
	logRoom(
		("empty-destroy scheduled roomId=%s delay=%ss status=%s placeRole=%s matchId=%s"):format(
			tostring(room.RoomId),
			tostring(delaySeconds),
			tostring(room.Status),
			tostring(RoomService.GetPlaceRole(Constants)),
			getCurrentMatchId()
		)
	)

	task.delay(delaySeconds, function()
		if emptyRoomDestroyTokenByRoomId[room.RoomId] ~= token then
			return
		end
		emptyRoomDestroyTokenByRoomId[room.RoomId] = nil

		local liveRoom = roomsById[room.RoomId]
		if not liveRoom then
			logRoom(("empty-destroy skipped roomId=%s reason=room_missing"):format(tostring(room.RoomId)))
			return
		end
		if getConnectedHumanMemberCount(liveRoom) > 0 then
			logRoom(
				("empty-destroy skipped roomId=%s reason=humans_returned connectedHumans=%s"):format(
					tostring(liveRoom.RoomId),
					tostring(getConnectedHumanMemberCount(liveRoom))
				)
			)
			return
		end

		logRoom(("empty-destroy firing roomId=%s"):format(tostring(liveRoom.RoomId)))
		destroyRoom(Constants, liveRoom, "empty_timeout")
	end)
end

function RoomService.MarkActiveBattleFinished(Constants, winner)
	local activeRoom = findActivePlayingRoom()
	if not activeRoom then
		return false, "room_not_found"
	end

	if activeRoom.Status == "finished" then
		return true, activeRoom
	end

	activeRoom.Status = "finished"
	activeRoom.Winner = winner
	activeRoom.EndedAt = Workspace:GetServerTimeNow()
	cancelCountdown(activeRoom)
	logRoom(
		("match finished roomId=%s winner=%s placeRole=%s matchId=%s connectedHumans=%s"):format(
			tostring(activeRoom.RoomId),
			tostring(winner),
			tostring(RoomService.GetPlaceRole(Constants)),
			getCurrentMatchId(),
			tostring(getConnectedHumanMemberCount(activeRoom))
		)
	)
	updateGlobalRoomMatchActive(Constants)
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(activeRoom))
	ensureEmptyRoomDestroySchedule(Constants, activeRoom)
	return true, activeRoom
end

markSlotAsAi = function(Constants, slot)
	slot.ControllerType = "AI"
	slot.PlayerUserId = nil
	slot.PlayerName = "AI"
	local fallbackHero = slot.LastKnownHeroArchetype
	fallbackHero = Constants.ResolveHeroArchetypeName(fallbackHero)
	if not fallbackHero or not Constants.HeroArchetypes[fallbackHero] then
		fallbackHero = Constants.Rooms.DefaultAiHeroArchetype
	end
	slot.HeroArchetype = Constants.ResolveHeroArchetypeName(slot.HeroArchetype)
	if not slot.HeroArchetype or not Constants.HeroArchetypes[slot.HeroArchetype] then
		slot.HeroArchetype = fallbackHero
	end
	slot.Joinable = true
end

local function snapshotPlayerProgressToSlot(Constants, player, slot)
	if not player or not slot then
		return
	end

	slot.HeroArchetype = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
		or Constants.ResolveHeroArchetypeName(slot.HeroArchetype)
		or Constants.Rooms.DefaultAiHeroArchetype
	slot.LastKnownHeroArchetype = slot.HeroArchetype
	slot.Level = player:GetAttribute("HeroLevel") or slot.Level or (Constants.Heroes.StartingLevel or 1)
	slot.Experience = player:GetAttribute("HeroExperience") or slot.Experience or (Constants.Heroes.StartingExperience or 0)
	slot.SkillLevels = {}
	for _, abilityKey in Constants.AbilityKeys do
		slot.SkillLevels[abilityKey] = player:GetAttribute("AbilityLevel_" .. abilityKey) or 0
	end
end

local function applySlotToPlayer(Constants, player, slot)
	if not player or not slot then
		return
	end

	player:SetAttribute("SelectedTeam", slot.Team)
	player:SetAttribute("TeamSide", slot.Team)
	player:SetAttribute("TeamSelectionLocked", true)
	player:SetAttribute("HeroSelectionLocked", true)
	player:SetAttribute("HeroSelectionEndsAt", 0)

	local heroArchetype = Constants.ResolveHeroArchetypeName(slot.HeroArchetype)
		or Constants.Rooms.DefaultAiHeroArchetype
		or Constants.Heroes.DefaultArchetype
	player:SetAttribute("HeroArchetype", heroArchetype)

	player:SetAttribute("HeroLevel", slot.Level or (Constants.Heroes.StartingLevel or 1))
	player:SetAttribute("HeroExperience", slot.Experience or (Constants.Heroes.StartingExperience or 0))
	for _, abilityKey in Constants.AbilityKeys do
		local skillLevel = slot.SkillLevels and slot.SkillLevels[abilityKey] or nil
		if skillLevel == nil then
			skillLevel = abilityKey == Constants.AbilityKeys.R and 0 or 1
		end
		player:SetAttribute("AbilityLevel_" .. abilityKey, skillLevel)
		player:SetAttribute("CooldownEnd_" .. abilityKey, 0)
	end

	player:LoadCharacter()
end

local function cloneRoomSlotForTeleport(slot)
	local clonedSkillLevels = {}
	for abilityKey, level in slot.SkillLevels or {} do
		clonedSkillLevels[abilityKey] = level
	end

	return {
		SlotId = slot.SlotId,
		Team = slot.Team,
		SlotIndex = slot.SlotIndex,
		ControllerType = slot.ControllerType,
		PlayerUserId = slot.PlayerUserId,
		PlayerName = slot.PlayerName,
		HeroArchetype = slot.HeroArchetype,
		LastKnownHeroArchetype = slot.LastKnownHeroArchetype,
		Level = slot.Level,
		Experience = slot.Experience,
		SkillLevels = clonedSkillLevels,
		Joinable = slot.Joinable == true,
	}
end

local function getOrCreateBattleMatchId(room)
	if type(room.BattleMatchId) ~= "string" or room.BattleMatchId == "" then
		room.BattleMatchId = HttpService:GenerateGUID(false)
	end
	return room.BattleMatchId
end

local function buildBattleTeleportPayload(Constants, room)
	local slots = {}
	for _, slot in room.Slots do
		table.insert(slots, cloneRoomSlotForTeleport(slot))
	end

	local humanUserIds = {}
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" and slot.PlayerUserId then
			table.insert(humanUserIds, slot.PlayerUserId)
		end
	end

	table.sort(humanUserIds, function(a, b)
		return tonumber(a) < tonumber(b)
	end)

	return {
		Flow = "RoomBattleV1",
		Version = tonumber(Constants.Rooms and Constants.Rooms.BattleTeleportDataVersion) or 1,
		MatchId = getOrCreateBattleMatchId(room),
		LobbyPlaceId = getLobbyPlaceId(Constants),
		BattlePlaceId = getBattlePlaceId(Constants),
		Room = {
			RoomId = room.RoomId,
			RoomName = room.RoomName,
			Status = "playing",
			ModeKey = room.ModeKey,
			ModeLabel = room.ModeLabel,
			TeamSize = room.TeamSize,
			OwnerUserId = room.OwnerUserId,
			CreatedAt = room.CreatedAt,
			StartedAt = Workspace:GetServerTimeNow(),
			Slots = slots,
			HumanUserIds = humanUserIds,
		},
	}
end

local function buildBattleJoinTeleportPayload(Constants, directorySummary)
	return {
		Flow = "RoomBattleJoinV1",
		Version = tonumber(Constants.Rooms and Constants.Rooms.BattleTeleportDataVersion) or 1,
		MatchId = tostring(directorySummary.MatchId or ""),
		LobbyPlaceId = getLobbyPlaceId(Constants),
		BattlePlaceId = getBattlePlaceId(Constants),
		RoomId = tostring(directorySummary.LocalRoomId or directorySummary.RoomId or ""),
		RoomName = tostring(directorySummary.RoomName or "Battle"),
	}
end

local function startRoomInCurrentServer(Constants, room)
	for _, slot in room.Slots do
		if slot.ControllerType == "Empty" then
			markSlotAsAi(Constants, slot)
		end
	end

	room.Status = "playing"
	cancelCountdown(room)
	room.StartedAt = Workspace:GetServerTimeNow()
	cancelEmptyRoomDestroy(room)
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" and slot.PlayerUserId then
			local slotPlayer = Players:GetPlayerByUserId(slot.PlayerUserId)
			if slotPlayer then
				applySlotToPlayer(Constants, slotPlayer, slot)
			end
		end
	end
	updateGlobalRoomMatchActive(Constants)
	broadcastRoomEvent(Constants, "room_started", getRoomDetails(room))
	return true, room
end

local function teleportRoomToBattle(Constants, room)
	local battlePlaceId = getBattlePlaceId(Constants)
	if not battlePlaceId then
		logTeleport(("room=%s teleport blocked: battle place id missing"):format(tostring(room and room.RoomId)))
		return false, "battle_place_not_configured"
	end

	for _, slot in room.Slots do
		if slot.ControllerType == "Empty" then
			markSlotAsAi(Constants, slot)
		end
	end

	local playersToTeleport = {}
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" and slot.PlayerUserId then
			local slotPlayer = Players:GetPlayerByUserId(slot.PlayerUserId)
			if slotPlayer then
				table.insert(playersToTeleport, slotPlayer)
			end
		end
	end

	if #playersToTeleport == 0 then
		logTeleport(("room=%s teleport blocked: no human players"):format(tostring(room and room.RoomId)))
		return false, "no_players_to_teleport"
	end

	local userIds = {}
	for _, player in playersToTeleport do
		table.insert(userIds, tostring(player.UserId))
	end
	logTeleport(
		("room=%s reserving battle server placeId=%s players=[%s]"):format(
			tostring(room.RoomId),
			tostring(battlePlaceId),
			table.concat(userIds, ",")
		)
	)

	local reservedServerAccessCode, privateServerId
	local reserveOk, reserveErr = pcall(function()
		reservedServerAccessCode, privateServerId = TeleportService:ReserveServer(battlePlaceId)
	end)
	if not reserveOk then
		logTeleport(("room=%s ReserveServer failed err=%s"):format(tostring(room.RoomId), tostring(reserveErr)))
		return false, tostring(reserveErr)
	end

	local teleportPayload = buildBattleTeleportPayload(Constants, room)
	teleportPayload.ReservedServerAccessCode = reservedServerAccessCode
	teleportPayload.PrivateServerId = privateServerId
	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerAccessCode = reservedServerAccessCode
	teleportOptions:SetTeleportData(teleportPayload)
	logTeleport(
		("room=%s dispatching TeleportAsync placeId=%s reservedServer=true matchId=%s"):format(
			tostring(room.RoomId),
			tostring(battlePlaceId),
			tostring(teleportPayload.MatchId)
		)
	)

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(battlePlaceId, playersToTeleport, teleportOptions)
	end)
	if not ok then
		logTeleport(("room=%s TeleportAsync failed err=%s"):format(tostring(room.RoomId), tostring(err)))
		return false, tostring(err)
	end
	logTeleport(("room=%s TeleportAsync dispatched to battle placeId=%s"):format(tostring(room.RoomId), tostring(battlePlaceId)))

	return true, room
end

local function getBattleTeleportDataForPlayer(player)
	if not player then
		return nil
	end

	local joinData = player:GetJoinData()
	local teleportData = joinData and joinData.TeleportData
	if type(teleportData) ~= "table" then
		return nil
	end
	if teleportData.Flow ~= "RoomBattleV1" and teleportData.Flow ~= "RoomBattleJoinV1" then
		return nil
	end
	if tonumber(teleportData.BattlePlaceId) ~= game.PlaceId then
		return nil
	end
	if teleportData.Flow == "RoomBattleV1" and (type(teleportData.Room) ~= "table" or type(teleportData.Room.Slots) ~= "table") then
		return nil
	end
	if teleportData.Flow == "RoomBattleJoinV1" and (teleportData.MatchId == nil or teleportData.RoomId == nil) then
		return nil
	end
	return teleportData
end

local function bootstrapBattleRoomFromTeleportData(Constants, teleportData)
	if teleportData.Flow == "RoomBattleJoinV1" then
		return
	end
	if not teleportData or activeBattleMatchId == teleportData.MatchId then
		if teleportData and activeBattleMatchId == teleportData.MatchId then
			logTeleport(("battle bootstrap skipped duplicate matchId=%s"):format(tostring(teleportData.MatchId)))
		end
		return
	end

	local roomData = teleportData.Room
	logTeleport(
		("battle bootstrap begin matchId=%s roomId=%s mode=%s slots=%d"):format(
			tostring(teleportData.MatchId),
			tostring(roomData.RoomId),
			tostring(roomData.ModeKey),
			#roomData.Slots
		)
	)
	local room = {
		RoomId = tostring(roomData.RoomId or "battle"),
		RoomName = tostring(roomData.RoomName or "Battle"),
		Status = "playing",
		ModeKey = tostring(roomData.ModeKey or Constants.Rooms.DefaultModeKey),
		ModeLabel = tostring(roomData.ModeLabel or roomData.ModeKey or Constants.Rooms.DefaultModeKey),
		TeamSize = tonumber(roomData.TeamSize) or 1,
		OwnerUserId = tonumber(roomData.OwnerUserId),
		CreatedAt = tonumber(roomData.CreatedAt) or Workspace:GetServerTimeNow(),
		CountdownEndsAt = nil,
		StartedAt = tonumber(roomData.StartedAt) or Workspace:GetServerTimeNow(),
		HeroSelectionRule = resolveHeroSelectionRule(Constants, roomData.HeroSelectionRule),
		Spectators = {},
		Slots = {},
	}

	for _, slotData in roomData.Slots do
		table.insert(room.Slots, {
			SlotId = slotData.SlotId,
			Team = slotData.Team,
			SlotIndex = tonumber(slotData.SlotIndex) or 1,
			ControllerType = slotData.ControllerType,
			PlayerUserId = tonumber(slotData.PlayerUserId),
			PlayerName = slotData.PlayerName,
			HeroArchetype = slotData.HeroArchetype,
			LastKnownHeroArchetype = slotData.LastKnownHeroArchetype or slotData.HeroArchetype,
			Level = tonumber(slotData.Level) or (Constants.Heroes.StartingLevel or 1),
			Experience = tonumber(slotData.Experience) or (Constants.Heroes.StartingExperience or 0),
			SkillLevels = slotData.SkillLevels or {},
			Joinable = slotData.Joinable == true,
		})
		if slotData.ControllerType == "Player" and slotData.PlayerUserId then
			playerRoomByUserId[tonumber(slotData.PlayerUserId)] = room.RoomId
		end
	end

	table.clear(roomsById)
	roomsById[room.RoomId] = room
	roomCounter = math.max(roomCounter, tonumber(room.RoomId) or roomCounter)
	activeBattleMatchId = tostring(teleportData.MatchId)
	activeBattleReservedServerAccessCode = teleportData.ReservedServerAccessCode
	activeBattlePrivateServerId = teleportData.PrivateServerId
	normalizeRoomOwnerMapping(room)
	updateGlobalRoomMatchActive(Constants)
	broadcastRoomEvent(Constants, "room_started", getRoomDetails(room))
	logTeleport(
		("battle bootstrap complete matchId=%s roomId=%s owner=%s"):format(
			tostring(activeBattleMatchId),
			tostring(room.RoomId),
			tostring(room.OwnerUserId)
		)
	)
end

local function tryInitializeBattleRoomForPlayer(Constants, player)
	if not isBattlePlace(Constants) then
		return
	end

	local teleportData = getBattleTeleportDataForPlayer(player)
	if not teleportData then
		logTeleport(("battle init player=%s no valid teleport data placeId=%s"):format(tostring(player.UserId), tostring(game.PlaceId)))
		return
	end
	logTeleport(
		("battle init player=%s matchId=%s roomId=%s"):format(
			tostring(player.UserId),
			tostring(teleportData.MatchId),
			tostring((teleportData.Room and teleportData.Room.RoomId) or teleportData.RoomId)
		)
	)

	if not activeBattleMatchId then
		bootstrapBattleRoomFromTeleportData(Constants, teleportData)
	end

	local targetRoomId = teleportData.Room and tostring(teleportData.Room.RoomId) or tostring(teleportData.RoomId or "")
	local room = findRoomById(targetRoomId)
	if not room and teleportData.Flow == "RoomBattleJoinV1" and activeBattleMatchId == tostring(teleportData.MatchId) then
		for _, candidateRoom in roomsById do
			if candidateRoom.Status == "playing" then
				room = candidateRoom
				break
			end
		end
	end
	if not room then
		if teleportData.Flow == "RoomBattleJoinV1" then
			logTeleport(("battle init player=%s active battle unavailable, returning to lobby matchId=%s"):format(
				tostring(player.UserId),
				tostring(teleportData.MatchId)
			))
			task.defer(function()
				teleportPlayerToLobby(Constants, player)
			end)
		end
		logTeleport(
			("battle init player=%s failed: room not found after bootstrap roomId=%s"):format(
				tostring(player.UserId),
				tostring(targetRoomId)
			)
		)
		return
	end

	local slot = findSlotByUserId(room, player.UserId)
	if slot then
		playerRoomByUserId[player.UserId] = room.RoomId
		room.Spectators[player.UserId] = nil
		cancelEmptyRoomDestroy(room)
		applySlotToPlayer(Constants, player, slot)
		local battleRoomEvent = remotesFolder and remotesFolder:FindFirstChild(Constants.Remotes.BattleRoomEvent)
		if battleRoomEvent and battleRoomEvent:IsA("RemoteEvent") then
			battleRoomEvent:FireClient(player, "room_started", getRoomDetails(room))
		end
		logTeleport(
			("battle init player=%s applied slot=%s hero=%s team=%s"):format(
				tostring(player.UserId),
				tostring(slot.SlotId),
				tostring(slot.HeroArchetype),
				tostring(slot.Team)
			)
		)
	else
		playerRoomByUserId[player.UserId] = room.RoomId
		room.Spectators[player.UserId] = true
		cancelEmptyRoomDestroy(room)
		local battleRoomEvent = remotesFolder and remotesFolder:FindFirstChild(Constants.Remotes.BattleRoomEvent)
		if battleRoomEvent and battleRoomEvent:IsA("RemoteEvent") then
			battleRoomEvent:FireClient(player, "room_started", getRoomDetails(room))
		end
		logTeleport(("battle init player=%s joined as spectator room=%s"):format(tostring(player.UserId), tostring(room.RoomId)))
	end
end

local function teleportPlayerToLobby(Constants, player)
	local lobbyPlaceId = getLobbyPlaceId(Constants)
	if not lobbyPlaceId then
		logTeleport(("player=%s return blocked: lobby place id missing"):format(tostring(player and player.UserId)))
		return false, "lobby_place_not_configured"
	end
	logRoom(
		("return request player=%s fromPlace=%s matchId=%s toLobby=%s"):format(
			tostring(player.UserId),
			tostring(game.PlaceId),
			getCurrentMatchId(),
			tostring(lobbyPlaceId)
		)
	)
	logTeleport(("player=%s returning to lobby placeId=%s"):format(tostring(player.UserId), tostring(lobbyPlaceId)))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(lobbyPlaceId, { player })
	end)
	if not ok then
		logTeleport(("player=%s return teleport failed err=%s"):format(tostring(player.UserId), tostring(err)))
		return false, tostring(err)
	end
	logTeleport(("player=%s return teleport dispatched placeId=%s"):format(tostring(player.UserId), tostring(lobbyPlaceId)))

	return true
end

local function teleportPlayerToActiveBattle(Constants, player, directorySummary)
	local battlePlaceId = tonumber(directorySummary and directorySummary.PlaceId) or getBattlePlaceId(Constants)
	local reservedServerAccessCode = directorySummary and directorySummary.ReservedServerAccessCode
	if not battlePlaceId or battlePlaceId <= 0 then
		return false, "battle_place_not_configured"
	end
	if type(reservedServerAccessCode) ~= "string" or reservedServerAccessCode == "" then
		return false, "battle_join_not_available"
	end

	logTeleport(
		("player=%s joining active battle roomId=%s matchId=%s placeId=%s"):format(
			tostring(player.UserId),
			tostring(directorySummary.RoomId),
			tostring(directorySummary.MatchId),
			tostring(battlePlaceId)
		)
	)
	logRoom(
		("join-remote request player=%s roomId=%s matchId=%s localRoomId=%s placeId=%s"):format(
			tostring(player.UserId),
			tostring(directorySummary.RoomId),
			tostring(directorySummary.MatchId),
			tostring(directorySummary.LocalRoomId),
			tostring(battlePlaceId)
		)
	)

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions.ReservedServerAccessCode = reservedServerAccessCode
	teleportOptions:SetTeleportData(buildBattleJoinTeleportPayload(Constants, directorySummary))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(battlePlaceId, { player }, teleportOptions)
	end)
	if not ok then
		logTeleport(("player=%s join active battle teleport failed err=%s"):format(tostring(player.UserId), tostring(err)))
		return false, tostring(err)
	end
	logRoom(
		("join-remote dispatched player=%s roomId=%s matchId=%s"):format(
			tostring(player.UserId),
			tostring(directorySummary.RoomId),
			tostring(directorySummary.MatchId)
		)
	)

	return true, {
		Summary = {
			RoomId = directorySummary.RoomId,
			RoomName = directorySummary.RoomName,
			Status = "playing",
			ModeKey = directorySummary.ModeKey,
			ModeLabel = directorySummary.ModeLabel,
			TeamSize = directorySummary.TeamSize,
		},
		Slots = {},
		TeleportingToBattle = true,
	}
end

local function getRoomPlayerCount(room)
	local count = 0
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" then
			count += 1
		end
	end
	return count
end

local function getRoomCapacity(room)
	return room.TeamSize * 2
end

findActivePlayingRoom = function()
	for _, room in roomsById do
		if room.Status == "playing" then
			return room
		end
	end
	return nil
end

local function ensureRoomSlotIntegrity(Constants, room)
	if not room then
		return
	end

	local expectedSlotsByKey = {}
	for _, teamName in { Constants.Teams.Red, Constants.Teams.Blue } do
		for slotIndex = 1, room.TeamSize do
			expectedSlotsByKey[("%s#%d"):format(teamName, slotIndex)] = true
		end
	end

	local seenSlotKeys = {}
	local normalized = {}
	for _, slot in room.Slots do
		local teamName = slot.Team
		local slotIndex = tonumber(slot.SlotIndex)
		local validTeam = teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue
		local validIndex = slotIndex and slotIndex >= 1 and slotIndex <= room.TeamSize
		local slotKey = validTeam and validIndex and ("%s#%d"):format(teamName, slotIndex) or nil
		if slotKey and not seenSlotKeys[slotKey] then
			seenSlotKeys[slotKey] = true
			slot.SlotId = makeSlotId(teamName, slotIndex)
			slot.Team = teamName
			slot.SlotIndex = slotIndex
			table.insert(normalized, slot)
		end
	end

	for _, teamName in { Constants.Teams.Red, Constants.Teams.Blue } do
		for slotIndex = 1, room.TeamSize do
			local slotKey = ("%s#%d"):format(teamName, slotIndex)
			if not seenSlotKeys[slotKey] then
				table.insert(normalized, {
					SlotId = makeSlotId(teamName, slotIndex),
					Team = teamName,
					SlotIndex = slotIndex,
					ControllerType = "Empty",
					PlayerUserId = nil,
					PlayerName = nil,
					HeroArchetype = nil,
					Level = Constants.Heroes.StartingLevel or 1,
					Experience = Constants.Heroes.StartingExperience or 0,
					SkillLevels = {},
					Joinable = false,
				})
			end
		end
	end

	table.sort(normalized, function(a, b)
		if a.Team ~= b.Team then
			return a.Team < b.Team
		end
		return (tonumber(a.SlotIndex) or 0) < (tonumber(b.SlotIndex) or 0)
	end)
	room.Slots = normalized
end

local function isRoomFullOfPlayers(room)
	return getRoomPlayerCount(room) >= getRoomCapacity(room)
end

local function areAllWaitingPlayersHeroReady(room)
	if not room then
		return false
	end
	for _, slot in room.Slots do
		if slot.ControllerType == "Player" then
			if type(slot.HeroArchetype) ~= "string" or slot.HeroArchetype == "" then
				return false
			end
		end
	end
	return true
end

cancelCountdown = function(room)
	countdownTokenByRoomId[room.RoomId] = nil
	room.CountdownEndsAt = nil
end

local function maybeAutoStartCountdown(Constants, room)
	if room.Status ~= "waiting" then
		return
	end

	if not isRoomFullOfPlayers(room) or not areAllWaitingPlayersHeroReady(room) then
		cancelCountdown(room)
		return
	end

	if room.CountdownEndsAt and countdownTokenByRoomId[room.RoomId] then
		return
	end

	local token = tostring(os.clock())
	countdownTokenByRoomId[room.RoomId] = token
	room.CountdownEndsAt = Workspace:GetServerTimeNow() + (Constants.Rooms.AutoStartCountdown or 5)
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))

	task.spawn(function()
		local waitSeconds = math.max(room.CountdownEndsAt - Workspace:GetServerTimeNow(), 0)
		if waitSeconds > 0 then
			task.wait(waitSeconds)
		end

		if countdownTokenByRoomId[room.RoomId] ~= token then
			return
		end
		countdownTokenByRoomId[room.RoomId] = nil

		if room.Status ~= "waiting" then
			return
		end
		if not isRoomFullOfPlayers(room) or not areAllWaitingPlayersHeroReady(room) then
			room.CountdownEndsAt = nil
			broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
			return
		end

		for _, slot in room.Slots do
			if slot.ControllerType == "Empty" then
				markSlotAsAi(Constants, slot)
			end
		end

		room.CountdownEndsAt = nil
		if shouldUseBattlePlaceTeleport(Constants) and isLobbyPlace(Constants) and not shouldUseStudioTeleportFallback(Constants) then
			local ok = teleportRoomToBattle(Constants, room)
			if ok then
				destroyRoom(Constants, room, "teleported_to_battle")
			else
				broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
			end
			return
		end

		startRoomInCurrentServer(Constants, room)
	end)
end

local function markSlotAsEmpty(Constants, slot)
	slot.ControllerType = "Empty"
	slot.PlayerUserId = nil
	slot.PlayerName = nil
	slot.HeroArchetype = nil
	slot.Level = Constants.Heroes.StartingLevel or 1
	slot.Experience = Constants.Heroes.StartingExperience or 0
	slot.SkillLevels = {}
	slot.Joinable = false
end

local function removePlayerFromCurrentRoom(Constants, player)
	local room = findRoomByPlayer(player)
	if not room then
		logRoom(("remove player=%s no_room placeRole=%s"):format(tostring(player and player.UserId), tostring(RoomService.GetPlaceRole(Constants))))
		return nil
	end
	logRoom(
		("remove begin player=%s roomId=%s status=%s owner=%s matchId=%s"):format(
			tostring(player.UserId),
			tostring(room.RoomId),
			tostring(room.Status),
			tostring(room.OwnerUserId),
			getCurrentMatchId()
		)
	)

	room.Spectators[player.UserId] = nil

	local slot = findSlotByUserId(room, player.UserId)
	if slot then
		if room.Status == "playing" then
			snapshotPlayerProgressToSlot(Constants, player, slot)
			markSlotAsAi(Constants, slot)
		else
			markSlotAsEmpty(Constants, slot)
		end
	end

	playerRoomByUserId[player.UserId] = nil
	if room.OwnerUserId == player.UserId then
		roomByOwnerUserId[player.UserId] = nil
		room.OwnerUserId = nil
		normalizeRoomOwnerMapping(room)
	end

	logRoom(
		("remove end player=%s roomId=%s newOwner=%s connectedHumans=%s"):format(
			tostring(player.UserId),
			tostring(room.RoomId),
			tostring(room.OwnerUserId),
			tostring(getConnectedHumanMemberCount(room))
		)
	)

	return room
end

local function scrubPlayerFromAllRooms(Constants, player)
	if not player then
		return
	end
	logRoom(("scrub begin player=%s placeRole=%s"):format(tostring(player.UserId), tostring(RoomService.GetPlaceRole(Constants))))

	local userId = player.UserId
	playerRoomByUserId[userId] = nil
	roomByOwnerUserId[userId] = nil

	for _, room in roomsById do
		local changed = false

		if room.Spectators[userId] then
			room.Spectators[userId] = nil
			changed = true
		end

		local slot = findSlotByUserId(room, userId)
		if slot then
			if room.Status == "playing" then
				markSlotAsAi(Constants, slot)
			else
				markSlotAsEmpty(Constants, slot)
			end
			changed = true
		end

		if room.OwnerUserId == userId then
			room.OwnerUserId = nil
			normalizeRoomOwnerMapping(room)
			changed = true
		end

		if changed then
			if room.Status == "waiting" then
				maybeAutoStartCountdown(Constants, room)
			end
			ensureEmptyRoomDestroySchedule(Constants, room)
			if roomsById[room.RoomId] then
				broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
			end
		end
	end

	logRoom(("scrub end player=%s"):format(tostring(player.UserId)))

end

local function resetPlayerForPlayAgain(Constants, player)
	if not player then
		return
	end

	player:SetAttribute("HeroArchetype", nil)
	player:SetAttribute("UnitHeroArchetype", nil)
	player:SetAttribute("SelectedTeam", nil)
	player:SetAttribute("TeamSide", nil)
	player:SetAttribute("TeamSelectionLocked", false)
	player:SetAttribute("HeroSelectionLocked", false)
	player:SetAttribute("HeroSelectionEndsAt", 0)

	player:SetAttribute("HeroLevel", Constants.Heroes.StartingLevel or 1)
	player:SetAttribute("HeroExperience", Constants.Heroes.StartingExperience or 0)
	player:SetAttribute("HeroExperienceToNextLevel", Constants.Heroes.ExperienceToNextLevel or 100)
	player:SetAttribute("HeroSkillPoints", 0)
	player:SetAttribute("HeroKills", 0)
	player:SetAttribute("HeroDeaths", 0)
	player:SetAttribute("HeroAssists", 0)
	player:SetAttribute("HeroDestroy", 0)
	player:SetAttribute("HeroHealingDone", 0)
	player:SetAttribute("IsRecalling", false)
	player:SetAttribute("RecallCountdown", 0)

	for _, abilityKey in Constants.AbilityKeys do
		local defaultLevel = abilityKey == Constants.AbilityKeys.R and 0 or 1
		player:SetAttribute("AbilityLevel_" .. abilityKey, defaultLevel)
		player:SetAttribute("CooldownEnd_" .. abilityKey, 0)
	end

	player:LoadCharacter()
end

local function getRoomMode(Constants, modeKey)
	local mode = Constants.Rooms.Modes[modeKey]
	if not mode then
		return nil
	end

	return {
		ModeKey = modeKey,
		ModeLabel = mode.ModeLabel,
		TeamSize = mode.TeamSize,
	}
end

function RoomService.CreateRoom(Constants, ownerPlayer, modeKey, groupedPlayers)
	if not ownerPlayer then
		return false, "invalid_owner"
	end
	if isBattlePlace(Constants) then
		return false, "lobby_only"
	end

	local mode = getRoomMode(Constants, modeKey)
	if not mode then
		return false, "invalid_mode"
	end
	logRoom(
		("create request owner=%s mode=%s placeRole=%s"):format(
			tostring(ownerPlayer.UserId),
			tostring(modeKey),
			tostring(RoomService.GetPlaceRole(Constants))
		)
	)

	local existingOwnerRoomId = roomByOwnerUserId[ownerPlayer.UserId]
	if existingOwnerRoomId then
		local existingOwnerRoom = roomsById[existingOwnerRoomId]
		if not existingOwnerRoom then
			-- Defensive cleanup for stale owner mapping.
			roomByOwnerUserId[ownerPlayer.UserId] = nil
		elseif not isUserMemberOfRoom(existingOwnerRoom, ownerPlayer.UserId) then
			roomByOwnerUserId[ownerPlayer.UserId] = nil
			if playerRoomByUserId[ownerPlayer.UserId] == existingOwnerRoomId then
				playerRoomByUserId[ownerPlayer.UserId] = nil
			end
			if existingOwnerRoom.OwnerUserId == ownerPlayer.UserId then
				existingOwnerRoom.OwnerUserId = nil
				normalizeRoomOwnerMapping(existingOwnerRoom)
			end
			ensureEmptyRoomDestroySchedule(Constants, existingOwnerRoom)
		else
			return false, "owner_has_room", getRoomDetails(existingOwnerRoom)
		end
	end

	roomCounter += 1
	local roomId = tostring(roomCounter)
	local roomName = ("%s%s"):format(Constants.Rooms.RoomNamePrefix, roomId)
	local room = {
		RoomId = roomId,
		RoomName = roomName,
		Status = "waiting",
		ModeKey = mode.ModeKey,
		ModeLabel = mode.ModeLabel,
		TeamSize = mode.TeamSize,
		-- Set owner after old-room cleanup to avoid findRoomByPlayer() matching this new room prematurely.
		OwnerUserId = nil,
		CreatedAt = Workspace:GetServerTimeNow(),
		CountdownEndsAt = nil,
		StartedAt = nil,
		BattleMatchId = nil,
		HeroSelectionRule = resolveHeroSelectionRule(Constants, nil),
		Slots = buildEmptySlots(Constants, mode.TeamSize),
		Spectators = {},
	}
	roomsById[roomId] = room

	local playersToBring = { ownerPlayer }
	if groupedPlayers then
		for _, groupedPlayer in groupedPlayers do
			if groupedPlayer and groupedPlayer ~= ownerPlayer then
				table.insert(playersToBring, groupedPlayer)
			end
		end
	end

	for _, groupedPlayer in playersToBring do
		local previousRoom = removePlayerFromCurrentRoom(Constants, groupedPlayer)
		if previousRoom and roomsById[previousRoom.RoomId] then
			if previousRoom.Status == "waiting" then
				maybeAutoStartCountdown(Constants, previousRoom)
			end
			ensureEmptyRoomDestroySchedule(Constants, previousRoom)
			broadcastRoomEvent(Constants, "room_updated", getRoomDetails(previousRoom))
		end
		playerRoomByUserId[groupedPlayer.UserId] = roomId
		room.Spectators[groupedPlayer.UserId] = true
	end
	room.OwnerUserId = ownerPlayer.UserId
	roomByOwnerUserId[ownerPlayer.UserId] = roomId
	cancelEmptyRoomDestroy(room)

	broadcastRoomEvent(Constants, "room_created", getRoomDetails(room))
	logRoom(
		("create success roomId=%s owner=%s mode=%s teamSize=%s grouped=%s"):format(
			tostring(room.RoomId),
			tostring(ownerPlayer.UserId),
			tostring(mode.ModeKey),
			tostring(mode.TeamSize),
			tostring(#playersToBring)
		)
	)
	return true, room
end

function RoomService.ListRooms(_Constants, status)
	if isBattlePlace(_Constants) then
		return {}
	end
	local result = {}
	local seenRoomIds = {}
	for _, room in roomsById do
		if not status or room.Status == status then
			local summary = getRoomSummary(room)
			table.insert(result, summary)
			seenRoomIds[summary.RoomId] = true
		end
	end
	if not status or status == "playing" then
		for _, summary in fetchGlobalBattleDirectorySummaries(_Constants) do
			if not seenRoomIds[summary.RoomId] then
				table.insert(result, summary)
				seenRoomIds[summary.RoomId] = true
			end
		end
	end

	table.sort(result, function(a, b)
		local aStartedAt = tonumber(a.StartedAt) or 0
		local bStartedAt = tonumber(b.StartedAt) or 0
		if aStartedAt ~= bStartedAt then
			return aStartedAt > bStartedAt
		end
		local aNumericRoomId = tonumber(a.LocalRoomId or a.RoomId)
		local bNumericRoomId = tonumber(b.LocalRoomId or b.RoomId)
		if aNumericRoomId and bNumericRoomId and aNumericRoomId ~= bNumericRoomId then
			return aNumericRoomId < bNumericRoomId
		end
		return tostring(a.RoomId) < tostring(b.RoomId)
	end)

	return result
end

function RoomService.JoinRoom(Constants, player, roomId)
	if isBattlePlace(Constants) then
		return false, "lobby_only"
	end
	logRoom(
		("join request player=%s roomId=%s placeRole=%s"):format(
			tostring(player.UserId),
			tostring(roomId),
			tostring(RoomService.GetPlaceRole(Constants))
		)
	)
	local room = findRoomById(roomId)
	if not room then
		local remoteBattleSummary = getGlobalBattleDirectorySummaryByRoomId(Constants, roomId)
		if remoteBattleSummary and remoteBattleSummary.Status == "playing" and remoteBattleSummary.Joinable == true then
			local previousRoom = findRoomByPlayer(player)
			logRoom(
				("join redirect_remote player=%s roomId=%s matchId=%s previousRoom=%s"):format(
					tostring(player.UserId),
					tostring(remoteBattleSummary.RoomId),
					tostring(remoteBattleSummary.MatchId),
					tostring(previousRoom and previousRoom.RoomId or nil)
				)
			)
			return teleportPlayerToActiveBattle(Constants, player, remoteBattleSummary)
		end
	end
	if not room then
		logRoom(("join failed player=%s roomId=%s reason=room_not_found"):format(tostring(player.UserId), tostring(roomId)))
		return false, "room_not_found"
	end
	if room.Status == "finished" then
		logRoom(("join failed player=%s roomId=%s reason=room_finished"):format(tostring(player.UserId), tostring(roomId)))
		return false, "room_finished"
	end

	local previousRoom = removePlayerFromCurrentRoom(Constants, player)
	if previousRoom and roomsById[previousRoom.RoomId] then
		if previousRoom.Status == "waiting" then
			maybeAutoStartCountdown(Constants, previousRoom)
		end
		ensureEmptyRoomDestroySchedule(Constants, previousRoom)
		broadcastRoomEvent(Constants, "room_updated", getRoomDetails(previousRoom))
	end
	playerRoomByUserId[player.UserId] = room.RoomId
	room.Spectators[player.UserId] = true
	normalizeRoomOwnerMapping(room)
	cancelEmptyRoomDestroy(room)
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	logRoom(
		("join success player=%s roomId=%s status=%s as=spectator connectedHumans=%s"):format(
			tostring(player.UserId),
			tostring(room.RoomId),
			tostring(room.Status),
			tostring(getConnectedHumanMemberCount(room))
		)
	)
	return true, room
end

function RoomService.SelectWaitingTeam(Constants, player, teamName)
	if isBattlePlace(Constants) then
		return false, "lobby_only"
	end
	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end
	if room.Status ~= "waiting" then
		return false, "room_not_waiting"
	end
	if teamName ~= Constants.Teams.Red and teamName ~= Constants.Teams.Blue then
		return false, "invalid_team"
	end

	local currentSlot = findSlotByUserId(room, player.UserId)
	local humanCountOnTargetTeam = countHumanPlayersByTeam(room, teamName)
	if currentSlot and currentSlot.ControllerType == "Player" and currentSlot.Team == teamName then
		humanCountOnTargetTeam -= 1
	end
	if humanCountOnTargetTeam >= room.TeamSize then
		return false, "team_full"
	end

	if currentSlot and currentSlot.ControllerType == "Player" and currentSlot.Team == teamName then
		room.Spectators[player.UserId] = nil
		cancelEmptyRoomDestroy(room)
		maybeAutoStartCountdown(Constants, room)
		broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
		return true, room
	end

	if currentSlot then
		markSlotAsEmpty(Constants, currentSlot)
	end

	local selectedSlot = nil
	for _, slot in room.Slots do
		if slot.Team == teamName and slot.ControllerType == "Empty" then
			selectedSlot = slot
			break
		end
	end

	if not selectedSlot then
		return false, "team_full"
	end

	selectedSlot.ControllerType = "Player"
	selectedSlot.PlayerUserId = player.UserId
	selectedSlot.PlayerName = player.Name
	selectedSlot.HeroArchetype = nil
	selectedSlot.LastKnownHeroArchetype = nil
	selectedSlot.Level = player:GetAttribute("HeroLevel") or (Constants.Heroes.StartingLevel or 1)
	selectedSlot.Experience = player:GetAttribute("HeroExperience") or (Constants.Heroes.StartingExperience or 0)
	selectedSlot.Joinable = false
	room.Spectators[player.UserId] = nil
	normalizeRoomOwnerMapping(room)
	cancelEmptyRoomDestroy(room)

	maybeAutoStartCountdown(Constants, room)
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	return true, room
end

function RoomService.SelectWaitingHero(Constants, player, heroArchetype)
	if isBattlePlace(Constants) then
		return false, "lobby_only"
	end
	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end
	if room.Status ~= "waiting" then
		return false, "room_not_waiting"
	end

	local currentSlot = findSlotByUserId(room, player.UserId)
	if not currentSlot or currentSlot.ControllerType ~= "Player" then
		return false, "select_team_first"
	end

	heroArchetype = Constants.ResolveHeroArchetypeName(heroArchetype)
	if not heroArchetype or not Constants.CanUseHeroArchetype(heroArchetype) then
		return false, "invalid_hero"
	end

	if not isHeroSelectableForTeam(Constants, room, currentSlot.Team, heroArchetype, player.UserId) then
		return false, "hero_unavailable"
	end

	currentSlot.HeroArchetype = heroArchetype
	currentSlot.LastKnownHeroArchetype = heroArchetype
	currentSlot.Level = player:GetAttribute("HeroLevel") or (Constants.Heroes.StartingLevel or 1)
	currentSlot.Experience = player:GetAttribute("HeroExperience") or (Constants.Heroes.StartingExperience or 0)
	room.Spectators[player.UserId] = nil
	cancelEmptyRoomDestroy(room)

	maybeAutoStartCountdown(Constants, room)
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	return true, room
end

function RoomService.SelectWaitingSlot(Constants, player, teamName, heroArchetype)
	local ok, roomOrErr = RoomService.SelectWaitingTeam(Constants, player, teamName)
	if ok ~= true then
		return ok, roomOrErr
	end
	return RoomService.SelectWaitingHero(Constants, player, heroArchetype)
end

function RoomService.SetHeroSelectionRule(Constants, player, ruleName)
	if isBattlePlace(Constants) then
		return false, "lobby_only"
	end
	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end
	if room.Status ~= "waiting" then
		return false, "room_not_waiting"
	end
	if room.OwnerUserId ~= player.UserId then
		return false, "not_owner"
	end
	if isHeroSelectionRuleLocked(room) then
		return false, "rule_locked"
	end

	local resolvedRule = resolveHeroSelectionRule(Constants, ruleName)
	room.HeroSelectionRule = resolvedRule
	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	return true, room
end

function RoomService.StartRoom(Constants, player)
	if isBattlePlace(Constants) then
		logTeleport(("start blocked in battle place player=%s placeId=%s"):format(tostring(player and player.UserId), tostring(game.PlaceId)))
		return false, "battle_room_already_running"
	end
	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end
	if room.Status ~= "waiting" then
		return false, "room_not_waiting"
	end
	if room.OwnerUserId and room.OwnerUserId ~= player.UserId then
		return false, "not_owner"
	end

	local ownerSlot = findSlotByUserId(room, player.UserId)
	local hasValidOwnerSlot = ownerSlot
		and ownerSlot.ControllerType == "Player"
		and (ownerSlot.Team == Constants.Teams.Red or ownerSlot.Team == Constants.Teams.Blue)
		and ownerSlot.HeroArchetype
		and Constants.HeroArchetypes[ownerSlot.HeroArchetype] ~= nil
	if not hasValidOwnerSlot then
		return false, "select_team_and_hero_first"
	end
	if not areAllWaitingPlayersHeroReady(room) then
		return false, "all_players_select_hero_first"
	end

	ensureRoomSlotIntegrity(Constants, room)
	logRoom(
		("start request roomId=%s owner=%s status=%s placeRole=%s"):format(
			tostring(room.RoomId),
			tostring(player.UserId),
			tostring(room.Status),
			tostring(RoomService.GetPlaceRole(Constants))
		)
	)
	logTeleport(
		("start request room=%s owner=%s placeRole=%s useTeleport=%s studioFallback=%s placeId=%s"):format(
			tostring(room.RoomId),
			tostring(player.UserId),
			tostring(RoomService.GetPlaceRole(Constants)),
			tostring(shouldUseBattlePlaceTeleport(Constants)),
			tostring(shouldUseStudioTeleportFallback(Constants)),
			tostring(game.PlaceId)
		)
	)

	if shouldUseBattlePlaceTeleport(Constants) and isLobbyPlace(Constants) and not shouldUseStudioTeleportFallback(Constants) then
		local ok, err = teleportRoomToBattle(Constants, room)
		if not ok then
			logTeleport(("start teleport failed room=%s err=%s"):format(tostring(room.RoomId), tostring(err)))
			return false, err
		end
		logTeleport(("start teleport dispatched room=%s destroying lobby room copy"):format(tostring(room.RoomId)))
		destroyRoom(Constants, room, "teleported_to_battle")
		return true, room
	end
	logTeleport(("start using in-server flow room=%s"):format(tostring(room.RoomId)))

	return startRoomInCurrentServer(Constants, room)
end

function RoomService.ClaimAiSlot(Constants, player, roomId, slotId)
	logRoom(
		("claim request player=%s roomId=%s slotId=%s placeRole=%s"):format(
			tostring(player.UserId),
			tostring(roomId),
			tostring(slotId),
			tostring(RoomService.GetPlaceRole(Constants))
		)
	)
	local room = findRoomById(roomId)
	if not room then
		return false, "room_not_found"
	end
	if room.Status ~= "playing" then
		return false, "room_not_playing"
	end

	local targetSlot = nil
	for _, slot in room.Slots do
		if slot.SlotId == slotId then
			targetSlot = slot
			break
		end
	end
	if not targetSlot then
		return false, "slot_not_found"
	end
	if targetSlot.ControllerType ~= "AI" or targetSlot.Joinable ~= true then
		return false, "slot_not_claimable"
	end

	local previousRoom = removePlayerFromCurrentRoom(Constants, player)
	if previousRoom and roomsById[previousRoom.RoomId] then
		if previousRoom.Status == "waiting" then
			maybeAutoStartCountdown(Constants, previousRoom)
		end
		ensureEmptyRoomDestroySchedule(Constants, previousRoom)
		broadcastRoomEvent(Constants, "room_updated", getRoomDetails(previousRoom))
	end
	playerRoomByUserId[player.UserId] = room.RoomId
	room.Spectators[player.UserId] = nil
	targetSlot.ControllerType = "Player"
	targetSlot.PlayerUserId = player.UserId
	targetSlot.PlayerName = player.Name
	targetSlot.Joinable = false
	targetSlot.LastKnownHeroArchetype = targetSlot.HeroArchetype
	local liveAiLevel = tonumber(Workspace:GetAttribute("AiHeroLevel"))
	if liveAiLevel and liveAiLevel > 0 then
		targetSlot.Level = math.max(tonumber(targetSlot.Level) or 0, liveAiLevel)
	end
	local liveAiArchetype = Workspace:GetAttribute("AiHeroArchetype")
	if type(liveAiArchetype) == "string" and Constants.HeroArchetypes[liveAiArchetype] then
		targetSlot.HeroArchetype = liveAiArchetype
		targetSlot.LastKnownHeroArchetype = liveAiArchetype
	end
	cancelEmptyRoomDestroy(room)
	normalizeRoomOwnerMapping(room)
	applySlotToPlayer(Constants, player, targetSlot)
	updateGlobalRoomMatchActive(Constants)

	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	logRoom(
		("claim success player=%s roomId=%s slotId=%s hero=%s team=%s"):format(
			tostring(player.UserId),
			tostring(room.RoomId),
			tostring(targetSlot.SlotId),
			tostring(targetSlot.HeroArchetype),
			tostring(targetSlot.Team)
		)
	)
	return true, getRoomDetails(room), {
		Team = targetSlot.Team,
		HeroArchetype = targetSlot.HeroArchetype,
		Level = targetSlot.Level,
		Experience = targetSlot.Experience,
		SkillLevels = cloneSkillLevels(targetSlot),
	}
end

function RoomService.LeaveRoom(Constants, player)
	logRoom(
		("leave request player=%s placeRole=%s"):format(
			tostring(player.UserId),
			tostring(RoomService.GetPlaceRole(Constants))
		)
	)
	local room = removePlayerFromCurrentRoom(Constants, player)
	if not room then
		return false, "not_in_room"
	end

	if room.Status == "waiting" then
		maybeAutoStartCountdown(Constants, room)
	end
	ensureEmptyRoomDestroySchedule(Constants, room)
	updateGlobalRoomMatchActive(Constants)
	if roomsById[room.RoomId] then
		broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	end
	logRoom(
		("leave success player=%s roomId=%s status=%s connectedHumans=%s"):format(
			tostring(player.UserId),
			tostring(room.RoomId),
			tostring(room.Status),
			tostring(getConnectedHumanMemberCount(room))
		)
	)
	return true
end

function RoomService.PlayAgain(Constants, player)
	logRoom(("play_again request player=%s placeRole=%s"):format(tostring(player.UserId), tostring(RoomService.GetPlaceRole(Constants))))
	if isBattlePlace(Constants) and shouldUseBattlePlaceTeleport(Constants) and not shouldUseStudioTeleportFallback(Constants) then
		return teleportPlayerToLobby(Constants, player)
	end

	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end

	local modeKey = room.ModeKey or "1v1"
	local previousTeam = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
	local previousHeroArchetype = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
		or Constants.Heroes.DefaultArchetype

	local leaveOk, leaveErr = RoomService.LeaveRoom(Constants, player)
	if leaveOk ~= true then
		return false, leaveErr
	end

	resetPlayerForPlayAgain(Constants, player)

	local createOk, createdRoom, createExtra = RoomService.CreateRoom(Constants, player, modeKey, {})
	if createOk ~= true then
		return false, createdRoom, createExtra
	end

	local finalRoom = createdRoom
	if (previousTeam == Constants.Teams.Red or previousTeam == Constants.Teams.Blue)
		and previousHeroArchetype
		and Constants.HeroArchetypes[previousHeroArchetype]
	then
		local selectOk, selectedRoom = RoomService.SelectWaitingSlot(Constants, player, previousTeam, previousHeroArchetype)
		if selectOk == true then
			finalRoom = selectedRoom
		end
	end

	return true, getRoomDetails(finalRoom), {
		ModeKey = modeKey,
		Team = previousTeam,
		HeroArchetype = previousHeroArchetype,
	}
end

function RoomService.RestartBattle(Constants, player)
	logRoom(("restart request player=%s placeRole=%s"):format(tostring(player.UserId), tostring(RoomService.GetPlaceRole(Constants))))
	if isBattlePlace(Constants) and shouldUseBattlePlaceTeleport(Constants) and not shouldUseStudioTeleportFallback(Constants) then
		return teleportPlayerToLobby(Constants, player)
	end

	local room = findRoomByPlayer(player)
	if not room then
		return false, "not_in_room"
	end

	local leaveOk, leaveErr = RoomService.LeaveRoom(Constants, player)
	if leaveOk ~= true then
		return false, leaveErr
	end

	scrubPlayerFromAllRooms(Constants, player)
	resetPlayerForPlayAgain(Constants, player)
	return true
end

local function createRemotes(Constants)
	remotesFolder = getOrCreateFolder(ReplicatedStorage, Constants.Remotes.FolderName)
	local battleRoomEvent = getOrCreateRemoteEvent(remotesFolder, Constants.Remotes.BattleRoomEvent)
	local requestCreateBattle = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestCreateBattle)
	local requestListBattles = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestListBattles)
	local requestJoinBattle = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestJoinBattle)
	local requestLeaveBattle = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestLeaveBattle)
	local requestSelectBattleTeam = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestSelectBattleTeam)
	local requestSelectBattleHero = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestSelectBattleHero)
	local requestSetBattleHeroRule = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestSetBattleHeroRule)
	local requestStartBattle = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestStartBattle)
	local requestClaimAiSlot = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestClaimAiSlot)
	local requestGetBattleState = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestGetBattleState)
	local requestPlayAgain = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestPlayAgain)
	local requestRestartBattle = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestRestartBattle)

	requestCreateBattle.OnServerInvoke = function(player, modeKey, groupedUserIds)
		local groupedPlayers = {}
		if type(groupedUserIds) == "table" then
			for _, userId in groupedUserIds do
				local candidate = Players:GetPlayerByUserId(tonumber(userId))
				if candidate then
					table.insert(groupedPlayers, candidate)
				end
			end
		end
		local ok, result, extra = RoomService.CreateRoom(Constants, player, modeKey, groupedPlayers)
		if not ok then
			return ok, result, extra
		end
		return true, getRoomDetails(result)
	end

	requestListBattles.OnServerInvoke = function(_player, status)
		return RoomService.ListRooms(Constants, status)
	end

	requestJoinBattle.OnServerInvoke = function(player, roomId)
		local ok, result = RoomService.JoinRoom(Constants, player, tostring(roomId))
		if not ok then
			return false, result
		end
		if type(result) == "table" and result.Summary then
			return true, result
		end
		return true, getRoomDetails(result)
	end

	requestLeaveBattle.OnServerInvoke = function(player)
		return RoomService.LeaveRoom(Constants, player)
	end

	requestSelectBattleTeam.OnServerInvoke = function(player, teamName)
		local ok, result = RoomService.SelectWaitingTeam(Constants, player, teamName)
		if not ok then
			return false, result
		end
		return true, getRoomDetails(result)
	end

	requestSelectBattleHero.OnServerInvoke = function(player, heroArchetype)
		local ok, result = RoomService.SelectWaitingHero(Constants, player, heroArchetype)
		if not ok then
			return false, result
		end
		return true, getRoomDetails(result)
	end

	requestSetBattleHeroRule.OnServerInvoke = function(player, ruleName)
		local ok, result = RoomService.SetHeroSelectionRule(Constants, player, ruleName)
		if not ok then
			return false, result
		end
		return true, getRoomDetails(result)
	end

	requestStartBattle.OnServerInvoke = function(player)
		local ok, result = RoomService.StartRoom(Constants, player)
		if not ok then
			return false, result
		end
		return true, getRoomDetails(result)
	end

	requestClaimAiSlot.OnServerInvoke = function(player, roomId, slotId)
		return RoomService.ClaimAiSlot(Constants, player, tostring(roomId), tostring(slotId))
	end

	requestGetBattleState.OnServerInvoke = function(player)
		local room = findRoomByPlayer(player)
		if not room then
			if isBattlePlace(Constants) then
				local activeRoom = findActivePlayingRoom()
				if activeRoom then
					registerPlayerAsRoomSpectator(Constants, activeRoom, player, "get_state_fallback")
					lastGetStateInRoomByUserId[player.UserId] = "spectator_fallback"
					logRoom(
						("get_state spectator_fallback player=%s roomId=%s status=%s"):format(
							tostring(player.UserId),
							tostring(activeRoom.RoomId),
							tostring(activeRoom.Status)
						)
					)
					return true, getRoomDetails(activeRoom)
				end
			end
			if lastGetStateInRoomByUserId[player.UserId] ~= false then
				lastGetStateInRoomByUserId[player.UserId] = false
			end
			return false, "not_in_room"
		end
		lastGetStateInRoomByUserId[player.UserId] = true
		return true, getRoomDetails(room)
	end

	requestPlayAgain.OnServerInvoke = function(player)
		return RoomService.PlayAgain(Constants, player)
	end

	requestRestartBattle.OnServerInvoke = function(player)
		return RoomService.RestartBattle(Constants, player)
	end

	battleRoomEvent:FireAllClients("room_service_ready", nil)
end

function RoomService.Start(Constants)
	if started then
		return
	end

	started = true
	activeBattleMatchId = nil
	activeBattleRegistryKey = nil
	activeBattleReservedServerAccessCode = nil
	activeBattlePrivateServerId = nil
	Workspace:SetAttribute("RoomMatchActive", false)
	Workspace:SetAttribute("RoomAiSlots", 0)
	Workspace:SetAttribute("RoomAiRedSlots", 0)
	Workspace:SetAttribute("RoomAiBlueSlots", 0)
	createRemotes(Constants)
	logTeleport(
		("service start placeRole=%s placeId=%s lobbyPlaceId=%s battlePlaceId=%s useTeleport=%s studioFallback=%s"):format(
			tostring(RoomService.GetPlaceRole(Constants)),
			tostring(game.PlaceId),
			tostring(getLobbyPlaceId(Constants)),
			tostring(getBattlePlaceId(Constants)),
			tostring(shouldUseBattlePlaceTeleport(Constants)),
			tostring(shouldUseStudioTeleportFallback(Constants))
		)
	)
	logRoom(
		("service start placeRole=%s placeId=%s jobId=%s"):format(
			tostring(RoomService.GetPlaceRole(Constants)),
			tostring(game.PlaceId),
			tostring(game.JobId)
		)
	)

	for _, player in Players:GetPlayers() do
		task.defer(function()
			tryInitializeBattleRoomForPlayer(Constants, player)
		end)
	end

	if isBattlePlace(Constants) and getGlobalBattleDirectoryEnabled(Constants) and not directoryHeartbeatThreadStarted then
		directoryHeartbeatThreadStarted = true
		task.spawn(function()
			while started do
				task.wait(getGlobalBattleDirectoryHeartbeat(Constants))
				syncActiveBattleDirectoryEntry(Constants)
			end
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		task.defer(function()
			tryInitializeBattleRoomForPlayer(Constants, player)
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastGetStateInRoomByUserId[player.UserId] = nil
		RoomService.LeaveRoom(Constants, player)
	end)
end

return RoomService
