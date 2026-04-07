local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BaseService = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")

if not gameFolder then
	error("Missing Game folder under ServerScriptService. Expected 'Game' or 'game'.")
end

local roomServiceModule = gameFolder:FindFirstChild("RoomService")
	or gameFolder:FindFirstChild("RoomService.legacy")

if not roomServiceModule or not roomServiceModule:IsA("ModuleScript") then
	error("Missing RoomService ModuleScript under ServerScriptService.Game.")
end

local RoomService = require(roomServiceModule)

local started = false
local matchEnded = false
local healthGuiByBase = {}
local originalColorByBase = {}
local lastAttackTimeByBase = {}
local aggroByBase = {}

local function getOrCreateRemotesFolder(folderName)
	local remotes = ReplicatedStorage:FindFirstChild(folderName)
	if remotes then
		return remotes
	end

	remotes = Instance.new("Folder")
	remotes.Name = folderName
	remotes.Parent = ReplicatedStorage
	return remotes
end

local function getOrCreateRemoteEvent(remotes, remoteName)
	local remote = remotes:FindFirstChild(remoteName)
	if remote then
		return remote
	end

	remote = Instance.new("RemoteEvent")
	remote.Name = remoteName
	remote.Parent = remotes
	return remote
end

local function getBasesFolder(Constants)
	local folder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if folder then
		return folder
	end

	folder = Workspace:FindFirstChild("Bases")
	if folder then
		return folder
	end

	folder = Workspace:FindFirstChild("Towers")
	if folder then
		return folder
	end
	error(
		("Missing base folder in Workspace. Expected '%s', 'Bases', or 'Towers'.")
			:format(Constants.Bases.FolderName)
	)
end

local function getBasePart(Constants, baseName)
	local basesFolder = getBasesFolder(Constants)
	local existing = basesFolder:FindFirstChild(baseName)
	if existing and existing:IsA("BasePart") then
		return existing
	end

	error(("Missing base BasePart '%s' under Workspace.%s"):format(baseName, Constants.Bases.FolderName))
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

local function getBaseTeamName(Constants, basePart)
	if not basePart then
		return nil
	end

	if basePart.Name == Constants.Bases.RedBaseName then
		return Constants.Teams.Red
	elseif basePart.Name == Constants.Bases.BlueBaseName then
		return Constants.Teams.Blue
	end

	if string.find(basePart.Name, "Red", 1, true) == 1 then
		return Constants.Teams.Red
	elseif string.find(basePart.Name, "Blue", 1, true) == 1 then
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

local function isEnemyTargetForBase(Constants, HeroService, basePart, target)
	local baseTeamName = getBaseTeamName(Constants, basePart)
	local targetTeamName = getTargetTeamName(Constants, HeroService, target)
	if not baseTeamName or not targetTeamName then
		return false
	end

	return baseTeamName ~= targetTeamName
end

local function playBaseBeam(Constants, basePart, target)
	local startPosition = basePart.Position
	local endPosition = target.Position
	local midpoint = (startPosition + endPosition) * 0.5
	local length = (endPosition - startPosition).Magnitude

	local beamPart = Instance.new("Part")
	beamPart.Name = "BaseAttackBeam"
	beamPart.Anchored = true
	beamPart.CanCollide = false
	beamPart.CanTouch = false
	beamPart.CanQuery = false
	beamPart.Material = Enum.Material.Neon
	beamPart.Color = Constants.Bases.BeamColor
	beamPart.Size = Vector3.new(Constants.Bases.BeamThickness, Constants.Bases.BeamThickness, length)
	beamPart.CFrame = CFrame.lookAt(midpoint, endPosition)
	beamPart.Parent = Workspace

	task.delay(Constants.Bases.BeamDuration, function()
		if beamPart.Parent then
			beamPart:Destroy()
		end
	end)
end

local function ensureHealthBar(Constants, basePart)
	local existing = healthGuiByBase[basePart]
	if existing and existing.Parent then
		return existing
	end

	local gui = Instance.new("BillboardGui")
	gui.Name = "BaseHealthBillboard"
	gui.Size = UDim2.fromOffset(Constants.Bases.HealthBarSize.X, Constants.Bases.HealthBarSize.Y)
	gui.StudsOffset = Constants.Bases.HealthBarOffset
	gui.AlwaysOnTop = true
	gui.Parent = basePart

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
	fill.BorderSizePixel = 0
	fill.Parent = background

	healthGuiByBase[basePart] = gui
	return gui
