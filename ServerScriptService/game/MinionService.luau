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

local function getNextAliveTower(Constants, towerFolder)
	if not towerFolder then
		return nil
	end

	local preferredNames = Constants.Minions.TargetTowerNames
		or Constants.Towers.RedTowerNames
		or { Constants.Minions.TargetName, Constants.Towers.RedTowerName, "RedTower" }

	for _, towerName in preferredNames do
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

local function applyDamageToMinion(Constants, minion, damage)
	local config = Constants.Minions
	local currentHealth = minion:GetAttribute("Health") or config.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	minion:SetAttribute("Health", newHealth)

	if newHealth > 0 then
		minion.Color = config.HitColor
		print(("%s took %d damage. Health: %d/%d")
			:format(minion.Name, damage, newHealth, minion:GetAttribute("MaxHealth") or config.MaxHealth))
		task.delay(0.3, function()
			if minion.Parent and (minion:GetAttribute("Health") or 0) > 0 then
				minion.Color = config.AliveColor
			end
		end)
		return true
	end

	minion.Color = config.DeadColor
	minion.Transparency = 0.3
	print(minion.Name .. " died")
	task.delay(0.1, function()
		cleanupMinion(minion)
	end)
	return true
end

local function countActiveMinions()
	local count = 0
	for minion in activeMinions do
		if minion.Parent then
			count += 1
		end
	end
	return count
end

local function spawnMinion(Constants, spawnPart, minionFolder, spawnIndex)
	local config = Constants.Minions

	local minion = Instance.new("Part")
	minion.Name = config.Name
	minion.Size = config.Size
	minion.Color = config.AliveColor
	minion.Anchored = true
	minion.CanCollide = true
	local spawnOffset = Vector3.new((spawnIndex - 1) * config.SpawnSpacing, (config.Size.Y * 0.5) + 0.5, 0)
	minion.Position = spawnPart.Position + spawnOffset
	minion.Parent = minionFolder

	minion:SetAttribute("MaxHealth", config.MaxHealth)
	minion:SetAttribute("Health", config.MaxHealth)

	activeMinions[minion] = true
	print("Blue minion spawned")

	task.spawn(function()
		local lastAttackTime = 0
		local towerFolder = getTowerFolder(Constants)
		local targetTower = getNextAliveTower(Constants, towerFolder)

		while minion.Parent do
			if (minion:GetAttribute("Health") or 0) <= 0 then
				break
			end

			if not towerFolder or not towerFolder.Parent then
				towerFolder = getTowerFolder(Constants)
			end

			if not targetTower or not targetTower.Parent then
				targetTower = getNextAliveTower(Constants, towerFolder)
			end

			local targetHealth = targetTower and (targetTower:GetAttribute("Health") or Constants.Towers.MaxHealth) or 0
			if targetHealth <= 0 then
				targetTower = getNextAliveTower(Constants, towerFolder)
			end

			if not targetTower or not targetTower.Parent then
				task.wait(0.2)
				continue
			end

			local offset = targetTower.Position - minion.Position
			local planarOffset = Vector3.new(offset.X, 0, offset.Z)
			local distance = planarOffset.Magnitude

			if distance > config.AttackRange then
				local forwardDirection = distance > 0 and planarOffset.Unit or Vector3.zero
				local separationVector = getSeparationVector(Constants, minion) * (config.SeparationStrength or 1)
				local moveDirection = forwardDirection + separationVector
				if moveDirection.Magnitude > 0 then
					moveDirection = moveDirection.Unit
				else
					moveDirection = forwardDirection
				end
				local step = math.min(config.MoveSpeed * 0.1, math.max(distance - config.AttackRange, 0))
				minion.Position += Vector3.new(moveDirection.X, 0, moveDirection.Z) * step
			else
				local now = os.clock()
				if now - lastAttackTime >= config.AttackInterval then
					lastAttackTime = now
					minion.Color = config.HitColor
					print(("%s attacked %s"):format(minion.Name, targetTower.Name))
					if TowerService then
						TowerService.ApplyDamage(Constants, targetTower, config.AttackDamage)
					end
					task.delay(0.15, function()
						if minion.Parent then
							minion.Color = config.AliveColor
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
	local spawnPart = spawnFolder:WaitForChild(config.SpawnPartName)
	local minionFolder = Workspace:WaitForChild(config.MinionFolderName)

	task.spawn(function()
		while true do
			if countActiveMinions() < config.MaxActive then
				local spawnCount = math.min(config.SpawnCount or 1, config.MaxActive - countActiveMinions())
				for index = 1, spawnCount do
					spawnMinion(Constants, spawnPart, minionFolder, index)
				end
			end

			task.wait(config.SpawnInterval)
		end
	end)
end

function MinionService.ApplyDamage(Constants, minion, damage)
	return applyDamageToMinion(Constants, minion, damage)
end

return MinionService
