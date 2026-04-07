local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local TowerService = {}
local ENABLE_TEAM_DEBUG = false

local started = false
local healthGuiByTower = {}
local lastAttackTimeByTower = {}
local originalColorByTower = {}
local aggroByTower = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local matchAnnouncementModule = gameFolder and (
	gameFolder:FindFirstChild("MatchAnnouncementService")
	or gameFolder:FindFirstChild("MatchAnnouncementService.legacy")
)
local MatchAnnouncementService = matchAnnouncementModule and require(matchAnnouncementModule) or nil

local function debugTowerTeamLog(message)
	if ENABLE_TEAM_DEBUG then
		print("[TowerTeamDebug] " .. message)
	end
end

local function getTowerFolder(towerFolderName)
	return Workspace:FindFirstChild(towerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
end

local function getTowerInstances(towerFolder, preferredNames)
	local towers = {}

	if preferredNames then
		for _, towerName in preferredNames do
			local tower = towerName and towerFolder:FindFirstChild(towerName)
			if tower and tower:IsA("BasePart") then
				table.insert(towers, tower)
			end
		end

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

local function getStructureEdgeDistance(structure, target)
	if not structure or not target or not structure:IsA("BasePart") or not target:IsA("BasePart") then
		return math.huge
	end

	local centerDistance = getPlanarDistance(structure.Position, target.Position)
	local structureRadius = math.max(structure.Size.X, structure.Size.Z) * 0.5
	local targetRadius = math.max(target.Size.X, target.Size.Z) * 0.5
	return math.max(centerDistance - structureRadius - targetRadius, 0)
end

local function getTowerTeamName(Constants, tower)
	if not tower then
		return nil
	end

	for _, towerName in Constants.Towers.RedTowerNames or {} do
		if tower.Name == towerName then
			return Constants.Teams.Red
		end
	end

	for _, towerName in Constants.Towers.BlueTowerNames or {} do
		if tower.Name == towerName then
			return Constants.Teams.Blue
		end
	end

	if string.find(tower.Name, "Red", 1, true) == 1 then
		return Constants.Teams.Red
	elseif string.find(tower.Name, "Blue", 1, true) == 1 then
		return Constants.Teams.Blue
	end

	return nil
end

local function getTargetTeamName(Constants, HeroService, target)
	if not target or not target.Parent or not target:IsA("BasePart") then
		return nil
	end

	if target:GetAttribute("IsEnemyHero") == true then
		local teamName = target:GetAttribute("TeamSide")
		if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
			return teamName
		end
	end

	if target.Name == "HumanoidRootPart" then
		return HeroService and HeroService.GetTeamFromRootPart(Constants, target) or nil
	end

	local minionTeamName = target:GetAttribute("TeamName")
	if minionTeamName == Constants.Teams.Red or minionTeamName == Constants.Teams.Blue then
		return minionTeamName
	end

	return nil
end

local function isEnemyTargetForTower(Constants, HeroService, tower, target)
	local towerTeamName = getTowerTeamName(Constants, tower)
	local targetTeamName = getTargetTeamName(Constants, HeroService, target)
	if not towerTeamName or not targetTeamName then
		return false
	end

	return towerTeamName ~= targetTeamName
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

local function removeTowerHealthBar(tower)
	local existingGui = healthGuiByTower[tower]
	if existingGui and existingGui.Parent then
		existingGui:Destroy()
	end
	healthGuiByTower[tower] = nil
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
	tower.Anchored = true
	originalColorByTower[tower] = originalColorByTower[tower] or tower.Color
	tower:SetAttribute("IsTower", true)

	if tower:GetAttribute("MaxHealth") == nil then
		tower:SetAttribute("MaxHealth", towerConfig.MaxHealth)
	end

	if tower:GetAttribute("Health") == nil then
		tower:SetAttribute("Health", towerConfig.MaxHealth)
	end

	if (tower:GetAttribute("Health") or 0) > 0 then
		tower.Color = originalColorByTower[tower]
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

local function getTowerAggroTable(tower)
	local aggroTable = aggroByTower[tower]
	if not aggroTable then
		aggroTable = {}
		aggroByTower[tower] = aggroTable
	end
	return aggroTable
end

local function clearInvalidAggroEntries(Constants, HeroService, tower)
	local aggroTable = getTowerAggroTable(tower)
	local range = Constants.Towers.AttackRange

	for target in aggroTable do
		local shouldRemove = false

		if not target or not target.Parent then
			shouldRemove = true
		elseif target:IsA("BasePart") then
			local distance = getStructureEdgeDistance(tower, target)
			if distance > range then
				shouldRemove = true
			elseif not isEnemyTargetForTower(Constants, HeroService, tower, target) then
				shouldRemove = true
			elseif target.Name == "HumanoidRootPart" then
				local character = target.Parent
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if not humanoid or humanoid.Health <= 0 then
					shouldRemove = true
				end
			else
				local health = target:GetAttribute("Health") or 0
				if health <= 0 then
					shouldRemove = true
				end
			end
		else
			shouldRemove = true
		end

		if shouldRemove then
			aggroTable[target] = nil
		end
	end
end

local function seedRedTowerAggro(Constants, HeroService, EnemyHeroService, tower, minionFolder)
	local aggroTable = getTowerAggroTable(tower)
	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == Constants.Towers.TargetMinionName then
			local health = candidate:GetAttribute("Health") or 0
			local distance = getStructureEdgeDistance(tower, candidate)
			if health > 0 and distance <= Constants.Towers.AttackRange then
				local currentAggro = aggroTable[candidate]
				if currentAggro == nil or currentAggro < Constants.Towers.BaseMinionAggro then
					aggroTable[candidate] = Constants.Towers.BaseMinionAggro
				end
			end
		end
	end

	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, Constants.Towers.AttackRange, tower.Position, Constants.Teams.Blue) do
		local currentAggro = aggroTable[heroInfo.rootPart]
		if currentAggro == nil then
			aggroTable[heroInfo.rootPart] = Constants.Towers.BaseHeroAggro
		end
	end

	if EnemyHeroService then
		local enemyHero = EnemyHeroService.GetClosestEnemyHero(
			Constants,
			tower.Position,
			Constants.Towers.AttackRange,
			Constants.Teams.Red
		)
		debugTowerTeamLog(("seedRedTowerAggro tower=%s requester=%s gotEnemyHero=%s"):format(
			tower.Name,
			Constants.Teams.Red,
			enemyHero and (enemyHero.Name .. ":" .. tostring(enemyHero:GetAttribute("TeamSide"))) or "nil"
		))
		if enemyHero then
			local currentAggro = aggroTable[enemyHero]
			if currentAggro == nil then
				aggroTable[enemyHero] = Constants.Towers.BaseHeroAggro
			end
		end
	end
