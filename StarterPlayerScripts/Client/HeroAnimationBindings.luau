local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HeroAnimationBindings = {}

local activeControllersByCharacter = {}
local activeActionStatesByCharacter = {}
local localBasicAttackCooldownEndsByCharacter = {}
local warnedMissingActionAnimations = {}
local warnedActionAnimationLoadFailures = {}

local STANDARD_ANIMATION_CONTAINER_NAMES = {
	Idle = "idle",
	Walk = "walk",
	Run = "run",
}

local function isValidAnimationId(animationId)
	return type(animationId) == "string"
		and animationId ~= ""
		and animationId ~= "rbxassetid://0"
end

local function findAnimationInstance(character, animationName)
	if not character or not animationName then
		return nil
	end

	local standardContainerName = STANDARD_ANIMATION_CONTAINER_NAMES[animationName]
	local preferredContainers = {
		character:FindFirstChild("HeroAnimations"),
		character:FindFirstChild("Animations"),
		character:FindFirstChild("Animate"),
	}

	for _, container in preferredContainers do
		if container then
			if standardContainerName then
				local standardNode = container:FindFirstChild(standardContainerName)
				if standardNode then
					for _, child in standardNode:GetChildren() do
						if child:IsA("Animation") and child.AnimationId ~= "" then
							return child
						end
					end
				end
			end

			local candidate = container:FindFirstChild(animationName, true)
			if candidate and candidate:IsA("Animation") then
				return candidate
			end
		end
	end

	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Animation") and descendant.Name == animationName then
			return descendant
		end
	end

	return nil
end

local function buildAnimationAsset(character, animationName, animationConfig)
	if animationConfig and isValidAnimationId(animationConfig.AnimationId) then
		local animation = Instance.new("Animation")
		animation.Name = animationName
		animation.AnimationId = animationConfig.AnimationId
		return animation
	end

	return findAnimationInstance(character, animationName)
end

