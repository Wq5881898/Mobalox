local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MinimapBindings = {}

local activeConnection = nil
local minimapFrame = nil
local minimapCanvas = nil
local markerPool = {}
local localPlayer = Players.LocalPlayer

local function getMinimapConfig(constants)
	return constants.Minimap or {}
end

local function getTeamNameFromTarget(target)
	if not target then
		return nil
	end

	local explicitTeam = target:GetAttribute("TeamSide")
	if explicitTeam == "Red" or explicitTeam == "Blue" then
		return explicitTeam
	end

	local name = target.Name
	if string.find(name, "Blue", 1, true) == 1 then
		return "Blue"
	elseif string.find(name, "Red", 1, true) == 1 then
		return "Red"
	end

	return nil
end

local function destroyMarkerPool()
	for _, marker in pairs(markerPool) do
		if marker and marker.Parent then
			marker:Destroy()
		end
	end
	table.clear(markerPool)
end

local function ensureMarker(key, parent)
	local marker = markerPool[key]
	if marker and marker.Parent then
		return marker
	end

	marker = Instance.new("Frame")
	marker.Name = "HeroMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.BorderSizePixel = 0
	marker.Visible = false
	marker.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = marker

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Transparency = 0.15
	stroke.Parent = marker

	markerPool[key] = marker
	return marker
end

local function styleMarker(marker, style)
	marker.Size = UDim2.fromOffset(style.size, style.size)
	marker.BackgroundColor3 = style.color
	marker.ZIndex = style.zIndex or 2
	local corner = marker:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = style.shape == "triangle" and UDim.new(0, 0) or UDim.new(1, 0)
	end

	local existingTriangle = marker:FindFirstChild("TriangleShape")
	if existingTriangle then
		existingTriangle.Visible = style.shape == "triangle"
		existingTriangle.TextColor3 = style.color
		existingTriangle.ZIndex = marker.ZIndex
	end

	if style.shape == "triangle" then
		marker.BackgroundTransparency = 1
		if not existingTriangle then
			local triangle = Instance.new("TextLabel")
			triangle.Name = "TriangleShape"
			triangle.AnchorPoint = Vector2.new(0.5, 0.5)
			triangle.Position = UDim2.fromScale(0.5, 0.5)
			triangle.Size = UDim2.fromScale(1, 1)
			triangle.BackgroundTransparency = 1
			triangle.Text = "▲"
			triangle.Font = Enum.Font.GothamBold
			triangle.TextScaled = true
			triangle.TextColor3 = style.color
			triangle.TextStrokeTransparency = 1
			triangle.Parent = marker
			existingTriangle = triangle
		end
		existingTriangle.Visible = true
	else
		marker.BackgroundTransparency = 0
		if existingTriangle then
			existingTriangle.Visible = false
		end
	end

	local stroke = marker:FindFirstChildOfClass("UIStroke")
	if stroke then
		if style.shape == "triangle" then
			stroke.Transparency = 1
		else
			stroke.Transparency = 0.15
			stroke.Color = style.strokeColor or Color3.fromRGB(240, 240, 240)
			stroke.Thickness = style.strokeThickness or 1
		end
	end
end

local function getAlivePlayerRootPartsByTeam(teamName)
	local roots = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local playerTeam = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
		if playerTeam == teamName then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if rootPart and humanoid and humanoid.Health > 0 then
				table.insert(roots, { player = player, rootPart = rootPart })
			end
		end
	end
	return roots
end

local function getAliveAiHeroRootPartsByTeam(constants, teamName, hiddenVisionTargets, requireVisible)
	local roots = {}
	local enemyHeroFolder = Workspace:FindFirstChild(constants.EnemyHero.FolderName)
	if not enemyHeroFolder then
		return roots
	end

	for _, heroPart in ipairs(enemyHeroFolder:GetChildren()) do
		if heroPart:IsA("BasePart")
			and heroPart:GetAttribute("IsEnemyHero") == true
			and heroPart:GetAttribute("TeamSide") == teamName
			and (heroPart:GetAttribute("Health") or 0) > 0
		then
			if not requireVisible or not hiddenVisionTargets[heroPart] then
				table.insert(roots, { key = heroPart, rootPart = heroPart, kind = "AIHero" })
			end
		end
	end

	return roots
end

