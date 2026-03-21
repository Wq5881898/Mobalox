local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local MinionService = {}

local started = false
local activeMinions = {}
local respawningTargets = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local towerServiceModule = gameFolder and (
	gameFolder:FindFirstChild("TowerService")
	or gameFolder:FindFirstChild("TowerService.legacy")
)
local TowerService = towerServiceModule and require(towerServiceModule) or nil
local heroServiceModule = gameFolder and (
	gameFolder:FindFirstChild("HeroService")
	or gameFolder:FindFirstChild("HeroService.legacy")
)
local HeroService = heroServiceModule and require(heroServiceModule) or nil
local enemyHeroServiceModule = gameFolder and (
	gameFolder:FindFirstChild("EnemyHeroService")
	or gameFolder:FindFirstChild("EnemyHeroService.legacy")
)
local EnemyHeroService = enemyHeroServiceModule and require(enemyHeroServiceModule) or nil
local baseServiceModule = gameFolder and (
	gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")
)
local BaseService = baseServiceModule and require(baseServiceModule) or nil

local function ensureMinionHealthBar(Constants, minion)
	local existingGui = minion:FindFirstChild("MinionHealthBillboard")
	if existingGui then
		return existingGui
	end

	local config = Constants.Minions
	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Name = "MinionHealthBillboard"
	billboardGui.Size = UDim2.fromOffset(config.HealthBarSize.X, config.HealthBarSize.Y)
	billboardGui.StudsOffset = config.HealthBarOffset
	billboardGui.AlwaysOnTop = true
	billboardGui.Parent = minion

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
	background.BorderSizePixel = 0
	background.Parent = billboardGui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(110, 255, 120)
	fill.BorderSizePixel = 0
	fill.Parent = background

	return billboardGui
end

local function updateMinionHealthBar(Constants, minion)
	local gui = ensureMinionHealthBar(Constants, minion)
	local background = gui:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	if not fill then
		return
	end

	local maxHealth = minion:GetAttribute("MaxHealth") or Constants.Minions.MaxHealth
	local currentHealth = minion:GetAttribute("Health") or 0
	local ratio = math.clamp(currentHealth / math.max(maxHealth, 1), 0, 1)
	fill.Size = UDim2.fromScale(ratio, 1)
	gui.Enabled = currentHealth > 0
end

local function getDummyTargetConfig(Constants)
	return Constants.DummyTarget or {
		MaxHealth = 200,
		RespawnDelay = 3,
		AliveColor = Color3.fromRGB(255, 255, 255),
		HitColor = Color3.fromRGB(255, 0, 0),
		DeadColor = Color3.fromRGB(60, 60, 60),
	}
end

local function initializeDummyTarget(Constants, dummyTarget)
	local dummyTargetConfig = getDummyTargetConfig(Constants)

	if dummyTarget:GetAttribute("MaxHealth") == nil then
		dummyTarget:SetAttribute("MaxHealth", dummyTargetConfig.MaxHealth)
	end

	if dummyTarget:GetAttribute("Health") == nil then
		dummyTarget:SetAttribute("Health", dummyTargetConfig.MaxHealth)
	end

	if (dummyTarget:GetAttribute("Health") or 0) > 0 then
		dummyTarget.Color = dummyTargetConfig.AliveColor
		dummyTarget.Transparency = 0
	end
end

local function respawnDummyTarget(Constants, dummyTarget)
	local dummyTargetConfig = getDummyTargetConfig(Constants)

	if respawningTargets[dummyTarget] then
		return
	end

	respawningTargets[dummyTarget] = true
	task.delay(dummyTargetConfig.RespawnDelay, function()
		respawningTargets[dummyTarget] = nil

		if not dummyTarget.Parent then
			return
		end

		dummyTarget:SetAttribute("Health", dummyTarget:GetAttribute("MaxHealth") or dummyTargetConfig.MaxHealth)
		dummyTarget.Color = dummyTargetConfig.AliveColor
		dummyTarget.Transparency = 0
		print("DummyTarget respawned with full health after minion kill")
	end)
