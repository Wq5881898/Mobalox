local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")

local function resolveConstantsModule()
	local candidates = {
		sharedFolder:FindFirstChild("Constants"),
		sharedFolder:FindFirstChild("Constants.legacy"),
	}

	for _, candidate in candidates do
		if candidate and candidate:IsA("ModuleScript") then
			return candidate
		end
	end

	for _, candidate in candidates do
		if candidate then
			error(
				("Shared constants object must be a ModuleScript, but '%s' is a %s.")
					:format(candidate.Name, candidate.ClassName)
			)
		end
	end

	error("Missing Shared Constants module. Expected ModuleScript 'Constants' or 'Constants.legacy' under ReplicatedStorage.Shared.")
end

local constantsModule = resolveConstantsModule()
local Constants = require(constantsModule)
local localPlayer = Players.LocalPlayer
local mouse = localPlayer:GetMouse()
local playerGui = localPlayer:WaitForChild("PlayerGui")
local roomModeEnabled = Constants.Rooms and Constants.Rooms.Enabled == true
local clientFolder = script.Parent
assert(clientFolder, "ClientMain must be parented under Client folder")

local currentTargetHighlight = nil
local currentTargetInstance = nil
local visionEnabled = Constants.Vision.EnabledByDefault
local hiddenVisionTargets = {}
local matchEnded = false
local activeGroundTargetAbilityKey = nil
local groundTargetIndicator = nil
local activeSkillTouchInput = nil
local isTouchGroundTargeting = false
local suppressSkillButtonClickUntil = 0
local HeroAnimationBindings
local canAttemptLocalAction
local refreshTargetHud = function() end
local getLocalTeamName = function()
	return Constants.Teams.Default or Constants.Teams.Red
end
local getLocalTargetTeamName = function()
	return nil
end
local triggerLocalExitResult = function() end
local cameraAlignToken = 0

local function bindCameraToCharacter(character, tag)
	local camera = Workspace.CurrentCamera
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if camera and humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
		cameraAlignToken += 1
		local alignToken = cameraAlignToken
		local stepName = "SpawnCameraAlign_" .. tostring(localPlayer.UserId)
		local alignUntil = os.clock() + 3
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		local initialForward = rootPart and Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z) or Vector3.new(0, 0, -1)
		if initialForward.Magnitude <= 0.01 then
			initialForward = Vector3.new(0, 0, -1)
		else
			initialForward = initialForward.Unit
		end
		local cameraOffset = Vector3.new(0, 4.53, 0) - initialForward * 12.13
		pcall(function()
			RunService:UnbindFromRenderStep(stepName)
		end)
		RunService:BindToRenderStep(stepName, Enum.RenderPriority.Camera.Value + 1, function()
			if alignToken ~= cameraAlignToken or os.clock() >= alignUntil then
				RunService:UnbindFromRenderStep(stepName)
				return
			end
			if localPlayer.Character ~= character then
				RunService:UnbindFromRenderStep(stepName)
				return
			end

			local activeCamera = Workspace.CurrentCamera
			local rootPart = character:FindFirstChild("HumanoidRootPart")
			if not activeCamera or not rootPart then
				RunService:UnbindFromRenderStep(stepName)
				return
			end
			if UserInputService:GetMouseDelta().Magnitude > 0.01 then
				RunService:UnbindFromRenderStep(stepName)
				return
			end
			local focusPosition = rootPart.Position + Vector3.new(0, 2.5, 0)
			local cameraPosition = focusPosition + cameraOffset
			activeCamera.CFrame = CFrame.lookAt(cameraPosition, focusPosition)
			activeCamera.Focus = CFrame.new(focusPosition)
		end)
	end
end

local function playLocalHeroActionAnimation(actionKind, abilityKey)
	local character = localPlayer.Character
	if not character then
		return false
	end

	if canAttemptLocalAction and canAttemptLocalAction(actionKind, abilityKey) == false then
		return false
	end

	if actionKind == "BasicAttack" then
		return HeroAnimationBindings.PlayBasicAttack({
			character = character,
			constants = Constants,
			heroArchetypeName = localPlayer:GetAttribute("HeroArchetype"),
		})
	end

	if actionKind == "Ability" and abilityKey then
		return HeroAnimationBindings.PlayAbilityAction({
			character = character,
			constants = Constants,
			heroArchetypeName = localPlayer:GetAttribute("HeroArchetype"),
			abilityKey = abilityKey,
		})
	end

	return false
end

-- Centralized, type-safe module loading for client bindings.
-- This prevents repeated `script.Parent:WaitForChild(...)` optional-instance warnings.
local function requireClientModule(moduleName)
	local moduleInstance = clientFolder:WaitForChild(moduleName)
	assert(moduleInstance:IsA("ModuleScript"), moduleName .. " must be a ModuleScript")
	return require(moduleInstance)
end

local UserInputBindings = requireClientModule("UserInputBindings")
local SkillInputBindings = requireClientModule("SkillInputBindings")
local HeroSelectionBindings = requireClientModule("HeroSelectionBindings")
local RoomPanelBindings = requireClientModule("RoomPanelBindings")
local MatchAndLoopBindings = requireClientModule("MatchAndLoopBindings")
local BattleRoomEventBindings = requireClientModule("BattleRoomEventBindings")
local BillboardBindings = requireClientModule("BillboardBindings")
HeroAnimationBindings = requireClientModule("HeroAnimationBindings")
local MinionVisualBindings = requireClientModule("MinionVisualBindings")
local MinimapBindings = requireClientModule("MinimapBindings")
local TutorialGuideBindings = requireClientModule("TutorialGuideBindings")
local HudBarsBindings = requireClientModule("HudBarsBindings")
local HeroHealthWatcherBindings = requireClientModule("HeroHealthWatcherBindings")
local CombatActionButtonsBindings = requireClientModule("CombatActionButtonsBindings")
local RoomPanelViewBindings = requireClientModule("RoomPanelViewBindings")
local ClientHudViewBindings = requireClientModule("ClientHudViewBindings")
local RoomPanelRuntimeBindings = requireClientModule("RoomPanelRuntimeBindings")
local RoomRuntimeContext = requireClientModule("RoomRuntimeContext")
local ClientRemotes = requireClientModule("ClientRemotes")
local tutorialGuideConfig = require(sharedFolder:WaitForChild("TutorialGuideConfig"))

