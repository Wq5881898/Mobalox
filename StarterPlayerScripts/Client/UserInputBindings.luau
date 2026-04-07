local UserInputBindings = {}

function UserInputBindings.CreateMovementHelpers(config)
	local localPlayer = config.localPlayer
	local playerGui = config.playerGui
	local starterGui = config.starterGui
	local requestRecall = config.requestRecall

	local lastMoveDirection = Vector3.zero
	local lastMoveDirectionTime = 0
	local lastRecallCancelRequestTime = 0

	local helpers = {}

	local function getLocalHumanoid()
		local character = localPlayer.Character
		return character and character:FindFirstChildOfClass("Humanoid") or nil
	end

	function helpers.recordCurrentMoveDirection()
		local humanoid = getLocalHumanoid()
		if not humanoid then
			return
		end

		local moveDirection = humanoid.MoveDirection
		if moveDirection.Magnitude > 0.05 then
			lastMoveDirection = Vector3.new(moveDirection.X, 0, moveDirection.Z).Unit
			lastMoveDirectionTime = os.clock()

			if localPlayer:GetAttribute("IsRecalling") == true and os.clock() - lastRecallCancelRequestTime > 0.2 then
				lastRecallCancelRequestTime = os.clock()
				requestRecall:FireServer()
			end
		end
	end

	function helpers.preserveMovementIfRecent()
		local humanoid = getLocalHumanoid()
		if not humanoid then
			return
		end
		if os.clock() - lastMoveDirectionTime > 0.25 then
			return
		end
		if lastMoveDirection.Magnitude <= 0.05 then
			return
		end

		task.defer(function()
			local currentHumanoid = getLocalHumanoid()
			if currentHumanoid and currentHumanoid.Health > 0 then
				currentHumanoid:Move(lastMoveDirection, false)
			end
		end)
	end

	function helpers.configureMobileJumpUi()
		pcall(function()
			starterGui:SetCore("JumpButtonEnabled", true)
		end)

		local touchGui = playerGui:FindFirstChild("TouchGui")
		if not touchGui then
			return
		end

		for _, descendant in touchGui:GetDescendants() do
			local loweredName = string.lower(descendant.Name)
			if descendant:IsA("GuiObject") and string.find(loweredName, "jump", 1, true) then
				descendant.Visible = true
				local uiScale = descendant:FindFirstChildOfClass("UIScale")
				if not uiScale then
					uiScale = Instance.new("UIScale")
					uiScale.Parent = descendant
				end
				uiScale.Scale = 0.1

				if loweredName == "jumpbutton" then
					descendant.AnchorPoint = Vector2.new(1, 1)
					descendant.Position = UDim2.new(1, -8, 1, -8)
				end

				if descendant:IsA("GuiButton") then
					descendant.Active = false
					descendant.AutoButtonColor = false
				end
			end
		end
	end

	return helpers
end

function UserInputBindings.CreateUiStateHelpers(config)
	local statsPanel = config.statsPanel
	local infoToggleButton = config.infoToggleButton
	local visionToggleButton = config.visionToggleButton
	local getInfoExpanded = config.getInfoExpanded
	local getVisionEnabled = config.getVisionEnabled

	local helpers = {}

	function helpers.refreshInfoPanelVisibility()
		if not statsPanel or not infoToggleButton then
			return
		end
		statsPanel.Visible = getInfoExpanded()
		infoToggleButton.Text = getInfoExpanded() and "Close" or "Info"
	end

	function helpers.refreshVisionButton()
		if not visionToggleButton then
			return
		end
		if getVisionEnabled() then
			visionToggleButton.Text = "Fog: ON"
			visionToggleButton.BackgroundColor3 = Color3.fromRGB(35, 85, 45)
		else
			visionToggleButton.Text = "Fog: OFF"
			visionToggleButton.BackgroundColor3 = Color3.fromRGB(85, 45, 45)
		end
	end

	return helpers
end