end

local function applyDamageToDummyTarget(Constants, dummyTarget, damage)
	local dummyTargetConfig = getDummyTargetConfig(Constants)
	initializeDummyTarget(Constants, dummyTarget)

	local currentHealth = dummyTarget:GetAttribute("Health") or dummyTargetConfig.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	dummyTarget:SetAttribute("Health", newHealth)

	if newHealth > 0 then
		dummyTarget.Color = dummyTargetConfig.HitColor
		print(("DummyTarget took %d damage from minion. Health: %d/%d")
			:format(damage, newHealth, dummyTarget:GetAttribute("MaxHealth") or dummyTargetConfig.MaxHealth))
		task.delay(0.2, function()
			if dummyTarget.Parent and (dummyTarget:GetAttribute("Health") or 0) > 0 then
				dummyTarget.Color = dummyTargetConfig.AliveColor
			end
		end)
		return true
	end

	dummyTarget.Color = dummyTargetConfig.DeadColor
	dummyTarget.Transparency = 0.4
	print("DummyTarget died from minion damage")
	respawnDummyTarget(Constants, dummyTarget)
	return true
end

local function cleanupMinion(minion)
	activeMinions[minion] = nil
	if minion.Parent then
		minion:Destroy()
	end
end

local function getTowerFolder(Constants)
	return Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
end

local function getNextAliveTower(Constants, towerFolder, preferredNames)
	if not towerFolder then
		return nil
	end

	local targetNames = preferredNames
		or Constants.Minions.TargetTowerNames
		or Constants.Towers.RedTowerNames
		or { Constants.Minions.TargetName, Constants.Towers.RedTowerName, "RedTower" }

	for _, towerName in targetNames do
		local tower = towerName and towerFolder:FindFirstChild(towerName)
		if tower and tower:IsA("BasePart") then
			local towerHealth = tower:GetAttribute("Health") or Constants.Towers.MaxHealth
			if towerHealth > 0 then
				return tower
			end
		end
	end

	return nil
end

local function getClosestEnemyMinion(Constants, minion, enemyMinionName)
	local bestTarget = nil
	local bestDistance = math.huge

	for otherMinion in activeMinions do
		if otherMinion ~= minion and otherMinion.Parent and otherMinion.Name == enemyMinionName then
			local otherHealth = otherMinion:GetAttribute("Health") or 0
			if otherHealth > 0 then
				local offset = otherMinion.Position - minion.Position
				local planarOffset = Vector3.new(offset.X, 0, offset.Z)
				local distance = planarOffset.Magnitude
				if distance <= Constants.Minions.AggroRange and distance < bestDistance then
					bestDistance = distance
					bestTarget = otherMinion
				end
			end
		end
	end

	return bestTarget
end

local function getMinionClassProfile(Constants, minion)
	local className = minion:GetAttribute("MinionClass") or "Melee"
	return className, (Constants.Minions.Classes and Constants.Minions.Classes[className]) or {}
end

local function getMinionAttackRange(Constants, minion)
	local _, profile = getMinionClassProfile(Constants, minion)
	return profile.AttackRange or Constants.Minions.AttackRange
end

local function getMinionAttackDamage(Constants, minion)
	local _, profile = getMinionClassProfile(Constants, minion)
	return profile.AttackDamage or Constants.Minions.AttackDamage
end

local function getMinionAttackInterval(Constants, minion)
	local _, profile = getMinionClassProfile(Constants, minion)
	return profile.AttackInterval or Constants.Minions.AttackInterval
end

local function getMinionMaxHealth(Constants, minionOrClassName)
	local className = typeof(minionOrClassName) == "string"
		and minionOrClassName
		or (minionOrClassName and minionOrClassName:GetAttribute("MinionClass"))
	local profile = (Constants.Minions.Classes and Constants.Minions.Classes[className or "Melee"]) or {}
	return profile.MaxHealth or Constants.Minions.MaxHealth
end