end

local function updateHealthBar(Constants, basePart)
	local maxHealth = basePart:GetAttribute("MaxHealth") or 1
	local currentHealth = basePart:GetAttribute("Health") or 0
	local ratio = math.clamp(currentHealth / maxHealth, 0, 1)
	local gui = ensureHealthBar(Constants, basePart)
	local background = gui:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
end

local function initializeBase(Constants, basePart)
	originalColorByBase[basePart] = originalColorByBase[basePart] or basePart.Color
	basePart:SetAttribute("IsBase", true)

	if basePart:GetAttribute("MaxHealth") == nil then
		basePart:SetAttribute("MaxHealth", Constants.Bases.MaxHealth)
	end

	if basePart:GetAttribute("Health") == nil then
		basePart:SetAttribute("Health", Constants.Bases.MaxHealth)
	end

	basePart.Color = originalColorByBase[basePart]
	basePart.Transparency = 0
	updateHealthBar(Constants, basePart)
end

local function getAggroTable(basePart)
	local aggroTable = aggroByBase[basePart]
	if not aggroTable then
		aggroTable = {}
		aggroByBase[basePart] = aggroTable
	end
	return aggroTable
end

local function clearInvalidAggroEntries(Constants, HeroService, basePart)
	local aggroTable = getAggroTable(basePart)

	for target in aggroTable do
		local shouldRemove = false
		if not target or not target.Parent then
			shouldRemove = true
		elseif target:IsA("BasePart") then
			local distance = getStructureEdgeDistance(basePart, target)
			if distance > Constants.Bases.AttackRange then
				shouldRemove = true
			elseif not isEnemyTargetForBase(Constants, HeroService, basePart, target) then
				shouldRemove = true
			elseif target.Name == "HumanoidRootPart" then
				local humanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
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

local function seedRedBaseAggro(Constants, basePart, minionFolder, HeroService, EnemyHeroService)
	local aggroTable = getAggroTable(basePart)

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == Constants.Minions.Name then
			local health = candidate:GetAttribute("Health") or 0
			local distance = getStructureEdgeDistance(basePart, candidate)
			if health > 0 and distance <= Constants.Bases.AttackRange then
				local currentAggro = aggroTable[candidate]
				if currentAggro == nil or currentAggro < Constants.Towers.BaseMinionAggro then
					aggroTable[candidate] = Constants.Towers.BaseMinionAggro
				end
			end
		end
	end

	if HeroService then
		for _, heroInfo in HeroService.GetLivingHeroesInRange(
			Constants,
			Constants.Bases.AttackRange,
			basePart.Position,
			Constants.Teams.Blue
		) do
			local currentAggro = aggroTable[heroInfo.rootPart]
			if currentAggro == nil then
				aggroTable[heroInfo.rootPart] = Constants.Towers.BaseHeroAggro
			end
		end
	end

	if EnemyHeroService then
		local enemyHero = EnemyHeroService.GetClosestEnemyHero(
			Constants,
			basePart.Position,
			Constants.Bases.AttackRange,
			Constants.Teams.Red
		)
		if enemyHero then
			local currentAggro = aggroTable[enemyHero]
			if currentAggro == nil then
				aggroTable[enemyHero] = Constants.Towers.BaseHeroAggro
			end
		end
	end
end

local function seedBlueBaseAggro(Constants, basePart, minionFolder, HeroService, EnemyHeroService)
	local aggroTable = getAggroTable(basePart)

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == Constants.Minions.RedName then
			local health = candidate:GetAttribute("Health") or 0
			local distance = getStructureEdgeDistance(basePart, candidate)
			if health > 0 and distance <= Constants.Bases.AttackRange then
				local currentAggro = aggroTable[candidate]
				if currentAggro == nil or currentAggro < Constants.Towers.BaseMinionAggro then
					aggroTable[candidate] = Constants.Towers.BaseMinionAggro
				end
			end
		end
	end

	if HeroService then
		for _, heroInfo in HeroService.GetLivingHeroesInRange(
			Constants,
			Constants.Bases.AttackRange,
			basePart.Position,
			Constants.Teams.Red
		) do
			local currentAggro = aggroTable[heroInfo.rootPart]
			if currentAggro == nil then
				aggroTable[heroInfo.rootPart] = Constants.Towers.BaseHeroAggro
			end
		end
	end

	if EnemyHeroService then
		local enemyHero = EnemyHeroService.GetClosestEnemyHero(
			Constants,
			basePart.Position,
			Constants.Bases.AttackRange,
			Constants.Teams.Blue
		)
		if enemyHero then
			local currentAggro = aggroTable[enemyHero]
			if currentAggro == nil then
				aggroTable[enemyHero] = Constants.Towers.BaseHeroAggro
			end
		end
	end