localPlayer.CharacterAdded:Connect(function(character)
	bindCameraToCharacter(character, "CharacterAdded")
	HeroAnimationBindings.BindLocomotion({
		character = character,
		constants = Constants,
		heroArchetypeName = localPlayer:GetAttribute("HeroArchetype"),
	})
end)

if localPlayer.Character then
	bindCameraToCharacter(localPlayer.Character, "initial")
	HeroAnimationBindings.BindLocomotion({
		character = localPlayer.Character,
		constants = Constants,
		heroArchetypeName = localPlayer:GetAttribute("HeroArchetype"),
	})
end

local clientRemotes = ClientRemotes.Load(ReplicatedStorage, Constants)

local movementHelpers = UserInputBindings.CreateMovementHelpers({
	localPlayer = localPlayer,
	playerGui = playerGui,
	starterGui = StarterGui,
	requestRecall = clientRemotes.recall,
})
local recordCurrentMoveDirection = movementHelpers.recordCurrentMoveDirection
local preserveMovementIfRecent = movementHelpers.preserveMovementIfRecent
local configureMobileJumpUi = movementHelpers.configureMobileJumpUi

-- Temporary: hide Roblox default health CoreGui (rounded top-right bar),
-- keep only custom HP/MP HUD bars.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local hudView = ClientHudViewBindings.Create(playerGui, Constants, HeroSelectionBindings.BuildHeroSelectButtons)
local hudGui = hudView.hudGui

local infoExpanded = false
local refreshInfoPanelVisibility = function() end
local refreshVisionButton = function() end
local refreshInfoPanelContents = function() end

local hudBars = HudBarsBindings.Create(hudGui)

local uiStateHelpers = UserInputBindings.CreateUiStateHelpers({
	statsPanel = hudView.statsPanel,
	infoToggleButton = hudView.infoToggleButton,
	visionToggleButton = hudView.visionToggleButton,
	getInfoExpanded = function()
		return infoExpanded
	end,
	getVisionEnabled = function()
		return visionEnabled
	end,
})
refreshInfoPanelVisibility = uiStateHelpers.refreshInfoPanelVisibility
refreshVisionButton = uiStateHelpers.refreshVisionButton
refreshInfoPanelVisibility()

local actionButtons = CombatActionButtonsBindings.Create(hudGui)
local recallButton = actionButtons.recallButton
local basicAttackButton = actionButtons.basicAttackButton
local cycleTargetButton = actionButtons.cycleTargetButton

task.spawn(function()
	while hudGui.Parent do
		configureMobileJumpUi()
		task.wait(0.5)
	end
end)

RunService.RenderStepped:Connect(function()
	recordCurrentMoveDirection()
	refreshTargetHud()
end)

refreshVisionButton()
MinionVisualBindings.Start(Constants)

local roomSystemAvailable = roomModeEnabled
	and clientRemotes.createBattle ~= nil
	and clientRemotes.listBattles ~= nil
	and clientRemotes.joinBattle ~= nil
	and clientRemotes.leaveBattle ~= nil
	and clientRemotes.selectBattleTeam ~= nil
	and clientRemotes.selectBattleHero ~= nil
	and clientRemotes.setBattleHeroRule ~= nil
	and clientRemotes.startBattle ~= nil
	and clientRemotes.claimAiSlot ~= nil
	and clientRemotes.getBattleState ~= nil
local roomRuntime = RoomRuntimeContext.Create({
	constants = Constants,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	hudGui = hudGui,
	roomModeEnabled = roomModeEnabled,
	roomSystemAvailable = roomSystemAvailable,
	roomPanelBindings = RoomPanelBindings,
	roomPanelViewBindings = RoomPanelViewBindings,
	roomPanelRuntimeBindings = RoomPanelRuntimeBindings,
	clientRemotes = clientRemotes,
})
local roomPanelView = roomRuntime.roomPanelView

TutorialGuideBindings.Create({
	constants = Constants,
	hudGui = hudGui,
	playerGui = playerGui,
	tutorialConfig = tutorialGuideConfig,
	completeTutorialRemote = clientRemotes.completeTutorial,
	guideButton = hudView.gameGuideButton,
})

local skillButtons = SkillInputBindings.BuildSkillButtons({
	constants = Constants,
	parent = hudGui,
})

local heroHelpers = HeroSelectionBindings.CreateHelpers({
	constants = Constants,
	playersService = Players,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	isRoomModeEnabled = function()
		return roomModeEnabled
	end,
	isMatchEnded = function()
		return matchEnded
	end,
})
local function getCurrentHeroConfig()
	return Constants.HeroArchetypes[heroHelpers.getCurrentHeroArchetypeName()]
end

local function getLocalRootPart()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") or nil
end

local function resolveTargetWorldPosition(target)
	if not target or not target.Parent then
		return nil
	end
	if target:IsA("BasePart") then
		return target.Position
	end
	if target:IsA("Model") then
		local rootPart = target.PrimaryPart or target:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			return rootPart.Position
		end
	end

	return nil
end