local function playRangedAttackFx(Constants, minion, target, teamName)
	local _, profile = getMinionClassProfile(Constants, minion)
	local beamColor = teamName == "Red" and profile.RedBeamColor or profile.BlueBeamColor
	local startPosition = minion.Position + Vector3.new(0, 1.3, 0)
	local targetPosition = target.Position + Vector3.new(0, 1.3, 0)
	local direction = targetPosition - startPosition
	local distance = direction.Magnitude
	if distance <= 0.05 then
		return
	end

	local beam = Instance.new("Part")
	beam.Name = "MinionRangedAttackFx"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanTouch = false
	beam.CanQuery = false
	beam.Material = Enum.Material.Neon
	beam.Color = beamColor or Color3.fromRGB(255, 255, 255)
	beam.Size = Vector3.new(profile.BeamThickness or 0.35, profile.BeamThickness or 0.35, distance)
	beam.CFrame = CFrame.lookAt(startPosition, targetPosition) * CFrame.new(0, 0, -distance * 0.5)
	beam.Parent = Workspace

	task.delay(profile.BeamDuration or 0.08, function()
		if beam.Parent then
			beam:Destroy()
		end
	end)
end

local function getClosestEnemyHeroTarget(Constants, minion, minionInfo)
	if minionInfo.TeamName == "Blue" then
		if not HeroService then
			return nil
		end

		local bestTarget = nil
		local bestDistance = math.huge
		for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants.Minions.AggroRange, minion.Position) do
			if heroInfo.rootPart and heroInfo.distance < bestDistance then
				bestDistance = heroInfo.distance
				bestTarget = heroInfo.rootPart
			end
		end
		return bestTarget
	end

	if minionInfo.TeamName == "Red" and EnemyHeroService then
		return EnemyHeroService.GetClosestEnemyHero(Constants, minion.Position, Constants.Minions.AggroRange)
	end

	return nil
end

local function getNextObjective(Constants, towerFolder, minionInfo)
	local nextTower = getNextAliveTower(Constants, towerFolder, minionInfo.TargetTowerNames)
	if nextTower then
		return nextTower
	end

	if BaseService then
		return BaseService.GetEnemyBase(Constants, minionInfo.TeamName)
	end

	return nil
end

local function getSeparationVector(Constants, minion)
	local config = Constants.Minions
	local separationRadius = config.SeparationRadius or 0
	local separationVector = Vector3.zero

	if separationRadius <= 0 then
		return separationVector
	end

	for otherMinion in activeMinions do
		if otherMinion ~= minion and otherMinion.Parent then
			local otherHealth = otherMinion:GetAttribute("Health") or 0
			if otherHealth > 0 then
				local offset = minion.Position - otherMinion.Position
				local planarOffset = Vector3.new(offset.X, 0, offset.Z)
				local distance = planarOffset.Magnitude
				if distance > 0 and distance < separationRadius then
					local pushScale = (separationRadius - distance) / separationRadius
					separationVector += planarOffset.Unit * pushScale
				end
			end
		end
	end

	return separationVector
end

local function buildObstacleRaycastParams(minion, targetTower)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude

	local filterList = { minion }
	if targetTower then
		table.insert(filterList, targetTower)
	end

	for otherMinion in activeMinions do
		if otherMinion.Parent then
			table.insert(filterList, otherMinion)
		end
	end

	raycastParams.FilterDescendantsInstances = filterList
	return raycastParams
end

