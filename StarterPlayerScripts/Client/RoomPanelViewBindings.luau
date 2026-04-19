local RoomPanelViewBindings = {}

function RoomPanelViewBindings.CreateView(hudGui)
	local battlePanel = Instance.new("Frame")
	battlePanel.Name = "BattleRoomPanel"
	battlePanel.Size = UDim2.fromOffset(560, 360)
	battlePanel.Position = UDim2.new(0.5, -280, 0.5, -170)
	battlePanel.BackgroundColor3 = Color3.fromRGB(14, 14, 14)
	battlePanel.BackgroundTransparency = 0.1
	battlePanel.BorderSizePixel = 0
	battlePanel.Visible = false
	battlePanel.Parent = hudGui

	local battleTitle = Instance.new("TextLabel")
	battleTitle.Name = "BattlePanelTitle"
	battleTitle.Size = UDim2.fromOffset(190, 30)
	battleTitle.Position = UDim2.fromOffset(152, 5)
	battleTitle.BackgroundTransparency = 1
	battleTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	battleTitle.Font = Enum.Font.GothamBold
	battleTitle.TextScaled = true
	battleTitle.Text = "Battle Rooms"
	battleTitle.Parent = battlePanel

	local heroUniqueToggleButton = Instance.new("TextButton")
	heroUniqueToggleButton.Name = "HeroUniqueToggleButton"
	heroUniqueToggleButton.Size = UDim2.fromOffset(86, 24)
	heroUniqueToggleButton.Position = UDim2.fromOffset(340, 8)
	heroUniqueToggleButton.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
	heroUniqueToggleButton.BorderSizePixel = 0
	heroUniqueToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	heroUniqueToggleButton.Font = Enum.Font.GothamBold
	heroUniqueToggleButton.TextScaled = false
	heroUniqueToggleButton.TextSize = 11
	heroUniqueToggleButton.Text = "Hero Unique"
	heroUniqueToggleButton.Visible = false
	heroUniqueToggleButton.Parent = battlePanel

	local teamHeroUniqueToggleButton = Instance.new("TextButton")
	teamHeroUniqueToggleButton.Name = "TeamHeroUniqueToggleButton"
	teamHeroUniqueToggleButton.Size = UDim2.fromOffset(86, 24)
	teamHeroUniqueToggleButton.Position = UDim2.fromOffset(432, 8)
	teamHeroUniqueToggleButton.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
	teamHeroUniqueToggleButton.BorderSizePixel = 0
	teamHeroUniqueToggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	teamHeroUniqueToggleButton.Font = Enum.Font.GothamBold
	teamHeroUniqueToggleButton.TextScaled = false
	teamHeroUniqueToggleButton.TextSize = 11
	teamHeroUniqueToggleButton.Text = "Team Unique"
	teamHeroUniqueToggleButton.Visible = false
	teamHeroUniqueToggleButton.Parent = battlePanel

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
	battleStatus.Position = UDim2.fromOffset(10, 32)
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
	createBattleButton.Name = "CreateBattleButton"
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
	startRoomButton.Name = "StartRoomButton"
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
	selectRedMageButton.Name = "SelectRedTeamButton"
	selectRedMageButton.Size = UDim2.fromOffset(220, 28)
	selectRedMageButton.Position = UDim2.fromOffset(48, 54)
	selectRedMageButton.BackgroundColor3 = Color3.fromRGB(120, 70, 70)
	selectRedMageButton.BorderSizePixel = 0
	selectRedMageButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	selectRedMageButton.Font = Enum.Font.GothamBold
	selectRedMageButton.TextScaled = false
	selectRedMageButton.TextSize = 16
	selectRedMageButton.Text = "Red Team"
	selectRedMageButton.Visible = false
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
	selectBlueMageButton.Name = "SelectBlueTeamButton"
	selectBlueMageButton.Size = UDim2.fromOffset(220, 28)
	selectBlueMageButton.Position = UDim2.fromOffset(292, 54)
	selectBlueMageButton.BackgroundColor3 = Color3.fromRGB(70, 90, 150)
	selectBlueMageButton.BorderSizePixel = 0
	selectBlueMageButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	selectBlueMageButton.Font = Enum.Font.GothamBold
	selectBlueMageButton.TextScaled = false
	selectBlueMageButton.TextSize = 16
	selectBlueMageButton.Text = "Blue Team"
	selectBlueMageButton.Visible = false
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
	waitingHeroScrollFrame.Size = UDim2.fromOffset(532, 108)
	waitingHeroScrollFrame.Position = UDim2.fromOffset(14, 206)
	waitingHeroScrollFrame.BackgroundTransparency = 1
	waitingHeroScrollFrame.BorderSizePixel = 0
	waitingHeroScrollFrame.ElasticBehavior = Enum.ElasticBehavior.Never
	waitingHeroScrollFrame.ScrollingDirection = Enum.ScrollingDirection.Y
	waitingHeroScrollFrame.ScrollBarThickness = 8
	waitingHeroScrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	waitingHeroScrollFrame.Visible = false
	waitingHeroScrollFrame.Parent = battlePanel

	local waitingHeroGridLayout = Instance.new("UIGridLayout")
	waitingHeroGridLayout.CellSize = UDim2.fromOffset(100, 22)
	waitingHeroGridLayout.CellPadding = UDim2.fromOffset(6, 6)
	waitingHeroGridLayout.FillDirectionMaxCells = 5
	waitingHeroGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	waitingHeroGridLayout.Parent = waitingHeroScrollFrame

	local waitingHeroButtons = {}
	local WAITING_HERO_TEST_SLOT_COUNT = 24
	for index = 1, WAITING_HERO_TEST_SLOT_COUNT do
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(100, 22)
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
		title.Position = UDim2.fromOffset(x, 68)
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
			frame.Position = UDim2.fromOffset(x, 88 + (slotIndex - 1) * 22)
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

	local redWaitingSlots = createWaitingSlotColumn(battlePanel, 48)
	local blueWaitingSlots = createWaitingSlotColumn(battlePanel, 292)

	return {
		battlePanel = battlePanel,
		battleTitle = battleTitle,
		closeBattlePanelButton = closeBattlePanelButton,
		battleStatus = battleStatus,
		createModeLabel = createModeLabel,
		createModeButtons = createModeButtons,
		createBattleButton = createBattleButton,
		roomsListTitle = roomsListTitle,
		roomsList = roomsList,
		roomsListLayout = roomsListLayout,
		roomActionsLabel = roomActionsLabel,
		joinRoomButton = joinRoomButton,
		leaveRoomButton = leaveRoomButton,
		startRoomButton = startRoomButton,
		startRequirementHint = startRequirementHint,
		refreshRoomsButton = refreshRoomsButton,
		selectRedMageButton = selectRedMageButton,
		selectRedOrcButton = selectRedOrcButton,
		selectBlueMageButton = selectBlueMageButton,
		selectBlueOrcButton = selectBlueOrcButton,
		heroUniqueToggleButton = heroUniqueToggleButton,
		teamHeroUniqueToggleButton = teamHeroUniqueToggleButton,
		waitingHeroScrollFrame = waitingHeroScrollFrame,
		waitingHeroButtons = waitingHeroButtons,
		claimAiButton = claimAiButton,
		slotActionsLabel = slotActionsLabel,
		redWaitingSlots = redWaitingSlots,
		blueWaitingSlots = blueWaitingSlots,
	}
end

return RoomPanelViewBindings
