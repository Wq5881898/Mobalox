print("Client Main started [ROOM-PATCH-20260325-1]")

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
local requestSetTeam = remotes:WaitForChild(Constants.Remotes.RequestSetTeam)
local roomModeEnabled = Constants.Rooms and Constants.Rooms.Enabled == true
local function getRoomRemote(name)
	if roomModeEnabled then
		return remotes:WaitForChild(name, 10)
	end
	return remotes:FindFirstChild(name)
end
local requestCreateBattle = getRoomRemote(Constants.Remotes.RequestCreateBattle)
local requestListBattles = getRoomRemote(Constants.Remotes.RequestListBattles)
local requestJoinBattle = getRoomRemote(Constants.Remotes.RequestJoinBattle)
local requestLeaveBattle = getRoomRemote(Constants.Remotes.RequestLeaveBattle)
local requestSelectBattleTeam = getRoomRemote(Constants.Remotes.RequestSelectBattleTeam)
local requestStartBattle = getRoomRemote(Constants.Remotes.RequestStartBattle)
local requestClaimAiSlot = getRoomRemote(Constants.Remotes.RequestClaimAiSlot)
local requestGetBattleState = getRoomRemote(Constants.Remotes.RequestGetBattleState)
local battleRoomEvent = getRoomRemote(Constants.Remotes.BattleRoomEvent)
if roomModeEnabled then
	print(
		"[ROOM-TRACE-20260325]",
		"remote-check",
		"create",
		requestCreateBattle ~= nil,
		"list",
		requestListBattles ~= nil,
		"join",
		requestJoinBattle ~= nil,
		"leave",
		requestLeaveBattle ~= nil,
		"select",
		requestSelectBattleTeam ~= nil,
		"start",
		requestStartBattle ~= nil,
		"claim",
		requestClaimAiSlot ~= nil,
		"state",
		requestGetBattleState ~= nil,
		"event",
		battleRoomEvent ~= nil
	)
end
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
local clientFolder = script.Parent
assert(clientFolder, "ClientMain must be parented under Client folder")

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

local movementHelpers = UserInputBindings.CreateMovementHelpers({
	localPlayer = localPlayer,
	playerGui = playerGui,
	starterGui = StarterGui,
	requestRecall = requestRecall,
})
local recordCurrentMoveDirection = movementHelpers.recordCurrentMoveDirection
local preserveMovementIfRecent = movementHelpers.preserveMovementIfRecent
local configureMobileJumpUi = movementHelpers.configureMobileJumpUi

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
local refreshInfoPanelVisibility = function() end
local refreshVisionButton = function() end

local heroSelectFrame = Instance.new("Frame")
heroSelectFrame.Name = "HeroSelectFrame"
heroSelectFrame.Size = UDim2.fromOffset(440, 218)
heroSelectFrame.Position = UDim2.new(0.5, -220, 0, 42)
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
heroSelectTimer.Size = UDim2.new(1, 0, 0, 18)
heroSelectTimer.Position = UDim2.new(0, 0, 0, 28)
heroSelectTimer.BackgroundTransparency = 1
heroSelectTimer.TextColor3 = Color3.fromRGB(255, 220, 120)
heroSelectTimer.TextScaled = true
heroSelectTimer.Font = Enum.Font.GothamBold
heroSelectTimer.Text = ""
heroSelectTimer.Parent = heroSelectFrame

local heroSelectMode = Instance.new("TextLabel")
heroSelectMode.Name = "HeroSelectMode"
heroSelectMode.Size = UDim2.new(1, 0, 0, 18)
heroSelectMode.Position = UDim2.new(0, 0, 0, 46)
heroSelectMode.BackgroundTransparency = 1
heroSelectMode.TextColor3 = Color3.fromRGB(180, 220, 255)
heroSelectMode.TextScaled = true
heroSelectMode.Font = Enum.Font.GothamBold
heroSelectMode.Text = Constants.Teams.ModeLabel or "1v1"
heroSelectMode.Parent = heroSelectFrame

local teamRedButton = Instance.new("TextButton")
teamRedButton.Name = "TeamRedButton"
teamRedButton.Size = UDim2.fromOffset(96, 28)
teamRedButton.Position = UDim2.fromOffset(52, 70)
teamRedButton.BackgroundColor3 = Color3.fromRGB(130, 60, 60)
teamRedButton.BorderSizePixel = 0
teamRedButton.TextColor3 = Color3.fromRGB(255, 255, 255)
teamRedButton.TextScaled = true
teamRedButton.Font = Enum.Font.GothamBold
teamRedButton.Text = "Join Red"
teamRedButton.Parent = heroSelectFrame

local teamBlueButton = Instance.new("TextButton")
teamBlueButton.Name = "TeamBlueButton"
teamBlueButton.Size = UDim2.fromOffset(96, 28)
teamBlueButton.Position = UDim2.fromOffset(292, 70)
teamBlueButton.BackgroundColor3 = Color3.fromRGB(60, 80, 140)
teamBlueButton.BorderSizePixel = 0
teamBlueButton.TextColor3 = Color3.fromRGB(255, 255, 255)
teamBlueButton.TextScaled = true
teamBlueButton.Font = Enum.Font.GothamBold
teamBlueButton.Text = "Join Blue"
teamBlueButton.Parent = heroSelectFrame

local redTeamListLabel = Instance.new("TextLabel")
redTeamListLabel.Name = "RedTeamListLabel"
redTeamListLabel.Size = UDim2.fromOffset(180, 60)
redTeamListLabel.Position = UDim2.fromOffset(20, 104)
redTeamListLabel.BackgroundTransparency = 1
redTeamListLabel.TextColor3 = Color3.fromRGB(255, 215, 215)
redTeamListLabel.TextXAlignment = Enum.TextXAlignment.Left
redTeamListLabel.TextYAlignment = Enum.TextYAlignment.Top
redTeamListLabel.TextScaled = false
redTeamListLabel.TextSize = 15
redTeamListLabel.Font = Enum.Font.GothamBold
redTeamListLabel.Text = ""
redTeamListLabel.Parent = heroSelectFrame

local blueTeamListLabel = Instance.new("TextLabel")
blueTeamListLabel.Name = "BlueTeamListLabel"
blueTeamListLabel.Size = UDim2.fromOffset(180, 60)
blueTeamListLabel.Position = UDim2.fromOffset(240, 104)
blueTeamListLabel.BackgroundTransparency = 1
blueTeamListLabel.TextColor3 = Color3.fromRGB(210, 225, 255)
blueTeamListLabel.TextXAlignment = Enum.TextXAlignment.Left
blueTeamListLabel.TextYAlignment = Enum.TextYAlignment.Top
blueTeamListLabel.TextScaled = false
blueTeamListLabel.TextSize = 15
blueTeamListLabel.Font = Enum.Font.GothamBold
blueTeamListLabel.Text = ""
blueTeamListLabel.Parent = heroSelectFrame