local function getAvoidanceDirection(Constants, minion, desiredDirection, targetTower)
	local config = Constants.Minions
	if desiredDirection.Magnitude <= 0 then
		return desiredDirection
	end

	local planarDirection = Vector3.new(desiredDirection.X, 0, desiredDirection.Z)
	if planarDirection.Magnitude <= 0 then
		return desiredDirection
	end

	planarDirection = planarDirection.Unit
	local checkDistance = config.ObstacleCheckDistance or 5
	local origin = minion.Position + Vector3.new(0, config.Size.Y * 0.25, 0)
	local raycastParams = buildObstacleRaycastParams(minion, targetTower)
	local forwardHit = Workspace:Raycast(origin, planarDirection * checkDistance, raycastParams)
	if not forwardHit then
		return planarDirection
	end

	local rightVector = Vector3.new(-planarDirection.Z, 0, planarDirection.X)
	local avoidanceStrength = config.AvoidanceStrength or 1
	local rightDirection = (planarDirection + rightVector * avoidanceStrength).Unit
	local leftDirection = (planarDirection - rightVector * avoidanceStrength).Unit

	local rightHit = Workspace:Raycast(origin, rightDirection * checkDistance, raycastParams)
	if not rightHit then
		return rightDirection
	end

	local leftHit = Workspace:Raycast(origin, leftDirection * checkDistance, raycastParams)
	if not leftHit then
		return leftDirection
	end

	if rightHit.Distance > leftHit.Distance then
		return rightDirection
	end

	return leftDirection
end

local function getMinionVisualConfig(Constants, minion)
	local config = Constants.Minions
	local className, classProfile = getMinionClassProfile(Constants, minion)
	if minion.Name == config.RedName then
		return {
			Name = config.RedName,
			AliveColor = className == "Ranged" and (classProfile.RedColor or config.RedAliveColor) or config.RedAliveColor,
			HitColor = config.RedHitColor,
			DeadColor = config.RedDeadColor,
			MaxHealth = getMinionMaxHealth(Constants, className),
		}
	end

	return {
		Name = config.Name,
		AliveColor = className == "Ranged" and (classProfile.BlueColor or config.AliveColor) or config.AliveColor,
		HitColor = config.HitColor,
		DeadColor = config.DeadColor,
		MaxHealth = getMinionMaxHealth(Constants, className),
	}
end

local function applyDamageToMinion(Constants, minion, damage, _sourcePlayer)
	local config = Constants.Minions
	local visualConfig = getMinionVisualConfig(Constants, minion)
	local currentHealth = minion:GetAttribute("Health") or visualConfig.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	minion:SetAttribute("Health", newHealth)
	updateMinionHealthBar(Constants, minion)

	if newHealth > 0 then
		minion.Color = visualConfig.HitColor
		print(("%s took %d damage. Health: %d/%d")
			:format(minion.Name, damage, newHealth, minion:GetAttribute("MaxHealth") or visualConfig.MaxHealth))
		task.delay(0.3, function()
			if minion.Parent and (minion:GetAttribute("Health") or 0) > 0 then
				minion.Color = visualConfig.AliveColor
			end
		end)
		return true
	end

	minion.Color = visualConfig.DeadColor
	minion.Transparency = 0.3
	print(minion.Name .. " died")
	if HeroService and minion.Name == Constants.Minions.Name then
		HeroService.AwardExperienceToNearbyHeroes(Constants, minion.Position, Constants.Heroes.MinionKillExperience)
	end
	if EnemyHeroService and minion.Name == Constants.Minions.RedName then
		EnemyHeroService.AwardExperienceNearPosition(Constants, minion.Position, Constants.EnemyHero.MinionKillExperience)
	end
	task.delay(0.1, function()
		cleanupMinion(minion)
	end)
	return true
end

local function getFormationSlot(_config, spawnIndex, _minionClass)
	local fixedSlots = {
		[1] = { column = 0, row = 0 }, -- left
		[2] = { column = 1, row = 0 }, -- right
	}

	local pairIndex = ((spawnIndex - 1) % 2) + 1
	local slot = fixedSlots[pairIndex] or fixedSlots[1]
	return slot.column, slot.row
end