local function getOrCreateAnimator(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	return animator
end

local function stopAndDestroyController(character)
	local controller = activeControllersByCharacter[character]
	if not controller then
		return
	end

	if controller.runningConnection then
		controller.runningConnection:Disconnect()
	end
	if controller.diedConnection then
		controller.diedConnection:Disconnect()
	end
	if controller.ancestryConnection then
		controller.ancestryConnection:Disconnect()
	end

	for _, track in controller.tracks do
		pcall(function()
			track:Stop(0.1)
			track:Destroy()
		end)
	end

	if controller.generatedAnimations then
		for _, animation in controller.generatedAnimations do
			animation:Destroy()
		end
	end

	if controller.animateScript and controller.animateWasEnabled ~= nil then
		controller.animateScript.Disabled = controller.animateWasEnabled
	end

	activeControllersByCharacter[character] = nil
end

local function clearBasicAttackCooldownIfExpired(character)
	local nextAllowedTime = localBasicAttackCooldownEndsByCharacter[character]
	if nextAllowedTime and os.clock() >= nextAllowedTime then
		localBasicAttackCooldownEndsByCharacter[character] = nil
	end
end

local function stopAndDestroyActionState(character, fadeTime)
	local state = activeActionStatesByCharacter[character]
	if not state then
		return
	end

	if state.heartbeatConnection then
		state.heartbeatConnection:Disconnect()
	end
	if state.stoppedConnection then
		state.stoppedConnection:Disconnect()
	end
	if state.endedConnection then
		state.endedConnection:Disconnect()
	end
	if state.diedConnection then
		state.diedConnection:Disconnect()
	end
	if state.ancestryConnection then
		state.ancestryConnection:Disconnect()
	end
	if state.markerConnection then
		state.markerConnection:Disconnect()
	end
	if state.commitFallbackTask then
		task.cancel(state.commitFallbackTask)
	end

	if state.track then
		pcall(function()
			state.track:Stop(fadeTime or 0.08)
			state.track:Destroy()
		end)
	end

	if state.generatedAnimation then
		pcall(function()
			state.generatedAnimation:Destroy()
		end)
	end

	activeActionStatesByCharacter[character] = nil
end

local function getResolvedArchetypeName(character, config)
	local archetypeName = character and character:GetAttribute("HeroArchetype") or nil
	if type(archetypeName) == "string" and archetypeName ~= "" then
		return archetypeName
	end

	local providedName = config and config.heroArchetypeName
	if type(providedName) == "string" and providedName ~= "" then
		return providedName
	end

	return nil
end

local function resolveActionAnimationConfig(constants, archetypeName, animationName)
	local animationConfig = constants.HeroAnimations and constants.HeroAnimations[archetypeName]
	if type(animationConfig) ~= "table" then
		return nil
	end

	return animationConfig[animationName], animationConfig
end

local function getMoveMagnitude(humanoid)
	return humanoid and humanoid.MoveDirection.Magnitude or 0
end

local function markActionCommitted(character, state)
	if not state or state.commitReached then
		return
	end

	state.commitReached = true
	state.commitAt = os.clock()
	if state.actionName == "BasicAttack" and state.timing.AttackInterval then
		localBasicAttackCooldownEndsByCharacter[character] = state.startedAt + state.timing.AttackInterval
	end
end

local function getResolvedCommitPoint(timing)
	local configuredCastPoint = tonumber(timing.CastPoint)
	if configuredCastPoint and configuredCastPoint >= 0 then
		return configuredCastPoint
	end

	return math.max(tonumber(timing.Windup or timing.CastLeadTime) or 0, 0)
end

local function warnOnce(cache, key, message)
	if cache[key] then
		return
	end
	cache[key] = true
	warn(message)
end

local function beginActionPlayback(config)
	local character = config.character
	local constants = config.constants
	local actionName = config.actionName
	local timing = config.timing
	if not character or not constants or not actionName or type(timing) ~= "table" then
		return nil
	end

	clearBasicAttackCooldownIfExpired(character)

	if actionName == "BasicAttack" then
		local nextAllowedTime = localBasicAttackCooldownEndsByCharacter[character]
		if nextAllowedTime and os.clock() < nextAllowedTime then
			return false
		end
	end

	local existingState = activeActionStatesByCharacter[character]
	if existingState and existingState.actionName == actionName and existingState.commitReached ~= true then
		return false
	end

	stopAndDestroyActionState(character, 0.05)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = getOrCreateAnimator(character)
	local archetypeName = getResolvedArchetypeName(character, config)
	if not humanoid or not animator or not archetypeName then
		return nil
	end

	local actionAnimationConfig, fullAnimationConfig = resolveActionAnimationConfig(constants, archetypeName, actionName)
	local actionAnimation = buildAnimationAsset(character, actionName, actionAnimationConfig)
	if not actionAnimation then
		local warningKey = ("%s:%s:missing"):format(archetypeName, actionName)
		warnOnce(
			warnedMissingActionAnimations,
			warningKey,
			("[HeroAnim][%s] animation not found for %s; checked HeroAnimations/Animations/Animate and fallback model search")
				:format(actionName, archetypeName)
		)
		return nil
	end

	local generatedAnimation = nil
	if actionAnimation.Parent == nil then
		generatedAnimation = actionAnimation
	end

	local ok, track = pcall(function()
		local loadedTrack = animator:LoadAnimation(actionAnimation)
		if actionAnimationConfig and actionAnimationConfig.Priority then
			loadedTrack.Priority = actionAnimationConfig.Priority
		else
			loadedTrack.Priority = Enum.AnimationPriority.Action
		end
		loadedTrack.Looped = false
		return loadedTrack
	end)
	if not ok or not track then
		if generatedAnimation then
			generatedAnimation:Destroy()
		end
		local warningKey = ("%s:%s:load_failed"):format(archetypeName, actionName)
		warnOnce(
			warnedActionAnimationLoadFailures,
			warningKey,
			("[HeroAnim][%s] load failed for %s"):format(actionName, archetypeName)
		)
		return nil
	end

	local startedAt = os.clock()
	local commitPoint = getResolvedCommitPoint(timing)
	local hardRecovery = math.max(tonumber(timing.HardRecovery) or 0, 0)
	local canMoveAfterFire = timing.CanMoveAfterFire ~= false
	local interruptOnMoveBeforeCommit = timing.InterruptOnMoveBeforeCommit ~= false
	local markerName = tostring(timing.MarkerName or "Fire")
	local useMarker = timing.UseMarker ~= false

	local state = {
		actionName = actionName,
		track = track,
		generatedAnimation = generatedAnimation,
		humanoid = humanoid,
		timing = timing,
		startedAt = startedAt,
		commitPoint = commitPoint,
		hardRecovery = hardRecovery,
		canMoveAfterFire = canMoveAfterFire,
		interruptOnMoveBeforeCommit = interruptOnMoveBeforeCommit,
		markerName = markerName,
		useMarker = useMarker,
		commitReached = false,
		player = Players:GetPlayerFromCharacter(character),
		isChannelingAction = config.isChannelingAction == true,
		serverChannelObserved = false,
	}

	activeActionStatesByCharacter[character] = state

	if useMarker then
		local okMarker, markerSignal = pcall(function()
			return track:GetMarkerReachedSignal(markerName)
		end)
		if okMarker and markerSignal then
			state.markerConnection = markerSignal:Connect(function()
				markActionCommitted(character, state)
			end)
		end
	end

	state.commitFallbackTask = task.delay(commitPoint, function()
		if activeActionStatesByCharacter[character] == state then
			markActionCommitted(character, state)
		end
	end)

	state.heartbeatConnection = RunService.Heartbeat:Connect(function()
		if activeActionStatesByCharacter[character] ~= state then
			return
		end
		if not character.Parent or not humanoid.Parent or humanoid.Health <= 0 then
			stopAndDestroyActionState(character, 0.05)
			return
		end

		local moving = getMoveMagnitude(humanoid) > 0.05
		if not state.commitReached then
			return
		end

		if state.isChannelingAction and state.player then
			local isServerChanneling = state.player:GetAttribute("IsChanneling") == true
			if isServerChanneling then
				state.serverChannelObserved = true
			elseif state.serverChannelObserved then
				stopAndDestroyActionState(character, 0.08)
				return
			end
		end

		if canMoveAfterFire and moving and (os.clock() - (state.commitAt or startedAt)) >= hardRecovery then
			stopAndDestroyActionState(character, 0.08)
		end
	end)

	state.stoppedConnection = track.Stopped:Connect(function()
		if activeActionStatesByCharacter[character] == state then
			stopAndDestroyActionState(character, 0)
		end
	end)

	state.endedConnection = track.Ended:Connect(function()
		if activeActionStatesByCharacter[character] == state then
			stopAndDestroyActionState(character, 0)
		end
	end)

	state.diedConnection = humanoid.Died:Connect(function()
		stopAndDestroyActionState(character, 0.05)
	end)

	state.ancestryConnection = character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			stopAndDestroyActionState(character, 0)
		end
	end)

	if fullAnimationConfig and fullAnimationConfig[actionName] and fullAnimationConfig[actionName].Priority then
		track.Priority = fullAnimationConfig[actionName].Priority
	end

	print(("[HeroAnim][%s] play %s %s"):format(actionName, archetypeName, actionAnimation:GetFullName()))
	track:Play(0.05)
	return true
