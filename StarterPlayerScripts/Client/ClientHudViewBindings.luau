local ClientHudViewBindings = {}

function ClientHudViewBindings.Create(playerGui, constants, buildHeroSelectButtons)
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
	heroSelectMode.Text = (type(constants.ResolveModeLabel) == "function" and constants.ResolveModeLabel()) or "1v1"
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

	local heroSelectButtons = buildHeroSelectButtons({
		constants = constants,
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

	return {
		hudGui = hudGui,
		infoToggleButton = infoToggleButton,
		statsLabel = statsLabel,
		heroSelectFrame = heroSelectFrame,
		heroSelectTitle = heroSelectTitle,
		heroSelectTimer = heroSelectTimer,
		heroSelectMode = heroSelectMode,
		teamRedButton = teamRedButton,
		teamBlueButton = teamBlueButton,
		redTeamListLabel = redTeamListLabel,
		blueTeamListLabel = blueTeamListLabel,
		unassignedPlayersLabel = unassignedPlayersLabel,
		heroSelectButtons = heroSelectButtons,
		respawnLabel = respawnLabel,
		matchLabel = matchLabel,
		visionToggleButton = visionToggleButton,
	}
end

return ClientHudViewBindings