local function getDisplayNameForTarget(target)
	if not target then
		return "Target"
	end

	if target.Name == "HumanoidRootPart" then
		local character = target.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		if player then
			return player.DisplayName or player.Name
		end
		return character and character.Name or "Hero"
	end

	if target:GetAttribute("IsEnemyHero") == true then
		local archetypeName = target:GetAttribute("UnitHeroArchetype")
		local heroConfig = archetypeName and Constants.HeroArchetypes[archetypeName]
		return (heroConfig and heroConfig.DisplayName) or archetypeName or target.Name
	end

	return target.Name
end

local function getTargetResourceState(target)
	if not target or not target.Parent then
		return nil
	end

	if target.Name == "HumanoidRootPart" then
		local character = target.Parent
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return nil
		end

		local player = character and Players:GetPlayerFromCharacter(character)
		local mana = 0
		local maxMana = 0
		if player then
			mana = math.max(tonumber(player:GetAttribute("Mana")) or 0, 0)
			maxMana = math.max(tonumber(player:GetAttribute("MaxMana")) or 0, 0)
		end

		return {
			name = getDisplayNameForTarget(target),
			health = math.max(humanoid.Health, 0),
			maxHealth = math.max(humanoid.MaxHealth, 1),
			mana = mana,
			maxMana = maxMana,
		}
	end

	local health = tonumber(target:GetAttribute("Health"))
	local maxHealth = tonumber(target:GetAttribute("MaxHealth"))
	if health == nil and maxHealth == nil then
		return nil
	end

	return {
		name = getDisplayNameForTarget(target),
		health = math.max(health or 0, 0),
		maxHealth = math.max(maxHealth or health or 1, 1),
		mana = math.max(tonumber(target:GetAttribute("Mana")) or 0, 0),
		maxMana = math.max(tonumber(target:GetAttribute("MaxMana")) or 0, 0),
	}
end

refreshTargetHud = function()
	local currentBattleRoomState = roomRuntime and roomRuntime.state and roomRuntime.state.currentBattleRoomState or nil
	local roomStatus = currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status or nil
	local blockCombatHudByRoomState = roomModeEnabled and roomStatus ~= "playing"
	if heroHelpers.isPreMatchSelectionOpen() or blockCombatHudByRoomState then
		local targetHealthBarFrame = hudBars.targetHealthBarFrame
		local targetManaBarFrame = hudBars.targetManaBarFrame
		local targetBarsTitle = hudBars.targetBarsTitle
		if targetHealthBarFrame then
			targetHealthBarFrame.Visible = false
		end
		if targetManaBarFrame then
			targetManaBarFrame.Visible = false
		end
		if targetBarsTitle then
			targetBarsTitle.Visible = false
		end
		return
	end

	local target = currentTargetInstance
	local state = getTargetResourceState(target)

	local targetHealthBarFrame = hudBars.targetHealthBarFrame
	local targetHealthBarFill = hudBars.targetHealthBarFill
	local targetHealthBarLabel = hudBars.targetHealthBarLabel
	local targetManaBarFrame = hudBars.targetManaBarFrame
	local targetManaBarFill = hudBars.targetManaBarFill
	local targetManaBarLabel = hudBars.targetManaBarLabel
	local targetBarsTitle = hudBars.targetBarsTitle

	if not targetHealthBarFrame or not targetHealthBarFill or not targetHealthBarLabel then
		return
	end

	if not state then
		targetHealthBarFrame.Visible = false
		if targetBarsTitle then
			targetBarsTitle.Visible = false
		end
		if targetManaBarFrame then
			targetManaBarFrame.Visible = false
		end
		return
	end

	local healthRatio = math.clamp(state.health / math.max(state.maxHealth, 1), 0, 1)
	local targetTeamName = getLocalTargetTeamName(target)
	local isFriendlyTarget = targetTeamName ~= nil and targetTeamName == getLocalTeamName()
	targetHealthBarFill.BackgroundColor3 = isFriendlyTarget
		and Color3.fromRGB(95, 205, 110)
		or Color3.fromRGB(205, 95, 95)
	targetHealthBarFrame.Visible = true
	if targetBarsTitle then
		targetBarsTitle.Visible = true
		targetBarsTitle.Text = ("Target: %s"):format(state.name)
	end
	targetHealthBarFill.Size = UDim2.fromScale(healthRatio, 1)
	targetHealthBarLabel.Text = ("HP %d / %d"):format(
		math.floor(state.health + 0.5),
		math.floor(state.maxHealth + 0.5)
	)

	if targetManaBarFrame and targetManaBarFill and targetManaBarLabel then
		local showMana = state.maxMana > 0
		targetManaBarFrame.Visible = showMana
		if showMana then
			local manaRatio = math.clamp(state.mana / math.max(state.maxMana, 1), 0, 1)
			targetManaBarFill.Size = UDim2.fromScale(manaRatio, 1)
			targetManaBarLabel.Text = ("MP %d / %d"):format(
				math.floor(state.mana + 0.5),
				math.floor(state.maxMana + 0.5)
			)
		end
	end
end

local function resolveTargetBasePart(target)
	if not target or not target.Parent then
		return nil
	end
	if target:IsA("BasePart") then
		return target
	end
	if target:IsA("Model") then
		local rootPart = target.PrimaryPart or target:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			return rootPart
		end
	end

	return nil
end

local function getLocalTargetHitRadius(target)
	local targetPart = resolveTargetBasePart(target)
	if not targetPart then
		return 0
	end

	return math.max(targetPart.Size.X, targetPart.Size.Z) * 0.5
end

local function isTargetAliveLocally(target)
	if not target or not target.Parent then
		return false
	end

	local model = target:IsA("Model") and target or target.Parent
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		return humanoid.Health > 0
	end

	return true