local function getAliveEnemyTargets(constants, getLocalTeamName, hiddenVisionTargets)
	local targets = {}
	local localTeamName = getLocalTeamName()

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer then
			local playerTeam = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
			if playerTeam == constants.Teams.Red or playerTeam == constants.Teams.Blue then
				if localTeamName and playerTeam ~= localTeamName then
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					local rootPart = character and character:FindFirstChild("HumanoidRootPart")
					if rootPart
						and humanoid
						and humanoid.Health > 0
						and not hiddenVisionTargets[rootPart]
					then
						table.insert(targets, { key = player, rootPart = rootPart, kind = "EnemyPlayer" })
					end
				end
			end
		end
	end

	local enemyTeamName = localTeamName == constants.Teams.Red and constants.Teams.Blue or constants.Teams.Red
	for _, info in ipairs(getAliveAiHeroRootPartsByTeam(constants, enemyTeamName, hiddenVisionTargets, true)) do
		info.kind = "EnemyAI"
		table.insert(targets, info)
	end

	return targets
end

local function getStructureTargets(constants)
	local targets = {}
	local towersFolder = Workspace:FindFirstChild(constants.Towers.TowerFolderName)
	if not towersFolder then
		return targets
	end

	for _, child in ipairs(towersFolder:GetChildren()) do
		if child:IsA("BasePart") then
			local isTower = child:GetAttribute("IsTower") == true
			local isBase = child:GetAttribute("IsBase") == true
			if isTower or isBase then
				local health = child:GetAttribute("Health")
				if health == nil or health > 0 then
					table.insert(targets, {
						key = child,
						rootPart = child,
						teamName = getTeamNameFromTarget(child),
						kind = isBase and "Base" or "Tower",
					})
				end
			end
		end
	end

	return targets
end

local function gatherMapPoints(constants)
	local points = {}

	local towersFolder = Workspace:FindFirstChild(constants.Towers.TowerFolderName)
	if towersFolder then
		for _, child in ipairs(towersFolder:GetChildren()) do
			if child:IsA("BasePart") then
				table.insert(points, child.Position)
			end
		end
	end

	local spawnFolder = Workspace:FindFirstChild(constants.Minions.SpawnFolderName)
	if spawnFolder then
		for _, child in ipairs(spawnFolder:GetChildren()) do
			if child:IsA("BasePart") then
				table.insert(points, child.Position)
			end
		end
	end

	return points
end

