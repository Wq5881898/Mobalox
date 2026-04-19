local RoomPanelRuntimeBindings = {}

function RoomPanelRuntimeBindings.BindCloseButton(params)
	local roomPanelBindings = params.roomPanelBindings
	local roomPanelView = params.roomPanelView

	roomPanelBindings.BindCloseButton({
		closeBattlePanelButton = roomPanelView.closeBattlePanelButton,
		getCurrentBattleRoomState = params.getCurrentBattleRoomState,
		roomTrace = params.roomTrace,
		battleStatus = roomPanelView.battleStatus,
		setBattlePanelManuallyClosed = params.setBattlePanelManuallyClosed,
		refreshBattlePanel = params.refreshBattlePanel,
		invokeRemote = params.invokeRemote,
		requestLeaveBattle = params.requestLeaveBattle,
		setCurrentBattleRoomState = params.setCurrentBattleRoomState,
		refreshBattleRoomLists = params.refreshBattleRoomLists,
		setTeleportInProgress = params.setTeleportInProgress,
	})
end

function RoomPanelRuntimeBindings.BindMain(params)
	local roomPanelBindings = params.roomPanelBindings
	local roomPanelView = params.roomPanelView

	roomPanelBindings.Bind({
		roomSystemAvailable = params.roomSystemAvailable,
		createModeButtons = roomPanelView.createModeButtons,
		setSelectedModeKey = params.setSelectedModeKey,
		getSelectedModeKey = params.getSelectedModeKey,
		updateModeButtons = function()
			roomPanelBindings.UpdateModeButtons({
				createModeButtons = roomPanelView.createModeButtons,
				selectedModeKey = params.getSelectedModeKey(),
			})
		end,
		createBattleButton = roomPanelView.createBattleButton,
		roomTrace = params.roomTrace,
		invokeRemote = params.invokeRemote,
		requestCreateBattle = params.requestCreateBattle,
		setCurrentBattleRoomState = params.setCurrentBattleRoomState,
		getCurrentBattleRoomState = params.getCurrentBattleRoomState,
		battleStatus = roomPanelView.battleStatus,
		getTeleportInProgress = params.getTeleportInProgress,
		setTeleportInProgress = params.setTeleportInProgress,
		refreshCurrentBattleState = params.refreshCurrentBattleState,
		refreshBattleRoomLists = params.refreshBattleRoomLists,
		refreshBattlePanel = params.refreshBattlePanel,
		joinRoomButton = roomPanelView.joinRoomButton,
		getSelectedJoinRoomId = params.getSelectedJoinRoomId,
		requestJoinBattle = params.requestJoinBattle,
		leaveRoomButton = roomPanelView.leaveRoomButton,
		requestLeaveBattle = params.requestLeaveBattle,
		startRoomButton = roomPanelView.startRoomButton,
		requestStartBattle = params.requestStartBattle,
		refreshRoomsButton = roomPanelView.refreshRoomsButton,
		battleTitle = roomPanelView.battleTitle,
		selectRedMageButton = roomPanelView.selectRedMageButton,
		selectBlueMageButton = roomPanelView.selectBlueMageButton,
		heroUniqueToggleButton = roomPanelView.heroUniqueToggleButton,
		teamHeroUniqueToggleButton = roomPanelView.teamHeroUniqueToggleButton,
		constants = params.constants,
		setSelectedWaitingTeam = params.setSelectedWaitingTeam,
		getSelectedClaimSlotId = params.getSelectedClaimSlotId,
		setSelectedClaimSlotId = params.setSelectedClaimSlotId,
		getSelectedWaitingTeam = params.getSelectedWaitingTeam,
		setSelectedWaitingHeroArchetype = params.setSelectedWaitingHeroArchetype,
		getSelectedWaitingHeroArchetype = params.getSelectedWaitingHeroArchetype,
		getStartRequirementHintRequested = params.getStartRequirementHintRequested,
		setStartRequirementHintRequested = params.setStartRequirementHintRequested,
		updateWaitingSelectionButtons = function(inRoom, isPlaying, isPlayingSpectator)
			roomPanelBindings.UpdateWaitingSelectionButtons({
				constants = params.constants,
				currentBattleRoomState = params.getCurrentBattleRoomState(),
				localUserId = game:GetService("Players").LocalPlayer.UserId,
				selectedWaitingTeam = params.getSelectedWaitingTeam(),
				selectedWaitingHeroArchetype = params.getSelectedWaitingHeroArchetype(),
				selectRedMageButton = roomPanelView.selectRedMageButton,
				selectBlueMageButton = roomPanelView.selectBlueMageButton,
				waitingHeroButtons = roomPanelView.waitingHeroButtons,
				waitingHeroArchetypes = params.waitingHeroArchetypes,
			}, inRoom, isPlaying, isPlayingSpectator)
		end,
		waitingHeroScrollFrame = roomPanelView.waitingHeroScrollFrame,
		waitingHeroButtons = roomPanelView.waitingHeroButtons,
		redWaitingSlots = roomPanelView.redWaitingSlots,
		blueWaitingSlots = roomPanelView.blueWaitingSlots,
		requestSelectBattleTeam = params.requestSelectBattleTeam,
		requestSelectBattleHero = params.requestSelectBattleHero,
		requestSetBattleHeroRule = params.requestSetBattleHeroRule,
		claimAiButton = roomPanelView.claimAiButton,
		requestClaimAiSlot = params.requestClaimAiSlot,
	})
end

function RoomPanelRuntimeBindings.BindAll(params)
	RoomPanelRuntimeBindings.BindCloseButton(params)
	RoomPanelRuntimeBindings.BindMain(params)
end

return RoomPanelRuntimeBindings