end

function HeroAnimationBindings.BindLocomotion(config)
	local character = config.character
	local constants = config.constants
	if not character or not constants then
		return
	end

	stopAndDestroyController(character)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local animator = getOrCreateAnimator(character)
	if not animator then
		return
	end

	local archetypeName = getResolvedArchetypeName(character, config)
	if not archetypeName then
		return
	end

	local animationConfig = constants.HeroAnimations and constants.HeroAnimations[archetypeName]
	if type(animationConfig) ~= "table" then
		return
	end

	local idleAnimation = buildAnimationAsset(character, "Idle", animationConfig.Idle)
	local walkAnimation = buildAnimationAsset(character, "Walk", animationConfig.Walk)
	local runAnimation = buildAnimationAsset(character, "Run", animationConfig.Run)
	if not idleAnimation and not walkAnimation and not runAnimation then
		return
	end

	local generatedAnimations = {}
	for _, animation in { idleAnimation, walkAnimation, runAnimation } do
		if animation and animation.Parent == nil then
			table.insert(generatedAnimations, animation)
		end
	end

	local tracks = {}
	local function loadTrack(key, animation)
		if not animation then
			return nil
		end
		local track = animator:LoadAnimation(animation)
		if animationConfig[key] and animationConfig[key].Priority then
			track.Priority = animationConfig[key].Priority
		end
		tracks[key] = track
		return track
	end

	local idleTrack = loadTrack("Idle", idleAnimation)
	local walkTrack = loadTrack("Walk", walkAnimation)
	local runTrack = loadTrack("Run", runAnimation)

	local animateScript = character:FindFirstChild("Animate")
	local animateWasEnabled = nil
	if animateScript and (idleTrack or walkTrack or runTrack) then
		animateWasEnabled = animateScript.Disabled
		animateScript.Disabled = true
	end

	local currentState = nil
	local function playState(nextState, speed)
		if currentState == nextState then
			if nextState == "Run" and runTrack then
				runTrack:AdjustSpeed(math.max(speed / 16, 0.1))
			elseif nextState == "Walk" and walkTrack then
				walkTrack:AdjustSpeed(math.max(speed / 8, 0.1))
			end
			return
		end

		for _, track in tracks do
			if track.IsPlaying then
				track:Stop(0.1)
			end
		end

		currentState = nextState
		if nextState == "Run" and runTrack then
			runTrack:Play(0.1)
			runTrack:AdjustSpeed(math.max(speed / 16, 0.1))
		elseif nextState == "Walk" and walkTrack then
			walkTrack:Play(0.1)
			walkTrack:AdjustSpeed(math.max(speed / 8, 0.1))
		elseif nextState == "Idle" and idleTrack then
			idleTrack:Play(0.1)
		end
	end

	playState("Idle", 0)

	local controller = {
		tracks = tracks,
		generatedAnimations = generatedAnimations,
		animateScript = animateScript,
		animateWasEnabled = animateWasEnabled,
	}

	controller.runningConnection = humanoid.Running:Connect(function(speed)
		if speed > 10 and runTrack then
			playState("Run", speed)
		elseif speed > 0.1 and walkTrack then
			playState("Walk", speed)
		elseif speed > 0.1 and runTrack then
			playState("Run", speed)
		else
			playState("Idle", speed)
		end
	end)

	controller.diedConnection = humanoid.Died:Connect(function()
		stopAndDestroyController(character)
		stopAndDestroyActionState(character, 0.05)
	end)

	controller.ancestryConnection = character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			stopAndDestroyController(character)
			stopAndDestroyActionState(character, 0)
		end
	end)

	activeControllersByCharacter[character] = controller