end

local function seedBlueTowerAggro(Constants, HeroService, EnemyHeroService, tower)
	local aggroTable = getTowerAggroTable(tower)

	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionFolder then
		for _, candidate in minionFolder:GetChildren() do
			if candidate:IsA("BasePart") and candidate.Name == Constants.Towers.BlueTargetMinionName then
				local health = candidate:GetAttribute("Health") or 0
				local distance = getStructureEdgeDistance(tower, candidate)
				if health > 0 and distance <= Constants.Towers.AttackRange then
					local currentAggro = aggroTable[candidate]
					if currentAggro == nil or currentAggro < Constants.Towers.BaseMinionAggro then
						aggroTable[candidate] = Constants.Towers.BaseMinionAggro
					end
				end
			end
		end
	end

	for _, heroInfo in HeroService.GetLivingHeroesInRange(
		Constants,
		Constants.Towers.AttackRange,
		tower.Position,
		Constants.Teams.Red
	) do
		local currentAggro = aggroTable[heroInfo.rootPart]
		if currentAggro == nil then
			aggroTable[heroInfo.rootPart] = Constants.Towers.BaseHeroAggro
		end
	end

	if EnemyHeroService then
		local enemyHero = EnemyHeroService.GetClosestEnemyHero(
			Constants,
			tower.Position,
			Constants.Towers.AttackRange,
			Constants.Teams.Blue
		)
		debugTowerTeamLog(("seedBlueTowerAggro tower=%s requester=%s gotEnemyHero=%s"):format(
			tower.Name,
			Constants.Teams.Blue,
			enemyHero and (enemyHero.Name .. ":" .. tostring(enemyHero:GetAttribute("TeamSide"))) or "nil"
		))
		if enemyHero then
			local currentAggro = aggroTable[enemyHero]
			if currentAggro == nil then
				aggroTable[enemyHero] = Constants.Towers.BaseHeroAggro
			end
		end
	end
