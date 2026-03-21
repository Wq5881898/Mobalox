print("Client Main started")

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

local remotes = ReplicatedStorage:WaitForChild(Constants.Remotes.FolderName)
local requestCastAbility = remotes:WaitForChild(Constants.Remotes.RequestCastAbility)
local requestBasicAttack = remotes:WaitForChild(Constants.Remotes.RequestBasicAttack)
local requestSetTarget = remotes:WaitForChild(Constants.Remotes.RequestSetTarget)
local requestUpgradeAbility = remotes:WaitForChild(Constants.Remotes.RequestUpgradeAbility)
local requestRecall = remotes:WaitForChild(Constants.Remotes.RequestRecall)
local requestSetHeroArchetype = remotes:WaitForChild(Constants.Remotes.RequestSetHeroArchetype)
local playAbilityFx = remotes:WaitForChild(Constants.Remotes.PlayAbilityFx)
local playCombatFx = remotes:WaitForChild(Constants.Remotes.PlayCombatFx)
local matchEvent = remotes:WaitForChild(Constants.Remotes.MatchEvent)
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
local lastMoveDirection = Vector3.zero
local lastMoveDirectionTime = 0

local function getLocalHumanoid()
	local character = localPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid") or nil
end

local function recordCurrentMoveDirection()
	local humanoid = getLocalHumanoid()
	if not humanoid then
		return
	end

	local moveDirection = humanoid.MoveDirection
	if moveDirection.Magnitude > 0.05 then
		lastMoveDirection = Vector3.new(moveDirection.X, 0, moveDirection.Z).Unit
		lastMoveDirectionTime = os.clock()
	end
end

local function preserveMovementIfRecent()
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