local function computeMapBounds(constants)
	local minimapConfig = getMinimapConfig(constants)
	local explicitWorldSquare = minimapConfig.WorldSquare
	if explicitWorldSquare and explicitWorldSquare.Enabled == true then
		local cornerA = explicitWorldSquare.CornerA
		local cornerB = explicitWorldSquare.CornerB
		if typeof(cornerA) == "Vector2" and typeof(cornerB) == "Vector2" then
			local diagonal = cornerA - cornerB
			local diagonalLength = diagonal.Magnitude
			if diagonalLength > 0.001 then
				local u = diagonal / diagonalLength
				local v = Vector2.new(-u.Y, u.X)
				local orientationTop = explicitWorldSquare.OrientationTop
				local orientationBottom = explicitWorldSquare.OrientationBottom
				if typeof(orientationTop) == "Vector2" and typeof(orientationBottom) == "Vector2" then
					local topProjection = (orientationTop - cornerB):Dot(v)
					local bottomProjection = (orientationBottom - cornerB):Dot(v)
					if topProjection < bottomProjection then
						v = -v
					end
				elseif typeof(orientationTop) == "Vector2" then
					local topProjection = (orientationTop - cornerB):Dot(v)
					if topProjection < 0 then
						v = -v
					end
				end

				return {
					mode = "diagonal_square",
					origin = cornerB,
					u = u,
					v = v,
					diagonalLength = diagonalLength,
				}
			end

			return {
				mode = "axis_aligned_square",
				minX = math.min(cornerA.X, cornerB.X),
				maxX = math.max(cornerA.X, cornerB.X),
				minZ = math.min(cornerA.Y, cornerB.Y),
				maxZ = math.max(cornerA.Y, cornerB.Y),
			}
		end
	end

	local points = gatherMapPoints(constants)
	if #points == 0 then
		return {
			minX = -128,
			maxX = 128,
			minZ = -128,
			maxZ = 128,
			flipX = false,
			flipY = true,
		}
	end

	local spawnFolder = Workspace:FindFirstChild(constants.Minions.SpawnFolderName)
	local towerFolder = Workspace:FindFirstChild(constants.Towers.TowerFolderName)
	local redAnchor = nil
	local blueAnchor = nil

	if minimapConfig.AnchorFromBases == true and towerFolder then
		redAnchor = towerFolder:FindFirstChild(minimapConfig.RedAnchorName or constants.Bases.RedBaseName)
		blueAnchor = towerFolder:FindFirstChild(minimapConfig.BlueAnchorName or constants.Bases.BlueBaseName)
	end

	if not (redAnchor and redAnchor:IsA("BasePart")) or not (blueAnchor and blueAnchor:IsA("BasePart")) then
		redAnchor = spawnFolder and spawnFolder:FindFirstChild(constants.Minions.RedSpawnPartName)
		blueAnchor = spawnFolder and spawnFolder:FindFirstChild(constants.Minions.BlueSpawnPartName)
	end

	if redAnchor and redAnchor:IsA("BasePart") and blueAnchor and blueAnchor:IsA("BasePart") then
		local centerX = (redAnchor.Position.X + blueAnchor.Position.X) * 0.5
		local centerZ = (redAnchor.Position.Z + blueAnchor.Position.Z) * 0.5
		local halfExtent = math.max(
			math.abs(blueAnchor.Position.X - redAnchor.Position.X) * 0.5,
			math.abs(blueAnchor.Position.Z - redAnchor.Position.Z) * 0.5
		)

		for _, position in ipairs(points) do
			halfExtent = math.max(
				halfExtent,
				math.abs(position.X - centerX),
				math.abs(position.Z - centerZ)
			)
		end

		halfExtent += 26
		return {
			minX = centerX - halfExtent,
			maxX = centerX + halfExtent,
			minZ = centerZ - halfExtent,
			maxZ = centerZ + halfExtent,
			flipX = redAnchor.Position.X > blueAnchor.Position.X,
			flipY = redAnchor.Position.Z < blueAnchor.Position.Z,
		}
	end

	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	for _, position in ipairs(points) do
		minX = math.min(minX, position.X)
		maxX = math.max(maxX, position.X)
		minZ = math.min(minZ, position.Z)
		maxZ = math.max(maxZ, position.Z)
	end

	local centerX = (minX + maxX) * 0.5
	local centerZ = (minZ + maxZ) * 0.5
	local halfExtent = math.max(maxX - minX, maxZ - minZ) * 0.5 + 24

	return {
		minX = centerX - halfExtent,
		maxX = centerX + halfExtent,
		minZ = centerZ - halfExtent,
		maxZ = centerZ + halfExtent,
		flipX = false,
		flipY = true,
	}
end

local function worldToMinimap(bounds, worldPosition, canvasAbsoluteSize)
	if bounds.mode == "diagonal_square" then
		local relative = Vector2.new(worldPosition.X, worldPosition.Z) - bounds.origin
		local du = relative:Dot(bounds.u)
		local dv = relative:Dot(bounds.v)
		local diagonalLength = math.max(bounds.diagonalLength, 0.001)
		local nx = math.clamp((du - dv) / diagonalLength, 0, 1)
		local ny = math.clamp((du + dv) / diagonalLength, 0, 1)
		return Vector2.new(nx * canvasAbsoluteSize.X, ny * canvasAbsoluteSize.Y)
	end

	local width = math.max(bounds.maxX - bounds.minX, 1)
	local height = math.max(bounds.maxZ - bounds.minZ, 1)
	local nx = math.clamp((worldPosition.X - bounds.minX) / width, 0, 1)
	local nz = math.clamp((worldPosition.Z - bounds.minZ) / height, 0, 1)
	if bounds.flipX then
		nx = 1 - nx
	end
	if bounds.flipY then
		nz = 1 - nz
	end
	return Vector2.new(nx * canvasAbsoluteSize.X, nz * canvasAbsoluteSize.Y)
end

local function orientForLocalTeam(position, canvasAbsoluteSize, localTeamName, constants)
	if localTeamName == constants.Teams.Blue then
		return Vector2.new(canvasAbsoluteSize.X - position.X, canvasAbsoluteSize.Y - position.Y)
	end
	return position
end

local function rotateDisplayCounterClockwise(position, canvasAbsoluteSize)
	return Vector2.new(position.Y, canvasAbsoluteSize.Y - position.X)