end

local function getEdgeAwareDistanceToTarget(target)
	local rootPart = getLocalRootPart()
	local targetPart = resolveTargetBasePart(target)
	if not rootPart or not targetPart then
		return math.huge
	end

	local centerDistance = (
		Vector2.new(rootPart.Position.X, rootPart.Position.Z)
		- Vector2.new(targetPart.Position.X, targetPart.Position.Z)
	).Magnitude
	local targetRadius = getLocalTargetHitRadius(target)
	local sourceRadius = math.max(2, math.max(rootPart.Size.X, rootPart.Size.Z) * 0.5)
	return math.max(centerDistance - targetRadius - sourceRadius, 0)
end

local function isTargetInRange(maxRange, target)
	return getEdgeAwareDistanceToTarget(target) <= (tonumber(maxRange) or 0)
end

getLocalTeamName = function()
	local teamName = localPlayer:GetAttribute("TeamSide") or localPlayer:GetAttribute("SelectedTeam")
	if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
		return teamName
	end

	return Constants.Teams.Default or Constants.Teams.Red
end

MinimapBindings.Start({
	hudGui = hudGui,
	constants = Constants,
	getLocalTeamName = getLocalTeamName,
	getCurrentBattleRoomState = function()
		return roomRuntime and roomRuntime.state and roomRuntime.state.currentBattleRoomState or nil
	end,
	hiddenVisionTargets = hiddenVisionTargets,
})

local function getEnemyMinionName()
	return getLocalTeamName() == Constants.Teams.Red and Constants.Minions.Name or Constants.Minions.RedName
end

local function getEnemyTowerNames()
	return getLocalTeamName() == Constants.Teams.Red
		and (Constants.Towers.BlueTowerNames or {})
		or (Constants.Towers.RedTowerNames or {})
end

local function getEnemyBaseName()
	return getLocalTeamName() == Constants.Teams.Red and Constants.Bases.BlueBaseName or Constants.Bases.RedBaseName
end

getLocalTargetTeamName = function(target)
	local targetPart = resolveTargetBasePart(target)
	if not targetPart then
		return nil
	end

	if targetPart.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(targetPart.Parent)
		if targetPlayer then
			return targetPlayer:GetAttribute("TeamSide") or targetPlayer:GetAttribute("SelectedTeam")
		end
	end

	if targetPart:GetAttribute("IsEnemyHero") == true then
		return getLocalTeamName() == Constants.Teams.Red and Constants.Teams.Blue or Constants.Teams.Red
	end

	if targetPart:GetAttribute("IsTower") == true or targetPart:GetAttribute("IsBase") == true then
		if string.find(targetPart.Name, "Blue", 1, true) == 1 then
			return Constants.Teams.Blue
		elseif string.find(targetPart.Name, "Red", 1, true) == 1 then
			return Constants.Teams.Red
		end
	end

	if targetPart.Name == Constants.Minions.Name then
		return Constants.Teams.Blue
	end
	if targetPart.Name == Constants.Minions.RedName then
		return Constants.Teams.Red
	end

	return nil
end

local function isEnemyTargetLocally(target)
	local targetTeamName = getLocalTargetTeamName(target)
	local localTeamName = getLocalTeamName()
	return targetTeamName ~= nil and localTeamName ~= nil and targetTeamName ~= localTeamName
end

local function isFriendlyHeroTargetLocally(target)
	local targetPart = resolveTargetBasePart(target)
	if not targetPart then
		return false
	end

	local targetTeamName = getLocalTargetTeamName(targetPart)
	local localTeamName = getLocalTeamName()
	if targetTeamName == nil or localTeamName == nil or targetTeamName ~= localTeamName then
		return false
	end

	return targetPart.Name == "HumanoidRootPart" or targetPart:GetAttribute("IsEnemyHero") == true
end

local function isFriendlyHeroOrMinionTargetLocally(target)
	local targetPart = resolveTargetBasePart(target)
	if not targetPart then
		return false
	end
	if not isTargetAliveLocally(targetPart) then
		return false
	end

	local targetTeamName = getLocalTargetTeamName(targetPart)
	local localTeamName = getLocalTeamName()
	if targetTeamName == nil or localTeamName == nil or targetTeamName ~= localTeamName then
		return false
	end

	if targetPart.Name == "HumanoidRootPart" then
		return true
	end

	if targetPart:GetAttribute("IsEnemyHero") == true then
		return true
	end

	return targetPart.Name == Constants.Minions.Name or targetPart.Name == Constants.Minions.RedName
end

local billboardController = BillboardBindings.CreateController({
	constants = Constants,
	playersService = Players,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	getLocalTeamName = getLocalTeamName,
})

local function isEnemyVisionHero(target)
	return target
		and target:GetAttribute("IsEnemyHero") == true
		and target:GetAttribute("TeamSide") ~= getLocalTeamName()
end

local function isEnemyPlayerHeroRootPart(target)
	if not target or target.Name ~= "HumanoidRootPart" then
		return false
	end

	local character = target.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local player = Players:GetPlayerFromCharacter(character)
	if not player or player == localPlayer then
		return false
	end

	local teamName = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
	local isValidTeam = teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue
	return isValidTeam and teamName ~= getLocalTeamName()
end