end

local function getHighestAggroTarget(Constants, tower)
	local aggroTable = getTowerAggroTable(tower)
	local bestTarget = nil
	local bestAggro = -math.huge
	local bestDistance = math.huge

	for target, aggroValue in aggroTable do
		if target and target.Parent then
			local targetPosition = target.Position
			local distance = getStructureEdgeDistance(tower, target)
			if aggroValue > bestAggro or (aggroValue == bestAggro and distance < bestDistance) then
				bestAggro = aggroValue
				bestDistance = distance
				bestTarget = target
			end
		end
	end

	return bestTarget
end

local function attackMinionTower(Constants, MinionService, HeroService, EnemyHeroService, towerConfig, tower, minionFolder)
	clearInvalidAggroEntries(Constants, HeroService, tower)
	seedRedTowerAggro(Constants, HeroService, EnemyHeroService, tower, minionFolder)

	local target = getHighestAggroTarget(Constants, tower)
	if not target then
		return
	end
	if not isEnemyTargetForTower(Constants, HeroService, tower, target) then
		local aggroTable = getTowerAggroTable(tower)
		aggroTable[target] = nil
		return
	end

	local now = os.clock()
	local lastAttackTime = lastAttackTimeByTower[tower] or 0
	if now - lastAttackTime < towerConfig.AttackInterval then
		return
	end

	lastAttackTimeByTower[tower] = now
	if target:GetAttribute("IsEnemyHero") == true and EnemyHeroService then
		tower.Color = towerConfig.AttackFlashColor
		playTowerBeam(towerConfig, tower, target)
		if EnemyHeroService.NotifyDamagedByTower then
			EnemyHeroService.NotifyDamagedByTower(target)
		end
		EnemyHeroService.ApplyDamage(Constants, target, towerConfig.AttackDamage, tower)
		task.delay(0.15, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = originalColorByTower[tower] or tower.Color
			end
		end)
		return
	end

	if target.Name == "HumanoidRootPart" and HeroService then
		local targetCharacter = target.Parent
		local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
		if not targetHumanoid or targetHumanoid.Health <= 0 then
			local aggroTable = getTowerAggroTable(tower)
			aggroTable[target] = nil
			return
		end
		tower.Color = towerConfig.AttackFlashColor
		playTowerBeam(towerConfig, tower, target)
		HeroService.ApplyDamage(Constants, targetHumanoid, towerConfig.AttackDamage, tower)
		task.delay(0.15, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = originalColorByTower[tower] or tower.Color
			end
		end)
		return
	end
	tower.Color = towerConfig.AttackFlashColor
	playTowerBeam(towerConfig, tower, target)
	MinionService.ApplyDamage(Constants, target, towerConfig.AttackDamage)
	task.delay(0.15, function()
		if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
			tower.Color = originalColorByTower[tower] or tower.Color
		end
	end)
end