end

local function buildMinimapUi(hudGui, constants)
	local minimapConfig = getMinimapConfig(constants)
	local frameSize = Vector2.new(184, 202)
	local canvasSize = Vector2.new(164, 164)
	frameSize = minimapConfig.FrameSize or frameSize
	canvasSize = minimapConfig.CanvasSize or canvasSize

	local frame = Instance.new("Frame")
	frame.Name = "MinimapFrame"
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Position = UDim2.new(1, -16, 0, 16)
	frame.Size = UDim2.fromOffset(frameSize.X, frameSize.Y)
	frame.BackgroundColor3 = Color3.fromRGB(14, 20, 18)
	frame.BackgroundTransparency = 0.35
	frame.BorderSizePixel = 0
	frame.Parent = hudGui

	local frameCorner = Instance.new("UICorner")
	frameCorner.CornerRadius = UDim.new(0, 10)
	frameCorner.Parent = frame

	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = Color3.fromRGB(90, 120, 105)
	frameStroke.Transparency = 0.35
	frameStroke.Thickness = 1
	frameStroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(10, 6)
	title.Size = UDim2.fromOffset(80, 16)
	title.Text = "Minimap"
	title.TextColor3 = Color3.fromRGB(220, 235, 225)
	title.TextSize = 13
	title.Font = Enum.Font.GothamBold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = frame

	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.Position = UDim2.fromOffset(10, 26)
	canvas.Size = UDim2.fromOffset(canvasSize.X, canvasSize.Y)
	canvas.BackgroundColor3 = Color3.fromRGB(28, 36, 33)
	canvas.BackgroundTransparency = 0.28
	canvas.BorderSizePixel = 0
	canvas.Parent = frame

	local canvasCorner = Instance.new("UICorner")
	canvasCorner.CornerRadius = UDim.new(0, 8)
	canvasCorner.Parent = canvas

	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(110, 135, 122)
	border.Transparency = 0.35
	border.Thickness = 1
	border.Parent = canvas

	local diagonalA = Instance.new("Frame")
	diagonalA.Name = "DiagonalA"
	diagonalA.AnchorPoint = Vector2.new(0.5, 0.5)
	diagonalA.Position = UDim2.fromScale(0.5, 0.5)
	diagonalA.Size = UDim2.new(1.18, 0, 0, 1)
	diagonalA.BackgroundColor3 = Color3.fromRGB(60, 78, 70)
	diagonalA.BackgroundTransparency = 0.35
	diagonalA.BorderSizePixel = 0
	diagonalA.Rotation = 45
	diagonalA.Parent = canvas

	local diagonalB = Instance.new("Frame")
	diagonalB.Name = "DiagonalB"
	diagonalB.AnchorPoint = Vector2.new(0.5, 0.5)
	diagonalB.Position = UDim2.fromScale(0.5, 0.5)
	diagonalB.Size = UDim2.new(1.18, 0, 0, 1)
	diagonalB.BackgroundColor3 = Color3.fromRGB(60, 78, 70)
	diagonalB.BackgroundTransparency = 0.35
	diagonalB.BorderSizePixel = 0
	diagonalB.Rotation = -45
	diagonalB.Parent = canvas

	local markers = Instance.new("Frame")
	markers.Name = "Markers"
	markers.BackgroundTransparency = 1
	markers.Size = UDim2.fromScale(1, 1)
	markers.Parent = canvas

	return frame, canvas, markers
end