local targetingHelpers = UserInputBindings.CreateTargetingHelpers({
	constants = Constants,
	playersService = Players,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	requestSetTarget = clientRemotes.setTarget,
	getEnemyMinionName = function()
		return getEnemyMinionName()
	end,
	isEnemyPlayerHeroRootPart = function(target)
		return isEnemyPlayerHeroRootPart(target)
	end,
	isEnemyVisionHero = function(target)
		return isEnemyVisionHero(target)
	end,
	getEnemyTowerNames = function()
		return getEnemyTowerNames()
	end,
	getEnemyBaseName = function()
		return getEnemyBaseName()
	end,
	getGroundTargetIndicator = function()
		return groundTargetIndicator
	end,
	getCurrentTargetInstance = function()
		return currentTargetInstance
	end,
	setCurrentTargetInstance = function(value)
		currentTargetInstance = value
	end,
	getCurrentTargetHighlight = function()
		return currentTargetHighlight
	end,
	setCurrentTargetHighlight = function(value)
		currentTargetHighlight = value
	end,
	getCurrentAbilityRules = heroHelpers.getCurrentAbilityRules,
	hiddenVisionTargets = hiddenVisionTargets,
	getVisionEnabled = function()
		return visionEnabled
	end,
})

local function getNearestAutoBasicAttackTarget(attackRange)
	local bestTarget = nil
	local bestDistance = math.huge
	local checked = {}

	local function considerTarget(candidate)
		if not candidate or checked[candidate] then
			return
		end
		checked[candidate] = true
		if not targetingHelpers.isLockableTarget(candidate) then
			return
		end
		if not isTargetAliveLocally(candidate) then
			return
		end
		if not isEnemyTargetLocally(candidate) then
			return
		end

		local edgeAwareDistance = getEdgeAwareDistanceToTarget(candidate)
		if edgeAwareDistance <= (tonumber(attackRange) or 0) and edgeAwareDistance < bestDistance then
			bestDistance = edgeAwareDistance
			bestTarget = candidate
		end
	end

	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionFolder then
		for _, minion in minionFolder:GetChildren() do
			if minion:IsA("BasePart") then
				considerTarget(minion)
			end
		end
	end

	local enemyHeroFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if enemyHeroFolder then
		for _, enemyHero in enemyHeroFolder:GetChildren() do
			if enemyHero:IsA("BasePart") then
				considerTarget(enemyHero)
			end
		end
	end

	local towersFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
	if towersFolder then
		for _, candidate in towersFolder:GetChildren() do
			if candidate:IsA("BasePart") then
				considerTarget(candidate)
			end
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			local character = player.Character
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if rootPart and rootPart:IsA("BasePart") then
				considerTarget(rootPart)
			end
		end
	end

	return bestTarget, bestDistance
end

canAttemptLocalAction = function(actionKind, abilityKey)
	local heroConfig = getCurrentHeroConfig()
	if not heroConfig then
		return false
	end

	if actionKind == "BasicAttack" then
		local attackRange = heroConfig.BasicAttackRange or Constants.Heroes.BasicAttackRange
		local target = currentTargetInstance
		if not target or not isTargetAliveLocally(target) or not isEnemyTargetLocally(target) then
			local autoTarget, autoTargetDistance = getNearestAutoBasicAttackTarget(attackRange)
			if autoTarget then
				return true
			end
			return false
		end

		local inRange = isTargetInRange(attackRange, target)
		if inRange then
			return true
		end

		local autoTarget, autoTargetDistance = getNearestAutoBasicAttackTarget(attackRange)
		if autoTarget then
			return true
		end

		return false
	end

	if actionKind ~= "Ability" or not abilityKey then
		return true
	end

	local abilityRules = heroHelpers.getCurrentAbilityRules(abilityKey)
	if not abilityRules then
		return false
	end

	local abilityType = abilityRules.AbilityType or abilityRules.Type
	if abilityType == Constants.AbilityTypes.TargetedSingle
		or abilityType == Constants.AbilityTypes.BlinkToTarget
	then
		local target = currentTargetInstance
		if not target or not isTargetAliveLocally(target) or not isEnemyTargetLocally(target) then
			return false
		end
		return isTargetInRange(abilityRules.CastRange or 0, target)
	end

	if abilityType == Constants.AbilityTypes.TargetedAllyBuff then
		local target = currentTargetInstance
		if not target or not isFriendlyHeroOrMinionTargetLocally(target) then
			return false
		end
		return isTargetInRange(abilityRules.CastRange or 0, target)
	end

	if abilityType == Constants.AbilityTypes.Channeling and abilityRules.RequireTarget ~= false then
		local target = currentTargetInstance
		if not target or not isTargetAliveLocally(target) or not isEnemyTargetLocally(target) then
			return false
		end
		return isTargetInRange(abilityRules.CastRange or 0, target)
	end

	return true
end

local groundTargetingHelpers = SkillInputBindings.CreateGroundTargetingHelpers({
	constants = Constants,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	userInputService = UserInputService,
	mouse = mouse,
	requestCastAbility = clientRemotes.castAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	playAbilityAnimation = function(abilityKey)
		return playLocalHeroActionAnimation("Ability", abilityKey)
	end,
	getCurrentAbilityRules = heroHelpers.getCurrentAbilityRules,
	isAbilityReadyLocally = heroHelpers.isAbilityReadyLocally,
	isMatchEnded = function()
		return matchEnded
	end,
	getGroundTargetIndicator = function()
		return groundTargetIndicator
	end,
	setGroundTargetIndicator = function(value)
		groundTargetIndicator = value
	end,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	setActiveGroundTargetAbilityKey = function(value)
		activeGroundTargetAbilityKey = value
	end,
	getActiveSkillTouchInput = function()
		return activeSkillTouchInput
	end,
	setActiveSkillTouchInput = function(value)
		activeSkillTouchInput = value
	end,
	getIsTouchGroundTargeting = function()
		return isTouchGroundTargeting
	end,
	setIsTouchGroundTargeting = function(value)
		isTouchGroundTargeting = value
	end,
	basicAttackButton = basicAttackButton,
	cycleTargetButton = cycleTargetButton,
	recallButton = recallButton,
	infoToggleButton = hudView.infoToggleButton,
	visionToggleButton = hudView.visionToggleButton,
	skillButtons = skillButtons,
	getExtraRaycastFilter = function()
		local extra = {}
		if roomPanelView.battlePanel then
			table.insert(extra, roomPanelView.battlePanel)
		end
		return extra
	end,
})