function UserInputBindings.CreateTargetingHelpers(config)
	local constants = config.constants
	local playersService = config.playersService
	local workspaceService = config.workspaceService
	local localPlayer = config.localPlayer
	local requestSetTarget = config.requestSetTarget
	local getEnemyMinionName = config.getEnemyMinionName
	local isEnemyPlayerHeroRootPart = config.isEnemyPlayerHeroRootPart
	local isEnemyVisionHero = config.isEnemyVisionHero
	local getEnemyTowerNames = config.getEnemyTowerNames
	local getEnemyBaseName = config.getEnemyBaseName
	local getGroundTargetIndicator = config.getGroundTargetIndicator
	local getCurrentTargetInstance = config.getCurrentTargetInstance
	local setCurrentTargetInstance = config.setCurrentTargetInstance
	local getCurrentTargetHighlight = config.getCurrentTargetHighlight
	local setCurrentTargetHighlight = config.setCurrentTargetHighlight
	local getCurrentAbilityRules = config.getCurrentAbilityRules
	local hiddenVisionTargets = config.hiddenVisionTargets
	local getVisionEnabled = config.getVisionEnabled

	local helpers = {}

	local function getLocalTeamName()
		local teamName = localPlayer:GetAttribute("TeamSide") or localPlayer:GetAttribute("SelectedTeam")
		if teamName == constants.Teams.Red or teamName == constants.Teams.Blue then
			return teamName
		end
		return constants.Teams.Default or constants.Teams.Red
	end

	local function getFriendlyMinionName()
		return getLocalTeamName() == constants.Teams.Red and constants.Minions.RedName or constants.Minions.Name
	end

	local function getFriendlyTowerNames()
		return getLocalTeamName() == constants.Teams.Red
			and (constants.Towers.RedTowerNames or {})
			or (constants.Towers.BlueTowerNames or {})
	end

	local function getFriendlyBaseName()
		return getLocalTeamName() == constants.Teams.Red and constants.Bases.RedBaseName or constants.Bases.BlueBaseName
	end

	local function isFriendlyPlayerHeroRootPart(target)
		if not target or target.Name ~= "HumanoidRootPart" then
			return false
		end
		local character = target.Parent
		local player = character and playersService:GetPlayerFromCharacter(character)
		if not player then
			return false
		end
		local playerTeam = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
		return playerTeam == getLocalTeamName()
	end

	local function isFriendlyAiHero(target)
		if not target or not target:IsA("BasePart") then
			return false
		end
		if target:GetAttribute("IsEnemyHero") ~= true then
			return false
		end
		return target:GetAttribute("TeamSide") == getLocalTeamName()
	end

	local function getAllAiHeroes()
		local targets = {}
		local heroesFolder = workspaceService:FindFirstChild(constants.EnemyHero.FolderName)
		if not heroesFolder then
			return targets
		end

		for _, candidate in heroesFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate:GetAttribute("IsEnemyHero") == true
				and (candidate:GetAttribute("Health") or 0) > 0
			then
				table.insert(targets, candidate)
			end
		end

		return targets
	end

	local function isTargetHiddenByFog(target)
		if not getVisionEnabled or getVisionEnabled() ~= true then
			return false
		end
		if not hiddenVisionTargets or not target then
			return false
		end
		return hiddenVisionTargets[target] == true
	end

	function helpers.isLockableTarget(target)
		if not target or not target:IsA("BasePart") then
			return false
		end

		if target.Name == getEnemyMinionName() then
			return not isTargetHiddenByFog(target)
		end

		if target.Name == getFriendlyMinionName() then
			return true
		end

		if target.Name == "HumanoidRootPart" and isEnemyPlayerHeroRootPart(target) then
			return not isTargetHiddenByFog(target)
		end

		if target.Name == "HumanoidRootPart" and isFriendlyPlayerHeroRootPart(target) then
			return true
		end

		if isFriendlyAiHero(target) then
			return true
		end

		if target.Name == constants.EnemyHero.Name and isEnemyVisionHero(target) then
			return not isTargetHiddenByFog(target)
		end

		if target:GetAttribute("IsTower") == true then
			for _, towerName in getEnemyTowerNames() do
				if towerName == target.Name then
					return not isTargetHiddenByFog(target)
				end
			end
			for _, towerName in getFriendlyTowerNames() do
				if towerName == target.Name then
					return true
				end
			end
		end

		if target:GetAttribute("IsBase") == true and target.Name == getEnemyBaseName() then
			return not isTargetHiddenByFog(target)
		end

		if target:GetAttribute("IsBase") == true and target.Name == getFriendlyBaseName() then
			return true
		end

		return false
	end

	function helpers.clearTargetHighlight()
		setCurrentTargetInstance(nil)
		local currentTargetHighlight = getCurrentTargetHighlight()
		if currentTargetHighlight and currentTargetHighlight.Parent then
			currentTargetHighlight:Destroy()
		end
		setCurrentTargetHighlight(nil)
	end

	local function resolveHighlightAdornee(target)
		if not target then
			return nil
		end

		if target.Name == "HumanoidRootPart" then
			return target.Parent
		end

		if target.Name == constants.Minions.Name or target.Name == constants.Minions.RedName then
			local visualsFolder = workspaceService:FindFirstChild("ClientMinionVisuals")
			if visualsFolder then
				for _, visualModel in ipairs(visualsFolder:GetChildren()) do
					if visualModel:IsA("Model") then
						local logicRef = visualModel:FindFirstChild("LogicMinionRef")
						if logicRef and logicRef:IsA("ObjectValue") and logicRef.Value == target then
							return visualModel
						end
					end
				end
			end
		end

		return target
	end

	function helpers.setTargetHighlight(target)
		helpers.clearTargetHighlight()
		if not target then
			return
		end

		local highlight = Instance.new("Highlight")
		highlight.Name = "LockedTargetHighlight"
		highlight.Adornee = resolveHighlightAdornee(target)
		highlight.FillColor = constants.Targeting.HighlightFillColor
		highlight.FillTransparency = constants.Targeting.HighlightFillTransparency
		highlight.OutlineColor = constants.Targeting.HighlightOutlineColor
		highlight.OutlineTransparency = constants.Targeting.HighlightOutlineTransparency
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = workspaceService

		setCurrentTargetInstance(target)
		setCurrentTargetHighlight(highlight)
	end

	function helpers.syncTargetToServer(target)
		if target and target.Parent and helpers.isLockableTarget(target) then
			requestSetTarget:FireServer(target)
		else
			requestSetTarget:FireServer(false)
		end
	end

	function helpers.clearTargetAndSync()
		helpers.clearTargetHighlight()
		helpers.syncTargetToServer(nil)
	end

	function helpers.setTargetAndSync(target)
		helpers.setTargetHighlight(target)
		helpers.syncTargetToServer(target)
	end

	function helpers.syncCurrentTargetForAbilityCast(abilityKey)
		local abilityRules = getCurrentAbilityRules(abilityKey)
		if not abilityRules then
			return
		end

		local abilityType = abilityRules.Type or constants.AbilityTypes.TargetedSingle
		local needsLockedTarget = abilityType == constants.AbilityTypes.TargetedSingle
			or abilityType == constants.AbilityTypes.BlinkToTarget
			or abilityType == constants.AbilityTypes.TargetedAllyBuff
			or (abilityType == constants.AbilityTypes.Channeling and abilityRules.RequireTarget ~= false)
		if not needsLockedTarget then
			return
		end

		helpers.syncTargetToServer(getCurrentTargetInstance())
	end

	function helpers.resolveLockableTargetFromHit(hitInstance)
		if not hitInstance or not hitInstance:IsA("Instance") then
			return nil
		end

		if hitInstance:IsA("BasePart") then
			local directLogicRef = hitInstance:FindFirstChild("LogicMinionRef")
			if directLogicRef and directLogicRef:IsA("ObjectValue") then
				local logicMinion = directLogicRef.Value
				if logicMinion and logicMinion:IsA("BasePart") and helpers.isLockableTarget(logicMinion) then
					return logicMinion
				end
			end
		end

		if hitInstance:IsA("BasePart") and helpers.isLockableTarget(hitInstance) then
			return hitInstance
		end

		local current = hitInstance
		while current and current ~= workspaceService do
			if current:IsA("Accessory") then
				local character = current.Parent
				local rootPart = character and character:FindFirstChild("HumanoidRootPart")
				if rootPart and helpers.isLockableTarget(rootPart) then
					return rootPart
				end
			elseif current:IsA("Model") then
				local logicMinionRef = current:FindFirstChild("LogicMinionRef")
				if logicMinionRef and logicMinionRef:IsA("ObjectValue") then
					local logicMinion = logicMinionRef.Value
					if logicMinion and logicMinion:IsA("BasePart") and helpers.isLockableTarget(logicMinion) then
						return logicMinion
					end
				end
				local rootPart = current:FindFirstChild("HumanoidRootPart")
				if rootPart and helpers.isLockableTarget(rootPart) then
					return rootPart
				end
			elseif current:IsA("BasePart") and helpers.isLockableTarget(current) then
				return current
			end
			current = current.Parent
		end

		return nil
	end

	function helpers.getNearbyScreenLockableTarget(camera, screenPosition)
		local searchRadius = 80
		local bestTarget = nil
		local bestDistance = math.huge

		local function considerTarget(candidate, health, radiusOverride)
			if not candidate or not candidate:IsA("BasePart") or not helpers.isLockableTarget(candidate) then
				return
			end
			if (health or 0) <= 0 then
				return
			end

			local screenPos = camera:WorldToScreenPoint(candidate.Position)
			if screenPos.Z <= 0 then
				return
			end

			local screenDistance = (Vector2.new(screenPos.X, screenPos.Y) - screenPosition).Magnitude
			local allowedRadius = radiusOverride or searchRadius
			if screenDistance < allowedRadius and screenDistance < bestDistance then
				bestDistance = screenDistance
				bestTarget = candidate
			end
		end

		local minionFolder = workspaceService:FindFirstChild(constants.Minions.MinionFolderName)
		if minionFolder then
			for _, minion in minionFolder:GetChildren() do
				if minion:IsA("BasePart") then
					considerTarget(minion, minion:GetAttribute("Health") or 0)
				end
			end
		end

		for _, player in playersService:GetPlayers() do
			if player ~= localPlayer then
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local rootPart = character and character:FindFirstChild("HumanoidRootPart")
				if rootPart and humanoid then
					considerTarget(rootPart, humanoid.Health)
				end
			end
		end

		for _, aiHero in getAllAiHeroes() do
			considerTarget(aiHero, aiHero:GetAttribute("Health") or 0)
		end

		local towersFolder = workspaceService:FindFirstChild(constants.Towers.TowerFolderName)
		if towersFolder then
			for _, towerName in getEnemyTowerNames() do
				local tower = towersFolder:FindFirstChild(towerName)
				if tower and tower:IsA("BasePart") then
					considerTarget(tower, tower:GetAttribute("Health") or 0, 110)
				end
			end

			local enemyBase = towersFolder:FindFirstChild(getEnemyBaseName())
			if enemyBase and enemyBase:IsA("BasePart") then
				considerTarget(enemyBase, enemyBase:GetAttribute("Health") or 0, 110)
			end
		end

		return bestTarget
	end

	function helpers.getLockableTargetFromScreen(screenPosition)
		if typeof(screenPosition) == "Vector3" then
			screenPosition = Vector2.new(screenPosition.X, screenPosition.Y)
		end

		local camera = workspaceService.CurrentCamera
		if not camera then
			return nil
		end

		local ray = camera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
		local raycastParams = RaycastParams.new()
		raycastParams.FilterType = Enum.RaycastFilterType.Exclude
		local filterList = {}
		if localPlayer.Character then
			table.insert(filterList, localPlayer.Character)
		end
		local groundTargetIndicator = getGroundTargetIndicator()
		if groundTargetIndicator then
			table.insert(filterList, groundTargetIndicator)
		end
		raycastParams.FilterDescendantsInstances = filterList

		local result = workspaceService:Raycast(ray.Origin, ray.Direction * 2000, raycastParams)
		if result then
			local resolved = helpers.resolveLockableTargetFromHit(result.Instance)
			if resolved then
				return resolved
			end
		end

		local nearbyTarget = helpers.getNearbyScreenLockableTarget(camera, screenPosition)
		if nearbyTarget then
			return nearbyTarget
		end

		local minionFolder = workspaceService:FindFirstChild(constants.Minions.MinionFolderName)
		if not minionFolder then
			return nil
		end

		local bestTarget = nil
		local bestDistance = math.huge
		local searchRadius = 80

		for _, minion in minionFolder:GetChildren() do
			if minion:IsA("BasePart") and helpers.isLockableTarget(minion) then
				local screenPos = camera:WorldToScreenPoint(minion.Position)
				if screenPos.Z > 0 then
					local screenDistance = (Vector2.new(screenPos.X, screenPos.Y) - screenPosition).Magnitude
					if screenDistance < searchRadius and screenDistance < bestDistance then
						local health = minion:GetAttribute("Health") or 0
						if health > 0 then
							bestDistance = screenDistance
							bestTarget = minion
						end
					end
				end
			end
		end

		if not bestTarget then
			for _, aiHero in getAllAiHeroes() do
				if helpers.isLockableTarget(aiHero) then
					local screenPos = camera:WorldToScreenPoint(aiHero.Position)
					if screenPos.Z > 0 then
						local screenDistance = (Vector2.new(screenPos.X, screenPos.Y) - screenPosition).Magnitude
						if screenDistance < searchRadius then
							local health = aiHero:GetAttribute("Health") or 0
							if health > 0 then
								bestTarget = aiHero
								break
							end
						end
					end
				end
			end
		end

		return bestTarget
	end

	return helpers