local function attackHeroTower(Constants, MinionService, HeroService, EnemyHeroService, towerConfig, tower)
	clearInvalidAggroEntries(Constants, HeroService, tower)
	seedBlueTowerAggro(Constants, HeroService, EnemyHeroService, tower)

	local targetRootPart = getHighestAggroTarget(Constants, tower)
	if not targetRootPart or not targetRootPart.Parent then
		return
	end
	if not isEnemyTargetForTower(Constants, HeroService, tower, targetRootPart) then
		local aggroTable = getTowerAggroTable(tower)
		aggroTable[targetRootPart] = nil
		return
	end

	local now = os.clock()
	local lastAttackTime = lastAttackTimeByTower[tower] or 0
	if now - lastAttackTime < towerConfig.AttackInterval then
		return
	end

	lastAttackTimeByTower[tower] = now
	if targetRootPart:GetAttribute("IsEnemyHero") == true and EnemyHeroService then
		tower.Color = towerConfig.AttackFlashColor
			playTowerBeam(towerConfig, tower, targetRootPart)
			if EnemyHeroService.NotifyDamagedByTower then
				EnemyHeroService.NotifyDamagedByTower(targetRootPart)
			end
		EnemyHeroService.ApplyDamage(Constants, targetRootPart, towerConfig.AttackDamage, tower)
		task.delay(0.15, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = originalColorByTower[tower] or tower.Color
			end
		end)
		return
	end

	if targetRootPart.Name == Constants.Towers.BlueTargetMinionName then
		tower.Color = towerConfig.AttackFlashColor
		playTowerBeam(towerConfig, tower, targetRootPart)
		MinionService.ApplyDamage(Constants, targetRootPart, towerConfig.AttackDamage)
		task.delay(0.15, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = originalColorByTower[tower] or tower.Color
			end
		end)
		return
	end

	local targetCharacter = targetRootPart.Parent
	local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
	local targetPlayerName = targetCharacter and targetCharacter.Name or "UnknownHero"
	if not targetHumanoid or targetHumanoid.Health <= 0 then
		local aggroTable = getTowerAggroTable(tower)
		aggroTable[targetRootPart] = nil
		return
	end
	tower.Color = towerConfig.AttackFlashColor
	playTowerBeam(towerConfig, tower, targetRootPart)
	HeroService.ApplyDamage(Constants, targetHumanoid, towerConfig.AttackDamage, tower)
	task.delay(0.15, function()
		if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
			tower.Color = originalColorByTower[tower] or tower.Color
		end
	end)
end

function TowerService.Start(Constants, MinionService, HeroService, EnemyHeroService)
	if started then
		return
	end

	started = true

	local towerConfig = Constants.Towers
	local towerFolder = getTowerFolder(towerConfig.TowerFolderName)
	if not towerFolder then
		error("Missing tower folder in Workspace. Expected 'Towers' or 'Tower'.")
	end

	local redTowers = getTowerInstances(
		towerFolder,
		towerConfig.RedTowerNames or { towerConfig.RedTowerName, "RedTower", "RedTower2" }
	)
	local blueTowers = getTowerInstances(
		towerFolder,
		towerConfig.BlueTowerNames or { "BlueTower", "BlueTower2" }
	)

	if #redTowers == 0 and #blueTowers == 0 then
		error("Missing tower BasePart under Workspace.Towers.")
	end

	for _, tower in redTowers do
		initializeTower(towerConfig, tower)
	end

	for _, tower in blueTowers do
		initializeTower(towerConfig, tower)
	end

	local minionFolder = Workspace:WaitForChild(Constants.Minions.MinionFolderName)

	task.spawn(function()
		while true do
			for _, tower in redTowers do
				if tower.Parent then
					local towerHealth = tower:GetAttribute("Health") or towerConfig.MaxHealth
					if towerHealth > 0 then
						attackMinionTower(Constants, MinionService, HeroService, EnemyHeroService, towerConfig, tower, minionFolder)
					end
				end
			end

			for _, tower in blueTowers do
				if tower.Parent then
					local towerHealth = tower:GetAttribute("Health") or towerConfig.MaxHealth
					if towerHealth > 0 and HeroService then
						attackHeroTower(Constants, MinionService, HeroService, EnemyHeroService, towerConfig, tower)
					end
				end
			end

			task.wait(0.1)
		end
	end)
end

