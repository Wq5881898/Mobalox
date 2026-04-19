local RoomPanelBindings = {}
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

function RoomPanelBindings.RenderRoomsList(config)
	local roomsList = config.roomsList
	local roomsListLayout = config.roomsListLayout
	local waitingRoomsCache = config.waitingRoomsCache
	local playingRoomsCache = config.playingRoomsCache
	local selectedJoinRoomId = config.selectedJoinRoomId
	local setSelectedJoinRoomId = config.setSelectedJoinRoomId

	local function render()
		for _, child in roomsList:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end

		local rows = {}
		for _, entry in waitingRoomsCache do
			table.insert(rows, entry)
		end
		for _, entry in playingRoomsCache do
			table.insert(rows, entry)
		end
		local selectedRoomId = selectedJoinRoomId()
		if selectedRoomId ~= nil then
			local selectedEntryStillValid = false
			for _, entry in rows do
				if entry.RoomId == selectedRoomId and entry.Joinable ~= false then
					selectedEntryStillValid = true
					break
				end
			end
			if not selectedEntryStillValid then
				setSelectedJoinRoomId(nil)
				selectedRoomId = nil
			end
		end

		table.sort(rows, function(a, b)
			local aStatus = tostring(a.Status or "")
			local bStatus = tostring(b.Status or "")
			if aStatus ~= bStatus then
				if aStatus == "waiting" then
					return true
				end
				if bStatus == "waiting" then
					return false
				end
			end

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

		for _, entry in rows do
			local isJoinable = entry.Joinable ~= false
			local button = Instance.new("TextButton")
			button.Size = UDim2.new(1, -12, 0, 28)
			button.BackgroundColor3 = isJoinable and selectedRoomId == entry.RoomId
				and Color3.fromRGB(85, 105, 165)
				or (not isJoinable and Color3.fromRGB(28, 28, 28))
				or Color3.fromRGB(40, 40, 40)
			button.BorderSizePixel = 0
			button.TextColor3 = isJoinable and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(185, 185, 185)
			button.Font = Enum.Font.Code
			button.TextScaled = false
			button.TextSize = 14
			button.TextXAlignment = Enum.TextXAlignment.Left
			button.Active = isJoinable
			button.AutoButtonColor = isJoinable
			button.Text = ("  %s | %s | %s | %d/%d (P:%d AI:%d)%s"):format(
				tostring(entry.RoomName),
				tostring(entry.Status),
				tostring(entry.ModeLabel),
				tonumber(entry.OccupiedCount) or 0,
				tonumber(entry.Capacity) or 0,
				tonumber(entry.PlayerCount) or 0,
				tonumber(entry.AiCount) or 0,
				isJoinable and "" or " | active battle"
			)
			button.Parent = roomsList
			if isJoinable then
				button.MouseButton1Click:Connect(function()
					setSelectedJoinRoomId(entry.RoomId)
					render()
				end)
			end
		end

		roomsList.CanvasSize = UDim2.new(0, 0, 0, math.max(roomsListLayout.AbsoluteContentSize.Y + 8, 0))
	end

	render()
end

function RoomPanelBindings.UpdateModeButtons(config)
	local selectedModeKey = config.selectedModeKey
	for modeKey, button in config.createModeButtons do
		button.BackgroundColor3 = modeKey == selectedModeKey
			and Color3.fromRGB(95, 115, 175)
			or Color3.fromRGB(48, 48, 48)
	end
end

function RoomPanelBindings.BuildWaitingHeroArchetypes(constants)
	if type(constants.GetSelectableHeroArchetypes) == "function" then
		return constants.GetSelectableHeroArchetypes()
	end

	local ordered = {}
	for archetypeName in constants.HeroArchetypes do
		table.insert(ordered, archetypeName)
	end
	table.sort(ordered)
	return ordered
end

local function getCurrentPlayerWaitingSlot(currentBattleRoomState, localUserId)
	if not currentBattleRoomState or not localUserId then
		return nil
	end

	for _, slot in currentBattleRoomState.Slots or {} do
		if slot.ControllerType == "Player" and slot.PlayerUserId == localUserId then
			return slot
		end
	end

	return nil
end

local function countWaitingPlayersOnTeam(currentBattleRoomState, teamName, ignoreUserId)
	local count = 0
	if not currentBattleRoomState then
		return count
	end
	for _, slot in currentBattleRoomState.Slots or {} do
		if slot.ControllerType == "Player"
			and slot.Team == teamName
			and slot.PlayerUserId ~= ignoreUserId
		then
			count += 1
		end
	end
	return count
end

local function isHeroSelectableForClient(constants, currentBattleRoomState, teamName, archetypeName, localUserId)
	local rules = constants.Rooms and constants.Rooms.HeroSelectionRules or nil
	local summary = currentBattleRoomState and currentBattleRoomState.Summary or nil
	local currentRule = summary and summary.HeroSelectionRule or (rules and rules.None) or "none"
	if not rules or currentRule == rules.None then
		return true
	end

	for _, slot in currentBattleRoomState.Slots or {} do
		if slot.ControllerType == "Player"
			and slot.PlayerUserId ~= localUserId
			and slot.HeroArchetype == archetypeName
		then
			if currentRule == rules.GlobalUnique then
				return false
			end
			if currentRule == rules.TeamUnique and slot.Team == teamName then
				return false
			end
		end
	end

	return true
end

function RoomPanelBindings.UpdateWaitingSelectionButtons(config, inRoom, isPlaying, isPlayingSpectator)
	local constants = config.constants
	local currentBattleRoomState = config.currentBattleRoomState
	local localUserId = config.localUserId
	local selectedWaitingTeam = config.selectedWaitingTeam
	local selectedWaitingHeroArchetype = config.selectedWaitingHeroArchetype
	local selectRedMageButton = config.selectRedMageButton
	local selectBlueMageButton = config.selectBlueMageButton
	local waitingHeroButtons = config.waitingHeroButtons
	local waitingHeroArchetypes = config.waitingHeroArchetypes
	local currentPlayerSlot = getCurrentPlayerWaitingSlot(currentBattleRoomState, localUserId)
	if currentPlayerSlot then
		selectedWaitingTeam = currentPlayerSlot.Team
		selectedWaitingHeroArchetype = currentPlayerSlot.HeroArchetype
	end

	local canPickTeam = inRoom and (not isPlaying or isPlayingSpectator == true)
	local canPickHero = inRoom and not isPlaying and selectedWaitingTeam ~= nil
	local teamSize = tonumber(currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.TeamSize) or 1
	local redTeamFull = countWaitingPlayersOnTeam(currentBattleRoomState, constants.Teams.Red, currentPlayerSlot and currentPlayerSlot.Team == constants.Teams.Red and localUserId or nil) >= teamSize
	local blueTeamFull = countWaitingPlayersOnTeam(currentBattleRoomState, constants.Teams.Blue, currentPlayerSlot and currentPlayerSlot.Team == constants.Teams.Blue and localUserId or nil) >= teamSize

	selectRedMageButton.BackgroundColor3 = selectedWaitingTeam == constants.Teams.Red
		and Color3.fromRGB(165, 95, 95)
		or Color3.fromRGB(120, 70, 70)
	selectBlueMageButton.BackgroundColor3 = selectedWaitingTeam == constants.Teams.Blue
		and Color3.fromRGB(88, 140, 220)
		or Color3.fromRGB(58, 68, 92)

	selectRedMageButton.TextSize = selectedWaitingTeam == constants.Teams.Red and 19 or 16
	selectBlueMageButton.TextSize = selectedWaitingTeam == constants.Teams.Blue and 19 or 16

	selectRedMageButton.Active = canPickTeam and not redTeamFull
	selectRedMageButton.AutoButtonColor = canPickTeam and not redTeamFull
	selectBlueMageButton.Active = canPickTeam and not blueTeamFull
	selectBlueMageButton.AutoButtonColor = canPickTeam and not blueTeamFull
	selectRedMageButton.TextTransparency = (canPickTeam and not redTeamFull) and 0 or 0.35
	selectBlueMageButton.TextTransparency = (canPickTeam and not blueTeamFull) and 0 or 0.35

	for index, button in waitingHeroButtons do
		local archetypeName = waitingHeroArchetypes[index]
		if archetypeName and inRoom and not isPlaying then
			local archetype = constants.HeroArchetypes[archetypeName]
			local selectable = canPickHero and isHeroSelectableForClient(
				constants,
				currentBattleRoomState,
				selectedWaitingTeam,
				archetypeName,
				localUserId
			)
			button:SetAttribute("HeroArchetype", archetypeName)
			button.Text = archetype and archetype.DisplayName or archetypeName
			button.Visible = true
			button.Active = selectable
			button.AutoButtonColor = selectable
			if selectedWaitingHeroArchetype == archetypeName then
				button.BackgroundColor3 = Color3.fromRGB(98, 108, 138)
				button.TextColor3 = Color3.fromRGB(255, 255, 255)
			elseif selectable then
				button.BackgroundColor3 = Color3.fromRGB(64, 64, 64)
				button.TextColor3 = Color3.fromRGB(255, 255, 255)
			else
				button.BackgroundColor3 = Color3.fromRGB(42, 42, 42)
				button.TextColor3 = Color3.fromRGB(150, 150, 150)
			end
		else
			button:SetAttribute("HeroArchetype", nil)
			button.Text = "-"
			button.Visible = inRoom and not isPlaying
			button.Active = false
			button.AutoButtonColor = false
			button.BackgroundColor3 = Color3.fromRGB(64, 64, 64)
		end
	end
end

local function buildSlotSummaryText(roomState)
	if not roomState or type(roomState) ~= "table" then
		return ""
	end

	local lines = {}
	local summary = roomState.Summary or {}
	table.insert(lines, ("Room: %s  [%s]  %s"):format(
		tostring(summary.RoomName or summary.RoomId or "?"),
		tostring(summary.Status or "?"),
		tostring(summary.ModeLabel or "?")
	))
	for _, slot in roomState.Slots or {} do
		table.insert(lines, ("- %s #%d | %s | %s | %s"):format(
			tostring(slot.Team),
			tonumber(slot.SlotIndex) or 0,
			tostring(slot.ControllerType),
			tostring(slot.PlayerName or "Empty"),
			tostring(slot.HeroArchetype or "-")
		))
	end
	return table.concat(lines, "\n")
end

local function renderWaitingSlots(config, currentBattleRoomState, inRoom, isPlaying, isPlayingSpectator)
	local constants = config.constants
	local redWaitingSlots = config.redWaitingSlots or {}
	local blueWaitingSlots = config.blueWaitingSlots or {}
	local allColumns = { redWaitingSlots, blueWaitingSlots }
	local selectedClaimSlotId = config.getSelectedClaimSlotId and config.getSelectedClaimSlotId() or nil
	local selectedStillExists = false

	for _, column in allColumns do
		for _, slotView in column do
			slotView.Frame.Visible = false
			slotView.Label.Visible = false
			slotView.Label.Text = ""
			slotView.Frame:SetAttribute("SlotId", nil)
			slotView.Frame:SetAttribute("Team", nil)
			slotView.Frame:SetAttribute("JoinableAI", false)
			slotView.Frame.Active = false
			slotView.Frame.AutoButtonColor = false
		end
	end

	if not inRoom then
		return
	end

	local summary = currentBattleRoomState and currentBattleRoomState.Summary or {}
	local slots = currentBattleRoomState and currentBattleRoomState.Slots or {}
	local teamSize = tonumber(summary.TeamSize) or 1
	if not tonumber(summary.TeamSize) and type(summary.ModeLabel) == "string" then
		local parsedTeamSize = tonumber(string.match(summary.ModeLabel, "^(%d+)%s*[vV]%s*%d+$"))
		if parsedTeamSize then
			teamSize = parsedTeamSize
		end
	end
	teamSize = math.clamp(teamSize, 1, 5)

	local slotsByTeam = {
		Red = {},
		Blue = {},
	}
	for _, slot in slots do
		local team = tostring(slot.Team)
		if slotsByTeam[team] then
			table.insert(slotsByTeam[team], slot)
		end
	end
	for _, list in slotsByTeam do
		table.sort(list, function(a, b)
			return (tonumber(a.SlotIndex) or 0) < (tonumber(b.SlotIndex) or 0)
		end)
	end

	local function updateColumn(column, teamName)
		local teamSlots = slotsByTeam[teamName] or {}
		for slotIndex, slotView in column do
			slotView.Frame.Visible = true
			slotView.Label.Visible = true
			if slotIndex > teamSize then
				slotView.Frame.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
				slotView.Frame.BorderColor3 = Color3.fromRGB(120, 120, 120)
				slotView.Label.TextColor3 = Color3.fromRGB(170, 170, 170)
				slotView.Label.Text = "Locked"
			else
				local slotData = teamSlots[slotIndex]
				slotView.Frame.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
				slotView.Frame.BorderColor3 = Color3.fromRGB(245, 245, 245)
				slotView.Label.TextColor3 = Color3.fromRGB(230, 230, 230)
				if slotData then
					slotView.Frame:SetAttribute("SlotId", slotData.SlotId)
					slotView.Frame:SetAttribute("Team", teamName)
					local nameText = tostring(slotData.PlayerName or "AI")
					local heroArchetype = tostring(slotData.HeroArchetype or "-")
					local archetypeConfig = constants and constants.HeroArchetypes and constants.HeroArchetypes[heroArchetype] or nil
					local heroText = tostring(archetypeConfig and archetypeConfig.DisplayName or heroArchetype)
					local canPickAiSlot = isPlaying and isPlayingSpectator and slotData.ControllerType == "AI" and slotData.Joinable == true
					slotView.Frame:SetAttribute("JoinableAI", canPickAiSlot == true)
					slotView.Frame.Active = canPickAiSlot == true
					slotView.Frame.AutoButtonColor = canPickAiSlot == true
					if canPickAiSlot then
						slotView.Label.Text = ("[AI可加入] %s - %s"):format(nameText, heroText)
						if selectedClaimSlotId and selectedClaimSlotId == slotData.SlotId then
							slotView.Frame.BorderColor3 = Color3.fromRGB(255, 220, 90)
							selectedStillExists = true
						end
					else
						slotView.Label.Text = ("%s - %s"):format(nameText, heroText)
					end
				else
					slotView.Label.Text = "Empty"
				end
			end
		end
	end

	updateColumn(redWaitingSlots, "Red")
	updateColumn(blueWaitingSlots, "Blue")
	if selectedClaimSlotId and not selectedStillExists and config.setSelectedClaimSlotId then
		config.setSelectedClaimSlotId(nil)
	end
end

function RoomPanelBindings.CreateController(config)
	local controller = {}

	function controller.RefreshBattleRoomLists()
		if not config.roomSystemAvailable then
			return
		end

		local waitingList = config.invokeRemote(config.requestListBattles, "waiting")
		local playingList = config.invokeRemote(config.requestListBattles, "playing")
		local waitingRoomsCache = type(waitingList) == "table" and waitingList or {}
		local playingRoomsCache = type(playingList) == "table" and playingList or {}
		config.setWaitingRoomsCache(waitingRoomsCache)
		config.setPlayingRoomsCache(playingRoomsCache)

		local waitingFirst = waitingRoomsCache[1]
		local playingFirst = playingRoomsCache[1]
		local signature = table.concat({
			tostring(#waitingRoomsCache),
			tostring(#playingRoomsCache),
			tostring(waitingFirst and (waitingFirst.RoomId or "?") or "-"),
			tostring(playingFirst and (playingFirst.RoomId or "?") or "-"),
		}, "|")
		if config.getLastRoomListDebugSignature() ~= signature then
			config.setLastRoomListDebugSignature(signature)
			config.roomTrace(
				"room_list",
				"waiting",
				#waitingRoomsCache,
				"playing",
				#playingRoomsCache,
				"firstWaiting",
				tostring(waitingFirst and (waitingFirst.RoomId or "?") or "-"),
				"firstPlaying",
				tostring(playingFirst and (playingFirst.RoomId or "?") or "-")
			)
		end
		config.renderRoomsList()
	end

	function controller.RefreshCurrentBattleState()
		if not config.roomSystemAvailable then
			config.setCurrentBattleRoomState(nil)
			return
		end

		local ok, state = config.invokeRemote(config.requestGetBattleState)
		if ok == true and type(state) == "table" then
			local status = state.Summary and state.Summary.Status or nil
			if status == "finished" then
				config.setCurrentBattleRoomState(nil)
			else
				config.setCurrentBattleRoomState(state)
			end
		else
			if not (config.getTeleportInProgress and config.getTeleportInProgress() == true) then
				config.setCurrentBattleRoomState(nil)
			end
		end
	end

	function controller.RefreshBattlePanel()
		if not config.roomModeEnabled then
			config.battlePanel.Visible = false
			if config.getLastBattlePanelVisible() ~= false then
				config.setLastBattlePanelVisible(false)
				config.roomTrace("panel", "hidden", "reason=room_mode_disabled")
			end
			return
		end

		local currentBattleRoomState = config.getCurrentBattleRoomState()
		local teleportInProgress = config.getTeleportInProgress and config.getTeleportInProgress() == true
		local inRoom = currentBattleRoomState ~= nil
		local summary = inRoom and (currentBattleRoomState.Summary or {}) or nil
		local roomStatus = summary and summary.Status or nil
		if roomStatus == "finished" then
			inRoom = false
			currentBattleRoomState = nil
			summary = nil
			roomStatus = nil
		end
		local localPlayer = Players.LocalPlayer
		local localUserId = localPlayer and localPlayer.UserId or nil
		local hasOwnedPlayerSlot = false
		if inRoom and localUserId then
			for _, slot in currentBattleRoomState.Slots or {} do
				if slot.ControllerType == "Player" and slot.PlayerUserId == localUserId then
					hasOwnedPlayerSlot = true
					break
				end
			end
		end

		local isPlayingSpectator = inRoom and roomStatus == "playing" and not hasOwnedPlayerSlot
		local nearStartPoint = config.isNearStartPoint()
		if roomStatus == "playing" and hasOwnedPlayerSlot then
			config.setBattlePanelManuallyClosed(true)
		elseif isPlayingSpectator then
			-- In a playing room but still spectator: keep panel open so player can claim AI slot.
			config.setBattlePanelManuallyClosed(false)
		end

		if not nearStartPoint and roomStatus ~= "playing" then
			config.setBattlePanelManuallyClosed(false)
		end

		local shouldShowByContext = config.roomForcePanelDebug or inRoom or nearStartPoint or teleportInProgress
		config.battlePanel.Visible = shouldShowByContext and not config.getBattlePanelManuallyClosed()
		if config.getLastBattlePanelVisible() ~= config.battlePanel.Visible then
			config.setLastBattlePanelVisible(config.battlePanel.Visible)
			if config.onBattlePanelVisibilityChanged then
				config.onBattlePanelVisibilityChanged(config.battlePanel.Visible)
			end
			config.roomTrace(
				"panel",
				config.battlePanel.Visible and "visible" or "hidden",
				"force",
				config.roomForcePanelDebug,
				"inRoom",
				inRoom,
				"status",
				tostring(roomStatus),
				"manualClosed",
				config.getBattlePanelManuallyClosed(),
				"nearStartPoint",
				nearStartPoint
			)
		end

		if not config.battlePanel.Visible then
			return
		end

		if teleportInProgress then
			if config.battleTitle then
				config.battleTitle.Text = "Battle Rooms"
			end
			if config.heroUniqueToggleButton then
				config.heroUniqueToggleButton.Visible = false
			end
			if config.teamHeroUniqueToggleButton then
				config.teamHeroUniqueToggleButton.Visible = false
			end
			local roomName = summary and tostring(summary.RoomName or summary.RoomId or "?") or "current room"
			config.battleStatus.Text = ("Teleporting to battle from %s..."):format(roomName)
			config.slotActionsLabel.Visible = true
			config.slotActionsLabel.Text = "Preparing battle server...\nYou will be transferred automatically."
			if config.startRequirementHint then
				config.startRequirementHint.Visible = false
				config.startRequirementHint.Text = ""
			end
			config.startRoomButton.Visible = false
			config.leaveRoomButton.Visible = false
			config.joinRoomButton.Visible = false
			config.createBattleButton.Visible = false
			config.claimAiButton.Visible = false
			for _, button in config.createModeButtons do
				button.Visible = false
			end
			config.roomsList.Visible = false
			config.roomsListTitle.Visible = false
			config.refreshRoomsButton.Visible = false
			config.createModeLabel.Visible = false
			config.roomActionsLabel.Visible = false
			config.selectRedMageButton.Visible = false
			config.selectRedOrcButton.Visible = false
			config.selectBlueMageButton.Visible = false
			config.selectBlueOrcButton.Visible = false
			if config.waitingHeroScrollFrame then
				config.waitingHeroScrollFrame.Visible = false
			end
			for _, button in config.waitingHeroButtons do
				button.Visible = false
			end
			return
		end

		if not config.roomSystemAvailable then
			if config.battleTitle then
				config.battleTitle.Text = "Battle Rooms"
			end
			if config.heroUniqueToggleButton then
				config.heroUniqueToggleButton.Visible = false
			end
			if config.teamHeroUniqueToggleButton then
				config.teamHeroUniqueToggleButton.Visible = false
			end
			config.roomTrace("panel", "visible but remotes unavailable")
			config.battleStatus.Text = "Room service not ready (missing remotes)."
			config.slotActionsLabel.Text = ""
			if config.startRequirementHint then
				config.startRequirementHint.Visible = false
				config.startRequirementHint.Text = ""
			end
			config.startRoomButton.Visible = false
			config.leaveRoomButton.Visible = false
			config.joinRoomButton.Visible = false
			config.createBattleButton.Visible = false
			config.claimAiButton.Visible = false
			for _, button in config.createModeButtons do
				button.Visible = false
			end
			config.roomsList.Visible = false
			config.roomsListTitle.Visible = false
			config.refreshRoomsButton.Visible = false
			config.roomActionsLabel.Visible = true
			config.selectRedMageButton.Visible = false
			config.selectRedOrcButton.Visible = false
			config.selectBlueMageButton.Visible = false
			config.selectBlueOrcButton.Visible = false
			if config.waitingHeroScrollFrame then
				config.waitingHeroScrollFrame.Visible = false
			end
			for _, button in config.waitingHeroButtons do
				button.Visible = false
			end
			return
		end

			if inRoom then
				config.battleStatus.Text = ("In %s (%s)"):format(
					tostring(summary.RoomName or summary.RoomId or "?"),
					tostring(summary.Status or "?")
				)
				if roomStatus == "waiting" and not hasOwnedPlayerSlot then
					config.battleStatus.Text = config.battleStatus.Text .. " - Please select a team and hero then click Start."
				elseif isPlayingSpectator then
					config.battleStatus.Text = config.battleStatus.Text .. " - Select an available slot and click Join Battle."
				end
			else
				config.battleStatus.Text = ""
			end

		config.slotActionsLabel.Text = buildSlotSummaryText(currentBattleRoomState)

		local canStart = inRoom and (currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status == "waiting")
		local isPlaying = inRoom and (currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status == "playing")
		local isOwner = inRoom and summary and localUserId and summary.OwnerUserId == localUserId
		local heroSelectionRule = summary and summary.HeroSelectionRule or ((config.constants.Rooms and config.constants.Rooms.HeroSelectionRules and config.constants.Rooms.HeroSelectionRules.None) or "none")
		local heroSelectionRuleLocked = summary and summary.HeroSelectionRuleLocked == true or false
		local currentPlayerSlot = getCurrentPlayerWaitingSlot(currentBattleRoomState, localUserId)
		local shouldShowStartRequirementHint = canStart
			and isOwner == true
			and not hasOwnedPlayerSlot
			and config.getStartRequirementHintRequested
			and config.getStartRequirementHintRequested() == true
		if not inRoom then
			config.setSelectedWaitingTeam(nil)
			config.setSelectedWaitingHeroArchetype(nil)
			if config.setStartRequirementHintRequested then
				config.setStartRequirementHintRequested(false)
			end
			if config.setSelectedClaimSlotId then
				config.setSelectedClaimSlotId(nil)
			end
		end
		if hasOwnedPlayerSlot and config.setStartRequirementHintRequested then
			config.setStartRequirementHintRequested(false)
		end
		if isPlaying and not isPlayingSpectator and config.setSelectedClaimSlotId then
			config.setSelectedClaimSlotId(nil)
		end
		config.startRoomButton.Visible = canStart and isOwner == true
		if config.battleTitle then
			config.battleTitle.Text = inRoom and roomStatus == "waiting" and "Select Hero" or "Battle Rooms"
		end
		if config.heroUniqueToggleButton and config.teamHeroUniqueToggleButton then
			local showHeroRuleButtons = inRoom and roomStatus == "waiting" and isOwner == true
			local rules = config.constants.Rooms and config.constants.Rooms.HeroSelectionRules or {}
			config.heroUniqueToggleButton.Visible = showHeroRuleButtons
			config.teamHeroUniqueToggleButton.Visible = showHeroRuleButtons
			if showHeroRuleButtons then
				local heroUniqueOn = heroSelectionRule == rules.GlobalUnique
				local teamUniqueOn = heroSelectionRule == rules.TeamUnique
				config.heroUniqueToggleButton.Active = not heroSelectionRuleLocked
				config.heroUniqueToggleButton.AutoButtonColor = not heroSelectionRuleLocked
				config.teamHeroUniqueToggleButton.Active = not heroSelectionRuleLocked
				config.teamHeroUniqueToggleButton.AutoButtonColor = not heroSelectionRuleLocked
				config.heroUniqueToggleButton.BackgroundColor3 = heroUniqueOn
					and Color3.fromRGB(158, 132, 56)
					or Color3.fromRGB(48, 48, 48)
				config.teamHeroUniqueToggleButton.BackgroundColor3 = teamUniqueOn
					and Color3.fromRGB(88, 112, 168)
					or Color3.fromRGB(48, 48, 48)
				config.heroUniqueToggleButton.TextTransparency = heroSelectionRuleLocked and 0.35 or 0
				config.teamHeroUniqueToggleButton.TextTransparency = heroSelectionRuleLocked and 0.35 or 0
			end
		end
		if config.startRequirementHint then
			config.startRequirementHint.Visible = shouldShowStartRequirementHint == true
			config.startRequirementHint.Text = shouldShowStartRequirementHint
				and "Please select a team and hero then click Start."
				or ""
		end
		if config.battlePanel then
			config.battlePanel:SetAttribute("TutorialHasSelectedTeam", currentPlayerSlot ~= nil and currentPlayerSlot.Team ~= nil)
			config.battlePanel:SetAttribute("TutorialHasSelectedHero", currentPlayerSlot ~= nil and currentPlayerSlot.HeroArchetype ~= nil)
		end
		config.leaveRoomButton.Visible = inRoom
		config.joinRoomButton.Visible = not inRoom
		config.createBattleButton.Visible = not inRoom
		config.claimAiButton.Visible = isPlaying
		for _, button in config.createModeButtons do
			button.Visible = not inRoom
		end
		config.roomsList.Visible = not inRoom
		config.roomsListTitle.Visible = not inRoom
		config.refreshRoomsButton.Visible = not inRoom
		config.createModeLabel.Visible = not inRoom
		config.roomActionsLabel.Visible = not inRoom
		config.selectRedMageButton.Visible = inRoom and (not isPlaying or isPlayingSpectator)
		config.selectRedOrcButton.Visible = false
		config.selectBlueMageButton.Visible = inRoom and (not isPlaying or isPlayingSpectator)
		config.selectBlueOrcButton.Visible = false
		if config.waitingHeroScrollFrame then
			config.waitingHeroScrollFrame.Visible = inRoom and not isPlaying
		end
		config.setSelectedWaitingTeam(currentPlayerSlot and currentPlayerSlot.Team or nil)
		config.setSelectedWaitingHeroArchetype(currentPlayerSlot and currentPlayerSlot.HeroArchetype or nil)
		config.updateWaitingSelectionButtons(inRoom, isPlaying, isPlayingSpectator)
		renderWaitingSlots(config, currentBattleRoomState, inRoom, isPlaying, isPlayingSpectator)
	end

	return controller
end

function RoomPanelBindings.Bind(config)
	if not config.roomSystemAvailable then
		return
	end

	local createModeButtons = config.createModeButtons
	local setSelectedModeKey = config.setSelectedModeKey
	local getSelectedModeKey = config.getSelectedModeKey
	local updateModeButtons = config.updateModeButtons
	local createBattleButton = config.createBattleButton
	local roomTrace = config.roomTrace
	local invokeRemote = config.invokeRemote
	local requestCreateBattle = config.requestCreateBattle
	local setCurrentBattleRoomState = config.setCurrentBattleRoomState
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local battleStatus = config.battleStatus
	local refreshCurrentBattleState = config.refreshCurrentBattleState
	local refreshBattleRoomLists = config.refreshBattleRoomLists
	local refreshBattlePanel = config.refreshBattlePanel
	local joinRoomButton = config.joinRoomButton
	local getSelectedJoinRoomId = config.getSelectedJoinRoomId
	local requestJoinBattle = config.requestJoinBattle
	local setSelectedJoinRoomId = config.setSelectedJoinRoomId
	local leaveRoomButton = config.leaveRoomButton
	local requestLeaveBattle = config.requestLeaveBattle
	local startRoomButton = config.startRoomButton
	local requestStartBattle = config.requestStartBattle
	local refreshRoomsButton = config.refreshRoomsButton
	local selectRedMageButton = config.selectRedMageButton
	local selectBlueMageButton = config.selectBlueMageButton
	local constants = config.constants
	local setSelectedWaitingTeam = config.setSelectedWaitingTeam
	local getSelectedWaitingTeam = config.getSelectedWaitingTeam
	local getSelectedClaimSlotId = config.getSelectedClaimSlotId
	local setSelectedClaimSlotId = config.setSelectedClaimSlotId
	local setSelectedWaitingHeroArchetype = config.setSelectedWaitingHeroArchetype
	local getSelectedWaitingHeroArchetype = config.getSelectedWaitingHeroArchetype
	local setStartRequirementHintRequested = config.setStartRequirementHintRequested
	local updateWaitingSelectionButtons = config.updateWaitingSelectionButtons
	local waitingHeroButtons = config.waitingHeroButtons
	local redWaitingSlots = config.redWaitingSlots or {}
	local blueWaitingSlots = config.blueWaitingSlots or {}
	local requestSelectBattleTeam = config.requestSelectBattleTeam
	local requestSelectBattleHero = config.requestSelectBattleHero
	local requestSetBattleHeroRule = config.requestSetBattleHeroRule
	local claimAiButton = config.claimAiButton
	local requestClaimAiSlot = config.requestClaimAiSlot
	local heroUniqueToggleButton = config.heroUniqueToggleButton
	local teamHeroUniqueToggleButton = config.teamHeroUniqueToggleButton
	local localPlayer = Players.LocalPlayer
	local roomsConfig = constants and constants.Rooms or nil
	local teleportEnabled = roomsConfig and roomsConfig.Enabled == true and roomsConfig.UseBattlePlaceTeleport == true
	local lobbyPlaceId = tonumber(roomsConfig and roomsConfig.LobbyPlaceId)
	local studioFallbackEnabled = game:GetService("RunService"):IsStudio() and roomsConfig and roomsConfig.AllowStudioTeleportFallback == true

	if config.bindTeleportDiagnostics ~= false and localPlayer then
		local connectedKey = "__room_panel_teleport_diag_bound"
		if not localPlayer:GetAttribute(connectedKey) then
			localPlayer:SetAttribute(connectedKey, true)
			TeleportService.TeleportInitFailed:Connect(function(player, result, errorMessage, placeId, teleportOptions)
				if player ~= localPlayer then
					return
				end
				if config.setTeleportInProgress then
					config.setTeleportInProgress(false)
				end
				local extra = ""
				if type(errorMessage) == "string" and errorMessage ~= "" then
					extra = (" | %s"):format(errorMessage)
				end
				battleStatus.Text = ("Teleport failed: %s -> %s%s"):format(tostring(result), tostring(placeId), extra)
				refreshBattlePanel()
			end)
		end
	end

	local function submitWaitingTeamSelection(selectedTeam)
		local currentState = getCurrentBattleRoomState()
		local status = currentState and currentState.Summary and currentState.Summary.Status or nil
		if status ~= "waiting" then
			return
		end

		local ok, payload = invokeRemote(requestSelectBattleTeam, selectedTeam)
		if ok == true then
			setCurrentBattleRoomState(payload)
			if setStartRequirementHintRequested then
				setStartRequirementHintRequested(false)
			end
			battleStatus.Text = ("Team selected: %s"):format(selectedTeam)
		else
			battleStatus.Text = ("Team select failed: %s"):format(tostring(payload))
		end
		refreshBattlePanel()
	end

	local function submitWaitingHeroSelection(archetypeName)
		local currentState = getCurrentBattleRoomState()
		local status = currentState and currentState.Summary and currentState.Summary.Status or nil
		if status ~= "waiting" then
			return
		end

		local ok, payload = invokeRemote(requestSelectBattleHero, archetypeName)
		if ok == true then
			setCurrentBattleRoomState(payload)
			if setStartRequirementHintRequested then
				setStartRequirementHintRequested(false)
			end
			battleStatus.Text = ("Hero selected: %s"):format(archetypeName)
		else
			battleStatus.Text = ("Hero select failed: %s"):format(tostring(payload))
		end
		refreshBattlePanel()
	end

	local function submitHeroSelectionRule(ruleName)
		local ok, payload = invokeRemote(requestSetBattleHeroRule, ruleName)
		if ok == true then
			setCurrentBattleRoomState(payload)
			battleStatus.Text = "Hero rule updated."
		else
			battleStatus.Text = ("Rule update failed: %s"):format(tostring(payload))
		end
		refreshBattlePanel()
	end

	local function bindWaitingSlotButtons(slotColumn)
		for _, slotView in slotColumn do
			slotView.Frame.MouseButton1Click:Connect(function()
				if slotView.Frame:GetAttribute("JoinableAI") ~= true then
					return
				end
				local slotId = slotView.Frame:GetAttribute("SlotId")
				local slotTeam = slotView.Frame:GetAttribute("Team")
				if type(slotId) ~= "string" then
					return
				end
				setSelectedClaimSlotId(slotId)
				if slotTeam == constants.Teams.Red or slotTeam == constants.Teams.Blue then
					setSelectedWaitingTeam(slotTeam)
				end
				battleStatus.Text = ("Selected AI slot: %s"):format(slotId)
				refreshBattlePanel()
			end)
		end
	end
	bindWaitingSlotButtons(redWaitingSlots)
	bindWaitingSlotButtons(blueWaitingSlots)

	for modeKey, button in createModeButtons do
		button.MouseButton1Click:Connect(function()
			setSelectedModeKey(modeKey)
			updateModeButtons()
		end)
	end

	createBattleButton.MouseButton1Click:Connect(function()
		roomTrace("create_click", "mode", tostring(getSelectedModeKey()))
		if config.setTeleportInProgress then
			config.setTeleportInProgress(false)
		end
		local ok, payload, extra = invokeRemote(requestCreateBattle, getSelectedModeKey(), {})
		roomTrace("create_result", "ok", tostring(ok), "payload", tostring(payload))
		if ok == true then
			setCurrentBattleRoomState(payload)
			if setSelectedJoinRoomId then
				setSelectedJoinRoomId(nil)
			end
			battleStatus.Text = "Created room."
		else
			roomTrace("create_failed", tostring(payload), "mode", tostring(getSelectedModeKey()))
			if payload == "owner_has_room" and type(extra) == "table" and extra.Summary then
				setCurrentBattleRoomState(extra)
				battleStatus.Text = ("Still mapped to room %s. Please retry."):format(tostring(extra.Summary.RoomName or extra.Summary.RoomId or "?"))
				refreshCurrentBattleState()
				if not getCurrentBattleRoomState() then
					battleStatus.Text = "Owned room not found locally, please refresh."
				end
			else
				battleStatus.Text = ("Create failed: %s"):format(tostring(payload))
			end
		end
		refreshBattleRoomLists()
		refreshBattlePanel()
	end)

	joinRoomButton.MouseButton1Click:Connect(function()
		if not getSelectedJoinRoomId() then
			battleStatus.Text = "Select a room first."
			return
		end
		if config.setTeleportInProgress then
			config.setTeleportInProgress(false)
		end
		local ok, payload = invokeRemote(requestJoinBattle, getSelectedJoinRoomId())
		if ok == true then
			setCurrentBattleRoomState(payload)
			if payload and payload.TeleportingToBattle == true then
				if config.setTeleportInProgress then
					config.setTeleportInProgress(true)
				end
				battleStatus.Text = "Joining active battle..."
			else
				local status = payload and payload.Summary and payload.Summary.Status or nil
				if status == "playing" then
					battleStatus.Text = "Joined as spectator. Claim an AI slot to enter."
				else
					battleStatus.Text = "Joined room."
				end
			end
		else
			battleStatus.Text = ("Join failed: %s"):format(tostring(payload))
		end
		refreshBattlePanel()
	end)

	leaveRoomButton.MouseButton1Click:Connect(function()
		if config.setTeleportInProgress then
			config.setTeleportInProgress(false)
		end
		local ok, err = invokeRemote(requestLeaveBattle)
		if ok == true then
			setCurrentBattleRoomState(nil)
			if setSelectedJoinRoomId then
				setSelectedJoinRoomId(nil)
			end
			battleStatus.Text = "Left room."
		else
			battleStatus.Text = ("Leave failed: %s"):format(tostring(err))
		end
		refreshBattleRoomLists()
		refreshBattlePanel()
	end)

	startRoomButton.MouseButton1Click:Connect(function()
		if config.setTeleportInProgress then
			config.setTeleportInProgress(false)
		end
		local ok, payload = invokeRemote(requestStartBattle)
		if ok == true then
			setCurrentBattleRoomState(payload)
			if setStartRequirementHintRequested then
				setStartRequirementHintRequested(false)
			end
			if teleportEnabled and lobbyPlaceId == game.PlaceId and not studioFallbackEnabled then
				if config.setTeleportInProgress then
					config.setTeleportInProgress(true)
				end
				battleStatus.Text = "Teleporting to battle..."
			else
				battleStatus.Text = "Battle started."
			end
		else
			if payload == "select_team_and_hero_first" then
				if setStartRequirementHintRequested then
					setStartRequirementHintRequested(true)
				end
				battleStatus.Text = "Please select a team and hero before starting."
			elseif payload == "all_players_select_hero_first" then
				if setStartRequirementHintRequested then
					setStartRequirementHintRequested(true)
				end
				battleStatus.Text = "All joined players must select a hero before starting."
			else
				if setStartRequirementHintRequested then
					setStartRequirementHintRequested(false)
				end
				if config.setTeleportInProgress then
					config.setTeleportInProgress(false)
				end
				battleStatus.Text = ("Start failed: %s"):format(tostring(payload))
			end
		end
		refreshBattlePanel()
	end)

	refreshRoomsButton.MouseButton1Click:Connect(function()
		refreshBattleRoomLists()
		refreshCurrentBattleState()
		refreshBattlePanel()
	end)

	selectRedMageButton.MouseButton1Click:Connect(function()
		submitWaitingTeamSelection(constants.Teams.Red)
	end)

	selectBlueMageButton.MouseButton1Click:Connect(function()
		submitWaitingTeamSelection(constants.Teams.Blue)
	end)

	for _, heroButton in waitingHeroButtons do
		heroButton.MouseButton1Click:Connect(function()
			local archetypeName = heroButton:GetAttribute("HeroArchetype")
			if type(archetypeName) ~= "string" or not constants.HeroArchetypes[archetypeName] then
				return
			end
			if not getSelectedWaitingTeam() then
				battleStatus.Text = "Pick a team first."
				refreshBattlePanel()
				return
			end
			submitWaitingHeroSelection(archetypeName)
		end)
	end

	if heroUniqueToggleButton then
		heroUniqueToggleButton.MouseButton1Click:Connect(function()
			local rules = constants.Rooms and constants.Rooms.HeroSelectionRules or {}
			local currentState = getCurrentBattleRoomState()
			local currentRule = currentState and currentState.Summary and currentState.Summary.HeroSelectionRule or rules.None
			submitHeroSelectionRule(currentRule == rules.GlobalUnique and rules.None or rules.GlobalUnique)
		end)
	end

	if teamHeroUniqueToggleButton then
		teamHeroUniqueToggleButton.MouseButton1Click:Connect(function()
			local rules = constants.Rooms and constants.Rooms.HeroSelectionRules or {}
			local currentState = getCurrentBattleRoomState()
			local currentRule = currentState and currentState.Summary and currentState.Summary.HeroSelectionRule or rules.None
			submitHeroSelectionRule(currentRule == rules.TeamUnique and rules.None or rules.TeamUnique)
		end)
	end

	claimAiButton.MouseButton1Click:Connect(function()
		local currentState = getCurrentBattleRoomState()
		if not currentState or not currentState.Summary then
			battleStatus.Text = "Not in a playing room."
			return
		end

		local roomId = currentState.Summary.RoomId
		local selectedTeam = getSelectedWaitingTeam()
		local selectedSlotId = getSelectedClaimSlotId and getSelectedClaimSlotId() or nil
		if selectedSlotId then
			local ok, payload = invokeRemote(requestClaimAiSlot, roomId, selectedSlotId)
			if ok == true then
				setCurrentBattleRoomState(payload)
				if setSelectedClaimSlotId then
					setSelectedClaimSlotId(nil)
				end
				battleStatus.Text = ("Claimed %s"):format(tostring(selectedSlotId))
			else
				battleStatus.Text = ("Claim failed: %s"):format(tostring(payload))
			end
			refreshBattlePanel()
			return
		end

		local candidateSlots = {}
		for _, slot in currentState.Slots or {} do
			if slot.ControllerType == "AI" and slot.Joinable == true then
				table.insert(candidateSlots, slot)
			end
		end
		local chosenSlot = nil
		if selectedTeam == constants.Teams.Red or selectedTeam == constants.Teams.Blue then
			for _, slot in candidateSlots do
				if slot.Team == selectedTeam then
					chosenSlot = slot
					break
				end
			end
			if not chosenSlot then
				battleStatus.Text = ("No claimable AI on %s team."):format(tostring(selectedTeam))
				return
			end
		else
			chosenSlot = candidateSlots[1]
		end

		if chosenSlot then
			local ok, payload = invokeRemote(requestClaimAiSlot, roomId, chosenSlot.SlotId)
			if ok == true then
				setCurrentBattleRoomState(payload)
				battleStatus.Text = ("Claimed %s"):format(tostring(chosenSlot.SlotId))
			else
				battleStatus.Text = ("Claim failed: %s"):format(tostring(payload))
			end
			refreshBattlePanel()
			return
		end

		battleStatus.Text = "No claimable AI slot."
	end)
end

function RoomPanelBindings.BindCloseButton(config)
	local closeBattlePanelButton = config.closeBattlePanelButton
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local roomTrace = config.roomTrace
	local battleStatus = config.battleStatus
	local setBattlePanelManuallyClosed = config.setBattlePanelManuallyClosed
	local refreshBattlePanel = config.refreshBattlePanel
	local invokeRemote = config.invokeRemote
	local requestLeaveBattle = config.requestLeaveBattle
	local setCurrentBattleRoomState = config.setCurrentBattleRoomState
	local refreshBattleRoomLists = config.refreshBattleRoomLists

	closeBattlePanelButton.MouseButton1Click:Connect(function()
		if config.setTeleportInProgress then
			config.setTeleportInProgress(false)
		end
		local currentBattleRoomState = getCurrentBattleRoomState()
		local inRoom = currentBattleRoomState ~= nil
		local summary = inRoom and (currentBattleRoomState.Summary or {}) or nil
		local roomStatus = summary and summary.Status or nil
		roomTrace("panel_close_click", "inRoom", inRoom, "status", tostring(roomStatus))
		if inRoom and roomStatus == "waiting" then
			-- Waiting-room close should behave like Back: leave room first, then close panel.
			if invokeRemote and requestLeaveBattle and setCurrentBattleRoomState then
				local ok, err = invokeRemote(requestLeaveBattle)
				if ok == true then
					setCurrentBattleRoomState(nil)
					if refreshBattleRoomLists then
						refreshBattleRoomLists()
					end
					battleStatus.Text = "Left room."
				else
					battleStatus.Text = ("Leave failed: %s"):format(tostring(err))
				end
			else
				battleStatus.Text = "Panel closed. You are still in room."
			end
		end

		setBattlePanelManuallyClosed(true)
		refreshBattlePanel()
	end)
end

return RoomPanelBindings