end

function UserInputBindings.BindHudButtons(config)
	local visionToggleButton = config.visionToggleButton
	local isMatchEnded = config.isMatchEnded
	local getVisionEnabled = config.getVisionEnabled
	local setVisionEnabled = config.setVisionEnabled
	local refreshVisionButton = config.refreshVisionButton
	local refreshVisionState = config.refreshVisionState
	local basicAttackButton = config.basicAttackButton
	local triggerAutoBasicAttack = config.triggerAutoBasicAttack
	local cycleTargetButton = config.cycleTargetButton
	local cycleVisiblePriorityTarget = config.cycleVisiblePriorityTarget
	local recallButton = config.recallButton
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local requestRecall = config.requestRecall
	local infoToggleButton = config.infoToggleButton
	local getInfoExpanded = config.getInfoExpanded
	local setInfoExpanded = config.setInfoExpanded
	local refreshInfoPanelVisibility = config.refreshInfoPanelVisibility
	local exitMatchButton = config.exitMatchButton
	local exitConfirmFrame = config.exitConfirmFrame
	local exitConfirmYesButton = config.exitConfirmYesButton
	local exitConfirmNoButton = config.exitConfirmNoButton
	local triggerLocalExitResult = config.triggerLocalExitResult
	local holdBasicAttackActive = false
	local holdBasicAttackLoopRunning = false

	local function startHoldBasicAttack()
		if holdBasicAttackLoopRunning then
			return
		end

		holdBasicAttackLoopRunning = true
		task.spawn(function()
			while holdBasicAttackActive do
				triggerAutoBasicAttack()
				task.wait(0.08)
			end
			holdBasicAttackLoopRunning = false
		end)
	end

	if visionToggleButton then
		visionToggleButton.MouseButton1Click:Connect(function()
			if isMatchEnded() then
				return
			end
			setVisionEnabled(not getVisionEnabled())
			refreshVisionButton()
			refreshVisionState()
		end)
	end

	basicAttackButton.InputBegan:Connect(function(inputObject)
		local isPressInput = inputObject.UserInputType == Enum.UserInputType.Touch
			or inputObject.UserInputType == Enum.UserInputType.MouseButton1
		if not isPressInput then
			return
		end
		holdBasicAttackActive = true
		triggerAutoBasicAttack()
		startHoldBasicAttack()
	end)

	basicAttackButton.InputEnded:Connect(function(inputObject)
		local isReleaseInput = inputObject.UserInputType == Enum.UserInputType.Touch
			or inputObject.UserInputType == Enum.UserInputType.MouseButton1
		if not isReleaseInput then
			return
		end
		holdBasicAttackActive = false
	end)

	cycleTargetButton.MouseButton1Click:Connect(function()
		cycleVisiblePriorityTarget()
	end)

	recallButton.MouseButton1Click:Connect(function()
		if isMatchEnded() or getActiveGroundTargetAbilityKey() then
			return
		end
		requestRecall:FireServer()
	end)

	if infoToggleButton then
		infoToggleButton.MouseButton1Click:Connect(function()
			setInfoExpanded(not getInfoExpanded())
			refreshInfoPanelVisibility()
		end)
	end

	if exitMatchButton and exitConfirmFrame and exitConfirmYesButton and exitConfirmNoButton then
		exitMatchButton.MouseButton1Click:Connect(function()
			if isMatchEnded() then
				return
			end
			exitConfirmFrame.Visible = not exitConfirmFrame.Visible
		end)

		exitConfirmNoButton.MouseButton1Click:Connect(function()
			exitConfirmFrame.Visible = false
		end)

		exitConfirmYesButton.MouseButton1Click:Connect(function()
			exitConfirmFrame.Visible = false
			if triggerLocalExitResult then
				triggerLocalExitResult()
			end
		end)
	end
