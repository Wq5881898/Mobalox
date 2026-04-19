local RoomRuntimeContext = {}

function RoomRuntimeContext.Create(config)
	local context = {}
	context.constants = config.constants
	context.workspaceService = config.workspaceService
	context.localPlayer = config.localPlayer
	context.roomModeEnabled = config.roomModeEnabled
	context.roomSystemAvailable = config.roomSystemAvailable
	context.roomPanelBindings = config.roomPanelBindings
	context.roomPanelView = config.roomPanelViewBindings.CreateView(config.hudGui)
	context.roomPanelRuntimeBindings = config.roomPanelRuntimeBindings
	context.clientRemotes = config.clientRemotes

	local ROOM_TRACE_PREFIX = "[ROOM-TRACE-20260325]"
	local ROOM_TRACE_ENABLED = false
	local ROOM_FORCE_PANEL_DEBUG = false

	context.state = {
		currentBattleRoomState = nil,
		teleportInProgress = false,
		selectedModeKey = "1v1",
		selectedJoinRoomId = nil,
		selectedWaitingTeam = nil,
		selectedWaitingHeroArchetype = nil,
		selectedClaimSlotId = nil,
		waitingRoomsCache = {},
		playingRoomsCache = {},
		waitingHeroArchetypes = {},
		lastRoomListDebugSignature = nil,
		lastStartPointResolveKey = nil,
		lastNearStartPoint = nil,
		lastBattlePanelVisible = nil,
		battlePanelManuallyClosed = false,
		startRequirementHintRequested = false,
	}

	function context.trace(...)
		if ROOM_TRACE_ENABLED then
			print(ROOM_TRACE_PREFIX, ...)
		end
	end

	context.trace("boot", "roomModeEnabled", context.roomModeEnabled, "roomSystemAvailable", context.roomSystemAvailable)
	context.trace("boot", "force_panel_debug", ROOM_FORCE_PANEL_DEBUG)

	function context.invokeRemote(remoteFunction, ...)
		if not remoteFunction or not remoteFunction:IsA("RemoteFunction") then
			return false, "remote_unavailable"
		end

		local args = table.pack(...)
		local ok, a, b, c = pcall(function()
			return remoteFunction:InvokeServer(table.unpack(args, 1, args.n))
		end)
		if not ok then
			return false, tostring(a)
		end
		return a, b, c
	end

	local function findStartPointPart()
		local spawnFolder = context.workspaceService:FindFirstChild(context.constants.Heroes.SpawnFolderName or "Spawns")
		if not spawnFolder then
			local resolveKey = "missing_spawn_folder"
			if context.state.lastStartPointResolveKey ~= resolveKey then
				context.state.lastStartPointResolveKey = resolveKey
				context.trace("startpoint", "spawn folder not found", tostring(context.constants.Heroes.SpawnFolderName or "Spawns"))
			end
			return nil
		end

		local startPoint = spawnFolder:FindFirstChild(context.constants.Rooms.StartPointModelName)
		if not startPoint then
			local resolveKey = "missing_startpoint"
			if context.state.lastStartPointResolveKey ~= resolveKey then
				context.state.lastStartPointResolveKey = resolveKey
				context.trace(
					"startpoint",
					"object not found",
					spawnFolder:GetFullName(),
					tostring(context.constants.Rooms.StartPointModelName)
				)
			end
			return nil
		end
		if startPoint:IsA("BasePart") then
			local resolveKey = "ok_part:" .. startPoint:GetFullName()
			if context.state.lastStartPointResolveKey ~= resolveKey then
				context.state.lastStartPointResolveKey = resolveKey
				context.trace("startpoint", "using part", startPoint:GetFullName())
			end
			return startPoint
		end
		if startPoint:IsA("Model") then
			local resolvedPart = startPoint.PrimaryPart or startPoint:FindFirstChildWhichIsA("BasePart", true)
			if resolvedPart then
				local resolveKey = "ok_model_part:" .. resolvedPart:GetFullName()
				if context.state.lastStartPointResolveKey ~= resolveKey then
					context.state.lastStartPointResolveKey = resolveKey
					context.trace(
						"startpoint",
						"model resolved part",
						startPoint:GetFullName(),
						"->",
						resolvedPart:GetFullName()
					)
				end
				return resolvedPart
			end
			local resolveKey = "model_no_part:" .. startPoint:GetFullName()
			if context.state.lastStartPointResolveKey ~= resolveKey then
				context.state.lastStartPointResolveKey = resolveKey
				context.trace("startpoint", "model has no BasePart", startPoint:GetFullName())
			end
			return nil
		end
		local resolveKey = "unsupported:" .. startPoint.ClassName
		if context.state.lastStartPointResolveKey ~= resolveKey then
			context.state.lastStartPointResolveKey = resolveKey
			context.trace("startpoint", "unsupported class", startPoint.ClassName, startPoint:GetFullName())
		end
		return nil
	end

	function context.isNearStartPoint()
		local rootPart = context.localPlayer.Character and context.localPlayer.Character:FindFirstChild("HumanoidRootPart")
		local startPointPart = findStartPointPart()
		if not rootPart or not startPointPart then
			if context.state.lastNearStartPoint ~= false then
				context.state.lastNearStartPoint = false
				context.trace("startpoint", "near=false (missing rootPart or startPointPart)")
			end
			return false
		end
		local distance = (rootPart.Position - startPointPart.Position).Magnitude
		local near = distance <= 16
		if context.state.lastNearStartPoint ~= near then
			context.state.lastNearStartPoint = near
			context.trace("startpoint", "near", near, "distance", math.floor(distance + 0.5))
		end
		return near
	end

	context.state.waitingHeroArchetypes = context.roomPanelBindings.BuildWaitingHeroArchetypes(context.constants)
	context.roomPanelBindings.UpdateModeButtons({
		createModeButtons = context.roomPanelView.createModeButtons,
		selectedModeKey = context.state.selectedModeKey,
	})

	function context.CreateController(onBattlePanelVisibilityChanged)
		context.controller = context.roomPanelBindings.CreateController({
			roomSystemAvailable = context.roomSystemAvailable,
			roomModeEnabled = context.roomModeEnabled,
			roomForcePanelDebug = ROOM_FORCE_PANEL_DEBUG,
			invokeRemote = context.invokeRemote,
			requestListBattles = context.clientRemotes.listBattles,
			requestGetBattleState = context.clientRemotes.getBattleState,
			setWaitingRoomsCache = function(value)
				context.state.waitingRoomsCache = value
			end,
			setPlayingRoomsCache = function(value)
				context.state.playingRoomsCache = value
			end,
			getLastRoomListDebugSignature = function()
				return context.state.lastRoomListDebugSignature
			end,
			setLastRoomListDebugSignature = function(value)
				context.state.lastRoomListDebugSignature = value
			end,
			renderRoomsList = function()
				context.roomPanelBindings.RenderRoomsList({
					roomsList = context.roomPanelView.roomsList,
					roomsListLayout = context.roomPanelView.roomsListLayout,
					waitingRoomsCache = context.state.waitingRoomsCache,
					playingRoomsCache = context.state.playingRoomsCache,
					selectedJoinRoomId = function()
						return context.state.selectedJoinRoomId
					end,
					setSelectedJoinRoomId = function(value)
						context.state.selectedJoinRoomId = value
					end,
				})
			end,
			roomTrace = context.trace,
			getCurrentBattleRoomState = function()
				return context.state.currentBattleRoomState
			end,
			getTeleportInProgress = function()
				return context.state.teleportInProgress
			end,
			setTeleportInProgress = function(value)
				context.state.teleportInProgress = value == true
			end,
			setCurrentBattleRoomState = function(value)
				context.state.currentBattleRoomState = value
			end,
			battlePanel = context.roomPanelView.battlePanel,
			battleTitle = context.roomPanelView.battleTitle,
			getLastBattlePanelVisible = function()
				return context.state.lastBattlePanelVisible
			end,
			setLastBattlePanelVisible = function(value)
				context.state.lastBattlePanelVisible = value
			end,
			onBattlePanelVisibilityChanged = onBattlePanelVisibilityChanged,
			isNearStartPoint = context.isNearStartPoint,
			getBattlePanelManuallyClosed = function()
				return context.state.battlePanelManuallyClosed
			end,
			setBattlePanelManuallyClosed = function(value)
				context.state.battlePanelManuallyClosed = value
			end,
			battleStatus = context.roomPanelView.battleStatus,
			constants = context.constants,
			slotActionsLabel = context.roomPanelView.slotActionsLabel,
			startRequirementHint = context.roomPanelView.startRequirementHint,
			getStartRequirementHintRequested = function()
				return context.state.startRequirementHintRequested
			end,
			setStartRequirementHintRequested = function(value)
				context.state.startRequirementHintRequested = value == true
			end,
			startRoomButton = context.roomPanelView.startRoomButton,
			leaveRoomButton = context.roomPanelView.leaveRoomButton,
			joinRoomButton = context.roomPanelView.joinRoomButton,
			createBattleButton = context.roomPanelView.createBattleButton,
			battleTitle = context.roomPanelView.battleTitle,
			claimAiButton = context.roomPanelView.claimAiButton,
			createModeButtons = context.roomPanelView.createModeButtons,
			roomsList = context.roomPanelView.roomsList,
			roomsListTitle = context.roomPanelView.roomsListTitle,
			refreshRoomsButton = context.roomPanelView.refreshRoomsButton,
			createModeLabel = context.roomPanelView.createModeLabel,
			roomActionsLabel = context.roomPanelView.roomActionsLabel,
			selectRedMageButton = context.roomPanelView.selectRedMageButton,
			selectRedOrcButton = context.roomPanelView.selectRedOrcButton,
			selectBlueMageButton = context.roomPanelView.selectBlueMageButton,
			selectBlueOrcButton = context.roomPanelView.selectBlueOrcButton,
			heroUniqueToggleButton = context.roomPanelView.heroUniqueToggleButton,
			teamHeroUniqueToggleButton = context.roomPanelView.teamHeroUniqueToggleButton,
			waitingHeroScrollFrame = context.roomPanelView.waitingHeroScrollFrame,
			waitingHeroButtons = context.roomPanelView.waitingHeroButtons,
			updateWaitingSelectionButtons = function(inRoom, isPlaying, isPlayingSpectator)
				context.roomPanelBindings.UpdateWaitingSelectionButtons({
					constants = context.constants,
					currentBattleRoomState = context.state.currentBattleRoomState,
					localUserId = context.localPlayer and context.localPlayer.UserId or nil,
					selectedWaitingTeam = context.state.selectedWaitingTeam,
					selectedWaitingHeroArchetype = context.state.selectedWaitingHeroArchetype,
					selectRedMageButton = context.roomPanelView.selectRedMageButton,
					selectBlueMageButton = context.roomPanelView.selectBlueMageButton,
					waitingHeroButtons = context.roomPanelView.waitingHeroButtons,
					waitingHeroArchetypes = context.state.waitingHeroArchetypes,
				}, inRoom, isPlaying, isPlayingSpectator)
			end,
			setSelectedWaitingTeam = function(value)
				context.state.selectedWaitingTeam = value
			end,
			getSelectedClaimSlotId = function()
				return context.state.selectedClaimSlotId
			end,
			setSelectedClaimSlotId = function(value)
				context.state.selectedClaimSlotId = value
			end,
			getSelectedWaitingHeroArchetype = function()
				return context.state.selectedWaitingHeroArchetype
			end,
			setSelectedWaitingHeroArchetype = function(value)
				context.state.selectedWaitingHeroArchetype = value
			end,
			redWaitingSlots = context.roomPanelView.redWaitingSlots,
			blueWaitingSlots = context.roomPanelView.blueWaitingSlots,
		})
		return context.controller
	end

	function context.BindRuntime()
		context.roomPanelRuntimeBindings.BindCloseButton({
			roomPanelBindings = context.roomPanelBindings,
			roomPanelView = context.roomPanelView,
			getCurrentBattleRoomState = function()
				return context.state.currentBattleRoomState
			end,
			roomTrace = context.trace,
			setBattlePanelManuallyClosed = function(value)
				context.state.battlePanelManuallyClosed = value
			end,
			refreshBattlePanel = function()
				context.controller.RefreshBattlePanel()
			end,
			invokeRemote = context.invokeRemote,
			requestLeaveBattle = context.clientRemotes.leaveBattle,
			setCurrentBattleRoomState = function(value)
				context.state.currentBattleRoomState = value
			end,
			refreshBattleRoomLists = function()
				context.controller.RefreshBattleRoomLists()
			end,
		})

		context.roomPanelRuntimeBindings.BindMain({
			roomPanelBindings = context.roomPanelBindings,
			roomPanelView = context.roomPanelView,
			roomSystemAvailable = context.roomSystemAvailable,
			setSelectedModeKey = function(nextModeKey)
				context.state.selectedModeKey = nextModeKey
			end,
			getSelectedModeKey = function()
				return context.state.selectedModeKey
			end,
			roomTrace = context.trace,
			invokeRemote = context.invokeRemote,
			requestCreateBattle = context.clientRemotes.createBattle,
			setCurrentBattleRoomState = function(nextState)
				context.state.currentBattleRoomState = nextState
			end,
			getTeleportInProgress = function()
				return context.state.teleportInProgress
			end,
			setTeleportInProgress = function(value)
				context.state.teleportInProgress = value == true
			end,
			getCurrentBattleRoomState = function()
				return context.state.currentBattleRoomState
			end,
			refreshCurrentBattleState = function()
				context.controller.RefreshCurrentBattleState()
			end,
			refreshBattleRoomLists = function()
				context.controller.RefreshBattleRoomLists()
			end,
			refreshBattlePanel = function()
				context.controller.RefreshBattlePanel()
			end,
			getSelectedJoinRoomId = function()
				return context.state.selectedJoinRoomId
			end,
			setSelectedJoinRoomId = function(nextRoomId)
				context.state.selectedJoinRoomId = nextRoomId
			end,
			requestJoinBattle = context.clientRemotes.joinBattle,
			requestLeaveBattle = context.clientRemotes.leaveBattle,
			requestStartBattle = context.clientRemotes.startBattle,
			constants = context.constants,
			setSelectedWaitingTeam = function(nextTeam)
				context.state.selectedWaitingTeam = nextTeam
			end,
			getSelectedClaimSlotId = function()
				return context.state.selectedClaimSlotId
			end,
			setSelectedClaimSlotId = function(nextSlotId)
				context.state.selectedClaimSlotId = nextSlotId
			end,
			getSelectedWaitingTeam = function()
				return context.state.selectedWaitingTeam
			end,
			setSelectedWaitingHeroArchetype = function(nextHero)
				context.state.selectedWaitingHeroArchetype = nextHero
			end,
			getSelectedWaitingHeroArchetype = function()
				return context.state.selectedWaitingHeroArchetype
			end,
			getStartRequirementHintRequested = function()
				return context.state.startRequirementHintRequested
			end,
			setStartRequirementHintRequested = function(value)
				context.state.startRequirementHintRequested = value == true
			end,
			waitingHeroArchetypes = context.state.waitingHeroArchetypes,
			requestSelectBattleTeam = context.clientRemotes.selectBattleTeam,
			requestSelectBattleHero = context.clientRemotes.selectBattleHero,
			requestSetBattleHeroRule = context.clientRemotes.setBattleHeroRule,
			requestClaimAiSlot = context.clientRemotes.claimAiSlot,
		})
	end

	function context.RefreshCurrentBattleState()
		context.controller.RefreshCurrentBattleState()
	end

	function context.RefreshBattleRoomLists()
		context.controller.RefreshBattleRoomLists()
	end

	function context.RefreshBattlePanel()
		context.controller.RefreshBattlePanel()
	end

	return context
end

return RoomRuntimeContext