local unassignedPlayersLabel = Instance.new("TextLabel")
unassignedPlayersLabel.Name = "UnassignedPlayersLabel"
unassignedPlayersLabel.Size = UDim2.fromOffset(400, 18)
unassignedPlayersLabel.Position = UDim2.fromOffset(20, 166)
unassignedPlayersLabel.BackgroundTransparency = 1
unassignedPlayersLabel.TextColor3 = Color3.fromRGB(255, 235, 170)
unassignedPlayersLabel.TextXAlignment = Enum.TextXAlignment.Left
unassignedPlayersLabel.TextScaled = false
unassignedPlayersLabel.TextSize = 14
unassignedPlayersLabel.Font = Enum.Font.GothamBold
unassignedPlayersLabel.Text = ""
unassignedPlayersLabel.Parent = heroSelectFrame

local heroSelectButtons = HeroSelectionBindings.BuildHeroSelectButtons({
	constants = Constants,
	parent = heroSelectFrame,
})

local respawnLabel = Instance.new("TextLabel")
respawnLabel.Name = "RespawnLabel"
respawnLabel.Size = UDim2.fromOffset(420, 60)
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
matchLabel.AnchorPoint = Vector2.new(0.5, 0)
matchLabel.Size = UDim2.new(0.86, 0, 0, 400)
matchLabel.Position = UDim2.new(0.5, 0, 0.16, 0)
matchLabel.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
matchLabel.BackgroundTransparency = 0.2
matchLabel.BorderSizePixel = 0
matchLabel.ZIndex = 30
matchLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
matchLabel.TextStrokeTransparency = 0
matchLabel.TextWrapped = true
matchLabel.TextScaled = false
matchLabel.TextSize = 20
matchLabel.Font = Enum.Font.Code
matchLabel.TextXAlignment = Enum.TextXAlignment.Left
matchLabel.TextYAlignment = Enum.TextYAlignment.Top
matchLabel.Text = ""
matchLabel.Visible = false
matchLabel.Parent = hudGui

local matchLabelPadding = Instance.new("UIPadding")
matchLabelPadding.PaddingLeft = UDim.new(0, 32)
matchLabelPadding.PaddingRight = UDim.new(0, 24)
matchLabelPadding.PaddingTop = UDim.new(0, 14)
matchLabelPadding.PaddingBottom = UDim.new(0, 14)
matchLabelPadding.Parent = matchLabel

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