end

function UserInputBindings.Bind(config)
	local userInputService = config.userInputService
	local constants = config.constants
	local isMatchEnded = config.isMatchEnded
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local isScreenPositionInTouchControlZone = config.isScreenPositionInTouchControlZone
	local getLockableTargetFromScreen = config.getLockableTargetFromScreen
	local setTargetAndSync = config.setTargetAndSync
	local confirmGroundTargeting = config.confirmGroundTargeting
	local cancelGroundTargeting = config.cancelGroundTargeting
	local syncCurrentTargetForAbilityCast = config.syncCurrentTargetForAbilityCast
	local requestCastAbility = config.requestCastAbility
	local preserveMovementIfRecent = config.preserveMovementIfRecent
	local isAbilityUnlockedLocally = config.isAbilityUnlockedLocally
	local shouldUseGroundTargeting = config.shouldUseGroundTargeting
	local isAbilityReadyLocally = config.isAbilityReadyLocally
	local beginGroundTargeting = config.beginGroundTargeting
	local requestUpgradeAbility = config.requestUpgradeAbility
	local canSelectHero = config.canSelectHero
	local getCurrentHeroArchetypeName = config.getCurrentHeroArchetypeName
	local requestSetHeroArchetype = config.requestSetHeroArchetype
	local cycleVisiblePriorityTarget = config.cycleVisiblePriorityTarget
	local requestRecall = config.requestRecall
	local mouse = config.mouse
	local isLockableTarget = config.isLockableTarget
	local resolveLockableTargetFromHit = config.resolveLockableTargetFromHit
	local clearTargetAndSync = config.clearTargetAndSync
	local requestBasicAttack = config.requestBasicAttack
	local playBasicAttackAnimation = config.playBasicAttackAnimation
	local playAbilityAnimation = config.playAbilityAnimation
	local isTouchGroundTargeting = config.isTouchGroundTargeting
	local getActiveSkillTouchInput = config.getActiveSkillTouchInput
	local setActiveSkillTouchInput = config.setActiveSkillTouchInput
	local updateGroundTargetIndicator = config.updateGroundTargetIndicator
	local getGroundTargetPositionFromScreen = config.getGroundTargetPositionFromScreen
	local skillButtons = config.skillButtons
	local setSuppressSkillButtonClickUntil = config.setSuppressSkillButtonClickUntil

	userInputService.InputBegan:Connect(function(input, gameProcessedEvent)
		if gameProcessedEvent and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end

		if isMatchEnded() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			if getActiveGroundTargetAbilityKey() then
				return
			end
			if isScreenPositionInTouchControlZone(input.Position) then
				return
			end

			local tappedTarget = getLockableTargetFromScreen(input.Position)
			if tappedTarget then
				setTargetAndSync(tappedTarget)
			end
			return
		end

		if getActiveGroundTargetAbilityKey() then
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				confirmGroundTargeting()
				return
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.Escape then
				cancelGroundTargeting()
				return
			end
		end

		if input.KeyCode == Enum.KeyCode.Q then
			if not isAbilityReadyLocally(constants.AbilityKeys.Q) then
				return
			end
			syncCurrentTargetForAbilityCast(constants.AbilityKeys.Q)
			if playAbilityAnimation and playAbilityAnimation(constants.AbilityKeys.Q) == false then
				return
			end
			requestCastAbility:FireServer(constants.AbilityKeys.Q)
		elseif input.KeyCode == Enum.KeyCode.E then
			if not isAbilityReadyLocally(constants.AbilityKeys.E) then
				return
			end
			syncCurrentTargetForAbilityCast(constants.AbilityKeys.E)
			if playAbilityAnimation and playAbilityAnimation(constants.AbilityKeys.E) == false then
				return
			end
			requestCastAbility:FireServer(constants.AbilityKeys.E)
		elseif input.KeyCode == Enum.KeyCode.R and isAbilityUnlockedLocally(constants.AbilityKeys.R) then
			local useGroundTargeting = shouldUseGroundTargeting(constants.AbilityKeys.R)
			local isReady = isAbilityReadyLocally(constants.AbilityKeys.R)
			if useGroundTargeting then
				if isReady then
					beginGroundTargeting(constants.AbilityKeys.R, false)
				end
			else
				if not isReady then
					return
				end
				if playAbilityAnimation and playAbilityAnimation(constants.AbilityKeys.R) == false then
					return
				end
				requestCastAbility:FireServer(constants.AbilityKeys.R)
			end
		elseif input.KeyCode == Enum.KeyCode.One then
			requestUpgradeAbility:FireServer(constants.AbilityKeys.Q)
		elseif input.KeyCode == Enum.KeyCode.Two then
			requestUpgradeAbility:FireServer(constants.AbilityKeys.E)
		elseif input.KeyCode == Enum.KeyCode.Three and isAbilityUnlockedLocally(constants.AbilityKeys.R) then
			requestUpgradeAbility:FireServer(constants.AbilityKeys.R)
		elseif input.KeyCode == Enum.KeyCode.H and canSelectHero() then
			local selectableHeroes = type(constants.GetSelectableHeroArchetypes) == "function"
				and constants.GetSelectableHeroArchetypes()
				or constants.HeroArchetypeOrder
			if #selectableHeroes == 0 then
				return
			end
			local currentName = getCurrentHeroArchetypeName()
			local currentIndex = 1
			for index, archetypeName in selectableHeroes do
				if archetypeName == currentName then
					currentIndex = index
					break
				end
			end
			local nextIndex = (currentIndex % #selectableHeroes) + 1
			requestSetHeroArchetype:FireServer(selectableHeroes[nextIndex])
		elseif input.KeyCode == Enum.KeyCode.T then
			cycleVisiblePriorityTarget()
		elseif input.KeyCode == Enum.KeyCode.B then
			requestRecall:FireServer()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			local rawTarget = mouse.Target
			local clickedTarget = resolveLockableTargetFromHit and resolveLockableTargetFromHit(rawTarget) or rawTarget
			if clickedTarget and isLockableTarget(clickedTarget) then
				setTargetAndSync(clickedTarget)
			else
				clearTargetAndSync()
			end

			if playBasicAttackAnimation and playBasicAttackAnimation() == false then
				return
			end
			requestBasicAttack:FireServer()
		end
	end)

	userInputService.InputChanged:Connect(function(inputObject, gameProcessedEvent)
		if gameProcessedEvent or not getActiveGroundTargetAbilityKey() then
			return
		end

		if inputObject.UserInputType == Enum.UserInputType.Touch then
			if isTouchGroundTargeting() and getActiveSkillTouchInput() and inputObject ~= getActiveSkillTouchInput() then
				return
			end
			setActiveSkillTouchInput(inputObject)
			updateGroundTargetIndicator(getGroundTargetPositionFromScreen(inputObject.Position))
		end
	end)

	userInputService.InputEnded:Connect(function(inputObject, gameProcessedEvent)
		if gameProcessedEvent then
			return
		end

		if isTouchGroundTargeting() and inputObject.UserInputType == Enum.UserInputType.Touch then
			if getActiveSkillTouchInput() and inputObject ~= getActiveSkillTouchInput() then
				return
			end
			local rButton = skillButtons[constants.AbilityKeys.R]
			if rButton then
				local buttonCenter = rButton.AbsolutePosition + (rButton.AbsoluteSize * 0.5)
				local distanceToCenter = (Vector2.new(inputObject.Position.X, inputObject.Position.Y) - buttonCenter).Magnitude
				setSuppressSkillButtonClickUntil(os.clock() + 0.2)
				setActiveSkillTouchInput(nil)
				if distanceToCenter <= 18 then
					cancelGroundTargeting()
				else
					confirmGroundTargeting()
				end
				return
			end
		end
	end)

	userInputService.TouchTap:Connect(function(touchPositions)
		if isMatchEnded() or getActiveGroundTargetAbilityKey() then
			return
		end

		local touchPosition = touchPositions and touchPositions[1]
		if not touchPosition then
			return
		end

		if isScreenPositionInTouchControlZone(touchPosition) then
			return
		end

		local tappedTarget = getLockableTargetFromScreen(touchPosition)
		if tappedTarget then
			setTargetAndSync(tappedTarget)
		end
	end)
end

return UserInputBindings
