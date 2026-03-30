local HudBarsBindings = {}

function HudBarsBindings.Create(hudGui)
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

	local healthBarFrame = Instance.new("Frame")
	healthBarFrame.Name = "HealthBarFrame"
	healthBarFrame.Size = UDim2.fromOffset(180, 16)
	healthBarFrame.AnchorPoint = Vector2.new(1, 0)
	healthBarFrame.Position = UDim2.new(1, -12, 0, 38)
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
	manaBarFrame.Size = UDim2.fromOffset(180, 16)
	manaBarFrame.AnchorPoint = Vector2.new(1, 0)
	manaBarFrame.Position = UDim2.new(1, -12, 0, 58)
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

	return {
		matchTimerLabel = matchTimerLabel,
		healthBarFrame = healthBarFrame,
		healthBarFill = healthBarFill,
		healthBarLabel = healthBarLabel,
		manaBarFrame = manaBarFrame,
		manaBarFill = manaBarFill,
		manaBarLabel = manaBarLabel,
	}
end

return HudBarsBindings
