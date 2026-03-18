local Workspace = game:GetService("Workspace")

local TowerService = {}

local started = false
local healthGuiByTower = {}
local lastAttackTimeByTower = {}

local function getTowerFolder(towerFolderName)
	return Workspace:FindFirstChild(towerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
end

local function getTowerInstances(towerFolder, preferredNames)
	local towers = {}

	for _, towerName in preferredNames do
		local tower = towerName and towerFolder:FindFirstChild(towerName)
		if tower and tower:IsA("BasePart") then
			table.insert(towers, tower)
		end
	end

	if #towers > 0 then
		return towers
	end

	for _, child in towerFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(towers, child)
		end
	end

	return towers
end

local function getPlanarDistance(a, b)
	local a2 = Vector2.new(a.X, a.Z)
	local b2 = Vector2.new(b.X, b.Z)
	return (a2 - b2).Magnitude
end

local function playTowerBeam(towerConfig, tower, target)
	local startPosition = tower.Position
	local endPosition = target.Position
	local midpoint = (startPosition + endPosition) * 0.5
	local length = (endPosition - startPosition).Magnitude

	local beamPart = Instance.new("Part")
	beamPart.Name = "TowerAttackBeam"
	beamPart.Anchored = true
	beamPart.CanCollide = false
	beamPart.Material = Enum.Material.Neon
	beamPart.Color = towerConfig.BeamColor
	beamPart.Size = Vector3.new(towerConfig.BeamThickness, towerConfig.BeamThickness, length)
	beamPart.CFrame = CFrame.lookAt(midpoint, endPosition)
	beamPart.Parent = Workspace

	task.delay(towerConfig.BeamDuration, function()
		if beamPart.Parent then
			beamPart:Destroy()
		end
	end)
end

local function ensureTowerHealthBar(tower)
	local existingGui = healthGuiByTower[tower]
	if existingGui and existingGui.Parent then
		return existingGui
	end

	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Name = "TowerHealthBillboard"
	billboardGui.Size = UDim2.fromOffset(100, 14)
	billboardGui.StudsOffset = Vector3.new(0, 8, 0)
	billboardGui.AlwaysOnTop = true
	billboardGui.Parent = tower

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = billboardGui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
	fill.BorderSizePixel = 0
	fill.Parent = background

	healthGuiByTower[tower] = billboardGui
	return billboardGui
end

local function updateTowerHealthBar(tower)
	local maxHealth = tower:GetAttribute("MaxHealth") or 1
	local currentHealth = tower:GetAttribute("Health") or 0
	local ratio = math.clamp(currentHealth / maxHealth, 0, 1)
	local billboardGui = ensureTowerHealthBar(tower)
	local background = billboardGui:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
end

local function initializeTower(towerConfig, tower)
	if tower:GetAttribute("MaxHealth") == nil then
		tower:SetAttribute("MaxHealth", towerConfig.MaxHealth)
	end

	if tower:GetAttribute("Health") == nil then
		tower:SetAttribute("Health", towerConfig.MaxHealth)
	end

	if (tower:GetAttribute("Health") or 0) > 0 then
		tower.Color = towerConfig.AliveColor
		tower.Transparency = 0
	end

	updateTowerHealthBar(tower)
end

local function findClosestTarget(tower, minionFolder, targetName, range)
	local closestTarget = nil
	local closestDistance = range

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == targetName then
			local health = candidate:GetAttribute("Health") or 0
			if health > 0 then
				local distance = getPlanarDistance(candidate.Position, tower.Position)
				if distance <= closestDistance then
					closestDistance = distance
					closestTarget = candidate
				end
			end
		end
	end

	return closestTarget
end

function TowerService.Start(Constants, MinionService)
	if started then
		return
	end

	started = true

	local towerConfig = Constants.Towers
	local towerFolder = getTowerFolder(towerConfig.TowerFolderName)
	if not towerFolder then
		error("Missing tower folder in Workspace. Expected 'Towers' or 'Tower'.")
	end

	local towerNames = towerConfig.RedTowerNames
		or { towerConfig.RedTowerName, "RedTower", "RedTower2" }
	local towers = getTowerInstances(towerFolder, towerNames)
	if #towers == 0 then
		error("Missing RedTower BasePart under Workspace.Towers.")
	end

	for _, tower in towers do
		initializeTower(towerConfig, tower)
	end

	local minionFolder = Workspace:WaitForChild(Constants.Minions.MinionFolderName)

	task.spawn(function()
		while true do
			for _, tower in towers do
				if tower.Parent then
					local towerHealth = tower:GetAttribute("Health") or towerConfig.MaxHealth
					if towerHealth > 0 then
						local target = findClosestTarget(tower, minionFolder, towerConfig.TargetMinionName, towerConfig.AttackRange)
						if target then
							local now = os.clock()
							local lastAttackTime = lastAttackTimeByTower[tower] or 0
							if now - lastAttackTime >= towerConfig.AttackInterval then
								lastAttackTimeByTower[tower] = now
								print(("%s attacked %s"):format(tower.Name, target.Name))
								tower.Color = towerConfig.AttackFlashColor
								playTowerBeam(towerConfig, tower, target)
								MinionService.ApplyDamage(Constants, target, towerConfig.AttackDamage)
								task.delay(0.15, function()
									if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
										tower.Color = towerConfig.AliveColor
									end
								end)
							end
						end
					end
				end
			end

			task.wait(0.1)
		end
	end)
end

function TowerService.ApplyDamage(Constants, tower, damage)
	local towerConfig = Constants.Towers
	initializeTower(towerConfig, tower)

	local currentHealth = tower:GetAttribute("Health") or towerConfig.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	tower:SetAttribute("Health", newHealth)
	updateTowerHealthBar(tower)

	if newHealth > 0 then
		tower.Color = towerConfig.HitColor
		print(("%s took %d damage. Health: %d/%d")
			:format(tower.Name, damage, newHealth, tower:GetAttribute("MaxHealth") or towerConfig.MaxHealth))
		task.delay(0.2, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = towerConfig.AliveColor
			end
		end)
		return true
	end

	tower.Color = towerConfig.DeadColor
	tower.Transparency = 0.2
	print(tower.Name .. " destroyed")
	return true
end

return TowerService