local function spawnMinion(Constants, spawnPart, minionFolder, spawnIndex, minionInfo)
	local config = Constants.Minions
	local composition = config.WaveComposition or {}
	local minionClass = composition[spawnIndex] or "Melee"
	local classProfile = (config.Classes and config.Classes[minionClass]) or {}
	local columnSpacing = config.SpawnColumnSpacing or config.SpawnSpacing or 4
	local rowSpacing = config.SpawnRowSpacing or config.SpawnSpacing or 4
	local columnIndex, rowIndex = getFormationSlot(config, spawnIndex, minionClass)
	local lateralOffset = (columnIndex - 0.5) * columnSpacing
	local backwardOffset = rowIndex * rowSpacing

	local minion = Instance.new("Part")
	minion.Name = minionInfo.Name
	minion.Size = config.Size
	minion.Color = minionClass == "Ranged"
		and ((minionInfo.TeamName == "Red" and classProfile.RedColor) or (minionInfo.TeamName == "Blue" and classProfile.BlueColor) or minionInfo.AliveColor)
		or minionInfo.AliveColor
	minion.Anchored = true
	minion.CanCollide = classProfile.CanCollide ~= false
	local spawnOffset = (spawnPart.CFrame.LookVector * lateralOffset)
		- (spawnPart.CFrame.RightVector * backwardOffset)
		+ Vector3.new(0, (config.Size.Y * 0.5) + 0.5, 0)
	minion.Position = spawnPart.Position + spawnOffset
	minion.Parent = minionFolder

	local maxHealth = getMinionMaxHealth(Constants, minionClass)
	minion:SetAttribute("MaxHealth", maxHealth)
	minion:SetAttribute("Health", maxHealth)
	minion:SetAttribute("TeamName", minionInfo.TeamName)
	minion:SetAttribute("MinionClass", minionClass)
	updateMinionHealthBar(Constants, minion)

	activeMinions[minion] = true
	print(minion.Name .. " spawned")

	task.spawn(function()
		local lastAttackTime = 0
		local towerFolder = getTowerFolder(Constants)
		local targetTower = getNextObjective(Constants, towerFolder, minionInfo)

		while minion.Parent do
			if BaseService and BaseService.IsMatchEnded() then
				break
			end

			if (minion:GetAttribute("Health") or 0) <= 0 then
				break
			end

			if not towerFolder or not towerFolder.Parent then
				towerFolder = getTowerFolder(Constants)
			end

			local enemyMinion = getClosestEnemyMinion(Constants, minion, minionInfo.EnemyMinionName)
			local enemyHeroTarget = getClosestEnemyHeroTarget(Constants, minion, minionInfo)
			if enemyMinion then
				targetTower = enemyMinion
			elseif enemyHeroTarget then
				targetTower = enemyHeroTarget
			elseif targetTower and targetTower.Name == minionInfo.EnemyMinionName then
				targetTower = getNextObjective(Constants, towerFolder, minionInfo)
			elseif not targetTower or not targetTower.Parent then
				targetTower = getNextObjective(Constants, towerFolder, minionInfo)
			end

			local targetHealth = targetTower and (targetTower:GetAttribute("Health") or Constants.Towers.MaxHealth) or 0
			if targetHealth <= 0 then
				targetTower = getNextObjective(Constants, towerFolder, minionInfo)
			end

			if not targetTower or not targetTower.Parent then
				task.wait(0.2)
				continue
			end

			local offset = targetTower.Position - minion.Position
			local planarOffset = Vector3.new(offset.X, 0, offset.Z)
			local distance = planarOffset.Magnitude

			local attackRange = getMinionAttackRange(Constants, minion)
			local attackDamage = getMinionAttackDamage(Constants, minion)
			local attackInterval = getMinionAttackInterval(Constants, minion)
			local minionClassName = minion:GetAttribute("MinionClass") or "Melee"

			if distance > attackRange then
				local forwardDirection = distance > 0 and planarOffset.Unit or Vector3.zero
				local separationVector = getSeparationVector(Constants, minion) * (config.SeparationStrength or 1)
				local moveDirection = forwardDirection + separationVector
				if moveDirection.Magnitude > 0 then
					moveDirection = moveDirection.Unit
				else
					moveDirection = forwardDirection
				end
				moveDirection = getAvoidanceDirection(Constants, minion, moveDirection, targetTower)
				local step = math.min(config.MoveSpeed * 0.1, math.max(distance - attackRange, 0))
				minion.Position += Vector3.new(moveDirection.X, 0, moveDirection.Z) * step
			else
				local now = os.clock()
				if now - lastAttackTime >= attackInterval then
					lastAttackTime = now
					local visualConfig = getMinionVisualConfig(Constants, minion)
					minion.Color = visualConfig.HitColor
					print(("%s attacked %s"):format(minion.Name, targetTower.Name))
					if minionClassName == "Ranged" then
						playRangedAttackFx(Constants, minion, targetTower, minionInfo.TeamName)
					end
					if targetTower.Name == minionInfo.EnemyMinionName then
						applyDamageToMinion(Constants, targetTower, attackDamage)
					elseif targetTower:GetAttribute("IsEnemyHero") == true and EnemyHeroService then
						EnemyHeroService.ApplyDamage(Constants, targetTower, attackDamage)
					elseif targetTower.Name == "HumanoidRootPart" and HeroService then
						local targetHumanoid = targetTower.Parent and targetTower.Parent:FindFirstChildOfClass("Humanoid")
						if targetHumanoid then
							HeroService.ApplyDamage(Constants, targetHumanoid, attackDamage)
						end
					elseif targetTower:GetAttribute("IsBase") == true and BaseService then
						BaseService.ApplyDamage(Constants, targetTower, attackDamage)
					elseif TowerService then
						TowerService.ApplyDamage(Constants, targetTower, attackDamage)
					end
					task.delay(0.15, function()
						if minion.Parent then
							local aliveVisualConfig = getMinionVisualConfig(Constants, minion)
							minion.Color = aliveVisualConfig.AliveColor
						end
					end)
				end
			end

			task.wait(0.1)
		end

		cleanupMinion(minion)
	end)