local function configureMobileJumpUi()
	pcall(function()
		StarterGui:SetCore("JumpButtonEnabled", true)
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

local hudGui = Instance.new("ScreenGui")
hudGui.Name = "CombatHud"
hudGui.ResetOnSpawn = false
hudGui.IgnoreGuiInset = true
hudGui.Parent = playerGui

local infoToggleButton = Instance.new("TextButton")
infoToggleButton.Name = "InfoToggleButton"
infoToggleButton.Size = UDim2.fromOffset(76, 30)
infoToggleButton.Position = UDim2.new(0.5, -122, 0, 0)
infoToggleButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
infoToggleButton.BackgroundTransparency = 0.2
infoToggleButton.BorderSizePixel = 0
infoToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
infoToggleButton.TextScaled = false
infoToggleButton.TextSize = 15
infoToggleButton.Font = Enum.Font.GothamBold
infoToggleButton.Text = "Info"
infoToggleButton.Parent = hudGui

local statsLabel = Instance.new("TextLabel")
statsLabel.Name = "StatsLabel"
statsLabel.Size = UDim2.fromOffset(320, 170)
statsLabel.Position = UDim2.fromOffset(16, 58)
statsLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
statsLabel.BackgroundTransparency = 0.25
statsLabel.BorderSizePixel = 0
statsLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
statsLabel.TextStrokeTransparency = 0.6
statsLabel.TextXAlignment = Enum.TextXAlignment.Left
statsLabel.TextYAlignment = Enum.TextYAlignment.Top
statsLabel.TextScaled = false
statsLabel.TextSize = 18
statsLabel.Font = Enum.Font.GothamBold
statsLabel.Text = ""
statsLabel.Parent = hudGui

local infoExpanded = false

local function refreshInfoPanelVisibility()
	statsLabel.Visible = infoExpanded
	infoToggleButton.Text = infoExpanded and "Close" or "Info"
end

refreshInfoPanelVisibility()

local heroSelectFrame = Instance.new("Frame")
heroSelectFrame.Name = "HeroSelectFrame"
heroSelectFrame.Size = UDim2.fromOffset(360, 96)
heroSelectFrame.Position = UDim2.new(0.5, -180, 0, 42)
heroSelectFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
heroSelectFrame.BackgroundTransparency = 0.15
heroSelectFrame.BorderSizePixel = 0
heroSelectFrame.Parent = hudGui

local heroSelectTitle = Instance.new("TextLabel")
heroSelectTitle.Name = "HeroSelectTitle"
heroSelectTitle.Size = UDim2.new(1, 0, 0, 24)
heroSelectTitle.Position = UDim2.new(0, 0, 0, 4)
heroSelectTitle.BackgroundTransparency = 1
heroSelectTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
heroSelectTitle.TextScaled = true
heroSelectTitle.Font = Enum.Font.GothamBold
heroSelectTitle.Text = "Select Hero"
heroSelectTitle.Parent = heroSelectFrame

local heroSelectTimer = Instance.new("TextLabel")
heroSelectTimer.Name = "HeroSelectTimer"
heroSelectTimer.Size = UDim2.new(1, 0, 0, 20)
heroSelectTimer.Position = UDim2.new(0, 0, 0, 28)
heroSelectTimer.BackgroundTransparency = 1
heroSelectTimer.TextColor3 = Color3.fromRGB(255, 220, 120)
heroSelectTimer.TextScaled = true
heroSelectTimer.Font = Enum.Font.GothamBold
heroSelectTimer.Text = ""
heroSelectTimer.Parent = heroSelectFrame

local heroSelectButtons = {}

local function createHeroSelectButton(archetypeName, index)
	local button = Instance.new("TextButton")
	button.Name = archetypeName .. "SelectButton"
	button.Size = UDim2.fromOffset(150, 34)
	button.Position = UDim2.fromOffset(20 + ((index - 1) * 170), 58)
	button.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	button.BorderSizePixel = 0
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.Text = Constants.HeroArchetypes[archetypeName].DisplayName or archetypeName
	button.Parent = heroSelectFrame
	heroSelectButtons[archetypeName] = button
	return button
end

for index, archetypeName in Constants.HeroArchetypeOrder do
	createHeroSelectButton(archetypeName, index)
end

local respawnLabel = Instance.new("TextLabel")
respawnLabel.Name = "RespawnLabel"
respawnLabel.Size = UDim2.fromOffset(420, 48)
respawnLabel.Position = UDim2.new(0.5, -210, 0.75, 0)
respawnLabel.BackgroundTransparency = 1
respawnLabel.TextColor3 = Color3.fromRGB(255, 210, 120)
respawnLabel.TextStrokeTransparency = 0
respawnLabel.TextScaled = true
respawnLabel.Font = Enum.Font.GothamBold
respawnLabel.Text = ""
respawnLabel.Parent = hudGui

local matchLabel = Instance.new("TextLabel")
matchLabel.Name = "MatchLabel"
matchLabel.Size = UDim2.fromOffset(620, 220)
matchLabel.Position = UDim2.new(0.5, -310, 0.25, 0)
matchLabel.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
matchLabel.BackgroundTransparency = 0.2
matchLabel.BorderSizePixel = 0
matchLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
matchLabel.TextStrokeTransparency = 0
matchLabel.TextScaled = true
matchLabel.Font = Enum.Font.GothamBlack
matchLabel.Text = ""
matchLabel.Visible = false
matchLabel.Parent = hudGui

local matchTimerLabel = Instance.new("TextLabel")
matchTimerLabel.Name = "MatchTimerLabel"
matchTimerLabel.Size = UDim2.fromOffset(76, 30)
matchTimerLabel.Position = UDim2.new(0.5, -38, 0, 0)
matchTimerLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
matchTimerLabel.BackgroundTransparency = 0.2
matchTimerLabel.BorderSizePixel = 0
matchTimerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
matchTimerLabel.TextStrokeTransparency = 0.6
matchTimerLabel.TextScaled = false
matchTimerLabel.TextSize = 15
matchTimerLabel.Font = Enum.Font.GothamBold
matchTimerLabel.Text = "00:00"
matchTimerLabel.Parent = hudGui

local visionToggleButton = Instance.new("TextButton")
visionToggleButton.Name = "VisionToggleButton"
visionToggleButton.Size = UDim2.fromOffset(76, 30)
visionToggleButton.Position = UDim2.new(0.5, 46, 0, 0)
visionToggleButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
visionToggleButton.BackgroundTransparency = 0.2
visionToggleButton.BorderSizePixel = 0
visionToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
visionToggleButton.TextStrokeTransparency = 0.6
visionToggleButton.TextScaled = false
visionToggleButton.TextSize = 15
visionToggleButton.Font = Enum.Font.GothamBold
visionToggleButton.Parent = hudGui

local recallButton = Instance.new("TextButton")
recallButton.Name = "RecallButton"
recallButton.Size = UDim2.fromOffset(82, 82)
recallButton.AnchorPoint = Vector2.new(1, 1)
recallButton.Position = UDim2.new(1, -204, 1, -112)
recallButton.BackgroundColor3 = Color3.fromRGB(80, 120, 180)
recallButton.BorderSizePixel = 0
recallButton.TextColor3 = Color3.fromRGB(255, 255, 255)
recallButton.Text = "B"
recallButton.TextScaled = true
recallButton.Font = Enum.Font.GothamBlack
recallButton.Parent = hudGui

local recallCorner = Instance.new("UICorner")
recallCorner.CornerRadius = UDim.new(1, 0)
recallCorner.Parent = recallButton

local basicAttackButton = Instance.new("TextButton")
basicAttackButton.Name = "BasicAttackButton"
basicAttackButton.Size = UDim2.fromOffset(82, 82)
basicAttackButton.AnchorPoint = Vector2.new(1, 1)
basicAttackButton.Position = UDim2.new(1, -16, 1, -112)
basicAttackButton.BackgroundColor3 = Color3.fromRGB(170, 70, 70)
basicAttackButton.BorderSizePixel = 0
basicAttackButton.TextColor3 = Color3.fromRGB(255, 255, 255)
basicAttackButton.Text = "A"
basicAttackButton.TextScaled = true
basicAttackButton.Font = Enum.Font.GothamBlack
basicAttackButton.Parent = hudGui

local basicAttackCorner = Instance.new("UICorner")
basicAttackCorner.CornerRadius = UDim.new(1, 0)
basicAttackCorner.Parent = basicAttackButton

local cycleTargetButton = Instance.new("TextButton")
cycleTargetButton.Name = "CycleTargetButton"
cycleTargetButton.Size = UDim2.fromOffset(82, 82)
cycleTargetButton.AnchorPoint = Vector2.new(1, 1)
cycleTargetButton.Position = UDim2.new(1, -110, 1, -112)
cycleTargetButton.BackgroundColor3 = Color3.fromRGB(70, 70, 150)
cycleTargetButton.BorderSizePixel = 0
cycleTargetButton.TextColor3 = Color3.fromRGB(255, 255, 255)
cycleTargetButton.Text = "T"
cycleTargetButton.TextScaled = true
cycleTargetButton.Font = Enum.Font.GothamBlack
cycleTargetButton.Parent = hudGui

local cycleTargetCorner = Instance.new("UICorner")
cycleTargetCorner.CornerRadius = UDim.new(1, 0)
cycleTargetCorner.Parent = cycleTargetButton

task.spawn(function()
	while hudGui.Parent do
		configureMobileJumpUi()
		task.wait(0.5)
	end
end)

RunService.RenderStepped:Connect(function()
	recordCurrentMoveDirection()
end)

local function refreshVisionButton()
	if visionEnabled then
		visionToggleButton.Text = "Fog: ON"
		visionToggleButton.BackgroundColor3 = Color3.fromRGB(35, 85, 45)
	else
		visionToggleButton.Text = "Fog: OFF"
		visionToggleButton.BackgroundColor3 = Color3.fromRGB(85, 45, 45)
	end
end

refreshVisionButton()

local skillButtons = {}

local function getCurrentHeroArchetypeName()
	local archetypeName = localPlayer:GetAttribute("HeroArchetype")
	if archetypeName and Constants.HeroArchetypes[archetypeName] then
		return archetypeName
	end

	return Constants.Heroes.DefaultArchetype
end

local function getCurrentHeroConfig()
	return Constants.HeroArchetypes[getCurrentHeroArchetypeName()]
end

local function getCurrentAbilityRules(abilityKey)
	local heroConfig = getCurrentHeroConfig()
	return heroConfig.Abilities and heroConfig.Abilities[abilityKey] or nil
end

local function isAbilityUnlockedLocally(abilityKey)
	if abilityKey ~= Constants.AbilityKeys.R then
		return true
	end

	return (localPlayer:GetAttribute("HeroLevel") or 1) >= 5
end

local function getAbilityCooldownRemaining(abilityKey)
	local cooldownEnd = localPlayer:GetAttribute("CooldownEnd_" .. abilityKey) or 0
	return math.max(cooldownEnd - Workspace:GetServerTimeNow(), 0)
end

local function isAbilityReadyLocally(abilityKey)
	return getAbilityCooldownRemaining(abilityKey) <= 0
end

local function isHeroSelectionOpen()
	return not matchEnded
		and localPlayer:GetAttribute("HeroSelectionLocked") ~= true
		and (localPlayer:GetAttribute("HeroSelectionEndsAt") or 0) > Workspace:GetServerTimeNow()
end

local function createSkillButton(abilityKey, index)
	local button = Instance.new("TextButton")
	button.Name = abilityKey .. "SkillButton"
	button.Size = UDim2.fromOffset(82, 82)
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -(16 + ((3 - index) * 94)), 1, -16)
	button.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	button.BorderSizePixel = 0
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.Parent = hudGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	skillButtons[abilityKey] = button
	return button