function MinimapBindings.Start(config)
	if activeConnection then
		activeConnection:Disconnect()
		activeConnection = nil
	end

	destroyMarkerPool()

	local hudGui = config.hudGui
	local constants = config.constants
	local getLocalTeamName = config.getLocalTeamName
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local hiddenVisionTargets = config.hiddenVisionTargets
	if not hudGui or not constants or not getLocalTeamName or not hiddenVisionTargets or not getCurrentBattleRoomState then
		return
	end

	if minimapFrame and minimapFrame.Parent then
		minimapFrame:Destroy()
	end

	local frame, canvas, markersFolder = buildMinimapUi(hudGui, constants)
	minimapFrame = frame
	minimapCanvas = canvas

	local bounds = computeMapBounds(constants)

	activeConnection = RunService.RenderStepped:Connect(function()
		if not hudGui.Parent or not minimapFrame or not minimapFrame.Parent then
			return
		end

		local currentBattleRoomState = getCurrentBattleRoomState()
		local roomStatus = currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status or nil
		local isMatchActive = roomStatus == "playing"
		local hasLocalHero = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") ~= nil
		local shouldShow = isMatchActive and hasLocalHero
		minimapFrame.Visible = shouldShow
		if not shouldShow then
			for _, marker in pairs(markerPool) do
				if marker.Parent then
					marker.Visible = false
				end
			end
			return
		end

		local usedKeys = {}
		local canvasSize = minimapCanvas.AbsoluteSize
		if canvasSize.X <= 0 or canvasSize.Y <= 0 then
			return
		end

		local localTeamName = getLocalTeamName()
		for _, info in ipairs(getAlivePlayerRootPartsByTeam(localTeamName)) do
			local key = info.player
			local marker = ensureMarker(key, markersFolder)
			local pos = worldToMinimap(bounds, info.rootPart.Position, canvasSize)
			pos = orientForLocalTeam(pos, canvasSize, localTeamName, constants)
			pos = rotateDisplayCounterClockwise(pos, canvasSize)
			local isLocal = info.player == localPlayer
			styleMarker(marker, {
				size = isLocal and 10 or 8,
				color = isLocal and Color3.fromRGB(255, 220, 120) or Color3.fromRGB(90, 220, 110),
				strokeColor = isLocal and Color3.fromRGB(255, 250, 225) or Color3.fromRGB(220, 255, 230),
				zIndex = 4,
			})
			marker.Position = UDim2.fromOffset(pos.X, pos.Y)
			marker.Visible = true
			usedKeys[key] = true
		end

		for _, info in ipairs(getAliveAiHeroRootPartsByTeam(constants, localTeamName, hiddenVisionTargets, false)) do
			local marker = ensureMarker(info.key, markersFolder)
			local pos = worldToMinimap(bounds, info.rootPart.Position, canvasSize)
			pos = orientForLocalTeam(pos, canvasSize, localTeamName, constants)
			pos = rotateDisplayCounterClockwise(pos, canvasSize)
			styleMarker(marker, {
				size = 8,
				color = Color3.fromRGB(90, 220, 110),
				strokeColor = Color3.fromRGB(220, 255, 230),
				zIndex = 4,
			})
			marker.Position = UDim2.fromOffset(pos.X, pos.Y)
			marker.Visible = true
			usedKeys[info.key] = true
		end

		for _, info in ipairs(getAliveEnemyTargets(constants, getLocalTeamName, hiddenVisionTargets)) do
			local marker = ensureMarker(info.key, markersFolder)
			local pos = worldToMinimap(bounds, info.rootPart.Position, canvasSize)
			pos = orientForLocalTeam(pos, canvasSize, localTeamName, constants)
			pos = rotateDisplayCounterClockwise(pos, canvasSize)
			styleMarker(marker, {
				size = 8,
				color = Color3.fromRGB(255, 95, 95),
				strokeColor = Color3.fromRGB(255, 225, 225),
				zIndex = 4,
			})
			marker.Position = UDim2.fromOffset(pos.X, pos.Y)
			marker.Visible = true
			usedKeys[info.key] = true
		end

		for _, info in ipairs(getStructureTargets(constants)) do
			local marker = ensureMarker(info.key, markersFolder)
			local pos = worldToMinimap(bounds, info.rootPart.Position, canvasSize)
			pos = orientForLocalTeam(pos, canvasSize, localTeamName, constants)
			pos = rotateDisplayCounterClockwise(pos, canvasSize)
			styleMarker(marker, {
				size = info.kind == "Base" and 9 or 10,
				color = info.kind == "Base" and Color3.fromRGB(165, 150, 120) or Color3.fromRGB(122, 86, 56),
				strokeColor = info.kind == "Base" and Color3.fromRGB(235, 220, 190) or Color3.fromRGB(205, 170, 130),
				shape = info.kind == "Base" and "circle" or "triangle",
				zIndex = 3,
			})
			marker.Position = UDim2.fromOffset(pos.X, pos.Y)
			marker.Visible = true
			usedKeys[info.key] = true
		end

		for key, marker in pairs(markerPool) do
			if not usedKeys[key] and marker.Parent then
				marker.Visible = false
			end
		end
	end)
end

return MinimapBindings
