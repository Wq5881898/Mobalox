local HudBarsBindings = {}

function HudBarsBindings.Create(hudGui)
	local matchTimerLabel = Instance.new("TextLabel")
	matchTimerLabel.Name = "MatchTimerLabel"
	matchTimerLabel.AnchorPoint = Vector2.new(0.5, 0)
	matchTimerLabel.Size = UDim2.fromOffset(76, 20)
	matchTimerLabel.Position = UDim2.new(0.5, 0, 0, 0)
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

	local exitMatchButton = Instance.new("TextButton")
	exitMatchButton.Name = "ExitMatchButton"
	exitMatchButton.AnchorPoint = Vector2.new(0.5, 0)
	exitMatchButton.Size = UDim2.fromOffset(76, 20)
	exitMatchButton.Position = UDim2.new(0.5, 92, 0, 0)
	exitMatchButton.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	exitMatchButton.BackgroundTransparency = 0.2
	exitMatchButton.BorderSizePixel = 0
	exitMatchButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	exitMatchButton.TextStrokeTransparency = 0.6
	exitMatchButton.TextScaled = false
	exitMatchButton.TextSize = 15
	exitMatchButton.Font = Enum.Font.GothamBold
	exitMatchButton.Text = "Restart"
	exitMatchButton.Parent = hudGui

	local exitConfirmFrame = Instance.new("Frame")
	exitConfirmFrame.Name = "ExitConfirmFrame"
	exitConfirmFrame.Size = UDim2.fromOffset(260, 104)
	exitConfirmFrame.AnchorPoint = Vector2.new(0.5, 0)
	exitConfirmFrame.Position = UDim2.new(0.5, 0, 0, 36)
	exitConfirmFrame.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	exitConfirmFrame.BackgroundTransparency = 0.12
	exitConfirmFrame.BorderSizePixel = 0
	exitConfirmFrame.Visible = false
	exitConfirmFrame.Parent = hudGui

	local exitConfirmCorner = Instance.new("UICorner")
	exitConfirmCorner.CornerRadius = UDim.new(0, 12)
	exitConfirmCorner.Parent = exitConfirmFrame

	local exitConfirmLabel = Instance.new("TextLabel")
	exitConfirmLabel.Name = "ExitConfirmLabel"
	exitConfirmLabel.Size = UDim2.new(1, -20, 0, 42)
	exitConfirmLabel.Position = UDim2.fromOffset(10, 10)
	exitConfirmLabel.BackgroundTransparency = 1
	exitConfirmLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	exitConfirmLabel.TextStrokeTransparency = 0.65
	exitConfirmLabel.TextWrapped = true
	exitConfirmLabel.TextScaled = false
	exitConfirmLabel.TextSize = 15
	exitConfirmLabel.Font = Enum.Font.GothamMedium
	exitConfirmLabel.Text = "Leave the current match and restart?"
	exitConfirmLabel.Parent = exitConfirmFrame

	local exitConfirmYesButton = Instance.new("TextButton")
	exitConfirmYesButton.Name = "ExitConfirmYesButton"
	exitConfirmYesButton.Size = UDim2.fromOffset(108, 30)
	exitConfirmYesButton.Position = UDim2.fromOffset(12, 62)
	exitConfirmYesButton.BackgroundColor3 = Color3.fromRGB(120, 72, 72)
	exitConfirmYesButton.BorderSizePixel = 0
	exitConfirmYesButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	exitConfirmYesButton.TextScaled = false
	exitConfirmYesButton.TextSize = 15
	exitConfirmYesButton.Font = Enum.Font.GothamBold
	exitConfirmYesButton.Text = "Confirm"
	exitConfirmYesButton.Parent = exitConfirmFrame

	local exitConfirmNoButton = Instance.new("TextButton")
	exitConfirmNoButton.Name = "ExitConfirmNoButton"
	exitConfirmNoButton.Size = UDim2.fromOffset(108, 30)
	exitConfirmNoButton.Position = UDim2.fromOffset(140, 62)
	exitConfirmNoButton.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	exitConfirmNoButton.BorderSizePixel = 0
	exitConfirmNoButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	exitConfirmNoButton.TextScaled = false
	exitConfirmNoButton.TextSize = 15
	exitConfirmNoButton.Font = Enum.Font.GothamBold
	exitConfirmNoButton.Text = "Cancel"
	exitConfirmNoButton.Parent = exitConfirmFrame

	local selfBarsTitle = Instance.new("TextLabel")
	selfBarsTitle.Name = "SelfBarsTitle"
	selfBarsTitle.Size = UDim2.fromOffset(280, 12)
	selfBarsTitle.Position = UDim2.fromOffset(12, 54)
	selfBarsTitle.BackgroundTransparency = 1
	selfBarsTitle.TextColor3 = Color3.fromRGB(225, 235, 225)
	selfBarsTitle.TextStrokeTransparency = 0.7
	selfBarsTitle.TextScaled = false
	selfBarsTitle.TextSize = 13
	selfBarsTitle.Font = Enum.Font.GothamBold
	selfBarsTitle.TextXAlignment = Enum.TextXAlignment.Left
	selfBarsTitle.Text = "Self"
	selfBarsTitle.Parent = hudGui

	local healthBarFrame = Instance.new("Frame")
	healthBarFrame.Name = "HealthBarFrame"
	healthBarFrame.Size = UDim2.fromOffset(132, 16)
	healthBarFrame.AnchorPoint = Vector2.new(0, 0)
	healthBarFrame.Position = UDim2.fromOffset(12, 68)
	healthBarFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
	healthBarFrame.BackgroundTransparency = 0.2
	healthBarFrame.BorderSizePixel = 0
	healthBarFrame.Parent = hudGui

	local healthBarFill = Instance.new("Frame")
	healthBarFill.Name = "HealthBarFill"
	healthBarFill.Size = UDim2.fromScale(1, 1)
	healthBarFill.BackgroundColor3 = Color3.fromRGB(95, 205, 110)
	healthBarFill.BorderSizePixel = 0
	healthBarFill.Parent = healthBarFrame

	local healthBarLabel = Instance.new("TextLabel")
	healthBarLabel.Name = "HealthBarLabel"
	healthBarLabel.Size = UDim2.fromScale(1, 1)
	healthBarLabel.BackgroundTransparency = 1
	healthBarLabel.TextColor3 = Color3.fromRGB(240, 255, 240)
	healthBarLabel.TextStrokeTransparency = 0.6
	healthBarLabel.TextScaled = false
	healthBarLabel.TextSize = 12
	healthBarLabel.Font = Enum.Font.GothamBold
	healthBarLabel.Text = "HP 0 / 0"
	healthBarLabel.Parent = healthBarFrame

	local manaBarFrame = Instance.new("Frame")
	manaBarFrame.Name = "ManaBarFrame"
	manaBarFrame.Size = UDim2.fromOffset(132, 16)
	manaBarFrame.AnchorPoint = Vector2.new(0, 0)
	manaBarFrame.Position = UDim2.fromOffset(12, 88)
	manaBarFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
	manaBarFrame.BackgroundTransparency = 0.2
	manaBarFrame.BorderSizePixel = 0
	manaBarFrame.Parent = hudGui

	local manaBarFill = Instance.new("Frame")
	manaBarFill.Name = "ManaBarFill"
	manaBarFill.Size = UDim2.fromScale(1, 1)
	manaBarFill.BackgroundColor3 = Color3.fromRGB(70, 150, 255)
	manaBarFill.BorderSizePixel = 0
	manaBarFill.Parent = manaBarFrame

	local manaBarLabel = Instance.new("TextLabel")
	manaBarLabel.Name = "ManaBarLabel"
	manaBarLabel.Size = UDim2.fromScale(1, 1)
	manaBarLabel.BackgroundTransparency = 1
	manaBarLabel.TextColor3 = Color3.fromRGB(235, 245, 255)
	manaBarLabel.TextStrokeTransparency = 0.6
	manaBarLabel.TextScaled = false
	manaBarLabel.TextSize = 12
	manaBarLabel.Font = Enum.Font.GothamBold
	manaBarLabel.Text = "Mana 0 / 0"
	manaBarLabel.Parent = manaBarFrame

	local targetBarsTitle = Instance.new("TextLabel")
	targetBarsTitle.Name = "TargetBarsTitle"
	targetBarsTitle.Size = UDim2.fromOffset(132, 12)
	targetBarsTitle.Position = UDim2.fromOffset(12, 108)
	targetBarsTitle.BackgroundTransparency = 1
	targetBarsTitle.TextColor3 = Color3.fromRGB(225, 235, 225)
	targetBarsTitle.TextStrokeTransparency = 0.7
	targetBarsTitle.TextScaled = false
	targetBarsTitle.TextSize = 13
	targetBarsTitle.Font = Enum.Font.GothamBold
	targetBarsTitle.TextXAlignment = Enum.TextXAlignment.Left
	targetBarsTitle.Text = "Target"
	targetBarsTitle.Visible = false
	targetBarsTitle.Parent = hudGui

	local targetHealthBarFrame = Instance.new("Frame")
	targetHealthBarFrame.Name = "TargetHealthBarFrame"
	targetHealthBarFrame.Size = UDim2.fromOffset(132, 16)
	targetHealthBarFrame.AnchorPoint = Vector2.new(0, 0)
	targetHealthBarFrame.Position = UDim2.fromOffset(12, 122)
	targetHealthBarFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
	targetHealthBarFrame.BackgroundTransparency = 0.2
	targetHealthBarFrame.BorderSizePixel = 0
	targetHealthBarFrame.Visible = false
	targetHealthBarFrame.Parent = hudGui

	local targetHealthBarFill = Instance.new("Frame")
	targetHealthBarFill.Name = "TargetHealthBarFill"
	targetHealthBarFill.Size = UDim2.fromScale(1, 1)
	targetHealthBarFill.BackgroundColor3 = Color3.fromRGB(185, 98, 98)
	targetHealthBarFill.BorderSizePixel = 0
	targetHealthBarFill.Parent = targetHealthBarFrame

	local targetHealthBarLabel = Instance.new("TextLabel")
	targetHealthBarLabel.Name = "TargetHealthBarLabel"
	targetHealthBarLabel.Size = UDim2.fromScale(1, 1)
	targetHealthBarLabel.BackgroundTransparency = 1
	targetHealthBarLabel.TextColor3 = Color3.fromRGB(255, 242, 242)
	targetHealthBarLabel.TextStrokeTransparency = 0.6
	targetHealthBarLabel.TextScaled = false
	targetHealthBarLabel.TextSize = 12
	targetHealthBarLabel.Font = Enum.Font.GothamBold
	targetHealthBarLabel.Text = "HP 0 / 0"
	targetHealthBarLabel.Parent = targetHealthBarFrame

	local targetManaBarFrame = Instance.new("Frame")
	targetManaBarFrame.Name = "TargetManaBarFrame"
	targetManaBarFrame.Size = UDim2.fromOffset(132, 16)
	targetManaBarFrame.AnchorPoint = Vector2.new(0, 0)
	targetManaBarFrame.Position = UDim2.fromOffset(12, 142)
	targetManaBarFrame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
	targetManaBarFrame.BackgroundTransparency = 0.2
	targetManaBarFrame.BorderSizePixel = 0
	targetManaBarFrame.Visible = false
	targetManaBarFrame.Parent = hudGui

	local targetManaBarFill = Instance.new("Frame")
	targetManaBarFill.Name = "TargetManaBarFill"
	targetManaBarFill.Size = UDim2.fromScale(1, 1)
	targetManaBarFill.BackgroundColor3 = Color3.fromRGB(86, 146, 232)
	targetManaBarFill.BorderSizePixel = 0
	targetManaBarFill.Parent = targetManaBarFrame

	local targetManaBarLabel = Instance.new("TextLabel")
	targetManaBarLabel.Name = "TargetManaBarLabel"
	targetManaBarLabel.Size = UDim2.fromScale(1, 1)
	targetManaBarLabel.BackgroundTransparency = 1
	targetManaBarLabel.TextColor3 = Color3.fromRGB(235, 245, 255)
	targetManaBarLabel.TextStrokeTransparency = 0.6
	targetManaBarLabel.TextScaled = false
	targetManaBarLabel.TextSize = 12
	targetManaBarLabel.Font = Enum.Font.GothamBold
	targetManaBarLabel.Text = "MP 0 / 0"
	targetManaBarLabel.Parent = targetManaBarFrame

	return {
		matchTimerLabel = matchTimerLabel,
		exitMatchButton = exitMatchButton,
		exitConfirmFrame = exitConfirmFrame,
		exitConfirmYesButton = exitConfirmYesButton,
		exitConfirmNoButton = exitConfirmNoButton,
		selfBarsTitle = selfBarsTitle,
		healthBarFrame = healthBarFrame,
		healthBarFill = healthBarFill,
		healthBarLabel = healthBarLabel,
		manaBarFrame = manaBarFrame,
		manaBarFill = manaBarFill,
		manaBarLabel = manaBarLabel,
		targetBarsTitle = targetBarsTitle,
		targetHealthBarFrame = targetHealthBarFrame,
		targetHealthBarFill = targetHealthBarFill,
		targetHealthBarLabel = targetHealthBarLabel,
		targetManaBarFrame = targetManaBarFrame,
		targetManaBarFill = targetManaBarFill,
		targetManaBarLabel = targetManaBarLabel,
	}
end

return HudBarsBindings