end

function HeroAnimationBindings.PlayBasicAttack(config)
	local character = config.character
	local constants = config.constants
	local archetypeName = getResolvedArchetypeName(character, config)
	if not character or not constants or not archetypeName then
		return nil
	end

	local heroConfig = constants.HeroArchetypes and constants.HeroArchetypes[archetypeName]
	local timing = type(constants.ResolveHeroBasicAttackActionConfig) == "function"
		and constants.ResolveHeroBasicAttackActionConfig(heroConfig)
		or nil
	if type(timing) ~= "table" then
		return nil
	end

	return beginActionPlayback({
		character = character,
		constants = constants,
		heroArchetypeName = archetypeName,
		actionName = "BasicAttack",
		timing = timing,
	})
end

function HeroAnimationBindings.PlayAbilityAction(config)
	local character = config.character
	local constants = config.constants
	local abilityKey = config.abilityKey
	local archetypeName = getResolvedArchetypeName(character, config)
	if not character or not constants or not archetypeName or not abilityKey then
		return nil
	end

	local heroConfig = constants.HeroArchetypes and constants.HeroArchetypes[archetypeName]
	local actionConfig = type(constants.ResolveHeroAbilityActionConfig) == "function"
		and constants.ResolveHeroAbilityActionConfig(heroConfig, abilityKey)
		or nil
	if type(actionConfig) ~= "table" then
		return nil
	end

	local animationKey = actionConfig.AnimationKey or ("Cast_" .. tostring(abilityKey))
	local abilityRules = type(constants.ResolveHeroAbilityConfig) == "function"
		and constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
		or (heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey])
	return beginActionPlayback({
		character = character,
		constants = constants,
		heroArchetypeName = archetypeName,
		actionName = animationKey,
		timing = actionConfig,
		isChannelingAction = abilityRules
			and (abilityRules.AbilityType or abilityRules.Type) == constants.AbilityTypes.Channeling
			or false,
	})
end

return HeroAnimationBindings