local fxHelpers = SkillInputBindings.CreateFxHelpers({
    constants = Constants,
    workspaceService = Workspace,
    getCurrentAbilityRules = heroHelpers.getCurrentAbilityRules,
})
local playProjectileFx = fxHelpers.playProjectileFx
local playGroundImpactFx = fxHelpers.playGroundImpactFx
local playBasicAttackFx = fxHelpers.playBasicAttackFx
SkillInputBindings.BindFx({
	playAbilityFx = clientRemotes.playAbilityFx,
	playCombatFx = clientRemotes.playCombatFx,
	playProjectileFx = playProjectileFx,
	playGroundImpactFx = playGroundImpactFx,
	playBasicAttackFx = playBasicAttackFx,
})

local visionHelpers = MatchAndLoopBindings.CreateVisionHelpers({
    constants = Constants,
    playersService = Players,
    workspaceService = Workspace,
    localPlayer = localPlayer,
    getCurrentHeroConfig = getCurrentHeroConfig,
    getLocalTeamName = getLocalTeamName,
    getEnemyMinionName = getEnemyMinionName,
    getEnemyTowerNames = getEnemyTowerNames,
    getEnemyBaseName = getEnemyBaseName,
    isEnemyVisionHero = isEnemyVisionHero,
    isEnemyPlayerHeroRootPart = isEnemyPlayerHeroRootPart,
    isLockableTarget = targetingHelpers.isLockableTarget,
    setTargetAndSync = targetingHelpers.setTargetAndSync,
    clearTargetAndSync = targetingHelpers.clearTargetAndSync,
    getCurrentTargetInstance = function()
        return currentTargetInstance
    end,
    getMatchEnded = function()
        return matchEnded
    end,
    getActiveGroundTargetAbilityKey = function()
        return activeGroundTargetAbilityKey
    end,
    requestBasicAttack = clientRemotes.basicAttack,
    playBasicAttackAnimation = function()
        return playLocalHeroActionAnimation("BasicAttack")
    end,
    preserveMovementIfRecent = preserveMovementIfRecent,
    hiddenVisionTargets = hiddenVisionTargets,
    getVisionEnabled = function()
        return visionEnabled
    end,
})

local hudHelpers = MatchAndLoopBindings.CreateHudHelpers({
    constants = Constants,
    localPlayer = localPlayer,
    workspaceService = Workspace,
    roomModeEnabled = roomModeEnabled,
    getCurrentHeroConfig = getCurrentHeroConfig,
    getCurrentHeroArchetypeName = heroHelpers.getCurrentHeroArchetypeName,
    isAbilityUnlockedLocally = heroHelpers.isAbilityUnlockedLocally,
    isPreMatchSelectionOpen = heroHelpers.isPreMatchSelectionOpen,
    canSelectTeam = heroHelpers.canSelectTeam,
    canSelectHero = heroHelpers.canSelectHero,
    buildTeamListText = heroHelpers.buildTeamListText,
    buildInfoScoreboardTeamBlock = heroHelpers.buildInfoScoreboardTeamBlock,
    getCurrentBattleRoomState = function()
        return roomRuntime.state.currentBattleRoomState
    end,
    isBattlePanelVisible = function()
        return roomPanelView.battlePanel and roomPanelView.battlePanel.Visible or false
    end,
    isMatchEnded = function()
        return matchEnded
    end,
    statsPanel = hudView.statsPanel,
    statsLabel = hudView.statsLabel,
    respawnLabel = hudView.respawnLabel,
    heroSelectFrame = hudView.heroSelectFrame,
    heroSelectTimer = hudView.heroSelectTimer,
    heroSelectTitle = hudView.heroSelectTitle,
    heroSelectMode = hudView.heroSelectMode,
    redTeamListLabel = hudView.redTeamListLabel,
    blueTeamListLabel = hudView.blueTeamListLabel,
    unassignedPlayersLabel = hudView.unassignedPlayersLabel,
    teamRedButton = hudView.teamRedButton,
    teamBlueButton = hudView.teamBlueButton,
    heroSelectButtons = hudView.heroSelectButtons,
    basicAttackButton = basicAttackButton,
    cycleTargetButton = cycleTargetButton,
    recallButton = recallButton,
    skillButtons = skillButtons,
    matchTimerLabel = hudBars.matchTimerLabel,
    selfBarsTitle = hudBars.selfBarsTitle,
    healthBarFrame = hudBars.healthBarFrame,
    healthBarFill = hudBars.healthBarFill,
    healthBarLabel = hudBars.healthBarLabel,
    manaBarFrame = hudBars.manaBarFrame,
    manaBarFill = hudBars.manaBarFill,
    manaBarLabel = hudBars.manaBarLabel,
    targetBarsTitle = hudBars.targetBarsTitle,
    targetHealthBarFrame = hudBars.targetHealthBarFrame,
    targetManaBarFrame = hudBars.targetManaBarFrame,
	infoToggleButton = hudView.infoToggleButton,
	visionToggleButtonTopLeft = hudView.visionToggleButton,
	exitMatchButton = hudBars.exitMatchButton,
	exitConfirmFrame = hudBars.exitConfirmFrame,
})

refreshInfoPanelContents = hudHelpers.refreshHud