end

createSkillButton(Constants.AbilityKeys.Q, 1)
createSkillButton(Constants.AbilityKeys.E, 2)
createSkillButton(Constants.AbilityKeys.R, 3)

local function isLockableTarget(target)
	if not target or not target:IsA("BasePart") then
		return false
	end

	if target.Name == Constants.Minions.Name then
		return true
	end

	if target.Name == Constants.EnemyHero.Name and target:GetAttribute("IsEnemyHero") == true then
		return true
	end

	if target:GetAttribute("IsTower") == true then
		for _, towerName in Constants.Towers.BlueTowerNames or {} do
			if towerName == target.Name then
				return true
			end
		end
	end

	if target:GetAttribute("IsBase") == true and target.Name == Constants.Bases.BlueBaseName then
		return true
	end

	return false
end

local function clearTargetHighlight()
	currentTargetInstance = nil
	if currentTargetHighlight and currentTargetHighlight.Parent then
		currentTargetHighlight:Destroy()
	end
	currentTargetHighlight = nil
end

local function setTargetHighlight(target)
	clearTargetHighlight()

	if not target then
		return
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "LockedTargetHighlight"
	highlight.Adornee = target
	highlight.FillColor = Constants.Targeting.HighlightFillColor
	highlight.FillTransparency = Constants.Targeting.HighlightFillTransparency
	highlight.OutlineColor = Constants.Targeting.HighlightOutlineColor
	highlight.OutlineTransparency = Constants.Targeting.HighlightOutlineTransparency
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = Workspace

	currentTargetInstance = target
	currentTargetHighlight = highlight
end

local function getLockableTargetFromScreen(screenPosition)
	local camera = Workspace.CurrentCamera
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
	if groundTargetIndicator then
		table.insert(filterList, groundTargetIndicator)
	end
	raycastParams.FilterDescendantsInstances = filterList

	local result = Workspace:Raycast(ray.Origin, ray.Direction * 1000, raycastParams)
	if not result then
		return nil
	end

	local target = result.Instance
	if isLockableTarget(target) then
		return target
	end

	return nil
end

local function clearGroundTargetIndicator()
	if groundTargetIndicator and groundTargetIndicator.Parent then
		groundTargetIndicator:Destroy()
	end
	groundTargetIndicator = nil
end

local function getGroundTargetRootPart()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") or nil
end

local function getGroundTargetPositionFromScreen(screenPosition)
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local ray = camera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
	local rootPart = getGroundTargetRootPart()
	if not rootPart or math.abs(ray.Direction.Y) < 0.001 then
		return nil
	end

	-- First solve the screen ray against a horizontal plane near the hero, then
	-- snap that X/Z position down onto real ground while ignoring dynamic units.
	local t = (rootPart.Position.Y - ray.Origin.Y) / ray.Direction.Y
	if t <= 0 then
		return nil
	end

	local planePosition = ray.Origin + ray.Direction * t
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	local filterList = {}
	if localPlayer.Character then
		table.insert(filterList, localPlayer.Character)
	end
	if groundTargetIndicator then
		table.insert(filterList, groundTargetIndicator)
	end
	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionFolder then
		table.insert(filterList, minionFolder)
	end
	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if heroesFolder then
		table.insert(filterList, heroesFolder)
	end
	local towersFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
	if towersFolder then
		table.insert(filterList, towersFolder)
	end
	local brushFolder = Workspace:FindFirstChild(Constants.Vision.BrushFolderName)
	if brushFolder then
		table.insert(filterList, brushFolder)
	end
	raycastParams.FilterDescendantsInstances = filterList

	local downwardOrigin = Vector3.new(planePosition.X, planePosition.Y + 200, planePosition.Z)
	local result = Workspace:Raycast(downwardOrigin, Vector3.new(0, -500, 0), raycastParams)
	if result then
		return result.Position
	end

	return planePosition
end

local function getCurrentGroundTargetPosition()
	if UserInputService.TouchEnabled and activeSkillTouchInput then
		return getGroundTargetPositionFromScreen(activeSkillTouchInput.Position)
	end

	return getGroundTargetPositionFromScreen(Vector2.new(mouse.X, mouse.Y))
end

local function updateGroundTargetIndicator(position)
	if not position or not activeGroundTargetAbilityKey then
		return
	end

	local abilityRules = getCurrentAbilityRules(activeGroundTargetAbilityKey)
	if not abilityRules then
		return
	end

	if not groundTargetIndicator then
		local indicator = Instance.new("Part")
		indicator.Name = "GroundTargetIndicator"
		indicator.Shape = Enum.PartType.Cylinder
		indicator.Anchored = true
		indicator.CanCollide = false
		indicator.CanTouch = false
		indicator.CanQuery = false
		indicator.Material = Enum.Material.Neon
		indicator.Transparency = Constants.Targeting.GroundIndicatorTransparency
		indicator.Color = abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255)
		indicator.Parent = Workspace
		groundTargetIndicator = indicator
	end

	local radius = abilityRules.Radius or 12
	local rootPart = getGroundTargetRootPart()
	local castRange = abilityRules.CastRange or 999
	local isOutOfRange = false
	if rootPart then
		local planarDistance = (Vector2.new(position.X, position.Z) - Vector2.new(rootPart.Position.X, rootPart.Position.Z)).Magnitude
		isOutOfRange = planarDistance > castRange
	end

	groundTargetIndicator.Size = Vector3.new(
		Constants.Targeting.GroundIndicatorThickness,
		radius * 2,
		radius * 2
	)
	groundTargetIndicator.Color = isOutOfRange
		and Color3.fromRGB(255, 90, 90)
		or (abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255))
	groundTargetIndicator.CFrame = CFrame.new(
		position + Vector3.new(0, Constants.Targeting.GroundIndicatorYOffset, 0)
	) * CFrame.Angles(0, 0, math.rad(90))
end

local function cancelGroundTargeting()
	activeGroundTargetAbilityKey = nil
	activeSkillTouchInput = nil
	isTouchGroundTargeting = false
	clearGroundTargetIndicator()
end