end

local function getHighestAggroTarget(basePart)
	local aggroTable = getAggroTable(basePart)
	local bestTarget = nil
	local bestAggro = -math.huge
	local bestDistance = math.huge

	for target, aggroValue in aggroTable do
		if target and target.Parent then
			local distance = getStructureEdgeDistance(basePart, target)
			if aggroValue > bestAggro or (aggroValue == bestAggro and distance < bestDistance) then
				bestAggro = aggroValue
				bestDistance = distance
				bestTarget = target
			end
		end
	end

	return bestTarget
end

local function getClosestMinion(Constants, minionFolder, targetName, origin, range)
	local bestTarget = nil
	local bestDistance = math.huge

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == targetName then
			local health = candidate:GetAttribute("Health") or 0
			if health > 0 then
				local distance = getPlanarDistance(candidate.Position, origin)
				if distance <= range and distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
	end

	return bestTarget
end

local function tryAttackTarget(Constants, basePart, target, MinionService, HeroService, EnemyHeroService)
	if not target then
		return
	end
	if not isEnemyTargetForBase(Constants, HeroService, basePart, target) then
		local aggroTable = getAggroTable(basePart)
		aggroTable[target] = nil
		return
	end

	local now = os.clock()
	local lastAttackTime = lastAttackTimeByBase[basePart] or 0
	if now - lastAttackTime < Constants.Bases.AttackInterval then
		return
	end

	lastAttackTimeByBase[basePart] = now
	basePart.Color = Constants.Bases.AttackFlashColor
	playBaseBeam(Constants, basePart, target)

	if target:GetAttribute("IsEnemyHero") == true and EnemyHeroService then
		if EnemyHeroService.NotifyDamagedByTower then
			EnemyHeroService.NotifyDamagedByTower(target)
		end
		EnemyHeroService.ApplyDamage(Constants, target, Constants.Bases.AttackDamage)
	elseif target.Name == "HumanoidRootPart" and HeroService then
		local humanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
		if humanoid then
			HeroService.ApplyDamage(Constants, humanoid, Constants.Bases.AttackDamage)
		end
	elseif MinionService
		and (target.Name == Constants.Minions.Name or target.Name == Constants.Minions.RedName)
	then
		MinionService.ApplyDamage(Constants, target, Constants.Bases.AttackDamage)
	end

	task.delay(0.15, function()
		if basePart.Parent and (basePart:GetAttribute("Health") or 0) > 0 then
			basePart.Color = originalColorByBase[basePart] or Constants.Bases.AliveColor
		end
	end)
end

function BaseService.Start(Constants, MinionService, HeroService, EnemyHeroService)
	if started then
		return
	end

	started = true
	matchEnded = false
	local remotes = getOrCreateRemotesFolder(Constants.Remotes.FolderName)
	getOrCreateRemoteEvent(remotes, Constants.Remotes.MatchEvent)

	local redBase = getBasePart(Constants, Constants.Bases.RedBaseName)
	local blueBase = getBasePart(Constants, Constants.Bases.BlueBaseName)
	initializeBase(Constants, redBase)
	initializeBase(Constants, blueBase)

	local minionFolder = Workspace:WaitForChild(Constants.Minions.MinionFolderName)
	task.spawn(function()
		while true do
			if matchEnded then
				break
			end

			if redBase.Parent and (redBase:GetAttribute("Health") or 0) > 0 then
				clearInvalidAggroEntries(Constants, HeroService, redBase)
				seedRedBaseAggro(Constants, redBase, minionFolder, HeroService, EnemyHeroService)
				local target = getHighestAggroTarget(redBase)
				tryAttackTarget(Constants, redBase, target, MinionService, HeroService, EnemyHeroService)
			end

			if blueBase.Parent and (blueBase:GetAttribute("Health") or 0) > 0 then
				clearInvalidAggroEntries(Constants, HeroService, blueBase)
				seedBlueBaseAggro(Constants, blueBase, minionFolder, HeroService, EnemyHeroService)
				local target = getHighestAggroTarget(blueBase)
				tryAttackTarget(Constants, blueBase, target, MinionService, HeroService, EnemyHeroService)
			end

			task.wait(0.1)
		end
	end)
