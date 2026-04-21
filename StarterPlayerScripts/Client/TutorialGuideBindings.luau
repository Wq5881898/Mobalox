local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local TutorialGuideBindings = {}

local localPlayer = Players.LocalPlayer

local function splitPath(path)
	local parts = {}
	for segment in string.gmatch(path, "[^%.]+") do
		table.insert(parts, segment)
	end
	return parts
end

local function resolvePath(path, timeoutSeconds)
	if type(path) ~= "string" or path == "" then
		return nil
	end

	local parts = splitPath(path)
	if #parts == 0 then
		return nil
	end

	local current
	local first = parts[1]
	if first == "Workspace" then
		current = Workspace
	elseif first == "Players" then
		current = Players
	elseif first == "LocalPlayer" then
		current = localPlayer
	elseif first == "PlayerGui" then
		current = localPlayer:FindFirstChild("PlayerGui")
	else
		current = game:GetService(first)
	end

	if not current then
		return nil
	end

	local deadline = nil
	if type(timeoutSeconds) == "number" and timeoutSeconds > 0 then
		deadline = os.clock() + timeoutSeconds
	end

	for index = 2, #parts do
		local child = current:FindFirstChild(parts[index])
		if not child and deadline ~= nil then
			local remaining = deadline - os.clock()
			if remaining > 0 then
				child = current:WaitForChild(parts[index], remaining)
			end
		end

		current = child
		if not current then
			return nil
		end
	end

	return current
end

local function getRootPart()
	local character = localPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") or nil
end

local function getHeadPart()
	local character = localPlayer.Character
	if not character then
		return nil
	end

	return character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
end

local function getAdorneeWorldPosition(instance)
	if not instance then
		return nil
	end

	if instance:IsA("BasePart") then
		return instance.Position
	end

	if instance:IsA("Model") then
		local rootPart = instance.PrimaryPart or instance:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			return rootPart.Position
		end
	end

	if instance:IsA("GuiObject") then
		local absolutePosition = instance.AbsolutePosition
		local absoluteSize = instance.AbsoluteSize
		return Vector2.new(
			absolutePosition.X + absoluteSize.X * 0.5,
			absolutePosition.Y + absoluteSize.Y * 0.5
		)
	end

	return nil
end

local function isValidTarget(instance)
	return instance ~= nil and instance.Parent ~= nil
end

local function clampToViewportAxis(value, axisSize, padding)
	local safePadding = math.max(tonumber(padding) or 0, 0)
	local maxValue = math.max(axisSize - safePadding, safePadding)
	return math.clamp(value, safePadding, maxValue)
end

local function isAttributeCompletionSatisfied(step)
	if step == nil or type(step.CompleteWhenAttributePath) ~= "string" or step.CompleteWhenAttributePath == "" then
		return false
	end
	if type(step.CompleteWhenAttributeName) ~= "string" or step.CompleteWhenAttributeName == "" then
		return false
	end

	local target = resolvePath(step.CompleteWhenAttributePath)
	if not target then
		return false
	end

	local expectedValue = step.CompleteWhenAttributeValue
	if expectedValue == nil then
		expectedValue = true
	end
	return target:GetAttribute(step.CompleteWhenAttributeName) == expectedValue
end

local function getLocalTeamName()
	return localPlayer:GetAttribute("TeamSide") or localPlayer:GetAttribute("SelectedTeam")
end

local function isBattlePlace(constants)
	return constants
		and constants.Rooms
		and tonumber(constants.Rooms.BattlePlaceId) == game.PlaceId
end