local function confirmGroundTargeting()
	if not activeGroundTargetAbilityKey then
		return
	end

	local targetPosition = groundTargetIndicator and groundTargetIndicator.Position
	if not targetPosition then
		cancelGroundTargeting()
		return
	end

	local abilityRules = getCurrentAbilityRules(activeGroundTargetAbilityKey)
	local rootPart = getGroundTargetRootPart()
	if abilityRules and rootPart then
		local planarDistance = (Vector2.new(targetPosition.X, targetPosition.Z) - Vector2.new(rootPart.Position.X, rootPart.Position.Z)).Magnitude
		if planarDistance > (abilityRules.CastRange or 999) then
			return
		end
	end

	requestCastAbility:FireServer(activeGroundTargetAbilityKey, targetPosition)
	preserveMovementIfRecent()
	cancelGroundTargeting()
end

local function beginGroundTargeting(abilityKey, isTouchMode)
	if matchEnded then
		return
	end

	if not isAbilityReadyLocally(abilityKey) then
		return
	end

	activeGroundTargetAbilityKey = abilityKey
	isTouchGroundTargeting = isTouchMode == true
	updateGroundTargetIndicator(getCurrentGroundTargetPosition())
end

local function shouldUseGroundTargeting(abilityKey)
	local abilityRules = getCurrentAbilityRules(abilityKey)
	return abilityRules and abilityRules.Type == Constants.AbilityTypes.GroundTargetDelayedAoeStun
end

local function playProjectileFx(abilityKey, startPosition, direction)
	local visualConfig = Constants.AbilityVisuals[abilityKey]
	if not visualConfig then
		return
	end

	local fxPart = Instance.new("Part")
	fxPart.Name = visualConfig.PartName
	fxPart.Size = visualConfig.Size
	fxPart.Color = visualConfig.Color
	fxPart.Material = Enum.Material.Neon
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CFrame = CFrame.new(startPosition, startPosition + direction)
	fxPart.Parent = Workspace

	task.spawn(function()
		for _ = 1, visualConfig.StepCount do
			if not fxPart.Parent then
				return
			end

			fxPart.Position = fxPart.Position + direction * visualConfig.StepDistance
			task.wait(visualConfig.StepTime)
		end

		if fxPart.Parent then
			fxPart:Destroy()
		end
	end)
end

