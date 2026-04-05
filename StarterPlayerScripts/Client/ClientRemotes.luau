local ClientRemotes = {}

function ClientRemotes.Load(replicatedStorage, constants)
	local remotesFolder = replicatedStorage:WaitForChild(constants.Remotes.FolderName)
	local roomModeEnabled = constants.Rooms and constants.Rooms.Enabled == true

	local function getRoomRemote(name)
		if roomModeEnabled then
			return remotesFolder:WaitForChild(name, 10)
		end
		return remotesFolder:FindFirstChild(name)
	end

	return {
		folder = remotesFolder,
		castAbility = remotesFolder:WaitForChild(constants.Remotes.RequestCastAbility),
		basicAttack = remotesFolder:WaitForChild(constants.Remotes.RequestBasicAttack),
		setTarget = remotesFolder:WaitForChild(constants.Remotes.RequestSetTarget),
		upgradeAbility = remotesFolder:WaitForChild(constants.Remotes.RequestUpgradeAbility),
		recall = remotesFolder:WaitForChild(constants.Remotes.RequestRecall),
		setHeroArchetype = remotesFolder:WaitForChild(constants.Remotes.RequestSetHeroArchetype),
		setTeam = remotesFolder:WaitForChild(constants.Remotes.RequestSetTeam),
		createBattle = getRoomRemote(constants.Remotes.RequestCreateBattle),
		listBattles = getRoomRemote(constants.Remotes.RequestListBattles),
		joinBattle = getRoomRemote(constants.Remotes.RequestJoinBattle),
		leaveBattle = getRoomRemote(constants.Remotes.RequestLeaveBattle),
		selectBattleTeam = getRoomRemote(constants.Remotes.RequestSelectBattleTeam),
		startBattle = getRoomRemote(constants.Remotes.RequestStartBattle),
		claimAiSlot = getRoomRemote(constants.Remotes.RequestClaimAiSlot),
		getBattleState = getRoomRemote(constants.Remotes.RequestGetBattleState),
		playAgain = getRoomRemote(constants.Remotes.RequestPlayAgain),
		restartBattle = getRoomRemote(constants.Remotes.RequestRestartBattle),
		battleRoomEvent = getRoomRemote(constants.Remotes.BattleRoomEvent),
		playAbilityFx = remotesFolder:WaitForChild(constants.Remotes.PlayAbilityFx),
		playCombatFx = remotesFolder:WaitForChild(constants.Remotes.PlayCombatFx),
		matchEvent = remotesFolder:WaitForChild(constants.Remotes.MatchEvent),
	}
end

return ClientRemotes