end

function MinionService.Start(Constants)
	if started then
		return
	end

	started = true

	local config = Constants.Minions
	local spawnFolder = Workspace:WaitForChild(config.SpawnFolderName)
	local blueSpawnPart = spawnFolder:WaitForChild(config.BlueSpawnPartName)
	local redSpawnPart = spawnFolder:WaitForChild(config.RedSpawnPartName)
	local minionFolder = Workspace:WaitForChild(config.MinionFolderName)
	local blueMinionInfo = {
		Name = config.Name,
		AliveColor = config.AliveColor,
		HitColor = config.HitColor,
		EnemyMinionName = config.RedName,
		TeamName = "Blue",
		TargetTowerNames = config.TargetTowerNames,
	}
	local redMinionInfo = {
		Name = config.RedName,
		AliveColor = config.RedAliveColor,
		HitColor = config.RedHitColor,
		EnemyMinionName = config.Name,
		TeamName = "Red",
		TargetTowerNames = config.RedTargetTowerNames,
	}

	local function spawnFrontlineWave()
		spawnMinion(Constants, blueSpawnPart, minionFolder, 1, blueMinionInfo)
		spawnMinion(Constants, blueSpawnPart, minionFolder, 2, blueMinionInfo)
		spawnMinion(Constants, redSpawnPart, minionFolder, 1, redMinionInfo)
		spawnMinion(Constants, redSpawnPart, minionFolder, 2, redMinionInfo)
	end

	local function spawnBacklineWave()
		spawnMinion(Constants, blueSpawnPart, minionFolder, 3, blueMinionInfo)
		spawnMinion(Constants, blueSpawnPart, minionFolder, 4, blueMinionInfo)
		spawnMinion(Constants, redSpawnPart, minionFolder, 3, redMinionInfo)
		spawnMinion(Constants, redSpawnPart, minionFolder, 4, redMinionInfo)
	end

	task.spawn(function()
		while true do
			spawnFrontlineWave()
			task.delay(1, spawnBacklineWave)
			task.wait(config.SpawnInterval)
		end
	end)
end

function MinionService.ApplyDamage(Constants, minion, damage, sourcePlayer)
	return applyDamageToMinion(Constants, minion, damage, sourcePlayer)
end

return MinionService