function TowerService.ApplyDamage(Constants, tower, damage, sourceActor)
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
		task.delay(0.2, function()
			if tower.Parent and (tower:GetAttribute("Health") or 0) > 0 then
				tower.Color = originalColorByTower[tower] or tower.Color
			end
		end)
		return true
	end

	tower.Color = towerConfig.DeadColor
	tower.Transparency = 1
	tower.CanCollide = false
	tower.CanTouch = false
	tower.CanQuery = false
	removeTowerHealthBar(tower)
	aggroByTower[tower] = nil
	if sourceActor and MatchAnnouncementService then
		MatchAnnouncementService.AnnounceTowerDestroyed(Constants, sourceActor, tower)
	end
	task.delay(0.1, function()
		if tower.Parent then
			tower:Destroy()
		end
	end)
	return true
end

function TowerService.NotifyHeroAttackedTower(Constants, tower, heroRootPart)
	if not tower or not tower.Parent or not heroRootPart or not heroRootPart.Parent then
		return
	end

	local towerHealth = tower:GetAttribute("Health") or 0
	if towerHealth <= 0 then
		return
	end

	local distance = getStructureEdgeDistance(tower, heroRootPart)
	if distance > Constants.Towers.AttackRange then
		return
	end

	local aggroTable = getTowerAggroTable(tower)
	local currentAggro = aggroTable[heroRootPart] or Constants.Towers.BaseHeroAggro
	aggroTable[heroRootPart] = currentAggro + Constants.Towers.HeroAttackTowerAggro
end

function TowerService.NotifyHeroAttackedEnemyHero(Constants, heroRootPart)
	if not heroRootPart or not heroRootPart.Parent then
		return
	end

	local heroTeamName = HeroService and HeroService.GetTeamFromRootPart(Constants, heroRootPart) or nil
	local enemyTowerNames = heroTeamName == Constants.Teams.Blue
		and (Constants.Towers.RedTowerNames or {})
		or (Constants.Towers.BlueTowerNames or {})
	local towerFolder = getTowerFolder(Constants.Towers.TowerFolderName)
	if not towerFolder then
		return
	end

	for _, towerName in enemyTowerNames do
		local tower = towerFolder:FindFirstChild(towerName)
		if tower and tower:IsA("BasePart") then
			local towerHealth = tower:GetAttribute("Health") or 0
			local distance = getStructureEdgeDistance(tower, heroRootPart)
			if towerHealth > 0 and distance <= Constants.Towers.AttackRange then
				local aggroTable = getTowerAggroTable(tower)
				local currentAggro = aggroTable[heroRootPart] or Constants.Towers.BaseHeroAggro
				aggroTable[heroRootPart] = currentAggro + Constants.Towers.HeroAttackHeroUnderTowerAggro
			end
		end
	end
end

function TowerService.NotifyEnemyHeroAttackedHero(Constants, enemyHeroPart, enemyHeroTeamName)
	if not enemyHeroPart or not enemyHeroPart.Parent then
		return
	end

	local towerFolder = getTowerFolder(Constants.Towers.TowerFolderName)
	if not towerFolder then
		return
	end

	local targetTowerNames = enemyHeroTeamName == Constants.Teams.Red
		and (Constants.Towers.BlueTowerNames or {})
		or (Constants.Towers.RedTowerNames or {})
	for _, towerName in targetTowerNames do
		local tower = towerFolder:FindFirstChild(towerName)
		if tower and tower:IsA("BasePart") then
			local towerHealth = tower:GetAttribute("Health") or 0
			local distance = getStructureEdgeDistance(tower, enemyHeroPart)
			if towerHealth > 0 and distance <= Constants.Towers.AttackRange then
				local aggroTable = getTowerAggroTable(tower)
				local currentAggro = aggroTable[enemyHeroPart] or Constants.Towers.BaseHeroAggro
				aggroTable[enemyHeroPart] = currentAggro + Constants.Towers.HeroAttackHeroUnderTowerAggro
			end
		end
	end
end

return TowerService