local uiStateHelpers = UserInputBindings.CreateUiStateHelpers({
	statsLabel = statsLabel,
	infoToggleButton = infoToggleButton,
	visionToggleButton = visionToggleButton,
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

local recallButton = Instance.new("TextButton")
recallButton.Name = "RecallButton"
recallButton.Size = UDim2.fromOffset(72, 72)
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
cycleTargetButton.Size = UDim2.fromOffset(72, 72)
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

refreshVisionButton()

local roomSystemAvailable = roomModeEnabled
	and requestCreateBattle ~= nil
	and requestListBattles ~= nil
	and requestJoinBattle ~= nil
	and requestLeaveBattle ~= nil
	and requestSelectBattleTeam ~= nil
	and requestStartBattle ~= nil
	and requestClaimAiSlot ~= nil
	and requestGetBattleState ~= nil
local ROOM_TRACE_PREFIX = "[ROOM-TRACE-20260325]"
local ROOM_FORCE_PANEL_DEBUG = false
local function roomTrace(...)
	print(ROOM_TRACE_PREFIX, ...)
end
roomTrace("boot", "roomModeEnabled", roomModeEnabled, "roomSystemAvailable", roomSystemAvailable)
roomTrace("boot", "force_panel_debug", ROOM_FORCE_PANEL_DEBUG)

local currentBattleRoomState = nil
local selectedModeKey = "1v1"
local selectedJoinRoomId = nil
local selectedWaitingTeam = nil
local selectedWaitingHeroArchetype = nil
local selectedClaimSlotId = nil
local waitingRoomsCache = {}
local playingRoomsCache = {}
local waitingHeroButtons = {}
local waitingHeroArchetypes = {}
local redWaitingSlots = {}
local blueWaitingSlots = {}
local lastRoomListDebugSignature = nil
local lastStartPointResolveKey = nil
local lastNearStartPoint = nil
local lastBattlePanelVisible = nil
local battlePanelManuallyClosed = false
local startRequirementHintRequested = false

local battlePanel = Instance.new("Frame")
battlePanel.Name = "BattleRoomPanel"
battlePanel.Size = UDim2.fromOffset(560, 360)
battlePanel.Position = UDim2.new(0.5, -280, 0.5, -180)
battlePanel.BackgroundColor3 = Color3.fromRGB(14, 14, 14)
battlePanel.BackgroundTransparency = 0.1
battlePanel.BorderSizePixel = 0
battlePanel.Visible = false
battlePanel.Parent = hudGui

local battleTitle = Instance.new("TextLabel")
battleTitle.Size = UDim2.new(1, -20, 0, 30)
battleTitle.Position = UDim2.fromOffset(10, 8)
battleTitle.BackgroundTransparency = 1
battleTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
battleTitle.Font = Enum.Font.GothamBold
battleTitle.TextScaled = true
battleTitle.Text = "Battle Rooms"
battleTitle.Parent = battlePanel

local closeBattlePanelButton = Instance.new("TextButton")
closeBattlePanelButton.Name = "CloseBattlePanelButton"
closeBattlePanelButton.Size = UDim2.fromOffset(30, 24)
closeBattlePanelButton.Position = UDim2.new(1, -36, 0, 8)
closeBattlePanelButton.BackgroundColor3 = Color3.fromRGB(110, 60, 60)
closeBattlePanelButton.BorderSizePixel = 0
closeBattlePanelButton.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBattlePanelButton.Font = Enum.Font.GothamBold
closeBattlePanelButton.TextScaled = true
closeBattlePanelButton.Text = "X"
closeBattlePanelButton.Parent = battlePanel

local battleStatus = Instance.new("TextLabel")
battleStatus.Size = UDim2.new(1, -20, 0, 22)
battleStatus.Position = UDim2.fromOffset(10, 38)
battleStatus.BackgroundTransparency = 1
battleStatus.TextColor3 = Color3.fromRGB(255, 220, 140)
battleStatus.Font = Enum.Font.GothamBold
battleStatus.TextScaled = true
battleStatus.Text = ""
battleStatus.Parent = battlePanel

local createModeLabel = Instance.new("TextLabel")
createModeLabel.Size = UDim2.fromOffset(120, 24)
createModeLabel.Position = UDim2.fromOffset(12, 66)
createModeLabel.BackgroundTransparency = 1
createModeLabel.TextColor3 = Color3.fromRGB(200, 220, 255)
createModeLabel.Font = Enum.Font.GothamBold
createModeLabel.TextScaled = false
createModeLabel.TextSize = 22
createModeLabel.Text = "Create Room"
createModeLabel.Parent = battlePanel

local createModeButtons = {}
for index, modeKey in { "1v1", "3v3", "5v5" } do
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromOffset(66, 24)
	button.Position = UDim2.fromOffset(148 + ((index - 1) * 72), 66)
	button.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
	button.BorderSizePixel = 0
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Font = Enum.Font.GothamBold
	button.TextScaled = false
	button.TextSize = 18
	button.Text = modeKey
	button.Parent = battlePanel
	createModeButtons[modeKey] = button
end

local createBattleButton = Instance.new("TextButton")
createBattleButton.Size = UDim2.fromOffset(150, 30)
createBattleButton.Position = UDim2.fromOffset(392, 64)
createBattleButton.BackgroundColor3 = Color3.fromRGB(60, 105, 60)
createBattleButton.BorderSizePixel = 0
createBattleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
createBattleButton.Font = Enum.Font.GothamBold
createBattleButton.TextScaled = true
createBattleButton.Text = "Create Battle"
createBattleButton.Parent = battlePanel

local roomsListTitle = Instance.new("TextLabel")
roomsListTitle.Size = UDim2.new(1, -20, 0, 22)
roomsListTitle.Position = UDim2.fromOffset(10, 155)
roomsListTitle.BackgroundTransparency = 1
roomsListTitle.TextColor3 = Color3.fromRGB(180, 220, 255)
roomsListTitle.Font = Enum.Font.GothamBold
roomsListTitle.TextScaled = true
roomsListTitle.Text = "Room List"
roomsListTitle.Parent = battlePanel

local roomsList = Instance.new("ScrollingFrame")
roomsList.Size = UDim2.fromOffset(532, 170)
roomsList.Position = UDim2.fromOffset(14, 177)
roomsList.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
roomsList.BorderSizePixel = 0
roomsList.ScrollBarThickness = 8
roomsList.CanvasSize = UDim2.new(0, 0, 0, 0)
roomsList.Parent = battlePanel

local roomsListLayout = Instance.new("UIListLayout")
roomsListLayout.Padding = UDim.new(0, 6)
roomsListLayout.Parent = roomsList

local roomActionsLabel = Instance.new("TextLabel")
roomActionsLabel.Size = UDim2.new(1, -20, 0, 22)
roomActionsLabel.Position = UDim2.fromOffset(12, 126)
roomActionsLabel.BackgroundTransparency = 1
roomActionsLabel.TextColor3 = Color3.fromRGB(200, 220, 255)
roomActionsLabel.Font = Enum.Font.GothamBold
roomActionsLabel.TextScaled = false
roomActionsLabel.TextSize = 22
roomActionsLabel.TextXAlignment = Enum.TextXAlignment.Left
roomActionsLabel.Text = "Join Room"
roomActionsLabel.Parent = battlePanel

local joinRoomButton = Instance.new("TextButton")
joinRoomButton.Size = UDim2.fromOffset(180, 30)
joinRoomButton.Position = UDim2.fromOffset(190, 124)
joinRoomButton.BackgroundColor3 = Color3.fromRGB(70, 90, 150)
joinRoomButton.BorderSizePixel = 0
joinRoomButton.TextColor3 = Color3.fromRGB(255, 255, 255)
joinRoomButton.Font = Enum.Font.GothamBold
joinRoomButton.TextScaled = true
joinRoomButton.Text = "Join Selected Room"
joinRoomButton.Parent = battlePanel

local leaveRoomButton = Instance.new("TextButton")
leaveRoomButton.Size = UDim2.fromOffset(96, 30)
leaveRoomButton.Position = UDim2.fromOffset(14, 324)
leaveRoomButton.BackgroundColor3 = Color3.fromRGB(140, 70, 70)
leaveRoomButton.BorderSizePixel = 0
leaveRoomButton.TextColor3 = Color3.fromRGB(255, 255, 255)
leaveRoomButton.Font = Enum.Font.GothamBold
leaveRoomButton.TextScaled = true
leaveRoomButton.Text = "Back"
leaveRoomButton.Parent = battlePanel

local startRoomButton = Instance.new("TextButton")
startRoomButton.Size = UDim2.fromOffset(96, 30)
startRoomButton.Position = UDim2.fromOffset(450, 324)
startRoomButton.BackgroundColor3 = Color3.fromRGB(70, 130, 70)
startRoomButton.BorderSizePixel = 0
startRoomButton.TextColor3 = Color3.fromRGB(255, 255, 255)
startRoomButton.Font = Enum.Font.GothamBold
startRoomButton.TextScaled = true
startRoomButton.Text = "Start"
startRoomButton.Parent = battlePanel

local startRequirementHint = Instance.new("TextLabel")
startRequirementHint.Name = "StartRequirementHint"
startRequirementHint.Size = UDim2.fromOffset(320, 20)
startRequirementHint.Position = UDim2.fromOffset(120, 328)
startRequirementHint.BackgroundTransparency = 1
startRequirementHint.TextColor3 = Color3.fromRGB(255, 220, 140)
startRequirementHint.Font = Enum.Font.Gotham
startRequirementHint.TextScaled = false
startRequirementHint.TextSize = 13
startRequirementHint.TextXAlignment = Enum.TextXAlignment.Right
startRequirementHint.Text = ""
startRequirementHint.Visible = false
startRequirementHint.Parent = battlePanel

local refreshRoomsButton = Instance.new("TextButton")
refreshRoomsButton.Size = UDim2.fromOffset(96, 30)
refreshRoomsButton.Position = UDim2.fromOffset(432, 124)
refreshRoomsButton.BackgroundColor3 = Color3.fromRGB(60, 60, 95)
refreshRoomsButton.BorderSizePixel = 0
refreshRoomsButton.TextColor3 = Color3.fromRGB(255, 255, 255)
refreshRoomsButton.Font = Enum.Font.GothamBold
refreshRoomsButton.TextScaled = true
refreshRoomsButton.Text = "Refresh"
refreshRoomsButton.Parent = battlePanel

local selectRedMageButton = Instance.new("TextButton")
selectRedMageButton.Size = UDim2.fromOffset(220, 28)
selectRedMageButton.Position = UDim2.fromOffset(48, 166)
selectRedMageButton.BackgroundColor3 = Color3.fromRGB(120, 70, 70)
selectRedMageButton.BorderSizePixel = 0
selectRedMageButton.TextColor3 = Color3.fromRGB(255, 255, 255)
selectRedMageButton.Font = Enum.Font.GothamBold
selectRedMageButton.TextScaled = false
selectRedMageButton.TextSize = 16
selectRedMageButton.Text = "Red Team"
selectRedMageButton.Parent = battlePanel

local selectRedOrcButton = Instance.new("TextButton")
selectRedOrcButton.Size = UDim2.fromOffset(260, 28)
selectRedOrcButton.Position = UDim2.fromOffset(14, 178)
selectRedOrcButton.BackgroundColor3 = Color3.fromRGB(70, 100, 70)
selectRedOrcButton.BorderSizePixel = 0
selectRedOrcButton.TextColor3 = Color3.fromRGB(255, 255, 255)
selectRedOrcButton.Font = Enum.Font.GothamBold
selectRedOrcButton.TextScaled = false
selectRedOrcButton.TextSize = 13
selectRedOrcButton.Text = "-"
selectRedOrcButton.Visible = false
selectRedOrcButton.Parent = battlePanel

local selectBlueMageButton = Instance.new("TextButton")
selectBlueMageButton.Size = UDim2.fromOffset(220, 28)
selectBlueMageButton.Position = UDim2.fromOffset(292, 166)
selectBlueMageButton.BackgroundColor3 = Color3.fromRGB(70, 90, 150)
selectBlueMageButton.BorderSizePixel = 0
selectBlueMageButton.TextColor3 = Color3.fromRGB(255, 255, 255)
selectBlueMageButton.Font = Enum.Font.GothamBold
selectBlueMageButton.TextScaled = false
selectBlueMageButton.TextSize = 16
selectBlueMageButton.Text = "Blue Team"
selectBlueMageButton.Parent = battlePanel

local selectBlueOrcButton = Instance.new("TextButton")
selectBlueOrcButton.Size = UDim2.fromOffset(260, 28)
selectBlueOrcButton.Position = UDim2.fromOffset(286, 178)
selectBlueOrcButton.BackgroundColor3 = Color3.fromRGB(70, 90, 70)
selectBlueOrcButton.BorderSizePixel = 0
selectBlueOrcButton.TextColor3 = Color3.fromRGB(255, 255, 255)
selectBlueOrcButton.Font = Enum.Font.GothamBold
selectBlueOrcButton.TextScaled = false
selectBlueOrcButton.TextSize = 13
selectBlueOrcButton.Text = "-"
selectBlueOrcButton.Visible = false
selectBlueOrcButton.Parent = battlePanel

local waitingHeroScrollFrame = Instance.new("ScrollingFrame")
waitingHeroScrollFrame.Name = "WaitingHeroScrollFrame"
waitingHeroScrollFrame.Size = UDim2.fromOffset(532, 86)
waitingHeroScrollFrame.Position = UDim2.fromOffset(14, 74)
waitingHeroScrollFrame.BackgroundTransparency = 1
waitingHeroScrollFrame.BorderSizePixel = 0
waitingHeroScrollFrame.ScrollBarThickness = 8
waitingHeroScrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
waitingHeroScrollFrame.Visible = false
waitingHeroScrollFrame.Parent = battlePanel

local waitingHeroGridLayout = Instance.new("UIGridLayout")
waitingHeroGridLayout.CellSize = UDim2.fromOffset(128, 22)
waitingHeroGridLayout.CellPadding = UDim2.fromOffset(6, 6)
waitingHeroGridLayout.FillDirectionMaxCells = 4
waitingHeroGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
waitingHeroGridLayout.Parent = waitingHeroScrollFrame

local WAITING_HERO_TEST_SLOT_COUNT = 12

do
	for index = 1, WAITING_HERO_TEST_SLOT_COUNT do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(128, 22)
		button.BackgroundColor3 = Color3.fromRGB(64, 64, 64)
		button.BorderSizePixel = 0
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.Font = Enum.Font.GothamBold
		button.TextScaled = false
		button.TextSize = 13
		button.Text = "-"
		button.Visible = false
		button.LayoutOrder = index
		button.Parent = waitingHeroScrollFrame
		waitingHeroButtons[index] = button
	end
end

local function updateWaitingHeroScrollCanvas()
	waitingHeroScrollFrame.CanvasSize = UDim2.new(0, 0, 0, waitingHeroGridLayout.AbsoluteContentSize.Y + 8)
end
waitingHeroGridLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateWaitingHeroScrollCanvas)
updateWaitingHeroScrollCanvas()

local claimAiButton = Instance.new("TextButton")
claimAiButton.Size = UDim2.fromOffset(160, 24)
claimAiButton.Position = UDim2.fromOffset(200, 132)
claimAiButton.BackgroundColor3 = Color3.fromRGB(90, 80, 130)
claimAiButton.BorderSizePixel = 0
claimAiButton.TextColor3 = Color3.fromRGB(255, 255, 255)
claimAiButton.Font = Enum.Font.GothamBold
claimAiButton.TextScaled = true
claimAiButton.Text = "Join Battle"
claimAiButton.Parent = battlePanel

local slotActionsLabel = Instance.new("TextLabel")
slotActionsLabel.Size = UDim2.fromOffset(532, 56)
slotActionsLabel.Position = UDim2.fromOffset(14, 336)
slotActionsLabel.BackgroundTransparency = 1
slotActionsLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
slotActionsLabel.Font = Enum.Font.Code
slotActionsLabel.TextScaled = false
slotActionsLabel.TextSize = 12
slotActionsLabel.TextXAlignment = Enum.TextXAlignment.Left
slotActionsLabel.TextYAlignment = Enum.TextYAlignment.Top
slotActionsLabel.TextWrapped = true
slotActionsLabel.Text = ""
slotActionsLabel.Parent = battlePanel
slotActionsLabel.Visible = false

local function createWaitingSlotColumn(parentFrame, x)
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromOffset(220, 16)
	title.Position = UDim2.fromOffset(x, 179)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(225, 225, 225)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = false
	title.TextSize = 11
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Text = ""
	title.Visible = false
	title.Parent = parentFrame

	local slots = {}
	for slotIndex = 1, 5 do
		local frame = Instance.new("TextButton")
		frame.Size = UDim2.fromOffset(220, 20)
		frame.Position = UDim2.fromOffset(x, 199 + (slotIndex - 1) * 22)
		frame.BackgroundColor3 = Color3.fromRGB(16, 16, 16)
		frame.BorderColor3 = Color3.fromRGB(245, 245, 245)
		frame.BorderSizePixel = 1
		frame.Text = ""
		frame.AutoButtonColor = false
		frame.Active = false
		frame.Visible = false
		frame.Parent = parentFrame

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -6, 1, -2)
		label.Position = UDim2.fromOffset(3, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.fromRGB(230, 230, 230)
		label.Font = Enum.Font.Gotham
		label.TextSize = 11
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.Text = ""
		label.Visible = false
		label.Parent = frame

		slots[slotIndex] = {
			Frame = frame,
			Label = label,
		}
	end

	return slots
end

redWaitingSlots = createWaitingSlotColumn(battlePanel, 48)
blueWaitingSlots = createWaitingSlotColumn(battlePanel, 292)

local function invokeRemote(remoteFunction, ...)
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
	local spawnFolder = Workspace:FindFirstChild(Constants.Heroes.SpawnFolderName or "Spawns")
	if not spawnFolder then
		local resolveKey = "missing_spawn_folder"
		if lastStartPointResolveKey ~= resolveKey then
			lastStartPointResolveKey = resolveKey
			roomTrace("startpoint", "spawn folder not found", tostring(Constants.Heroes.SpawnFolderName or "Spawns"))
		end
		return nil
	end

	local startPoint = spawnFolder:FindFirstChild(Constants.Rooms.StartPointModelName)
	if not startPoint then
		local resolveKey = "missing_startpoint"
		if lastStartPointResolveKey ~= resolveKey then
			lastStartPointResolveKey = resolveKey
			roomTrace("startpoint", "object not found", spawnFolder:GetFullName(), tostring(Constants.Rooms.StartPointModelName))
		end
		return nil
	end
	if startPoint:IsA("BasePart") then
		local resolveKey = "ok_part:" .. startPoint:GetFullName()
		if lastStartPointResolveKey ~= resolveKey then
			lastStartPointResolveKey = resolveKey
			roomTrace("startpoint", "using part", startPoint:GetFullName())
		end
		return startPoint
	end
	if startPoint:IsA("Model") then
		local resolvedPart = startPoint.PrimaryPart or startPoint:FindFirstChildWhichIsA("BasePart", true)
		if resolvedPart then
			local resolveKey = "ok_model_part:" .. resolvedPart:GetFullName()
			if lastStartPointResolveKey ~= resolveKey then
				lastStartPointResolveKey = resolveKey
				roomTrace("startpoint", "model resolved part", startPoint:GetFullName(), "->", resolvedPart:GetFullName())
			end
			return resolvedPart
		end
		local resolveKey = "model_no_part:" .. startPoint:GetFullName()
		if lastStartPointResolveKey ~= resolveKey then
			lastStartPointResolveKey = resolveKey
			roomTrace("startpoint", "model has no BasePart", startPoint:GetFullName())
		end
		return nil
	end
	local resolveKey = "unsupported:" .. startPoint.ClassName
	if lastStartPointResolveKey ~= resolveKey then
		lastStartPointResolveKey = resolveKey
		roomTrace("startpoint", "unsupported class", startPoint.ClassName, startPoint:GetFullName())
	end
	return nil
end

local function isNearStartPoint()
	local rootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
	local startPointPart = findStartPointPart()
	if not rootPart or not startPointPart then
		if lastNearStartPoint ~= false then
			lastNearStartPoint = false
			roomTrace("startpoint", "near=false (missing rootPart or startPointPart)")
		end
		return false
	end
	local distance = (rootPart.Position - startPointPart.Position).Magnitude
	local near = distance <= 16
	if lastNearStartPoint ~= near then
		lastNearStartPoint = near
		roomTrace("startpoint", "near", near, "distance", math.floor(distance + 0.5))
	end
	return near
end

waitingHeroArchetypes = RoomPanelBindings.BuildWaitingHeroArchetypes(Constants)
RoomPanelBindings.UpdateModeButtons({
	createModeButtons = createModeButtons,
	selectedModeKey = selectedModeKey,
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
local getCurrentHeroArchetypeName = heroHelpers.getCurrentHeroArchetypeName
local getCurrentAbilityRules = heroHelpers.getCurrentAbilityRules
local isAbilityUnlockedLocally = heroHelpers.isAbilityUnlockedLocally
local isAbilityReadyLocally = heroHelpers.isAbilityReadyLocally
local isPreMatchSelectionOpen = heroHelpers.isPreMatchSelectionOpen
local canSelectHero = heroHelpers.canSelectHero
local canSelectTeam = heroHelpers.canSelectTeam
local buildTeamListText = heroHelpers.buildTeamListText
local buildMatchEndText = heroHelpers.buildMatchEndText
local function getCurrentHeroConfig()
	return Constants.HeroArchetypes[getCurrentHeroArchetypeName()]
end

local function getLocalTeamName()
	local teamName = localPlayer:GetAttribute("TeamSide") or localPlayer:GetAttribute("SelectedTeam")
	if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
		return teamName
	end

	return Constants.Teams.Default or Constants.Teams.Red
end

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
	requestSetTarget = requestSetTarget,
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
	getCurrentAbilityRules = getCurrentAbilityRules,
})
local isLockableTarget = targetingHelpers.isLockableTarget
local clearTargetAndSync = targetingHelpers.clearTargetAndSync
local setTargetAndSync = targetingHelpers.setTargetAndSync
local syncCurrentTargetForAbilityCast = targetingHelpers.syncCurrentTargetForAbilityCast
local getLockableTargetFromScreen = targetingHelpers.getLockableTargetFromScreen

local groundTargetingHelpers = SkillInputBindings.CreateGroundTargetingHelpers({
	constants = Constants,
	workspaceService = Workspace,
	localPlayer = localPlayer,
	userInputService = UserInputService,
	mouse = mouse,
	requestCastAbility = requestCastAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	getCurrentAbilityRules = getCurrentAbilityRules,
	isAbilityReadyLocally = isAbilityReadyLocally,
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
	infoToggleButton = infoToggleButton,
	visionToggleButton = visionToggleButton,
	skillButtons = skillButtons,
	getExtraRaycastFilter = function()
		local extra = {}
		if battlePanel then
			table.insert(extra, battlePanel)
		end
		return extra
	end,
})
local getGroundTargetPositionFromScreen = groundTargetingHelpers.getGroundTargetPositionFromScreen
local isScreenPositionInTouchControlZone = groundTargetingHelpers.isScreenPositionInTouchControlZone
local getCurrentGroundTargetPosition = groundTargetingHelpers.getCurrentGroundTargetPosition
local updateGroundTargetIndicator = groundTargetingHelpers.updateGroundTargetIndicator
local cancelGroundTargeting = groundTargetingHelpers.cancelGroundTargeting
local confirmGroundTargeting = groundTargetingHelpers.confirmGroundTargeting
local beginGroundTargeting = groundTargetingHelpers.beginGroundTargeting
local shouldUseGroundTargeting = groundTargetingHelpers.shouldUseGroundTargeting

local fxHelpers = SkillInputBindings.CreateFxHelpers({
    constants = Constants,
    workspaceService = Workspace,
    getCurrentAbilityRules = getCurrentAbilityRules,
})
local playProjectileFx = fxHelpers.playProjectileFx
local playGroundImpactFx = fxHelpers.playGroundImpactFx
local playBasicAttackFx = fxHelpers.playBasicAttackFx
SkillInputBindings.BindFx({
	playAbilityFx = playAbilityFx,
	playCombatFx = playCombatFx,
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
    isLockableTarget = isLockableTarget,
    setTargetAndSync = setTargetAndSync,
    clearTargetAndSync = clearTargetAndSync,
    getCurrentTargetInstance = function()
        return currentTargetInstance
    end,
    getMatchEnded = function()
        return matchEnded
    end,
    getActiveGroundTargetAbilityKey = function()
        return activeGroundTargetAbilityKey
    end,
    requestBasicAttack = requestBasicAttack,
    preserveMovementIfRecent = preserveMovementIfRecent,
    hiddenVisionTargets = hiddenVisionTargets,
    getVisionEnabled = function()
        return visionEnabled
    end,
})
local cycleVisiblePriorityTarget = visionHelpers.cycleVisiblePriorityTarget
local triggerAutoBasicAttack = visionHelpers.triggerAutoBasicAttack
local refreshVisionState = visionHelpers.refreshVisionState

local hudHelpers = MatchAndLoopBindings.CreateHudHelpers({
    constants = Constants,
    localPlayer = localPlayer,
    workspaceService = Workspace,
    roomModeEnabled = roomModeEnabled,
    getCurrentHeroConfig = getCurrentHeroConfig,
    getCurrentHeroArchetypeName = getCurrentHeroArchetypeName,
    isAbilityUnlockedLocally = isAbilityUnlockedLocally,
    isPreMatchSelectionOpen = isPreMatchSelectionOpen,
    canSelectTeam = canSelectTeam,
    canSelectHero = canSelectHero,
    buildTeamListText = buildTeamListText,
    getCurrentBattleRoomState = function()
        return currentBattleRoomState
    end,
    isBattlePanelVisible = function()
        return battlePanel and battlePanel.Visible or false
    end,
    isMatchEnded = function()
        return matchEnded
    end,
    statsLabel = statsLabel,
    respawnLabel = respawnLabel,
    heroSelectFrame = heroSelectFrame,
    heroSelectTimer = heroSelectTimer,
    heroSelectTitle = heroSelectTitle,
    heroSelectMode = heroSelectMode,
    redTeamListLabel = redTeamListLabel,
    blueTeamListLabel = blueTeamListLabel,
    unassignedPlayersLabel = unassignedPlayersLabel,
    teamRedButton = teamRedButton,
    teamBlueButton = teamBlueButton,
    heroSelectButtons = heroSelectButtons,
    basicAttackButton = basicAttackButton,
    cycleTargetButton = cycleTargetButton,
    recallButton = recallButton,
    skillButtons = skillButtons,
    matchTimerLabel = matchTimerLabel,
})
local refreshHud = hudHelpers.refreshHud
local refreshHeroSelectionUi = hudHelpers.refreshHeroSelectionUi
local refreshSkillButtons = hudHelpers.refreshSkillButtons
local refreshMatchTimer = hudHelpers.refreshMatchTimer

local roomPanelController = RoomPanelBindings.CreateController({
	roomSystemAvailable = roomSystemAvailable,
	roomModeEnabled = roomModeEnabled,
	roomForcePanelDebug = ROOM_FORCE_PANEL_DEBUG,
	invokeRemote = invokeRemote,
	requestListBattles = requestListBattles,
	requestGetBattleState = requestGetBattleState,
	setWaitingRoomsCache = function(value)
		waitingRoomsCache = value
	end,
	setPlayingRoomsCache = function(value)
		playingRoomsCache = value
	end,
	getLastRoomListDebugSignature = function()
		return lastRoomListDebugSignature
	end,
	setLastRoomListDebugSignature = function(value)
		lastRoomListDebugSignature = value
	end,
	renderRoomsList = function()
		RoomPanelBindings.RenderRoomsList({
			roomsList = roomsList,
			roomsListLayout = roomsListLayout,
			waitingRoomsCache = waitingRoomsCache,
			playingRoomsCache = playingRoomsCache,
			selectedJoinRoomId = function()
				return selectedJoinRoomId
			end,
			setSelectedJoinRoomId = function(value)
				selectedJoinRoomId = value
			end,
		})
	end,
	roomTrace = roomTrace,
	getCurrentBattleRoomState = function()
		return currentBattleRoomState
	end,
	setCurrentBattleRoomState = function(value)
		currentBattleRoomState = value
	end,
	battlePanel = battlePanel,
	getLastBattlePanelVisible = function()
		return lastBattlePanelVisible
	end,
	setLastBattlePanelVisible = function(value)
		lastBattlePanelVisible = value
	end,
	onBattlePanelVisibilityChanged = function()
		refreshSkillButtons()
	end,
	isNearStartPoint = isNearStartPoint,
	getBattlePanelManuallyClosed = function()
		return battlePanelManuallyClosed
	end,
	setBattlePanelManuallyClosed = function(value)
		battlePanelManuallyClosed = value
	end,
	battleStatus = battleStatus,
		slotActionsLabel = slotActionsLabel,
		startRequirementHint = startRequirementHint,
		getStartRequirementHintRequested = function()
			return startRequirementHintRequested
		end,
		setStartRequirementHintRequested = function(value)
			startRequirementHintRequested = value == true
		end,
		startRoomButton = startRoomButton,
	leaveRoomButton = leaveRoomButton,
	joinRoomButton = joinRoomButton,
	createBattleButton = createBattleButton,
	claimAiButton = claimAiButton,
	createModeButtons = createModeButtons,
	roomsList = roomsList,
	roomsListTitle = roomsListTitle,
	refreshRoomsButton = refreshRoomsButton,
	createModeLabel = createModeLabel,
	roomActionsLabel = roomActionsLabel,
	selectRedMageButton = selectRedMageButton,
	selectRedOrcButton = selectRedOrcButton,
	selectBlueMageButton = selectBlueMageButton,
	selectBlueOrcButton = selectBlueOrcButton,
	waitingHeroScrollFrame = waitingHeroScrollFrame,
	waitingHeroButtons = waitingHeroButtons,
	updateWaitingSelectionButtons = function(inRoom, isPlaying, isPlayingSpectator)
		RoomPanelBindings.UpdateWaitingSelectionButtons({
			constants = Constants,
			selectedWaitingTeam = selectedWaitingTeam,
			selectedWaitingHeroArchetype = selectedWaitingHeroArchetype,
			selectRedMageButton = selectRedMageButton,
			selectBlueMageButton = selectBlueMageButton,
			waitingHeroButtons = waitingHeroButtons,
			waitingHeroArchetypes = waitingHeroArchetypes,
		}, inRoom, isPlaying, isPlayingSpectator)
	end,
	setSelectedWaitingTeam = function(value)
		selectedWaitingTeam = value
	end,
	getSelectedClaimSlotId = function()
		return selectedClaimSlotId
	end,
	setSelectedClaimSlotId = function(value)
		selectedClaimSlotId = value
	end,
	getSelectedWaitingHeroArchetype = function()
		return selectedWaitingHeroArchetype
	end,
	setSelectedWaitingHeroArchetype = function(value)
		selectedWaitingHeroArchetype = value
	end,
	redWaitingSlots = redWaitingSlots,
	blueWaitingSlots = blueWaitingSlots,
})

RoomPanelBindings.BindCloseButton({
	closeBattlePanelButton = closeBattlePanelButton,
	getCurrentBattleRoomState = function()
		return currentBattleRoomState
	end,
	roomTrace = roomTrace,
	battleStatus = battleStatus,
	setBattlePanelManuallyClosed = function(value)
		battlePanelManuallyClosed = value
	end,
	refreshBattlePanel = function()
		roomPanelController.RefreshBattlePanel()
	end,
	invokeRemote = invokeRemote,
	requestLeaveBattle = requestLeaveBattle,
	setCurrentBattleRoomState = function(value)
		currentBattleRoomState = value
	end,
	refreshBattleRoomLists = function()
		roomPanelController.RefreshBattleRoomLists()
	end,
})

MatchAndLoopBindings.BindPlayerAttributeWatches({
	localPlayer = localPlayer,
	constants = Constants,
	refreshHud = refreshHud,
	refreshSkillButtons = refreshSkillButtons,
	refreshHeroSelectionUi = refreshHeroSelectionUi,
})

refreshHud()
refreshSkillButtons()
refreshHeroSelectionUi()
refreshInfoPanelVisibility()
refreshMatchTimer()
if roomModeEnabled then
	roomPanelController.RefreshCurrentBattleState()
	if roomSystemAvailable then
		roomPanelController.RefreshBattleRoomLists()
	end
	roomPanelController.RefreshBattlePanel()
end

;(function()
RoomPanelBindings.Bind({
	roomSystemAvailable = roomSystemAvailable,
	createModeButtons = createModeButtons,
	setSelectedModeKey = function(nextModeKey)
		selectedModeKey = nextModeKey
	end,
	getSelectedModeKey = function()
		return selectedModeKey
	end,
	updateModeButtons = function()
		RoomPanelBindings.UpdateModeButtons({
			createModeButtons = createModeButtons,
			selectedModeKey = selectedModeKey,
		})
	end,
	createBattleButton = createBattleButton,
	roomTrace = roomTrace,
	invokeRemote = invokeRemote,
	requestCreateBattle = requestCreateBattle,
	setCurrentBattleRoomState = function(nextState)
		currentBattleRoomState = nextState
	end,
	getCurrentBattleRoomState = function()
		return currentBattleRoomState
	end,
	battleStatus = battleStatus,
	refreshCurrentBattleState = function()
		roomPanelController.RefreshCurrentBattleState()
	end,
	refreshBattleRoomLists = function()
		roomPanelController.RefreshBattleRoomLists()
	end,
	refreshBattlePanel = function()
		roomPanelController.RefreshBattlePanel()
	end,
	joinRoomButton = joinRoomButton,
	getSelectedJoinRoomId = function()
		return selectedJoinRoomId
	end,
	requestJoinBattle = requestJoinBattle,
	leaveRoomButton = leaveRoomButton,
	requestLeaveBattle = requestLeaveBattle,
	startRoomButton = startRoomButton,
	requestStartBattle = requestStartBattle,
	refreshRoomsButton = refreshRoomsButton,
	selectRedMageButton = selectRedMageButton,
	selectBlueMageButton = selectBlueMageButton,
	constants = Constants,
	setSelectedWaitingTeam = function(nextTeam)
		selectedWaitingTeam = nextTeam
	end,
	getSelectedClaimSlotId = function()
		return selectedClaimSlotId
	end,
	setSelectedClaimSlotId = function(nextSlotId)
		selectedClaimSlotId = nextSlotId
	end,
	getSelectedWaitingTeam = function()
		return selectedWaitingTeam
	end,
	setSelectedWaitingHeroArchetype = function(nextHero)
		selectedWaitingHeroArchetype = nextHero
	end,
		getSelectedWaitingHeroArchetype = function()
			return selectedWaitingHeroArchetype
		end,
		getStartRequirementHintRequested = function()
			return startRequirementHintRequested
		end,
		setStartRequirementHintRequested = function(value)
			startRequirementHintRequested = value == true
		end,
		updateWaitingSelectionButtons = function(inRoom, isPlaying, isPlayingSpectator)
			RoomPanelBindings.UpdateWaitingSelectionButtons({
			constants = Constants,
			selectedWaitingTeam = selectedWaitingTeam,
			selectedWaitingHeroArchetype = selectedWaitingHeroArchetype,
			selectRedMageButton = selectRedMageButton,
			selectBlueMageButton = selectBlueMageButton,
			waitingHeroButtons = waitingHeroButtons,
			waitingHeroArchetypes = waitingHeroArchetypes,
		}, inRoom, isPlaying, isPlayingSpectator)
	end,
	waitingHeroScrollFrame = waitingHeroScrollFrame,
	waitingHeroButtons = waitingHeroButtons,
	redWaitingSlots = redWaitingSlots,
	blueWaitingSlots = blueWaitingSlots,
	requestSelectBattleTeam = requestSelectBattleTeam,
	claimAiButton = claimAiButton,
	requestClaimAiSlot = requestClaimAiSlot,
})

HeroSelectionBindings.Bind({
	teamRedButton = teamRedButton,
	teamBlueButton = teamBlueButton,
	canSelectTeam = canSelectTeam,
	requestSetTeam = requestSetTeam,
	constants = Constants,
	heroSelectButtons = heroSelectButtons,
	canSelectHero = canSelectHero,
	requestSetHeroArchetype = requestSetHeroArchetype,
})

SkillInputBindings.Bind({
	skillButtons = skillButtons,
	isMatchEnded = function()
		return matchEnded
	end,
	getSuppressSkillButtonClickUntil = function()
		return suppressSkillButtonClickUntil
	end,
	shouldUseGroundTargeting = shouldUseGroundTargeting,
	isAbilityReadyLocally = isAbilityReadyLocally,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	cancelGroundTargeting = cancelGroundTargeting,
	beginGroundTargeting = beginGroundTargeting,
	syncCurrentTargetForAbilityCast = syncCurrentTargetForAbilityCast,
	requestCastAbility = requestCastAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	setActiveSkillTouchInput = function(inputObject)
		activeSkillTouchInput = inputObject
	end,
})
end)()

BattleRoomEventBindings.Bind({
	roomSystemAvailable = roomSystemAvailable,
	battleRoomEvent = battleRoomEvent,
	getCurrentBattleRoomState = function()
		return currentBattleRoomState
	end,
	setCurrentBattleRoomState = function(nextState)
		currentBattleRoomState = nextState
	end,
	refreshBattleRoomLists = function()
		roomPanelController.RefreshBattleRoomLists()
	end,
	refreshBattlePanel = function()
		roomPanelController.RefreshBattlePanel()
	end,
	refreshCurrentBattleState = function()
		roomPanelController.RefreshCurrentBattleState()
	end,
})

MatchAndLoopBindings.Bind({
	matchEvent = matchEvent,
	setMatchEnded = function(value)
		matchEnded = value
	end,
	clearTargetAndSync = clearTargetAndSync,
	buildMatchEndText = buildMatchEndText,
	matchLabel = matchLabel,
	cancelGroundTargeting = cancelGroundTargeting,
	visionToggleButton = visionToggleButton,
	heroSelectFrame = heroSelectFrame,
	refreshSkillButtons = refreshSkillButtons,
	hudGui = hudGui,
	refreshVisionState = refreshVisionState,
	refreshHeroSelectionUi = refreshHeroSelectionUi,
	refreshMatchTimer = refreshMatchTimer,
	roomModeEnabled = roomModeEnabled,
	roomSystemAvailable = roomSystemAvailable,
	refreshCurrentBattleState = function()
		roomPanelController.RefreshCurrentBattleState()
	end,
	refreshBattleRoomLists = function()
		roomPanelController.RefreshBattleRoomLists()
	end,
	refreshBattlePanel = function()
		roomPanelController.RefreshBattlePanel()
	end,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	updateGroundTargetIndicator = updateGroundTargetIndicator,
	getCurrentGroundTargetPosition = getCurrentGroundTargetPosition,
	updateInterval = Constants.Vision.UpdateInterval,
})

UserInputBindings.BindHudButtons({
	visionToggleButton = visionToggleButton,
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
	refreshVisionState = refreshVisionState,
	basicAttackButton = basicAttackButton,
	triggerAutoBasicAttack = triggerAutoBasicAttack,
	cycleTargetButton = cycleTargetButton,
	cycleVisiblePriorityTarget = cycleVisiblePriorityTarget,
	recallButton = recallButton,
	getActiveGroundTargetAbilityKey = function()
		return activeGroundTargetAbilityKey
	end,
	requestRecall = requestRecall,
	infoToggleButton = infoToggleButton,
	getInfoExpanded = function()
		return infoExpanded
	end,
	setInfoExpanded = function(value)
		infoExpanded = value
	end,
	refreshInfoPanelVisibility = refreshInfoPanelVisibility,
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
	isScreenPositionInTouchControlZone = isScreenPositionInTouchControlZone,
	getLockableTargetFromScreen = getLockableTargetFromScreen,
	setTargetAndSync = setTargetAndSync,
	confirmGroundTargeting = confirmGroundTargeting,
	cancelGroundTargeting = cancelGroundTargeting,
	syncCurrentTargetForAbilityCast = syncCurrentTargetForAbilityCast,
	requestCastAbility = requestCastAbility,
	preserveMovementIfRecent = preserveMovementIfRecent,
	isAbilityUnlockedLocally = isAbilityUnlockedLocally,
	shouldUseGroundTargeting = shouldUseGroundTargeting,
	isAbilityReadyLocally = isAbilityReadyLocally,
	beginGroundTargeting = beginGroundTargeting,
	requestUpgradeAbility = requestUpgradeAbility,
	canSelectHero = canSelectHero,
	getCurrentHeroArchetypeName = getCurrentHeroArchetypeName,
	requestSetHeroArchetype = requestSetHeroArchetype,
	cycleVisiblePriorityTarget = cycleVisiblePriorityTarget,
	requestRecall = requestRecall,
	mouse = mouse,
	isLockableTarget = isLockableTarget,
	clearTargetAndSync = clearTargetAndSync,
	requestBasicAttack = requestBasicAttack,
	isTouchGroundTargeting = function()
		return isTouchGroundTargeting
	end,
	getActiveSkillTouchInput = function()
		return activeSkillTouchInput
	end,
	setActiveSkillTouchInput = function(value)
		activeSkillTouchInput = value
	end,
	updateGroundTargetIndicator = updateGroundTargetIndicator,
	getGroundTargetPositionFromScreen = getGroundTargetPositionFromScreen,
	skillButtons = skillButtons,
	setSuppressSkillButtonClickUntil = function(value)
		suppressSkillButtonClickUntil = value
	end,
})