do
	local lastInfoPanelRefreshTime = 0
	RunService.RenderStepped:Connect(function()
		if not infoExpanded then
			return
		end
		local now = os.clock()
		if now - lastInfoPanelRefreshTime >= 0.25 then
			lastInfoPanelRefreshTime = now
			refreshInfoPanelContents()
		end
	end)
end

roomRuntime.CreateController(function()
	hudHelpers.refreshSkillButtons()
end)

MatchAndLoopBindings.BindPlayerAttributeWatches({
	localPlayer = localPlayer,
	constants = Constants,
	refreshHud = hudHelpers.refreshHud,
	refreshSkillButtons = hudHelpers.refreshSkillButtons,
	refreshHeroSelectionUi = hudHelpers.refreshHeroSelectionUi,
})

HeroHealthWatcherBindings.Bind(localPlayer, hudHelpers.refreshHud)

billboardController.bind(hudGui)

hudHelpers.refreshHud()
refreshTargetHud()
hudHelpers.refreshSkillButtons()
hudHelpers.refreshHeroSelectionUi()
refreshInfoPanelVisibility()
hudHelpers.refreshMatchTimer()
billboardController.refreshAllUnitHealthBarColors()
billboardController.refreshAllUnitStatusLabels()
if roomModeEnabled then
	roomRuntime.RefreshCurrentBattleState()
	if roomSystemAvailable then
		roomRuntime.RefreshBattleRoomLists()
	end
	roomRuntime.RefreshBattlePanel()
end

roomRuntime.BindRuntime()

HeroSelectionBindings.Bind({
	teamRedButton = hudView.teamRedButton,
	teamBlueButton = hudView.teamBlueButton,
	canSelectTeam = heroHelpers.canSelectTeam,
	requestSetTeam = clientRemotes.setTeam,
	constants = Constants,
	heroSelectButtons = hudView.heroSelectButtons,
	canSelectHero = heroHelpers.canSelectHero,
	requestSetHeroArchetype = clientRemotes.setHeroArchetype,
})

SkillInputBindings.Bind({
	skillButtons = skillButtons,
	isMatchEnded = function()
		return matchEnded
	end,
	getSuppressSkillButtonClickUntil = function()
		return suppressSkillButtonClickUntil
	end,
	shouldUseGroundTargeting = groundTargetingHelpers.shouldUseGroundTargeting,
	isAbilityReadyLocally = heroHelpers.isAbilityReadyLocally,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	cancelGroundTargeting = groundTargetingHelpers.cancelGroundTargeting,
	beginGroundTargeting = groundTargetingHelpers.beginGroundTargeting,
	syncCurrentTargetForAbilityCast = targetingHelpers.syncCurrentTargetForAbilityCast,
	requestCastAbility = clientRemotes.castAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	playAbilityAnimation = function(abilityKey)
		return playLocalHeroActionAnimation("Ability", abilityKey)
	end,
	setActiveSkillTouchInput = function(inputObject)
		activeSkillTouchInput = inputObject
	end,
})

BattleRoomEventBindings.Bind({
	roomSystemAvailable = roomSystemAvailable,
	battleRoomEvent = clientRemotes.battleRoomEvent,
	getCurrentBattleRoomState = function()
		return roomRuntime.state.currentBattleRoomState
	end,
	setCurrentBattleRoomState = function(nextState)
		roomRuntime.state.currentBattleRoomState = nextState
	end,
	refreshBattleRoomLists = function()
		roomRuntime.RefreshBattleRoomLists()
	end,
	refreshBattlePanel = function()
		roomRuntime.RefreshBattlePanel()
	end,
	refreshCurrentBattleState = function()
		roomRuntime.RefreshCurrentBattleState()
	end,
})

MatchAndLoopBindings.Bind({
	matchEvent = clientRemotes.matchEvent,
	setMatchEnded = function(value)
		matchEnded = value
	end,
	clearTargetAndSync = targetingHelpers.clearTargetAndSync,
	buildMatchEndPanelData = heroHelpers.buildMatchEndPanelData,
	buildUnfinishedPanelData = heroHelpers.buildUnfinishedPanelData,
	matchResultFrame = hudView.matchResultFrame,
	matchResultTitle = hudView.matchResultTitle,
	matchResultSubtitle = hudView.matchResultSubtitle,
	matchResultAccent = hudView.matchResultAccent,
	matchResultStroke = hudView.matchResultStroke,
	matchResultBodyScroll = hudView.matchResultBodyScroll,
	matchResultBodyLabel = hudView.matchResultBodyLabel,
	matchResultPlayAgainButton = hudView.matchResultPlayAgainButton,
	combatAnnouncementLabel = hudView.combatAnnouncementLabel,
	cancelGroundTargeting = groundTargetingHelpers.cancelGroundTargeting,
	visionToggleButton = hudView.visionToggleButton,
	heroSelectFrame = hudView.heroSelectFrame,
	refreshSkillButtons = hudHelpers.refreshSkillButtons,
	hudGui = hudGui,
	refreshVisionState = visionHelpers.refreshVisionState,
	refreshHud = hudHelpers.refreshHud,
	refreshHeroSelectionUi = hudHelpers.refreshHeroSelectionUi,
	refreshMatchTimer = hudHelpers.refreshMatchTimer,
	roomModeEnabled = roomModeEnabled,
	roomSystemAvailable = roomSystemAvailable,
	getCurrentBattleRoomState = function()
		return roomRuntime.state.currentBattleRoomState
	end,
	refreshCurrentBattleState = function()
		roomRuntime.RefreshCurrentBattleState()
	end,
	refreshBattleRoomLists = function()
		roomRuntime.RefreshBattleRoomLists()
	end,
	refreshBattlePanel = function()
		roomRuntime.RefreshBattlePanel()
	end,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	updateGroundTargetIndicator = groundTargetingHelpers.updateGroundTargetIndicator,
	getCurrentGroundTargetPosition = groundTargetingHelpers.getCurrentGroundTargetPosition,
	updateInterval = Constants.Vision.UpdateInterval,
	requestPlayAgain = clientRemotes.playAgain,
	requestRestartBattle = clientRemotes.restartBattle,
	invokeRemote = roomRuntime.invokeRemote,
	setCurrentBattleRoomState = function(nextState)
		roomRuntime.state.currentBattleRoomState = nextState
	end,
	setSelectedModeKey = function(nextModeKey)
		roomRuntime.state.selectedModeKey = nextModeKey
	end,
	setSelectedWaitingTeam = function(nextTeam)
		roomRuntime.state.selectedWaitingTeam = nextTeam
	end,
	setSelectedWaitingHeroArchetype = function(nextHero)
		roomRuntime.state.selectedWaitingHeroArchetype = nextHero
	end,
	setSelectedClaimSlotId = function(nextSlotId)
		roomRuntime.state.selectedClaimSlotId = nextSlotId
	end,
	setSelectedJoinRoomId = function(nextRoomId)
		roomRuntime.state.selectedJoinRoomId = nextRoomId
	end,
	setBattlePanelManuallyClosed = function(value)
		roomRuntime.state.battlePanelManuallyClosed = value
	end,
	refreshVisionButton = refreshVisionButton,
	getLocalTeamName = function()
		return getLocalTeamName()
	end,
	setTriggerLocalExitResult = function(callback)
		triggerLocalExitResult = callback or function() end
	end,
})