local function playGroundImpactFx(abilityKey, targetPosition)
	local abilityRules = getCurrentAbilityRules(abilityKey) or Constants.HeroArchetypes.Mage.Abilities[abilityKey]
	if not abilityRules then
		return
	end

	if abilityRules.Type == Constants.AbilityTypes.AoeStun then
		local impactPart = Instance.new("Part")
		impactPart.Name = abilityKey .. "AoeStunFx"
		impactPart.Shape = Enum.PartType.Cylinder
		impactPart.Size = Vector3.new(
			Constants.Targeting.GroundIndicatorThickness * 1.8,
			(abilityRules.Radius or 12) * 2,
			(abilityRules.Radius or 12) * 2
		)
		impactPart.Material = Enum.Material.Neon
		impactPart.Color = abilityRules.ButtonColor or Color3.fromRGB(255, 210, 90)
		impactPart.Transparency = 0.15
		impactPart.Anchored = true
		impactPart.CanCollide = false
		impactPart.CanTouch = false
		impactPart.CanQuery = false
		impactPart.CFrame = CFrame.new(targetPosition + Vector3.new(0, Constants.Targeting.GroundIndicatorYOffset, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		impactPart.Parent = Workspace

		task.delay(0.25, function()
			if impactPart.Parent then
				impactPart:Destroy()
			end
		end)
		return
	end

	local delayTime = abilityRules.DelayTime or 1.0

	local fallingDisk = Instance.new("Part")
	fallingDisk.Name = abilityKey .. "GroundFallFx"
	fallingDisk.Shape = Enum.PartType.Cylinder
	fallingDisk.Size = Vector3.new(
		Constants.Targeting.GroundIndicatorThickness * 2.5,
		(abilityRules.Radius or 12) * 1.5,
		(abilityRules.Radius or 12) * 1.5
	)
	fallingDisk.Material = Enum.Material.Neon
	fallingDisk.Color = abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255)
	fallingDisk.Transparency = 0.15
	fallingDisk.Anchored = true
	fallingDisk.CanCollide = false
	fallingDisk.CanTouch = false
	fallingDisk.CanQuery = false
	fallingDisk.CFrame = CFrame.new(targetPosition + Vector3.new(0, 30, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	fallingDisk.Parent = Workspace

	task.spawn(function()
		local stepCount = math.max(math.floor(delayTime / 0.03), 1)
		for index = 1, stepCount do
			if not fallingDisk.Parent then
				return
			end

			local alpha = index / stepCount
			local currentY = targetPosition.Y + (30 * (1 - alpha)) + Constants.Targeting.GroundIndicatorYOffset
			fallingDisk.CFrame = CFrame.new(Vector3.new(targetPosition.X, currentY, targetPosition.Z))
				* CFrame.Angles(0, 0, math.rad(90))
			task.wait(0.03)
		end

		if fallingDisk.Parent then
			fallingDisk:Destroy()
		end
	end)

	task.delay(delayTime, function()
		local impactPart = Instance.new("Part")
		impactPart.Name = abilityKey .. "GroundImpactFx"
		impactPart.Shape = Enum.PartType.Cylinder
		impactPart.Size = Vector3.new(
			Constants.Targeting.GroundIndicatorThickness * 1.5,
			(abilityRules.Radius or 12) * 2,
			(abilityRules.Radius or 12) * 2
		)
		impactPart.Material = Enum.Material.Neon
		impactPart.Color = abilityRules.ImpactColor or Color3.fromRGB(255, 220, 140)
		impactPart.Transparency = 0.2
		impactPart.Anchored = true
		impactPart.CanCollide = false
		impactPart.CanTouch = false
		impactPart.CanQuery = false
		impactPart.CFrame = CFrame.new(targetPosition + Vector3.new(0, Constants.Targeting.GroundIndicatorYOffset, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		impactPart.Parent = Workspace

		task.delay(0.3, function()
			if impactPart.Parent then
				impactPart:Destroy()
			end
		end)
	end)
end

local function playBasicAttackFx(startPosition, targetPosition, attackStyle)
	local combatFxConfig = Constants.CombatFx.BasicAttack
	if typeof(startPosition) ~= "Vector3" or typeof(targetPosition) ~= "Vector3" then
		return
	end

	local direction = targetPosition - startPosition
	local distance = direction.Magnitude
	if distance <= 0.05 then
		return
	end

	if attackStyle == Constants.AttackStyles.Ranged then
		local projectile = Instance.new("Part")
		projectile.Name = "BasicAttackProjectileFx"
		projectile.Shape = Enum.PartType.Ball
		projectile.Anchored = true
		projectile.CanCollide = false
		projectile.CanTouch = false
		projectile.CanQuery = false
		projectile.Material = Enum.Material.Neon
		projectile.Color = combatFxConfig.BeamColor
		projectile.Size = combatFxConfig.ProjectileSize
		projectile.Position = startPosition
		projectile.Parent = Workspace

		task.spawn(function()
			local traveled = 0
			local directionUnit = direction.Unit
			local stepTime = 0.02
			local stepDistance = combatFxConfig.ProjectileSpeed * stepTime
			while projectile.Parent and traveled < distance do
				local moveDistance = math.min(stepDistance, distance - traveled)
				projectile.Position += directionUnit * moveDistance
				traveled += moveDistance
				task.wait(stepTime)
			end

			if projectile.Parent then
				projectile:Destroy()
			end
		end)
	else
		local heightOffset = combatFxConfig.MeleeHeightOffset or 2
		local meleeStart = startPosition + Vector3.new(0, heightOffset, 0)
		local planarDirection = Vector3.new(direction.X, 0, direction.Z)
		if planarDirection.Magnitude <= 0.05 then
			planarDirection = Vector3.zAxis * -1
		else
			planarDirection = planarDirection.Unit
		end

		local slashLength = math.min(distance, combatFxConfig.MeleeSlashLength or 5)
		local slashEnd = meleeStart + planarDirection * slashLength

		local meleeSlash = Instance.new("Part")
		meleeSlash.Name = "BasicAttackMeleeFx"
		meleeSlash.Anchored = true
		meleeSlash.CanCollide = false
		meleeSlash.CanTouch = false
		meleeSlash.CanQuery = false
		meleeSlash.Material = Enum.Material.Neon
		meleeSlash.Color = combatFxConfig.MeleeColor
		meleeSlash.Transparency = 0.08
		meleeSlash.Size = Vector3.new(
			combatFxConfig.MeleeBeamThickness,
			combatFxConfig.MeleeSlashHeight or 4.2,
			slashLength
		)
		meleeSlash.CFrame = CFrame.lookAt(meleeStart, slashEnd) * CFrame.new(0, 0, -slashLength * 0.5)
		meleeSlash.Parent = Workspace

		task.delay(combatFxConfig.MeleeDuration, function()
			if meleeSlash.Parent then
				meleeSlash:Destroy()
			end
		end)
	end

	local impact = Instance.new("Part")
	impact.Name = "BasicAttackImpactFx"
	impact.Shape = Enum.PartType.Ball
	impact.Anchored = true
	impact.CanCollide = false
	impact.CanTouch = false
	impact.CanQuery = false
	impact.Material = Enum.Material.Neon
	impact.Color = combatFxConfig.ImpactColor
	impact.Size = Vector3.new(combatFxConfig.ImpactSize, combatFxConfig.ImpactSize, combatFxConfig.ImpactSize)
	impact.Position = targetPosition
	impact.Parent = Workspace

	task.delay(combatFxConfig.ImpactDuration, function()
		if impact.Parent then
			impact:Destroy()
		end
	end)
end

local function getPlanarDistance(a, b)
	local a2 = Vector2.new(a.X, a.Z)
	local b2 = Vector2.new(b.X, b.Z)
	return (a2 - b2).Magnitude
end

local function isPositionInsidePart(part, position)
	if not part or not part:IsA("BasePart") then
		return false
	end

	local localPosition = part.CFrame:PointToObjectSpace(position)
	local halfSize = part.Size * 0.5
	return math.abs(localPosition.X) <= halfSize.X
		and math.abs(localPosition.Z) <= halfSize.Z
end

local function getContainingBrush(position)
	local brushFolder = Workspace:FindFirstChild(Constants.Vision.BrushFolderName)
	if not brushFolder then
		return nil
	end

	for _, candidate in brushFolder:GetChildren() do
		if candidate:IsA("BasePart") and isPositionInsidePart(candidate, position) then
			return candidate
		end
	end

	return nil
end

local function getAlliedVisionSources()
	local sources = {}

	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if rootPart and humanoid and humanoid.Health > 0 then
		table.insert(sources, {
			position = rootPart.Position,
			brush = getContainingBrush(rootPart.Position),
		})
	end

	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionFolder then
		for _, minion in minionFolder:GetChildren() do
			if minion:IsA("BasePart") and minion.Name == Constants.Minions.RedName then
				local health = minion:GetAttribute("Health") or 0
				if health > 0 then
					table.insert(sources, {
						position = minion.Position,
						brush = getContainingBrush(minion.Position),
					})
				end
			end
		end
	end

	local towersFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
	if towersFolder then
		for _, towerName in Constants.Towers.RedTowerNames or {} do
			local tower = towersFolder:FindFirstChild(towerName)
			if tower and tower:IsA("BasePart") then
				local health = tower:GetAttribute("Health") or 0
				if health > 0 then
					table.insert(sources, {
						position = tower.Position,
						brush = getContainingBrush(tower.Position),
					})
				end
			end
		end

		local redBase = towersFolder:FindFirstChild(Constants.Bases.RedBaseName)
		if redBase and redBase:IsA("BasePart") then
			local health = redBase:GetAttribute("Health") or 0
			if health > 0 then
				table.insert(sources, {
					position = redBase.Position,
					brush = getContainingBrush(redBase.Position),
				})
			end
		end
	end

	return sources
end

local function getEnemyVisionTargets()
	local targets = {}

	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionFolder then
		for _, minion in minionFolder:GetChildren() do
			if minion:IsA("BasePart") and minion.Name == Constants.Minions.Name then
				local health = minion:GetAttribute("Health") or 0
				if health > 0 then
					table.insert(targets, minion)
				end
			end
		end
	end

	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if heroesFolder then
		local enemyHero = heroesFolder:FindFirstChild(Constants.EnemyHero.Name)
		if enemyHero and enemyHero:IsA("BasePart") and (enemyHero:GetAttribute("Health") or 0) > 0 then
			table.insert(targets, enemyHero)
		end
	end

	local towersFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
	if towersFolder then
		for _, towerName in Constants.Towers.BlueTowerNames or {} do
			local tower = towersFolder:FindFirstChild(towerName)
			if tower and tower:IsA("BasePart") and (tower:GetAttribute("Health") or 0) > 0 then
				table.insert(targets, tower)
			end
		end

		local blueBase = towersFolder:FindFirstChild(Constants.Bases.BlueBaseName)
		if blueBase and blueBase:IsA("BasePart") and (blueBase:GetAttribute("Health") or 0) > 0 then
			table.insert(targets, blueBase)
		end
	end

	return targets
end

local function isTargetCurrentlyVisible(target)
	return target
		and target.Parent
		and not hiddenVisionTargets[target]
		and target.LocalTransparencyModifier < 1
end

local function isTargetAliveForSelection(target)
	if not target or not target.Parent or not target:IsA("BasePart") then
		return false
	end

	if target.Name == Constants.EnemyHero.Name and target:GetAttribute("IsEnemyHero") == true then
		return (target:GetAttribute("Health") or 0) > 0
	end

	if target.Name == Constants.Minions.Name then
		return (target:GetAttribute("Health") or 0) > 0
	end

	if target:GetAttribute("IsTower") == true or target:GetAttribute("IsBase") == true then
		return (target:GetAttribute("Health") or 0) > 0
	end

	return false
end

local function getPrioritizedVisibleTargets(includeMinions)
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return {}
	end

	local heroTargets = {}
	local towerTargets = {}
	local minionTargets = {}

	for _, target in getEnemyVisionTargets() do
		if isLockableTarget(target) and isTargetCurrentlyVisible(target) and isTargetAliveForSelection(target) then
			local distance = getPlanarDistance(rootPart.Position, target.Position)
			if target.Name == Constants.EnemyHero.Name and target:GetAttribute("IsEnemyHero") == true then
				table.insert(heroTargets, { target = target, distance = distance })
			elseif target:GetAttribute("IsTower") == true then
				table.insert(towerTargets, { target = target, distance = distance })
			elseif includeMinions and target.Name == Constants.Minions.Name then
				table.insert(minionTargets, { target = target, distance = distance })
			end
		end
	end

	table.sort(heroTargets, function(a, b)
		return a.distance < b.distance
	end)
	table.sort(towerTargets, function(a, b)
		return a.distance < b.distance
	end)
	table.sort(minionTargets, function(a, b)
		return a.distance < b.distance
	end)

	local orderedTargets = {}
	for _, entry in heroTargets do
		table.insert(orderedTargets, entry.target)
	end
	for _, entry in towerTargets do
		table.insert(orderedTargets, entry.target)
	end
	for _, entry in minionTargets do
		table.insert(orderedTargets, entry.target)
	end

	return orderedTargets
end

local function getAutoLockTargetFromVisibleEnemies()
	local orderedTargets = getPrioritizedVisibleTargets(true)
	return orderedTargets[1]
end

local function cycleVisiblePriorityTarget()
	if matchEnded or activeGroundTargetAbilityKey then
		return
	end

	local orderedTargets = getPrioritizedVisibleTargets(false)
	if #orderedTargets == 0 then
		clearTargetHighlight()
		requestSetTarget:FireServer(false)
		return
	end

	local nextIndex = 1
	for index, target in orderedTargets do
		if target == currentTargetInstance then
			nextIndex = (index % #orderedTargets) + 1
			break
		end
	end

	local nextTarget = orderedTargets[nextIndex]
	setTargetHighlight(nextTarget)
	requestSetTarget:FireServer(nextTarget)
end

local function triggerAutoBasicAttack()
	if matchEnded or activeGroundTargetAbilityKey then
		return
	end

	if currentTargetInstance and not isTargetAliveForSelection(currentTargetInstance) then
		clearTargetHighlight()
		requestSetTarget:FireServer(false)
	end

	local autoTarget = getAutoLockTargetFromVisibleEnemies()
	if autoTarget then
		setTargetHighlight(autoTarget)
		requestSetTarget:FireServer(autoTarget)
	else
		clearTargetHighlight()
		requestSetTarget:FireServer(false)
	end

	requestBasicAttack:FireServer()
	preserveMovementIfRecent()
end

local function setTargetVisibleForVision(target, isVisible)
	if not target or not target:IsA("BasePart") then
		return
	end

	target.LocalTransparencyModifier = isVisible and 0 or 1
	for _, child in target:GetChildren() do
		if child:IsA("BillboardGui") then
			child.Enabled = isVisible
		elseif child:IsA("Highlight") then
			child.Enabled = isVisible
		end
	end

	if not isVisible then
		hiddenVisionTargets[target] = true
		if currentTargetInstance == target then
			clearTargetHighlight()
			requestSetTarget:FireServer(false)
		end
	else
		hiddenVisionTargets[target] = nil
	end
end

local function clearAllVisionHiding()
	for target in hiddenVisionTargets do
		if target and target.Parent and target:IsA("BasePart") then
			target.LocalTransparencyModifier = 0
			for _, child in target:GetChildren() do
				if child:IsA("BillboardGui") then
					child.Enabled = true
				elseif child:IsA("Highlight") then
					child.Enabled = true
				end
			end
		end
	end
	table.clear(hiddenVisionTargets)
end

local function refreshVisionState()
	if not visionEnabled then
		clearAllVisionHiding()
		return
	end

	local visionSources = getAlliedVisionSources()
	local enemyTargets = getEnemyVisionTargets()
	for _, target in enemyTargets do
		local isVisible = false
		local targetBrush = getContainingBrush(target.Position)
		for _, sourceInfo in visionSources do
			if targetBrush then
				if sourceInfo.brush == targetBrush then
					isVisible = true
					break
				end
			else
				if getPlanarDistance(sourceInfo.position, target.Position) <= Constants.Vision.Radius then
					isVisible = true
					break
				end
			end
		end
		setTargetVisibleForVision(target, isVisible)
	end
end

playAbilityFx.OnClientEvent:Connect(function(abilityKey, startPosition, direction)
	if typeof(direction) == "Vector3" then
		playProjectileFx(abilityKey, startPosition, direction)
	elseif typeof(startPosition) == "Vector3" then
		playGroundImpactFx(abilityKey, startPosition)
	end
end)

playCombatFx.OnClientEvent:Connect(function(effectType, startPosition, targetPosition, attackStyle)
	if effectType == "BasicAttack" then
		playBasicAttackFx(startPosition, targetPosition, attackStyle)
	end
end)

local function refreshHud()
	local heroConfig = getCurrentHeroConfig()
	local level = localPlayer:GetAttribute("HeroLevel") or 1
	local xp = localPlayer:GetAttribute("HeroExperience") or 0
	local xpToNext = localPlayer:GetAttribute("HeroExperienceToNextLevel") or Constants.Heroes.ExperienceToNextLevel
	local skillPoints = localPlayer:GetAttribute("HeroSkillPoints") or 0
	local qLevel = localPlayer:GetAttribute("AbilityLevel_" .. Constants.AbilityKeys.Q) or 1
	local eLevel = localPlayer:GetAttribute("AbilityLevel_" .. Constants.AbilityKeys.E) or 1
	local rRules = heroConfig.Abilities and heroConfig.Abilities[Constants.AbilityKeys.R]
	local rLevelValue = localPlayer:GetAttribute("AbilityLevel_" .. Constants.AbilityKeys.R)
	local rLevel = rRules and (rLevelValue or 1) or 0
	local kills = localPlayer:GetAttribute("HeroKills") or 0
	local deaths = localPlayer:GetAttribute("HeroDeaths") or 0
	local assists = localPlayer:GetAttribute("HeroAssists") or 0

	statsLabel.Text = string.format(
		"Hero: %s\nLevel: %d\nXP: %d / %d\nK / D / A: %d / %d / %d\nSkill Points: %d\nQ Level: %d  [1]\nE Level: %d  [2]\nR Level: %s  [3]\nRecall: [B]",
		heroConfig.DisplayName or getCurrentHeroArchetypeName(),
		level,
		xp,
		xpToNext,
		kills,
		deaths,
		assists,
		skillPoints,
		qLevel,
		eLevel,
		(not isAbilityUnlockedLocally(Constants.AbilityKeys.R)) and "Locked<5" or tostring(math.max(rLevel, 0))
	)

	local respawnCountdown = localPlayer:GetAttribute("RespawnCountdown") or 0
	local recallCountdown = localPlayer:GetAttribute("RecallCountdown") or 0
	local isRecalling = localPlayer:GetAttribute("IsRecalling") == true
	if respawnCountdown > 0 then
		respawnLabel.Text = ("Respawn In %d"):format(respawnCountdown)
	elseif isRecalling and recallCountdown > 0 then
		respawnLabel.Text = ("Recalling %d"):format(recallCountdown)
	else
		respawnLabel.Text = ""
	end
end

local function refreshHeroSelectionUi()
	local selectionEndTime = localPlayer:GetAttribute("HeroSelectionEndsAt") or 0
	local remaining = math.max(selectionEndTime - Workspace:GetServerTimeNow(), 0)
	local isOpen = isHeroSelectionOpen()
	heroSelectFrame.Visible = isOpen

	if not isOpen then
		return
	end

	heroSelectTimer.Text = ("%.1fs"):format(remaining)

	local currentArchetype = getCurrentHeroArchetypeName()
	for archetypeName, button in heroSelectButtons do
		button.BackgroundColor3 = archetypeName == currentArchetype
			and Color3.fromRGB(90, 120, 70)
			or Color3.fromRGB(45, 45, 45)
	end
end

local function refreshSkillButtons()
	local heroConfig = getCurrentHeroConfig()
	for _, abilityKey in Constants.AbilityKeys do
		local button = skillButtons[abilityKey]
		local abilityRules = heroConfig.Abilities and heroConfig.Abilities[abilityKey]
		local buttonColor = abilityRules and abilityRules.ButtonColor or Color3.fromRGB(45, 45, 45)
		local cooldownEnd = localPlayer:GetAttribute("CooldownEnd_" .. abilityKey) or 0
		local remaining = math.max(cooldownEnd - Workspace:GetServerTimeNow(), 0)
		local level = localPlayer:GetAttribute("AbilityLevel_" .. abilityKey) or 0
		local unlocked = isAbilityUnlockedLocally(abilityKey)

		if not abilityRules or not unlocked then
			button.Visible = false
		else
			button.Visible = true
			button.BackgroundColor3 = buttonColor
			button.AutoButtonColor = not matchEnded
			button.Active = not matchEnded

			local bottomLine = remaining > 0 and ("%.1f"):format(remaining) or (level > 0 and "Ready" or "Learn")
			button.Text = string.format("%s\nLv.%d\n%s", abilityKey, math.max(level, 0), bottomLine)
		end
	end
end

local function refreshMatchTimer()
	local selectionEndTime = localPlayer:GetAttribute("HeroSelectionEndsAt") or 0
	local now = Workspace:GetServerTimeNow()
	if selectionEndTime <= 0 or now < selectionEndTime then
		matchTimerLabel.Text = "00:00"
		return
	end

	local elapsed = math.max(math.floor(now - selectionEndTime), 0)
	local minutes = math.floor(elapsed / 60)
	local seconds = elapsed % 60
	matchTimerLabel.Text = string.format("%02d:%02d", minutes, seconds)
end

for _, attributeName in {
	"HeroArchetype",
	"HeroSelectionEndsAt",
	"HeroSelectionLocked",
	"HeroLevel",
	"HeroExperience",
	"HeroExperienceToNextLevel",
	"HeroSkillPoints",
	"HeroKills",
	"HeroDeaths",
	"HeroAssists",
	"AbilityLevel_" .. Constants.AbilityKeys.Q,
	"AbilityLevel_" .. Constants.AbilityKeys.E,
	"AbilityLevel_" .. Constants.AbilityKeys.R,
	"CooldownEnd_" .. Constants.AbilityKeys.Q,
	"CooldownEnd_" .. Constants.AbilityKeys.E,
	"CooldownEnd_" .. Constants.AbilityKeys.R,
	"RespawnCountdown",
	"RecallCountdown",
	"IsRecalling",
} do
	localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshHud)
	localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshSkillButtons)
	localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshHeroSelectionUi)
end

refreshHud()
refreshSkillButtons()
refreshHeroSelectionUi()
refreshInfoPanelVisibility()
refreshMatchTimer()

visionToggleButton.MouseButton1Click:Connect(function()
	if matchEnded then
		return
	end
	visionEnabled = not visionEnabled
	refreshVisionButton()
	refreshVisionState()
end)

basicAttackButton.MouseButton1Click:Connect(function()
	triggerAutoBasicAttack()
end)

cycleTargetButton.MouseButton1Click:Connect(function()
	cycleVisiblePriorityTarget()
end)

recallButton.MouseButton1Click:Connect(function()
	if matchEnded or activeGroundTargetAbilityKey then
		return
	end
	requestRecall:FireServer()
end)

infoToggleButton.MouseButton1Click:Connect(function()
	infoExpanded = not infoExpanded
	refreshInfoPanelVisibility()
end)

for archetypeName, button in heroSelectButtons do
	button.MouseButton1Click:Connect(function()
		if not isHeroSelectionOpen() then
			return
		end

		requestSetHeroArchetype:FireServer(archetypeName)
	end)
end

for abilityKey, button in skillButtons do
	button.MouseButton1Click:Connect(function()
		if matchEnded then
			return
		end
		if os.clock() < suppressSkillButtonClickUntil then
			return
		end
		if shouldUseGroundTargeting(abilityKey) then
			if not isAbilityReadyLocally(abilityKey) then
				return
			end
			if activeGroundTargetAbilityKey == abilityKey then
				cancelGroundTargeting()
			else
				beginGroundTargeting(abilityKey, false)
			end
			return
		end
		requestCastAbility:FireServer(abilityKey)
		preserveMovementIfRecent()
	end)

	button.InputBegan:Connect(function(inputObject)
		if matchEnded or not shouldUseGroundTargeting(abilityKey) then
			return
		end

		if inputObject.UserInputType == Enum.UserInputType.Touch then
			if not isAbilityReadyLocally(abilityKey) then
				return
			end
			activeSkillTouchInput = inputObject
			beginGroundTargeting(abilityKey, true)
		end
	end)
end

matchEvent.OnClientEvent:Connect(function(eventName, winner)
	if eventName == "match_end" then
		matchEnded = true
		clearTargetHighlight()
		if winner == "Red" then
			matchLabel.Text = string.format(
				"Victory\nK / D / A\n%d / %d / %d",
				localPlayer:GetAttribute("HeroKills") or 0,
				localPlayer:GetAttribute("HeroDeaths") or 0,
				localPlayer:GetAttribute("HeroAssists") or 0
			)
			matchLabel.TextColor3 = Color3.fromRGB(120, 255, 140)
		else
			matchLabel.Text = string.format(
				"Defeat\nK / D / A\n%d / %d / %d",
				localPlayer:GetAttribute("HeroKills") or 0,
				localPlayer:GetAttribute("HeroDeaths") or 0,
				localPlayer:GetAttribute("HeroAssists") or 0
			)
			matchLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
		end
		matchLabel.Visible = true
		cancelGroundTargeting()
		visionToggleButton.Active = false
		visionToggleButton.AutoButtonColor = false
		visionToggleButton.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
		heroSelectFrame.Visible = false
		refreshSkillButtons()
	end
end)

task.spawn(function()
	while hudGui.Parent do
		refreshVisionState()
		refreshSkillButtons()
		refreshHeroSelectionUi()
		refreshMatchTimer()
		if activeGroundTargetAbilityKey then
			updateGroundTargetIndicator(getCurrentGroundTargetPosition())
		end
		task.wait(Constants.Vision.UpdateInterval)
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent then
		return
	end

	if matchEnded then
		return
	end

	if activeGroundTargetAbilityKey then
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			confirmGroundTargeting()
			return
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.Escape then
			cancelGroundTargeting()
			return
		end
	end

	if input.KeyCode == Enum.KeyCode.Q then
		print("Client pressed Q")
		requestCastAbility:FireServer(Constants.AbilityKeys.Q)
		preserveMovementIfRecent()
	elseif input.KeyCode == Enum.KeyCode.E then
		print("Client pressed E")
		requestCastAbility:FireServer(Constants.AbilityKeys.E)
		preserveMovementIfRecent()
	elseif input.KeyCode == Enum.KeyCode.R and isAbilityUnlockedLocally(Constants.AbilityKeys.R) then
		print("Client pressed R")
		if shouldUseGroundTargeting(Constants.AbilityKeys.R) then
			if isAbilityReadyLocally(Constants.AbilityKeys.R) then
				beginGroundTargeting(Constants.AbilityKeys.R, false)
			end
		else
			requestCastAbility:FireServer(Constants.AbilityKeys.R)
			preserveMovementIfRecent()
		end
	elseif input.KeyCode == Enum.KeyCode.One then
		requestUpgradeAbility:FireServer(Constants.AbilityKeys.Q)
	elseif input.KeyCode == Enum.KeyCode.Two then
		requestUpgradeAbility:FireServer(Constants.AbilityKeys.E)
	elseif input.KeyCode == Enum.KeyCode.Three and isAbilityUnlockedLocally(Constants.AbilityKeys.R) then
		requestUpgradeAbility:FireServer(Constants.AbilityKeys.R)
	elseif input.KeyCode == Enum.KeyCode.H and isHeroSelectionOpen() then
		local currentName = getCurrentHeroArchetypeName()
		local currentIndex = 1
		for index, archetypeName in Constants.HeroArchetypeOrder do
			if archetypeName == currentName then
				currentIndex = index
				break
			end
		end
		local nextIndex = (currentIndex % #Constants.HeroArchetypeOrder) + 1
		requestSetHeroArchetype:FireServer(Constants.HeroArchetypeOrder[nextIndex])
	elseif input.KeyCode == Enum.KeyCode.T then
		cycleVisiblePriorityTarget()
	elseif input.KeyCode == Enum.KeyCode.B then
		requestRecall:FireServer()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		local clickedTarget = mouse.Target
		if isLockableTarget(clickedTarget) then
			setTargetHighlight(clickedTarget)
			requestSetTarget:FireServer(clickedTarget)
		else
			clearTargetHighlight()
			requestSetTarget:FireServer(false)
		end

		print("Client basic attack")
		requestBasicAttack:FireServer()
		preserveMovementIfRecent()
	end
end)

UserInputService.InputChanged:Connect(function(inputObject, gameProcessedEvent)
	if gameProcessedEvent or not activeGroundTargetAbilityKey then
		return
	end

	if inputObject.UserInputType == Enum.UserInputType.Touch then
		activeSkillTouchInput = inputObject
		updateGroundTargetIndicator(getGroundTargetPositionFromScreen(inputObject.Position))
	end
end)

UserInputService.InputEnded:Connect(function(inputObject, gameProcessedEvent)
	if gameProcessedEvent then
		return
	end

	if isTouchGroundTargeting and inputObject.UserInputType == Enum.UserInputType.Touch then
		local rButton = skillButtons[Constants.AbilityKeys.R]
		if rButton then
			local buttonCenter = rButton.AbsolutePosition + (rButton.AbsoluteSize * 0.5)
			local distanceToCenter = (Vector2.new(inputObject.Position.X, inputObject.Position.Y) - buttonCenter).Magnitude
			suppressSkillButtonClickUntil = os.clock() + 0.2
			activeSkillTouchInput = nil
			if distanceToCenter <= 18 then
				cancelGroundTargeting()
			else
				confirmGroundTargeting()
			end
			return
		end
	end
end)