function TutorialGuideBindings.Create(config)
	local constants = config.constants
	local hudGui = config.hudGui
	local playerGui = config.playerGui
	local tutorialConfig = config.tutorialConfig
	local completeTutorialRemote = config.completeTutorialRemote
	local guideButton = config.guideButton
	local isMobileLayout = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local overlayFrame = Instance.new("Frame")
	overlayFrame.Name = "TutorialGuideOverlay"
	overlayFrame.Size = UDim2.fromScale(1, 1)
	overlayFrame.BackgroundTransparency = 1
	overlayFrame.Visible = false
	overlayFrame.ZIndex = 40
	overlayFrame.Parent = hudGui

	local instructionLabel = Instance.new("TextLabel")
	instructionLabel.Name = "TutorialInstructionLabel"
	instructionLabel.AnchorPoint = Vector2.new(0.5, 0)
	instructionLabel.Size = tutorialConfig.InstructionText.Size
	instructionLabel.Position = tutorialConfig.InstructionText.Position
	instructionLabel.BackgroundColor3 = tutorialConfig.InstructionText.BackgroundColor
	instructionLabel.BackgroundTransparency = tutorialConfig.InstructionText.BackgroundTransparency
	instructionLabel.BorderSizePixel = 0
	instructionLabel.TextColor3 = tutorialConfig.InstructionText.TextColor
	instructionLabel.TextStrokeTransparency = 0.65
	instructionLabel.TextScaled = false
	instructionLabel.TextSize = 18
	instructionLabel.Font = Enum.Font.GothamBold
	instructionLabel.TextWrapped = true
	instructionLabel.Text = ""
	instructionLabel.Visible = false
	instructionLabel.ZIndex = 41
	instructionLabel.Parent = overlayFrame

	local instructionCorner = Instance.new("UICorner")
	instructionCorner.CornerRadius = UDim.new(0, 12)
	instructionCorner.Parent = instructionLabel

	local arrowContainer = Instance.new("Frame")
	arrowContainer.Name = "ArrowContainer"
	arrowContainer.Size = UDim2.fromScale(1, 1)
	arrowContainer.BackgroundTransparency = 1
	arrowContainer.Visible = false
	arrowContainer.ZIndex = 42
	arrowContainer.Parent = overlayFrame

	local tapCatcher = Instance.new("TextButton")
	tapCatcher.Name = "TutorialTapCatcher"
	tapCatcher.Size = UDim2.fromScale(1, 1)
	tapCatcher.BackgroundTransparency = 1
	tapCatcher.Text = ""
	tapCatcher.Visible = false
	tapCatcher.ZIndex = 43
	tapCatcher.Parent = overlayFrame

	local bubbleGui = Instance.new("BillboardGui")
	bubbleGui.Name = "TutorialBubbleGui"
	bubbleGui.AlwaysOnTop = true
	bubbleGui.Enabled = false
	bubbleGui.LightInfluence = 0
	bubbleGui.Size = tutorialConfig.Bubble.Size
	bubbleGui.StudsOffsetWorldSpace = tutorialConfig.Bubble.StudsOffset
	bubbleGui.Parent = playerGui

	local bubbleFrame = Instance.new("Frame")
	bubbleFrame.Name = "BubbleFrame"
	bubbleFrame.Size = UDim2.fromScale(1, 1)
	bubbleFrame.BackgroundColor3 = tutorialConfig.Bubble.BackgroundColor
	bubbleFrame.BorderSizePixel = 0
	bubbleFrame.Parent = bubbleGui

	local bubbleCorner = Instance.new("UICorner")
	bubbleCorner.CornerRadius = UDim.new(0, 16)
	bubbleCorner.Parent = bubbleFrame

	local bubbleLabel = Instance.new("TextLabel")
	bubbleLabel.Name = "BubbleLabel"
	bubbleLabel.BackgroundTransparency = 1
	bubbleLabel.Size = UDim2.new(1, -18, 1, -18)
	bubbleLabel.Position = UDim2.fromOffset(9, 9)
	bubbleLabel.TextColor3 = tutorialConfig.Bubble.TextColor
	bubbleLabel.TextStrokeTransparency = 1
	bubbleLabel.TextScaled = false
	bubbleLabel.TextSize = 18
	bubbleLabel.Font = Enum.Font.GothamBold
	bubbleLabel.TextWrapped = true
	bubbleLabel.Text = ""
	bubbleLabel.Parent = bubbleFrame

	local bubblePointer = Instance.new("Frame")
	bubblePointer.Name = "BubblePointer"
	bubblePointer.AnchorPoint = Vector2.new(0.5, 0)
	bubblePointer.Size = UDim2.fromOffset(18, 18)
	bubblePointer.Position = UDim2.new(0.5, 0, 1, -2)
	bubblePointer.BackgroundColor3 = tutorialConfig.Bubble.BackgroundColor
	bubblePointer.BorderSizePixel = 0
	bubblePointer.Rotation = 45
	bubblePointer.Parent = bubbleFrame

	local arrowPool = {}
	local currentStepIndex = 0
	local currentStep = nil
	local currentStepList = tutorialConfig.Steps or {}
	local currentTarget = nil
	local currentTouchedConnection = nil
	local currentUiActivatedConnection = nil
	local currentUiLayoutConnections = {}
	local tutorialRunning = false
	local currentStepToken = 0
	local autoStartConsumed = false
	local battleFallbackConsumed = false
	local completionSent = false
	local completeOnFinish = true
	local inlineInstructionLabelBasePosition = nil
	local inlineInstructionArrowBasePosition = nil
	local timedMultiTargetStartedAt = nil

	local function clearInlineInstructionAnimationState()
		inlineInstructionLabelBasePosition = nil
		inlineInstructionArrowBasePosition = nil
	end

	local function clearTimedStepState()
		timedMultiTargetStartedAt = nil
	end

	local function getOrCreateArrow(index)
		local arrow = arrowPool[index]
		if arrow then
			return arrow
		end

		if tutorialConfig.ArrowImage ~= nil and tutorialConfig.ArrowImage ~= "" then
			arrow = Instance.new("ImageLabel")
			arrow.Image = tutorialConfig.ArrowImage
			arrow.ScaleType = Enum.ScaleType.Fit
			arrow.ImageColor3 = tutorialConfig.ArrowColor
			arrow.ImageTransparency = tutorialConfig.ArrowTransparency
		else
			arrow = Instance.new("TextLabel")
			arrow.Text = tutorialConfig.ArrowText
			arrow.TextColor3 = tutorialConfig.ArrowColor
			arrow.TextStrokeColor3 = tutorialConfig.ArrowOutlineColor
			arrow.TextStrokeTransparency = 0
			arrow.TextScaled = false
			arrow.TextSize = 26
			arrow.Font = Enum.Font.GothamBlack
			arrow.BackgroundTransparency = 1
		end

		arrow.Name = "GuideArrow_" .. tostring(index)
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Size = tutorialConfig.ArrowSize
		arrow.BackgroundTransparency = 1
		arrow.Visible = false
		arrow.ZIndex = 42
		arrow.Parent = arrowContainer
		arrowPool[index] = arrow
		return arrow
	end

	local function getArrowSizeForCurrentStep()
		local baseSize = tutorialConfig.ArrowSize
		local scale = tonumber(currentStep and (
			(isMobileLayout and currentStep.MobileUiPointerArrowScale)
			or currentStep.UiPointerArrowScale
			or currentStep.ArrowScale
		)) or 1
		if scale == 1 then
			return baseSize
		end

		return UDim2.fromOffset(
			math.floor(baseSize.X.Offset * scale + 0.5),
			math.floor(baseSize.Y.Offset * scale + 0.5)
		)
	end

	local function applyArrowAppearance(arrow)
		if not arrow then
			return
		end

		arrow.Size = getArrowSizeForCurrentStep()
		local arrowColor = currentStep and (currentStep.UiPointerColor or currentStep.ArrowColor) or tutorialConfig.ArrowColor
		if arrow:IsA("ImageLabel") then
			arrow.ImageColor3 = arrowColor
			arrow.ImageTransparency = tutorialConfig.ArrowTransparency
		else
			arrow.TextColor3 = arrowColor
			arrow.TextStrokeColor3 = tutorialConfig.ArrowOutlineColor
		end
	end

	local function hideAllArrows()
		for _, arrow in ipairs(arrowPool) do
			arrow.Visible = false
		end
	end

	local function restoreOverlayParents()
		clearInlineInstructionAnimationState()
		if instructionLabel.Parent ~= overlayFrame then
			instructionLabel.Parent = overlayFrame
		end
		for _, arrow in ipairs(arrowPool) do
			if arrow.Parent ~= arrowContainer then
				arrow.Parent = arrowContainer
			end
		end
	end

	local function resolveDynamicTargetsForCurrentStep(waitForTarget)
		if currentStep == nil or type(currentStep.DynamicTargetSet) ~= "string" then
			return {}
		end

		local resolveTimeout = nil
		if waitForTarget == true then
			resolveTimeout = currentStep.ResolveTimeout or tutorialConfig.TargetResolveTimeout
		end

		if currentStep.DynamicTargetSet == "battle_lanes_to_enemy_base" then
			local teamName = getLocalTeamName()
			if teamName ~= constants.Teams.Red and teamName ~= constants.Teams.Blue then
				return {}
			end

			local topLaneConfig = constants.Minions and constants.Minions.Lanes and constants.Minions.Lanes.Top or nil
			local bottomLaneConfig = constants.Minions and constants.Minions.Lanes and constants.Minions.Lanes.Bottom or nil
			local topTurnName = teamName == constants.Teams.Red
				and topLaneConfig and topLaneConfig.RedWaypointPartNames and topLaneConfig.RedWaypointPartNames[1]
				or topLaneConfig and topLaneConfig.BlueWaypointPartNames and topLaneConfig.BlueWaypointPartNames[1]
			local bottomTurnName = teamName == constants.Teams.Red
				and bottomLaneConfig and bottomLaneConfig.RedWaypointPartNames and bottomLaneConfig.RedWaypointPartNames[1]
				or bottomLaneConfig and bottomLaneConfig.BlueWaypointPartNames and bottomLaneConfig.BlueWaypointPartNames[1]
			local enemyBaseName = teamName == constants.Teams.Red and constants.Bases.BlueBaseName or constants.Bases.RedBaseName

			local targets = {}
			local topTurn = topTurnName and resolvePath("Workspace.Spawns." .. tostring(topTurnName), resolveTimeout) or nil
			local enemyBase = enemyBaseName and resolvePath("Workspace.Towers." .. tostring(enemyBaseName), resolveTimeout) or nil
			local bottomTurn = bottomTurnName and resolvePath("Workspace.Spawns." .. tostring(bottomTurnName), resolveTimeout) or nil
			if topTurn then
				table.insert(targets, topTurn)
			end
			if enemyBase then
				table.insert(targets, enemyBase)
			end
			if bottomTurn then
				table.insert(targets, bottomTurn)
			end
			return targets
		end

		return {}
	end

	local function disconnectStepConnections()
		if currentTouchedConnection then
			currentTouchedConnection:Disconnect()
			currentTouchedConnection = nil
		end
		if currentUiActivatedConnection then
			currentUiActivatedConnection:Disconnect()
			currentUiActivatedConnection = nil
		end
		for _, connection in ipairs(currentUiLayoutConnections) do
			connection:Disconnect()
		end
		table.clear(currentUiLayoutConnections)
	end

	local function updateGuideButton()
		if not guideButton then
			return
		end

		guideButton.AutoButtonColor = true
		guideButton.Active = true
		guideButton.Text = tutorialRunning and (tutorialConfig.HideButtonText or "Hide Guide") or tutorialConfig.ButtonText
	end

	local function layoutInlineInstructionForGuiTarget(target)
		if not tutorialRunning or currentStep == nil or currentTarget ~= target then
			return
		end
		if not target or not target:IsA("GuiObject") or target.Visible ~= true then
			restoreOverlayParents()
			instructionLabel.Visible = false
			hideAllArrows()
			return
		end

		local parentGui = target.Parent
		if not parentGui or (not parentGui:IsA("GuiObject") and not parentGui:IsA("ScreenGui")) then
			restoreOverlayParents()
			instructionLabel.Visible = false
			hideAllArrows()
			return
		end

		local buttonAbsolutePosition = target.AbsolutePosition
		local buttonAbsoluteSize = target.AbsoluteSize
		if buttonAbsoluteSize.X <= 0 or buttonAbsoluteSize.Y <= 0 then
			restoreOverlayParents()
			instructionLabel.Visible = false
			hideAllArrows()
			return
		end

		local textBounds = TextService:GetTextSize(
			currentStep.InstructionText or "",
			instructionLabel.TextSize,
			instructionLabel.Font,
			Vector2.new(2000, 200)
		)
		local inlineWidth = math.max(textBounds.X + 6, 1)
		local inlineHeight = math.max(textBounds.Y + 4, 1)
		local parentAbsolutePosition = Vector2.zero
		if parentGui:IsA("GuiObject") then
			parentAbsolutePosition = parentGui.AbsolutePosition
		end
		local buttonLeft = buttonAbsolutePosition.X - parentAbsolutePosition.X
		local buttonCenterY = tonumber(currentStep.InlineTargetCenterY)
			or ((buttonAbsolutePosition.Y - parentAbsolutePosition.Y) + (buttonAbsoluteSize.Y * 0.5))
		local arrow = getOrCreateArrow(1)
		applyArrowAppearance(arrow)
		local arrowGap = tonumber(currentStep.InstructionArrowGap) or 6
		local buttonGap = tonumber(currentStep.InstructionButtonGap) or 6
		local arrowHalfWidth = arrow.AbsoluteSize.X > 0 and (arrow.AbsoluteSize.X * 0.5) or (arrow.Size.X.Offset * 0.5)
		local arrowCenterX = buttonLeft - buttonGap - arrowHalfWidth
		local labelX = arrowCenterX - arrowHalfWidth - arrowGap - inlineWidth

		if instructionLabel.Parent ~= parentGui then
			instructionLabel.Parent = parentGui
		end
		if arrow.Parent ~= parentGui then
			arrow.Parent = parentGui
		end

		instructionLabel.AnchorPoint = Vector2.new(0, 0.5)
		instructionLabel.Position = UDim2.fromOffset(math.floor(labelX + 0.5), math.floor(buttonCenterY + 0.5))
		instructionLabel.Size = UDim2.fromOffset(inlineWidth, inlineHeight)
		instructionLabel.TextWrapped = false
		instructionLabel.TextXAlignment = Enum.TextXAlignment.Left
		instructionLabel.TextYAlignment = Enum.TextYAlignment.Center
		instructionLabel.ZIndex = math.max(target.ZIndex + 3, 41)
		instructionLabel.Visible = true
		inlineInstructionLabelBasePosition = Vector2.new(
			math.floor(labelX + 0.5),
			math.floor(buttonCenterY + 0.5)
		)
		instructionLabel.Position = UDim2.fromOffset(
			inlineInstructionLabelBasePosition.X,
			inlineInstructionLabelBasePosition.Y
		)

		inlineInstructionArrowBasePosition = Vector2.new(
			math.floor(arrowCenterX + 0.5),
			math.floor(buttonCenterY + 0.5)
		)
		arrow.Position = UDim2.fromOffset(
			inlineInstructionArrowBasePosition.X,
			inlineInstructionArrowBasePosition.Y
		)
		arrow.Rotation = 0
		arrow.ZIndex = math.max(target.ZIndex + 4, 42)
		arrow.Visible = true
		for index = 2, #arrowPool do
			if arrowPool[index].Parent ~= arrowContainer then
				arrowPool[index].Parent = arrowContainer
			end
			arrowPool[index].Visible = false
		end
	end

	local function animateInlineInstruction()
		if currentStep == nil or currentStep.InstructionMode ~= "inline_target" then
			return
		end
		if instructionLabel.Visible ~= true or inlineInstructionLabelBasePosition == nil then
			return
		end

		local swayAmplitude = tonumber(currentStep.InlineSwayAmplitude) or 0
		if swayAmplitude == 0 then
			return
		end

		local swaySpeed = tonumber(currentStep.InlineSwaySpeed) or 4
		local swayOffset = math.sin(os.clock() * swaySpeed) * swayAmplitude
		instructionLabel.Position = UDim2.fromOffset(
			math.floor(inlineInstructionLabelBasePosition.X + swayOffset + 0.5),
			inlineInstructionLabelBasePosition.Y
		)

		local arrow = arrowPool[1]
		if arrow and arrow.Visible == true and inlineInstructionArrowBasePosition ~= nil then
			arrow.Position = UDim2.fromOffset(
				math.floor(inlineInstructionArrowBasePosition.X + swayOffset + 0.5),
				inlineInstructionArrowBasePosition.Y
			)
		end
	end

	local function applyInstructionStyleForCurrentStep()
		instructionLabel.Text = currentStep and (currentStep.InstructionText or "") or ""
		instructionLabel.TextColor3 = currentStep and currentStep.InstructionTextColor or tutorialConfig.InstructionText.TextColor
		instructionLabel.BackgroundColor3 = tutorialConfig.InstructionText.BackgroundColor
		instructionLabel.BackgroundTransparency = currentStep and currentStep.InstructionBackgroundTransparency
			or tutorialConfig.InstructionText.BackgroundTransparency
		instructionLabel.TextStrokeTransparency = currentStep and currentStep.InstructionTextStrokeTransparency or 0.65
		instructionLabel.TextSize = currentStep and currentStep.InstructionTextSize or 18
		instructionLabel.Size = currentStep and currentStep.InstructionSize or tutorialConfig.InstructionText.Size
		instructionLabel.Position = currentStep and currentStep.InstructionPosition or tutorialConfig.InstructionText.Position
		instructionLabel.AnchorPoint = Vector2.new(0.5, 0)
		instructionLabel.TextWrapped = true
		instructionLabel.TextXAlignment = Enum.TextXAlignment.Center
		instructionLabel.Visible = instructionLabel.Text ~= ""
	end

	local function setBubbleAdornee()
		bubbleGui.Adornee = getHeadPart()
	end

	local function showBubble(text, token)
		local bubbleDuration = tutorialConfig.Bubble.Duration
		local fadeDuration = tutorialConfig.Bubble.FadeDuration
		setBubbleAdornee()
		bubbleLabel.Text = text or ""
		bubbleGui.Enabled = true
		bubbleFrame.BackgroundTransparency = 0
		bubblePointer.BackgroundTransparency = 0
		bubbleLabel.TextTransparency = 0

		task.delay(math.max(bubbleDuration - fadeDuration, 0), function()
			if token ~= currentStepToken then
				return
			end

			local tweenInfo = TweenInfo.new(fadeDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(bubbleFrame, tweenInfo, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(bubblePointer, tweenInfo, { BackgroundTransparency = 1 }):Play()
			local labelTween = TweenService:Create(bubbleLabel, tweenInfo, { TextTransparency = 1 })
			labelTween:Play()
			labelTween.Completed:Connect(function()
				if token == currentStepToken then
					bubbleGui.Enabled = false
				end
			end)
		end)
	end

	local function getCurrentStepTarget(waitForTarget)
		if currentStep == nil then
			return nil
		end

		local resolveTimeout = nil
		if waitForTarget == true then
			resolveTimeout = currentStep.ResolveTimeout or tutorialConfig.TargetResolveTimeout
		end

		if currentStep.CompletionType == "click_ui" then
			return resolvePath(currentStep.UiTargetPath, resolveTimeout)
		end

		return resolvePath(currentStep.TargetPath, resolveTimeout)
	end

	local function getCurrentStepTargets(waitForTarget)
		if currentStep == nil then
			return {}
		end

		if currentStep.CompletionType == "timed_multi_target" then
			return resolveDynamicTargetsForCurrentStep(waitForTarget)
		end

		local target = getCurrentStepTarget(waitForTarget)
		if target then
			return { target }
		end
		return {}
	end

	local function stopTutorial()
		tutorialRunning = false
		currentStep = nil
		currentTarget = nil
		currentStepToken += 1
		restoreOverlayParents()
		instructionLabel.Visible = false
		instructionLabel.Text = ""
		arrowContainer.Visible = false
		overlayFrame.Visible = false
		tapCatcher.Visible = false
		hideAllArrows()
		disconnectStepConnections()
		clearTimedStepState()
		updateGuideButton()
	end

	local function completeTutorialIfNeeded()
		if completionSent then
			return
		end

		local completedAttributeName = constants.Tutorial.PlayerAttributes.Completed
		if localPlayer:GetAttribute(completedAttributeName) == true then
			completionSent = true
			return
		end

		if completeTutorialRemote == nil then
			return
		end

		completionSent = true
		local ok, result, err = pcall(function()
			return completeTutorialRemote:InvokeServer()
		end)
		if not ok then
			warn(("[TutorialGuide] Failed to send completion state: %s"):format(tostring(result)))
			return
		end

		if result ~= true then
			warn(("[TutorialGuide] Completion remote returned failure: %s"):format(tostring(err)))
		end
	end

	local beginStep
	local tryStartBattleFallbackGuide

	local function finishCurrentTutorial()
		stopTutorial()
		if tryStartBattleFallbackGuide then
			task.defer(tryStartBattleFallbackGuide)
		end
		if completeOnFinish == true then
			completeTutorialIfNeeded()
		end
	end

	local function completeCurrentStep()
		if not tutorialRunning or currentStep == nil then
			return
		end

		local token = currentStepToken + 1
		currentStepToken = token
		local completedStep = currentStep
		disconnectStepConnections()
		hideAllArrows()
		arrowContainer.Visible = false
		tapCatcher.Visible = false
		restoreOverlayParents()
		instructionLabel.Visible = false
		instructionLabel.Text = ""

		if type(completedStep.OnCompleted) == "function" then
			local ok, err = pcall(completedStep.OnCompleted)
			if not ok then
				warn(("[TutorialGuide] Step callback failed for %s: %s")
					:format(tostring(completedStep.Id), tostring(err)))
			end
		end

		if completedStep.SkipCompletionBubble ~= true then
			showBubble(completedStep.CompletionBubbleText or "Good.", token)
		else
			bubbleGui.Enabled = false
		end

		local advanceDelay = tonumber(completedStep.AdvanceDelay)
		if advanceDelay == nil then
			advanceDelay = tutorialConfig.Bubble.Duration
		end

		if completedStep.SkipCompletionBubble == true and advanceDelay <= 0.05 then
			task.defer(function()
				if token ~= currentStepToken then
					return
				end

				if currentStepIndex >= #currentStepList then
					finishCurrentTutorial()
					return
				end
				beginStep(currentStepIndex + 1)
			end)
			return
		end

		task.delay(math.max(advanceDelay, 0), function()
			if token ~= currentStepToken then
				return
			end

			if currentStepIndex >= #currentStepList then
				finishCurrentTutorial()
				return
			end
			beginStep(currentStepIndex + 1)
		end)
	end

	beginStep = function(stepIndex)
		currentStepIndex = stepIndex
		currentStep = currentStepList[stepIndex]
		currentTarget = nil
		disconnectStepConnections()
		currentStepToken += 1
		restoreOverlayParents()
		clearTimedStepState()

		if currentStep == nil then
			finishCurrentTutorial()
			return
		end

		applyInstructionStyleForCurrentStep()
		tapCatcher.Visible = currentStep.CompletionType == "tap_anywhere"
		arrowContainer.Visible = currentStep.CompletionType == "reach_target"
			or currentStep.CompletionType == "click_ui"
			or currentStep.CompletionType == "timed_multi_target"

		currentTarget = getCurrentStepTarget(true)
		if currentTarget == nil and (currentStep.CompletionType == "reach_target" or currentStep.CompletionType == "click_ui") then
			warn(("[TutorialGuide] Missing target for step %s (%s)")
				:format(tostring(currentStep.Id), tostring(currentStep.TargetPath or currentStep.UiTargetPath)))
		end

		if currentStep.CompletionType == "reach_target" and currentStep.UseTouched == true and currentTarget and currentTarget:IsA("BasePart") then
			currentTouchedConnection = currentTarget.Touched:Connect(function(hit)
				local character = localPlayer.Character
				if hit and character and hit:IsDescendantOf(character) then
					completeCurrentStep()
				end
			end)
		end

		if currentStep.CompletionType == "click_ui" and currentTarget and currentTarget:IsA("GuiButton") then
			currentUiActivatedConnection = currentTarget.Activated:Connect(function()
				completeCurrentStep()
			end)
		end

		if currentStep.CompletionType == "click_ui" and currentTarget and currentTarget:IsA("GuiObject") then
			if currentStep.InstructionMode == "inline_target" then
				table.insert(currentUiLayoutConnections, currentTarget:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
					layoutInlineInstructionForGuiTarget(currentTarget)
				end))
				table.insert(currentUiLayoutConnections, currentTarget:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
					layoutInlineInstructionForGuiTarget(currentTarget)
				end))
				table.insert(currentUiLayoutConnections, currentTarget:GetPropertyChangedSignal("Visible"):Connect(function()
					layoutInlineInstructionForGuiTarget(currentTarget)
				end))
				task.defer(function()
					layoutInlineInstructionForGuiTarget(currentTarget)
					task.defer(function()
						layoutInlineInstructionForGuiTarget(currentTarget)
					end)
				end)
			end
		end
	end

	local function startTutorial(_reason, forceBattleSteps)
		local onBattlePlace = forceBattleSteps == true
			or isBattlePlace(constants)
		currentStepList = onBattlePlace and (tutorialConfig.BattleSteps or {}) or (tutorialConfig.Steps or {})
		completeOnFinish = onBattlePlace
		if #currentStepList == 0 then
			warn("[TutorialGuide] Tutorial config has no steps.")
			return
		end

		tutorialRunning = true
		overlayFrame.Visible = true
		bubbleGui.Enabled = false
		beginStep(1)
		updateGuideButton()
	end

	tryStartBattleFallbackGuide = function()
		if tutorialRunning or battleFallbackConsumed then
			return
		end

		local attributes = constants.Tutorial.PlayerAttributes
		local completed = localPlayer:GetAttribute(attributes.Completed) == true
		local dataLoaded = localPlayer:GetAttribute(attributes.DataLoaded) == true
		local isBattlePlace = constants.Rooms and tonumber(constants.Rooms.BattlePlaceId) == game.PlaceId
		local teamSelectionLocked = localPlayer:GetAttribute("TeamSelectionLocked") == true
		local heroSelectionLocked = localPlayer:GetAttribute("HeroSelectionLocked") == true
		local teamName = getLocalTeamName()
		if isBattlePlace or not dataLoaded or completed then
			return
		end
		if (teamName ~= constants.Teams.Red and teamName ~= constants.Teams.Blue)
			or (not teamSelectionLocked and not heroSelectionLocked)
		then
			return
		end

		battleFallbackConsumed = true
		startTutorial("battle_fallback", true)
	end

	tapCatcher.Activated:Connect(function()
		if tutorialRunning and currentStep and currentStep.CompletionType == "tap_anywhere" then
			completeCurrentStep()
		end
	end)

	if guideButton then
		guideButton.Activated:Connect(function()
			if tutorialRunning then
				stopTutorial()
				return
			end

			startTutorial("manual")
		end)
	end

	local function tryAutoStart()
		if autoStartConsumed then
			return
		end

		if tutorialConfig.AutoStartOnFirstJoin == false then
			return
		end

		local attributes = constants.Tutorial.PlayerAttributes
		local dataLoaded = localPlayer:GetAttribute(attributes.DataLoaded) == true
		local completed = localPlayer:GetAttribute(attributes.Completed) == true
		local shouldAutoStart = localPlayer:GetAttribute(attributes.ShouldAutoStart) == true
		local onBattlePlace = isBattlePlace(constants)
		if not dataLoaded then
			return
		end
		if completed then
			return
		end
		if not shouldAutoStart and not onBattlePlace then
			return
		end

		autoStartConsumed = true
		startTutorial("auto")
	end

	local completedAttributeName = constants.Tutorial.PlayerAttributes.Completed
	local dataLoadedAttributeName = constants.Tutorial.PlayerAttributes.DataLoaded
	local shouldAutoStartAttributeName = constants.Tutorial.PlayerAttributes.ShouldAutoStart

	localPlayer:GetAttributeChangedSignal(completedAttributeName):Connect(updateGuideButton)
	localPlayer:GetAttributeChangedSignal(dataLoadedAttributeName):Connect(function()
		updateGuideButton()
		tryAutoStart()
		tryStartBattleFallbackGuide()
	end)
	localPlayer:GetAttributeChangedSignal(shouldAutoStartAttributeName):Connect(tryAutoStart)
	localPlayer:GetAttributeChangedSignal("TeamSelectionLocked"):Connect(tryStartBattleFallbackGuide)
	localPlayer:GetAttributeChangedSignal("HeroSelectionLocked"):Connect(tryStartBattleFallbackGuide)
	localPlayer:GetAttributeChangedSignal("SelectedTeam"):Connect(tryStartBattleFallbackGuide)
	localPlayer:GetAttributeChangedSignal("TeamSide"):Connect(tryStartBattleFallbackGuide)
	localPlayer.CharacterAdded:Connect(function()
		setBubbleAdornee()
		task.defer(tryStartBattleFallbackGuide)
	end)

	local function updateArrows()
		if not tutorialRunning or currentStep == nil then
			hideAllArrows()
			return
		end

		if isAttributeCompletionSatisfied(currentStep) then
			completeCurrentStep()
			return
		end

		if currentStep.CompleteWhenVisiblePath then
			local visibilityTarget = resolvePath(currentStep.CompleteWhenVisiblePath)
			if visibilityTarget and visibilityTarget:IsA("GuiObject") and visibilityTarget.Visible == true then
				completeCurrentStep()
				return
			end
		end

		if currentStep.CompletionType == "tap_anywhere" then
			hideAllArrows()
			return
		end

		if currentStep.CompletionType == "timed_message" then
			hideAllArrows()
			if timedMultiTargetStartedAt == nil then
				timedMultiTargetStartedAt = os.clock()
			end

			local duration = tonumber(currentStep.Duration) or 5
			if os.clock() - timedMultiTargetStartedAt >= duration then
				completeCurrentStep()
			end
			return
		end

		if currentStep.CompletionType == "timed_multi_target" then
			local camera = Workspace.CurrentCamera
			local rootPart = getRootPart()
			local targets = getCurrentStepTargets()
			if not camera or not rootPart or #targets == 0 then
				hideAllArrows()
				return
			end

			if timedMultiTargetStartedAt == nil then
				timedMultiTargetStartedAt = os.clock()
			end

			local duration = tonumber(currentStep.Duration) or 5
			if os.clock() - timedMultiTargetStartedAt >= duration then
				completeCurrentStep()
				return
			end

			local viewportSize = camera.ViewportSize
			local padding = 24
			local nextArrowIndex = 1
			local maxArrowsPerTarget = math.max(1, math.floor(tutorialConfig.ArrowMaxCount / math.max(#targets, 1)))
			for _, target in ipairs(targets) do
				if isValidTarget(target) then
					local targetPosition = getAdorneeWorldPosition(target)
					if typeof(targetPosition) == "Vector3" then
						local startScreen = camera:WorldToViewportPoint(rootPart.Position + Vector3.new(0, 0.4, 0))
						local targetScreen = camera:WorldToViewportPoint(targetPosition + Vector3.new(0, 1.5, 0))
						if startScreen.Z > 0 and targetScreen.Z > 0 then
							local startPoint = Vector2.new(
								clampToViewportAxis(startScreen.X, viewportSize.X, padding),
								clampToViewportAxis(startScreen.Y, viewportSize.Y, padding)
							)
							local targetPoint = Vector2.new(
								clampToViewportAxis(targetScreen.X, viewportSize.X, padding),
								clampToViewportAxis(targetScreen.Y, viewportSize.Y, padding)
							)
							local delta = targetPoint - startPoint
							local distance = delta.Magnitude
							if distance > 1 then
								local angle = math.deg(math.atan2(delta.Y, delta.X))
								local arrowCount = math.clamp(
									math.floor(distance / tutorialConfig.ArrowSpacingPixels),
									1,
									maxArrowsPerTarget
								)
								for offset = 1, arrowCount do
									local arrow = getOrCreateArrow(nextArrowIndex)
									applyArrowAppearance(arrow)
									local alpha = offset / (arrowCount + 1)
									local position = startPoint:Lerp(targetPoint, alpha)
									arrow.Position = UDim2.fromOffset(position.X, position.Y)
									arrow.Rotation = angle
									arrow.Visible = true
									nextArrowIndex += 1
								end
							end
						end
					end
				end
			end
			for index = nextArrowIndex, #arrowPool do
				arrowPool[index].Visible = false
			end
			return
		end

		currentTarget = getCurrentStepTarget()
		if not isValidTarget(currentTarget) then
			hideAllArrows()
			return
		end

		if currentStep.CompletionType == "click_ui" then
			if currentStep.InstructionMode == "inline_target" and currentTarget:IsA("GuiObject") then
				animateInlineInstruction()
				return
			end
		end

		local camera = Workspace.CurrentCamera
		if not camera then
			hideAllArrows()
			return
		end

		local rootPart = getRootPart()
		if not rootPart then
			hideAllArrows()
			return
		end

		if currentStep.CompletionType == "reach_target" then
			local targetPosition = getAdorneeWorldPosition(currentTarget)
			if typeof(targetPosition) ~= "Vector3" then
				hideAllArrows()
				return
			end

			local reachRadius = currentStep.ReachRadius or tutorialConfig.DefaultReachRadius
			if (rootPart.Position - targetPosition).Magnitude <= reachRadius then
				completeCurrentStep()
				return
			end

			local startScreen, startOnScreen = camera:WorldToViewportPoint(rootPart.Position + Vector3.new(0, 0.4, 0))
			local targetScreen, targetOnScreen = camera:WorldToViewportPoint(targetPosition + Vector3.new(0, 1.5, 0))
			if startScreen.Z <= 0 or targetScreen.Z <= 0 then
				hideAllArrows()
				return
			end

			local viewportSize = camera.ViewportSize
			local padding = 24
			local startPoint = Vector2.new(
				clampToViewportAxis(startScreen.X, viewportSize.X, padding),
				clampToViewportAxis(startScreen.Y, viewportSize.Y, padding)
			)
			local targetPoint = Vector2.new(
				clampToViewportAxis(targetScreen.X, viewportSize.X, padding),
				clampToViewportAxis(targetScreen.Y, viewportSize.Y, padding)
			)

			if not startOnScreen and not targetOnScreen then
				hideAllArrows()
				return
			end

			local delta = targetPoint - startPoint
			local distance = delta.Magnitude
			if distance <= 1 then
				hideAllArrows()
				return
			end

			local angle = math.deg(math.atan2(delta.Y, delta.X))
			local arrowCount = math.clamp(math.floor(distance / tutorialConfig.ArrowSpacingPixels), 1, tutorialConfig.ArrowMaxCount)
			for index = 1, arrowCount do
				local arrow = getOrCreateArrow(index)
				applyArrowAppearance(arrow)
				local alpha = index / (arrowCount + 1)
				local position = startPoint:Lerp(targetPoint, alpha)
				arrow.Position = UDim2.fromOffset(position.X, position.Y)
				arrow.Rotation = angle
				arrow.Visible = true
			end
			for index = arrowCount + 1, #arrowPool do
				arrowPool[index].Visible = false
			end
			return
		end

		if currentStep.CompletionType == "click_ui" then
			local targetPoint = getAdorneeWorldPosition(currentTarget)
			if typeof(targetPoint) ~= "Vector2" then
				hideAllArrows()
				return
			end

			local rootScreen = camera:WorldToViewportPoint(rootPart.Position + Vector3.new(0, 0.4, 0))
			if rootScreen.Z <= 0 then
				hideAllArrows()
				return
			end

			local startPoint = Vector2.new(rootScreen.X, rootScreen.Y)
			local delta = targetPoint - startPoint
			local distance = delta.Magnitude
			if distance <= 1 then
				hideAllArrows()
				return
			end

			local angle = math.deg(math.atan2(delta.Y, delta.X))
			local arrowCount = math.clamp(math.floor(distance / tutorialConfig.ArrowSpacingPixels), 1, tutorialConfig.ArrowMaxCount)
			for index = 1, arrowCount do
				local arrow = getOrCreateArrow(index)
				applyArrowAppearance(arrow)
				local alpha = index / (arrowCount + 1)
				local position = startPoint:Lerp(targetPoint, alpha)
				arrow.Position = UDim2.fromOffset(position.X, position.Y)
				arrow.Rotation = angle
				arrow.Visible = true
			end
			for index = arrowCount + 1, #arrowPool do
				arrowPool[index].Visible = false
			end
			return
		end

		hideAllArrows()
	end

	updateGuideButton()
	tryAutoStart()
	tryStartBattleFallbackGuide()

	RunService:BindToRenderStep(
		constants.Tutorial.RenderStepName .. "_" .. tostring(localPlayer.UserId),
		Enum.RenderPriority.Last.Value,
		updateArrows
	)

	return {
		startTutorial = startTutorial,
		stopTutorial = stopTutorial,
	}
end

return TutorialGuideBindings
