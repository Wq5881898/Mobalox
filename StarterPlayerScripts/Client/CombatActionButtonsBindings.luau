local CombatActionButtonsBindings = {}

local function createRoundActionButton(hudGui, name, size, position, color, text)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = size
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = position
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Text = text
	button.TextScaled = true
	button.TextWrapped = true
	button.TextTruncate = Enum.TextTruncate.None
	button.TextXAlignment = Enum.TextXAlignment.Center
	button.TextYAlignment = Enum.TextYAlignment.Center
	button.AutoLocalize = false
	button.Font = Enum.Font.GothamBlack
	button.Parent = hudGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	return button
end

function CombatActionButtonsBindings.Create(hudGui)
	local recallButton = createRoundActionButton(
		hudGui,
		"RecallButton",
		UDim2.fromOffset(72, 72),
		UDim2.new(1, -204, 1, -112),
		Color3.fromRGB(80, 120, 180),
		"B\nRecall"
	)

	local basicAttackButton = createRoundActionButton(
		hudGui,
		"BasicAttackButton",
		UDim2.fromOffset(82, 82),
		UDim2.new(1, -16, 1, -112),
		Color3.fromRGB(170, 70, 70),
		"Attack"
	)

	local cycleTargetButton = createRoundActionButton(
		hudGui,
		"CycleTargetButton",
		UDim2.fromOffset(72, 72),
		UDim2.new(1, -110, 1, -112),
		Color3.fromRGB(70, 70, 150),
		"T\nTarget"
	)

	return {
		recallButton = recallButton,
		basicAttackButton = basicAttackButton,
		cycleTargetButton = cycleTargetButton,
	}
end

return CombatActionButtonsBindings
