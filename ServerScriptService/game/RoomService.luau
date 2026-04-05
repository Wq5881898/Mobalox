local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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
local broadcastRoomEvent
local isUserMemberOfRoom
local normalizeRoomOwnerMapping
local function updateGlobalRoomMatchActive()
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
end

local function getEmptyRoomDestroyDelay(Constants)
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
	}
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

local function getConnectedHumanMemberCount(room)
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
	updateGlobalRoomMatchActive()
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
		cancelEmptyRoomDestroy(room)
		return
	end

	if emptyRoomDestroyTokenByRoomId[room.RoomId] then
		return
	end

	local delaySeconds = getEmptyRoomDestroyDelay(Constants)
	local token = ("%s:%s"):format(tostring(room.RoomId), tostring(os.clock()))
	emptyRoomDestroyTokenByRoomId[room.RoomId] = token

	task.delay(delaySeconds, function()
		if emptyRoomDestroyTokenByRoomId[room.RoomId] ~= token then
			return
		end
		emptyRoomDestroyTokenByRoomId[room.RoomId] = nil

		local liveRoom = roomsById[room.RoomId]
		if not liveRoom then
			return
		end
		if getConnectedHumanMemberCount(liveRoom) > 0 then
			return
		end

		destroyRoom(Constants, liveRoom, "empty_timeout")
	end)
end

local function markSlotAsAi(Constants, slot)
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

	-- 统一用 LoadCharacter() 触发 CharacterAdded
	-- HeroService 的 setupCharacter 会在里面检测 archetype 并替换模型
	player:LoadCharacter()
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

local function cancelCountdown(room)
	countdownTokenByRoomId[room.RoomId] = nil
	room.CountdownEndsAt = nil
end

local function maybeAutoStartCountdown(Constants, room)
	if room.Status ~= "waiting" then
		return
	end

	if not isRoomFullOfPlayers(room) then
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
		if not isRoomFullOfPlayers(room) then
			room.CountdownEndsAt = nil
			broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
			return
		end

		for _, slot in room.Slots do
			if slot.ControllerType == "Empty" then
				markSlotAsAi(Constants, slot)
			end
		end

		room.Status = "playing"
		room.CountdownEndsAt = nil
		room.StartedAt = Workspace:GetServerTimeNow()
		updateGlobalRoomMatchActive()
		broadcastRoomEvent(Constants, "room_started", getRoomDetails(room))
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
		return nil
	end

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

	return room
end

local function scrubPlayerFromAllRooms(Constants, player)
	if not player then
		return
	end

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

	local mode = getRoomMode(Constants, modeKey)
	if not mode then
		return false, "invalid_mode"
	end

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
	return true, room
end

function RoomService.ListRooms(_Constants, status)
	local result = {}
	for _, room in roomsById do
		if not status or room.Status == status then
			table.insert(result, getRoomSummary(room))
		end
	end

	table.sort(result, function(a, b)
		return tonumber(a.RoomId) < tonumber(b.RoomId)
	end)

	return result
end

function RoomService.JoinRoom(Constants, player, roomId)
	local room = findRoomById(roomId)
	if not room then
		return false, "room_not_found"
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
	return true, room
end

function RoomService.SelectWaitingSlot(Constants, player, teamName, heroArchetype)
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
	heroArchetype = Constants.ResolveHeroArchetypeName(heroArchetype)
	if not heroArchetype or not Constants.HeroArchetypes[heroArchetype] then
		return false, "invalid_hero"
	end

	local currentSlot = findSlotByUserId(room, player.UserId)
	local humanCountOnTargetTeam = countHumanPlayersByTeam(room, teamName)
	if currentSlot and currentSlot.ControllerType == "Player" and currentSlot.Team == teamName then
		-- Switching hero inside the same team should not consume an extra team slot.
		humanCountOnTargetTeam -= 1
	end
	if humanCountOnTargetTeam >= room.TeamSize then
		return false, "team_full"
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
	selectedSlot.HeroArchetype = heroArchetype
	selectedSlot.LastKnownHeroArchetype = heroArchetype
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

function RoomService.StartRoom(Constants, player)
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

	ensureRoomSlotIntegrity(Constants, room)

	for _, slot in room.Slots do
		if slot.ControllerType == "Empty" then
			markSlotAsAi(Constants, slot)
		end
	end

	local redCount = 0
	local blueCount = 0
	local aiCount = 0
	local playerCount = 0
	for _, slot in room.Slots do
		if slot.Team == Constants.Teams.Red then
			redCount += 1
		elseif slot.Team == Constants.Teams.Blue then
			blueCount += 1
		end
		if slot.ControllerType == "AI" then
			aiCount += 1
		elseif slot.ControllerType == "Player" then
			playerCount += 1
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
	updateGlobalRoomMatchActive()
	broadcastRoomEvent(Constants, "room_started", getRoomDetails(room))
	return true, room
end

function RoomService.ClaimAiSlot(Constants, player, roomId, slotId)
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
	updateGlobalRoomMatchActive()

	broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	return true, getRoomDetails(room), {
		Team = targetSlot.Team,
		HeroArchetype = targetSlot.HeroArchetype,
		Level = targetSlot.Level,
		Experience = targetSlot.Experience,
		SkillLevels = cloneSkillLevels(targetSlot),
	}
end

function RoomService.LeaveRoom(Constants, player)
	local room = removePlayerFromCurrentRoom(Constants, player)
	if not room then
		return false, "not_in_room"
	end

	if room.Status == "waiting" then
		maybeAutoStartCountdown(Constants, room)
	end
	ensureEmptyRoomDestroySchedule(Constants, room)
	updateGlobalRoomMatchActive()
	if roomsById[room.RoomId] then
		broadcastRoomEvent(Constants, "room_updated", getRoomDetails(room))
	end
	return true
end

function RoomService.PlayAgain(Constants, player)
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
		return true, getRoomDetails(result)
	end

	requestLeaveBattle.OnServerInvoke = function(player)
		return RoomService.LeaveRoom(Constants, player)
	end

	requestSelectBattleTeam.OnServerInvoke = function(player, teamName, heroArchetype)
		local ok, result = RoomService.SelectWaitingSlot(Constants, player, teamName, heroArchetype)
		if not ok then
			return false, result
		end
		return true, getRoomDetails(result)
	end

	requestSelectBattleHero.OnServerInvoke = function(player, teamName, heroArchetype)
		local ok, result = RoomService.SelectWaitingSlot(Constants, player, teamName, heroArchetype)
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
	Workspace:SetAttribute("RoomMatchActive", false)
	Workspace:SetAttribute("RoomAiSlots", 0)
	createRemotes(Constants)

	Players.PlayerRemoving:Connect(function(player)
		lastGetStateInRoomByUserId[player.UserId] = nil
		RoomService.LeaveRoom(Constants, player)
	end)
end

return RoomService