end

function BaseService.NotifyHeroAttackedBase(Constants, basePart, heroRootPart)
	if not basePart or not basePart.Parent or not heroRootPart or not heroRootPart.Parent then
		return
	end

	local health = basePart:GetAttribute("Health") or 0
	if health <= 0 then
		return
	end

	local distance = getStructureEdgeDistance(basePart, heroRootPart)
	if distance > Constants.Bases.AttackRange then
		return
	end

	local aggroTable = getAggroTable(basePart)
	local currentAggro = aggroTable[heroRootPart] or Constants.Towers.BaseHeroAggro
	aggroTable[heroRootPart] = currentAggro + Constants.Towers.HeroAttackTowerAggro
end

function BaseService.NotifyHeroAttackedEnemyHero(Constants, heroRootPart)
	if not heroRootPart or not heroRootPart.Parent then
		return
	end

	local heroTeamName = HeroService and HeroService.GetTeamFromRootPart(Constants, heroRootPart) or nil
	local enemyBase = BaseService.GetEnemyBase(Constants, heroTeamName)
	if not enemyBase then
		return
	end

	local distance = getStructureEdgeDistance(enemyBase, heroRootPart)
	if distance > Constants.Bases.AttackRange then
		return
	end

	local aggroTable = getAggroTable(enemyBase)
	local currentAggro = aggroTable[heroRootPart] or Constants.Towers.BaseHeroAggro
	aggroTable[heroRootPart] = currentAggro + Constants.Towers.HeroAttackHeroUnderTowerAggro
end

function BaseService.NotifyEnemyHeroAttackedHero(Constants, enemyHeroPart, enemyHeroTeamName)
	if not enemyHeroPart or not enemyHeroPart.Parent then
		return
	end

	local enemyBase = BaseService.GetEnemyBase(Constants, enemyHeroTeamName)
	if not enemyBase then
		return
	end

	local distance = getStructureEdgeDistance(enemyBase, enemyHeroPart)
	if distance > Constants.Bases.AttackRange then
		return
	end

	local aggroTable = getAggroTable(enemyBase)
	local currentAggro = aggroTable[enemyHeroPart] or Constants.Towers.BaseHeroAggro
	aggroTable[enemyHeroPart] = currentAggro + Constants.Towers.HeroAttackHeroUnderTowerAggro
end

function BaseService.GetEnemyBase(Constants, teamName)
	local basesFolder = getBasesFolder(Constants)
	local baseName = teamName == "Blue" and Constants.Bases.RedBaseName or Constants.Bases.BlueBaseName
	local basePart = basesFolder:FindFirstChild(baseName)
	if not basePart or not basePart:IsA("BasePart") then
		return nil
	end

	local health = basePart:GetAttribute("Health") or 0
	if health <= 0 then
		return nil
	end

	return basePart
end

function BaseService.IsMatchEnded()
	return matchEnded
end

function BaseService.ApplyDamage(Constants, basePart, damage)
	if not basePart or not basePart.Parent or matchEnded then
		return false
	end

	initializeBase(Constants, basePart)

	local currentHealth = basePart:GetAttribute("Health") or Constants.Bases.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	basePart:SetAttribute("Health", newHealth)
	updateHealthBar(Constants, basePart)

	if newHealth > 0 then
		basePart.Color = Constants.Bases.HitColor
		task.delay(0.2, function()
			if basePart.Parent and (basePart:GetAttribute("Health") or 0) > 0 then
				basePart.Color = originalColorByBase[basePart] or Constants.Bases.AliveColor
			end
		end)
		return true
	end

	matchEnded = true
	basePart.Color = Constants.Bases.DeadColor
	basePart.Transparency = 0.35
	basePart.CanCollide = false
	aggroByBase[basePart] = nil

	local winner = basePart.Name == Constants.Bases.RedBaseName and "Blue" or "Red"
	local remotes = getOrCreateRemotesFolder(Constants.Remotes.FolderName)
	local matchEvent = getOrCreateRemoteEvent(remotes, Constants.Remotes.MatchEvent)
	RoomService.MarkActiveBattleFinished(Constants, winner)
	matchEvent:FireAllClients("match_end", winner)
	return true
end

return BaseService
