local TutorialGuideConfig = {
	ButtonText = "Game Guide",
	AutoStartOnFirstJoin = true,
	ReachCheckInterval = 0,
	TargetResolveTimeout = 2,
	DefaultReachRadius = 8,
	ArrowSpacingPixels = 36,
	ArrowMaxCount = 18,
	ArrowSize = UDim2.fromOffset(24, 24),
	ArrowText = ">",
	ArrowImage = "rbxassetid://117199335445181",
	ArrowColor = Color3.fromRGB(255, 255, 255),
	ArrowOutlineColor = Color3.fromRGB(20, 20, 20),
	ArrowTransparency = 0,
	InstructionText = {
		Size = UDim2.fromOffset(520, 46),
		Position = UDim2.new(0.5, 0, 0, 58),
		TextColor = Color3.fromRGB(255, 255, 255),
		BackgroundColor = Color3.fromRGB(18, 22, 28),
		BackgroundTransparency = 0.18,
	},
	Bubble = {
		Duration = 2.2,
		FadeDuration = 0.35,
		StudsOffset = Vector3.new(0, 5.6, 0),
		Size = UDim2.fromOffset(220, 64),
		TextColor = Color3.fromRGB(28, 28, 28),
		BackgroundColor = Color3.fromRGB(255, 255, 255),
	},
	Steps = {
		{
			Id = "move_to_intro_marker",
			InstructionText = "Move to the tutorial marker.",
			CompletionType = "reach_target",
			TargetPath = "Workspace.TutorialGuide.MoveTarget",
			ReachRadius = 8,
			CompletionBubbleText = "Good. You reached the marker.",
		},
		{
			Id = "tap_anywhere_intro",
			InstructionText = "Tap or click anywhere on the screen.",
			CompletionType = "tap_anywhere",
			CompletionBubbleText = "Good. Screen input is working.",
		},
	},
}

return TutorialGuideConfig
