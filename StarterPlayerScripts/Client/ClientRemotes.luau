local ClientRemotes = {}

function ClientRemotes.Load(replicatedStorage, constants)
	local remotesFolder = replicatedStorage:WaitForChild(constants.Remotes.FolderName)
	local roomModeEnabled = constants.Rooms and constants.Rooms.Enabled == true
	local remoteTimeoutSeconds = 10

	local function getRequiredRemote(name)
		local remote = remotesFolder:WaitForChild(name, remoteTimeoutSeconds)
		if remote then
			return remote
		end
		error(("Missing remote '%s' under ReplicatedStorage.%s after %ss."):format(
			tostring(name),
			tostring(constants.Remotes.FolderName),
			tostring(remoteTimeoutSeconds)
		))
	end

	local function getRoomRemote(name)
		if roomModeEnabled then
			return remotesFolder:WaitForChild(name, remoteTimeoutSeconds)
		end
		return remotesFolder:FindFirstChild(name)
	end

	return {
		folder = remotesFolder,
		castAbility = getRequiredRemote(constants.Remotes.RequestCastAbility),
		basicAttack = getRequiredRemote(constants.Remotes.RequestBasicAttack),
		setTarget = getRequiredRemote(constants.Remotes.RequestSetTarget),
		upgradeAbility = getRequiredRemote(constants.Remotes.RequestUpgradeAbility),
		recall = getRequiredRemote(constants.Remotes.RequestRecall),
		setHeroArchetype = getRequiredRemote(constants.Remotes.RequestSetHeroArchetype),
		setTeam = getRequiredRemote(constants.Remotes.RequestSetTeam),
		createBattle = getRoomRemote(constants.Remotes.RequestCreateBattle),
		listBattles = getRoomRemote(constants.Remotes.RequestListBattles),
		joinBattle = getRoomRemote(constants.Remotes.RequestJoinBattle),
		leaveBattle = getRoomRemote(constants.Remotes.RequestLeaveBattle),
		selectBattleTeam = getRoomRemote(constants.Remotes.RequestSelectBattleTeam),
		selectBattleHero = getRoomRemote(constants.Remotes.RequestSelectBattleHero),
		setBattleHeroRule = getRoomRemote(constants.Remotes.RequestSetBattleHeroRule),
		startBattle = getRoomRemote(constants.Remotes.RequestStartBattle),
		claimAiSlot = getRoomRemote(constants.Remotes.RequestClaimAiSlot),
		getBattleState = getRoomRemote(constants.Remotes.RequestGetBattleState),
		playAgain = getRoomRemote(constants.Remotes.RequestPlayAgain),
		restartBattle = getRoomRemote(constants.Remotes.RequestRestartBattle),
		battleRoomEvent = getRoomRemote(constants.Remotes.BattleRoomEvent),
		playAbilityFx = getRequiredRemote(constants.Remotes.PlayAbilityFx),
		playCombatFx = getRequiredRemote(constants.Remotes.PlayCombatFx),
		matchEvent = getRequiredRemote(constants.Remotes.MatchEvent),
		completeTutorial = getRequiredRemote(constants.Remotes.RequestCompleteTutorial),
	}
end

return ClientRemotes