UserInputBindings.BindHudButtons({
	visionToggleButton = hudView.visionToggleButton,
	isMatchEnded = function()
		return matchEnded
	end,
	getVisionEnabled = function()
		return visionEnabled
	end,
	setVisionEnabled = function(value)
		visionEnabled = value
	end,
	refreshVisionButton = refreshVisionButton,
	refreshVisionState = visionHelpers.refreshVisionState,
	basicAttackButton = basicAttackButton,
	triggerAutoBasicAttack = visionHelpers.triggerAutoBasicAttack,
	cycleTargetButton = cycleTargetButton,
	cycleVisiblePriorityTarget = visionHelpers.cycleVisiblePriorityTarget,
	recallButton = recallButton,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	requestRecall = clientRemotes.recall,
	infoToggleButton = hudView.infoToggleButton,
	getInfoExpanded = function()
		return infoExpanded
	end,
	setInfoExpanded = function(value)
		infoExpanded = value
	end,
	refreshInfoPanelVisibility = refreshInfoPanelVisibility,
	exitMatchButton = hudBars.exitMatchButton,
	exitConfirmFrame = hudBars.exitConfirmFrame,
	exitConfirmYesButton = hudBars.exitConfirmYesButton,
	exitConfirmNoButton = hudBars.exitConfirmNoButton,
	triggerLocalExitResult = function()
		triggerLocalExitResult()
	end,
})

UserInputBindings.Bind({
	userInputService = UserInputService,
	constants = Constants,
	isMatchEnded = function()
		return matchEnded
	end,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	isScreenPositionInTouchControlZone = groundTargetingHelpers.isScreenPositionInTouchControlZone,
	getLockableTargetFromScreen = targetingHelpers.getLockableTargetFromScreen,
	setTargetAndSync = targetingHelpers.setTargetAndSync,
	confirmGroundTargeting = groundTargetingHelpers.confirmGroundTargeting,
	cancelGroundTargeting = groundTargetingHelpers.cancelGroundTargeting,
	syncCurrentTargetForAbilityCast = targetingHelpers.syncCurrentTargetForAbilityCast,
	requestCastAbility = clientRemotes.castAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	isAbilityUnlockedLocally = heroHelpers.isAbilityUnlockedLocally,
	shouldUseGroundTargeting = groundTargetingHelpers.shouldUseGroundTargeting,
	isAbilityReadyLocally = heroHelpers.isAbilityReadyLocally,
	beginGroundTargeting = groundTargetingHelpers.beginGroundTargeting,
	requestUpgradeAbility = clientRemotes.upgradeAbility,
	canSelectHero = heroHelpers.canSelectHero,
	getCurrentHeroArchetypeName = heroHelpers.getCurrentHeroArchetypeName,
	requestSetHeroArchetype = clientRemotes.setHeroArchetype,
	cycleVisiblePriorityTarget = visionHelpers.cycleVisiblePriorityTarget,
	requestRecall = clientRemotes.recall,
	mouse = mouse,
	isLockableTarget = targetingHelpers.isLockableTarget,
	resolveLockableTargetFromHit = targetingHelpers.resolveLockableTargetFromHit,
	clearTargetAndSync = targetingHelpers.clearTargetAndSync,
	requestBasicAttack = clientRemotes.basicAttack,
	playBasicAttackAnimation = function()
		return playLocalHeroActionAnimation("BasicAttack")
	end,
	playAbilityAnimation = function(abilityKey)
		return playLocalHeroActionAnimation("Ability", abilityKey)
	end,
	isTouchGroundTargeting = function()
		return isTouchGroundTargeting
	end,
	getActiveSkillTouchInput = function()
		return activeSkillTouchInput
	end,
	setActiveSkillTouchInput = function(value)
		activeSkillTouchInput = value
	end,
	updateGroundTargetIndicator = groundTargetingHelpers.updateGroundTargetIndicator,
	getGroundTargetPositionFromScreen = groundTargetingHelpers.getGroundTargetPositionFromScreen,
	skillButtons = skillButtons,
	setSuppressSkillButtonClickUntil = function(value)
		suppressSkillButtonClickUntil = value
	end,
})


