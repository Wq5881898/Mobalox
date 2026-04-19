local UserInputService = game:GetService("UserInputService")

local ClientHudViewBindings = {}

function ClientHudViewBindings.Create(playerGui, constants, buildHeroSelectButtons)
	local isMobileLayout = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local mobileScale = isMobileLayout and 0.7 or 1

	local hudGui = Instance.new("ScreenGui")
	hudGui.Name = "CombatHud"
	hudGui.ResetOnSpawn = false
	hudGui.IgnoreGuiInset = true
	hudGui.Parent = playerGui
	local infoToggleButton = Instance.new("TextButton")
	infoToggleButton.Name = "InfoToggleButton"
	infoToggleButton.Size = UDim2.fromOffset(math.floor(64 * mobileScale + 0.5), math.floor(30 * mobileScale + 0.5))
	infoToggleButton.Position = UDim2.fromOffset(12, isMobileLayout and 144 or 168)
	infoToggleButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	infoToggleButton.BackgroundTransparency = 0.2
	infoToggleButton.BorderSizePixel = 0
	infoToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	infoToggleButton.TextScaled = false
	infoToggleButton.TextSize = isMobileLayout and 12 or 15
	infoToggleButton.Font = Enum.Font.GothamBold
	infoToggleButton.Text = "Info"
	infoToggleButton.Parent = hudGui

	local statsPanel = Instance.new("ScrollingFrame")
	statsPanel.Name = "StatsPanel"
	statsPanel.Size = UDim2.fromOffset(isMobileLayout and 292 or math.floor(430 * mobileScale + 0.5), math.floor(280 * mobileScale + 0.5))
	statsPanel.Position = UDim2.fromOffset(16, isMobileLayout and 180 or 204)
	statsPanel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	statsPanel.BackgroundTransparency = 0.25
	statsPanel.BorderSizePixel = 0
	statsPanel.ScrollBarThickness = 6
	statsPanel.ScrollBarImageColor3 = Color3.fromRGB(170, 170, 170)
	statsPanel.CanvasSize = UDim2.fromOffset(0, 0)
	statsPanel.ScrollingDirection = Enum.ScrollingDirection.Y
	statsPanel.AutomaticCanvasSize = Enum.AutomaticSize.None
	statsPanel.Parent = hudGui

	local statsLabel = Instance.new("TextLabel")
	statsLabel.Name = "StatsLabel"
	statsLabel.Size = UDim2.fromOffset(isMobileLayout and 268 or math.floor(404 * mobileScale + 0.5), 0)
	statsLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	statsLabel.BackgroundTransparency = 1
	statsLabel.TextStrokeTransparency = 0.6
	statsLabel.TextXAlignment = Enum.TextXAlignment.Left
	statsLabel.TextYAlignment = Enum.TextYAlignment.Top
	statsLabel.TextScaled = false
	statsLabel.TextSize = isMobileLayout and 12 or 15
	statsLabel.Font = Enum.Font.Code
	statsLabel.RichText = true
	statsLabel.TextWrapped = false
	statsLabel.AutomaticSize = Enum.AutomaticSize.Y
	statsLabel.Text = ""
	statsLabel.Parent = statsPanel

	local statsLabelPadding = Instance.new("UIPadding")
	statsLabelPadding.PaddingLeft = UDim.new(0, isMobileLayout and 8 or 10)
	statsLabelPadding.PaddingRight = UDim.new(0, isMobileLayout and 6 or 10)
	statsLabelPadding.PaddingTop = UDim.new(0, 8)
	statsLabelPadding.PaddingBottom = UDim.new(0, 8)
	statsLabelPadding.Parent = statsLabel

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

	local combatAnnouncementLabel = Instance.new("TextLabel")
	combatAnnouncementLabel.Name = "CombatAnnouncementLabel"
	combatAnnouncementLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	combatAnnouncementLabel.Size = UDim2.fromOffset(760, 40)
	combatAnnouncementLabel.Position = UDim2.new(0.5, 0, 0.18, 0)
	combatAnnouncementLabel.BackgroundTransparency = 1
	combatAnnouncementLabel.TextColor3 = Color3.fromRGB(255, 220, 90)
	combatAnnouncementLabel.TextStrokeColor3 = Color3.fromRGB(40, 30, 10)
	combatAnnouncementLabel.TextStrokeTransparency = 1
	combatAnnouncementLabel.TextScaled = false
	combatAnnouncementLabel.TextSize = 25
	combatAnnouncementLabel.Font = Enum.Font.GothamBold
	combatAnnouncementLabel.TextWrapped = true
	combatAnnouncementLabel.Text = ""
	combatAnnouncementLabel.Visible = false
	combatAnnouncementLabel.ZIndex = 25
	combatAnnouncementLabel.Parent = hudGui

	local matchResultFrame = Instance.new("Frame")
	matchResultFrame.Name = "MatchResultFrame"
	matchResultFrame.AnchorPoint = Vector2.new(0.5, 0)
	matchResultFrame.Size = UDim2.fromOffset(620, 438)
	matchResultFrame.Position = UDim2.new(0.5, 0, isMobileLayout and 0.06 or 0.12, 0)
	matchResultFrame.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
	matchResultFrame.BackgroundTransparency = 0.08
	matchResultFrame.BorderSizePixel = 0
	matchResultFrame.Visible = false
	matchResultFrame.ZIndex = 30
	matchResultFrame.Parent = hudGui

	if isMobileLayout then
		local matchResultScale = Instance.new("UIScale")
		matchResultScale.Scale = 0.7
		matchResultScale.Parent = matchResultFrame
	end

	local matchResultCorner = Instance.new("UICorner")
	matchResultCorner.CornerRadius = UDim.new(0, 16)
	matchResultCorner.Parent = matchResultFrame

	local matchResultStroke = Instance.new("UIStroke")
	matchResultStroke.Name = "MatchResultStroke"
	matchResultStroke.Thickness = 2
	matchResultStroke.Transparency = 0.15
	matchResultStroke.Color = Color3.fromRGB(255, 255, 255)
	matchResultStroke.Parent = matchResultFrame

	local matchResultGradient = Instance.new("UIGradient")
	matchResultGradient.Rotation = 90
	matchResultGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 34, 42)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 16, 22)),
	})
	matchResultGradient.Parent = matchResultFrame

	local matchResultAccent = Instance.new("Frame")
	matchResultAccent.Name = "MatchResultAccent"
	matchResultAccent.Size = UDim2.new(1, 0, 0, 6)
	matchResultAccent.BackgroundColor3 = Color3.fromRGB(120, 255, 140)
	matchResultAccent.BorderSizePixel = 0
	matchResultAccent.Visible = false
	matchResultAccent.ZIndex = 31
	matchResultAccent.Parent = matchResultFrame

	local accentCorner = Instance.new("UICorner")
	accentCorner.CornerRadius = UDim.new(0, 16)
	accentCorner.Parent = matchResultAccent

	local matchResultTitle = Instance.new("TextLabel")
	matchResultTitle.Name = "MatchResultTitle"
	matchResultTitle.Size = UDim2.new(1, -40, 0, 42)
	matchResultTitle.Position = UDim2.fromOffset(20, 18)
	matchResultTitle.BackgroundTransparency = 1
	matchResultTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	matchResultTitle.TextScaled = false
	matchResultTitle.TextSize = 31
	matchResultTitle.Font = Enum.Font.GothamBlack
	matchResultTitle.TextXAlignment = Enum.TextXAlignment.Left
	matchResultTitle.Text = ""
	matchResultTitle.ZIndex = 31
	matchResultTitle.Parent = matchResultFrame

	local matchResultSubtitle = Instance.new("TextLabel")
	matchResultSubtitle.Name = "MatchResultSubtitle"
	matchResultSubtitle.Size = UDim2.new(1, -40, 0, 22)
	matchResultSubtitle.Position = UDim2.fromOffset(20, 60)
	matchResultSubtitle.BackgroundTransparency = 1
	matchResultSubtitle.TextColor3 = Color3.fromRGB(212, 212, 212)
	matchResultSubtitle.TextScaled = false
	matchResultSubtitle.TextSize = 16
	matchResultSubtitle.Font = Enum.Font.GothamMedium
	matchResultSubtitle.TextXAlignment = Enum.TextXAlignment.Left
	matchResultSubtitle.Text = ""
	matchResultSubtitle.ZIndex = 31
	matchResultSubtitle.Parent = matchResultFrame

	local matchResultBodyScroll = Instance.new("ScrollingFrame")
	matchResultBodyScroll.Name = "MatchResultBodyScroll"
	matchResultBodyScroll.Size = UDim2.new(1, -40, 1, -152)
	matchResultBodyScroll.Position = UDim2.fromOffset(20, 92)
	matchResultBodyScroll.BackgroundColor3 = Color3.fromRGB(8, 11, 14)
	matchResultBodyScroll.BackgroundTransparency = 0.12
	matchResultBodyScroll.BorderSizePixel = 0
	matchResultBodyScroll.ScrollBarThickness = 6
	matchResultBodyScroll.ScrollBarImageColor3 = Color3.fromRGB(170, 170, 170)
	matchResultBodyScroll.CanvasSize = UDim2.fromOffset(0, 0)
	matchResultBodyScroll.ZIndex = 31
	matchResultBodyScroll.Parent = matchResultFrame

	local resultBodyCorner = Instance.new("UICorner")
	resultBodyCorner.CornerRadius = UDim.new(0, 12)
	resultBodyCorner.Parent = matchResultBodyScroll

	local matchResultBodyLabel = Instance.new("TextLabel")
	matchResultBodyLabel.Name = "MatchResultBodyLabel"
	matchResultBodyLabel.Size = UDim2.new(1, -20, 0, 0)
	matchResultBodyLabel.Position = UDim2.fromOffset(10, 10)
	matchResultBodyLabel.BackgroundTransparency = 1
	matchResultBodyLabel.TextColor3 = Color3.fromRGB(245, 245, 245)
	matchResultBodyLabel.TextStrokeTransparency = 0.75
	matchResultBodyLabel.TextWrapped = false
	matchResultBodyLabel.TextScaled = false
	matchResultBodyLabel.TextSize = 18
	matchResultBodyLabel.Font = Enum.Font.Code
	matchResultBodyLabel.RichText = true
	matchResultBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	matchResultBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	matchResultBodyLabel.AutomaticSize = Enum.AutomaticSize.Y
	matchResultBodyLabel.Text = ""
	matchResultBodyLabel.ZIndex = 32
	matchResultBodyLabel.Parent = matchResultBodyScroll

	local matchResultPlayAgainButton = Instance.new("TextButton")
	matchResultPlayAgainButton.Name = "MatchResultPlayAgainButton"
	matchResultPlayAgainButton.Size = UDim2.fromOffset(160, 36)
	matchResultPlayAgainButton.Position = UDim2.new(1, -180, 1, -48)
	matchResultPlayAgainButton.BackgroundColor3 = Color3.fromRGB(76, 126, 78)
	matchResultPlayAgainButton.BorderSizePixel = 0
	matchResultPlayAgainButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	matchResultPlayAgainButton.TextScaled = false
	matchResultPlayAgainButton.TextSize = 17
	matchResultPlayAgainButton.Font = Enum.Font.GothamBold
	matchResultPlayAgainButton.Text = "Play Again"
	matchResultPlayAgainButton.ZIndex = 31
	matchResultPlayAgainButton.Parent = matchResultFrame

	local playAgainCorner = Instance.new("UICorner")
	playAgainCorner.CornerRadius = UDim.new(0, 10)
	playAgainCorner.Parent = matchResultPlayAgainButton

	local playAgainStroke = Instance.new("UIStroke")
	playAgainStroke.Thickness = 1
	playAgainStroke.Transparency = 0.35
	playAgainStroke.Color = Color3.fromRGB(210, 240, 210)
	playAgainStroke.Parent = matchResultPlayAgainButton

	local visionToggleButton = Instance.new("TextButton")
	visionToggleButton.Name = "VisionToggleButton"
	visionToggleButton.Size = UDim2.fromOffset(math.floor(64 * mobileScale + 0.5), math.floor(30 * mobileScale + 0.5))
	visionToggleButton.Position = UDim2.fromOffset(
		12 + math.floor(64 * mobileScale + 0.5) + 8,
		isMobileLayout and 144 or 168
	)
	visionToggleButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	visionToggleButton.BackgroundTransparency = 0.2
	visionToggleButton.BorderSizePixel = 0
	visionToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	visionToggleButton.TextStrokeTransparency = 0.6
	visionToggleButton.TextScaled = false
	visionToggleButton.TextSize = isMobileLayout and 12 or 15
	visionToggleButton.Font = Enum.Font.GothamBold
	visionToggleButton.Parent = hudGui

	local gameGuideButton = Instance.new("TextButton")
	gameGuideButton.Name = "GameGuideButton"
	gameGuideButton.AnchorPoint = Vector2.new(0.5, 0)
	gameGuideButton.Size = UDim2.fromOffset(108, 30)
	gameGuideButton.Position = UDim2.new(0.5, -100, 0, 0)
	gameGuideButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	gameGuideButton.BackgroundTransparency = 0.2
	gameGuideButton.BorderSizePixel = 0
	gameGuideButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	gameGuideButton.TextStrokeTransparency = 0.6
	gameGuideButton.TextScaled = false
	gameGuideButton.TextSize = 15
	gameGuideButton.Font = Enum.Font.GothamBold
	gameGuideButton.Text = "Game Guide"
	gameGuideButton.ZIndex = 20
	gameGuideButton.Parent = hudGui

	return {
		hudGui = hudGui,
		infoToggleButton = infoToggleButton,
		statsPanel = statsPanel,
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
		combatAnnouncementLabel = combatAnnouncementLabel,
		matchResultFrame = matchResultFrame,
		matchResultTitle = matchResultTitle,
		matchResultSubtitle = matchResultSubtitle,
		matchResultAccent = matchResultAccent,
		matchResultStroke = matchResultStroke,
		matchResultBodyScroll = matchResultBodyScroll,
		matchResultBodyLabel = matchResultBodyLabel,
		matchResultPlayAgainButton = matchResultPlayAgainButton,
		visionToggleButton = visionToggleButton,
		gameGuideButton = gameGuideButton,
	}
end

return ClientHudViewBindings
