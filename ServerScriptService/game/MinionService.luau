local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MinionService = {}

local started = false
local activeMinions = {}
local minionStates = {}
local respawningTargets = {}
local warnedLaneObjectiveLookup = {}
local warnedMissingMinionVisualTemplate = {}
local TowerService = nil
local HeroService = nil
local EnemyHeroService = nil
local BaseService = nil
local getClosestEnemyMinion
local getMinionAttackRange
local getNextObjective

local function assertServiceDependency(serviceName, value)
	if value ~= nil and type(value) ~= "table" then
		error(("[MinionService] Invalid dependency '%s': expected table or nil, got %s.")
			:format(serviceName, typeof(value)))
	end
end

function MinionService.BindDependencies(towerService, heroService, enemyHeroService, baseService)
	assertServiceDependency("TowerService", towerService)
	assertServiceDependency("HeroService", heroService)
	assertServiceDependency("EnemyHeroService", enemyHeroService)
	assertServiceDependency("BaseService", baseService)

	if towerService ~= nil then
		TowerService = towerService
	end
	if heroService ~= nil then
		HeroService = heroService
	end
	if enemyHeroService ~= nil then
		EnemyHeroService = enemyHeroService
	end
	if baseService ~= nil then
		BaseService = baseService
	end
end

local function getPlanarDistance(a, b)
	local planarA = Vector2.new(a.X, a.Z)
	local planarB = Vector2.new(b.X, b.Z)
	return (planarA - planarB).Magnitude
end

local function ensureWorkspaceFolder(folderName)
	local existing = Workspace:FindFirstChild(folderName)
	if existing then
		assert(existing:IsA("Folder"), ("[MinionService] Workspace.%s must be a Folder, got %s")
			:format(folderName, existing.ClassName))
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = folderName
	folder.Parent = Workspace
	return folder
end

local function getMinionState(minion)
	local state = minionStates[minion]
	if state then
		return state
	end

	state = {
		currentTarget = nil,
		lastTargetSwitchTime = 0,
		lastScanTime = 0,
		recentAggro = {},
		routeIndex = 1,
	}
	minionStates[minion] = state
	return state
end

local function isMinionAlive(minion)
	return minion and minion.Parent and (minion:GetAttribute("Health") or 0) > 0
end

local function getTargetDistance(originPart, targetPart)
	if not originPart or not targetPart then
		return math.huge
	end

	return getPlanarDistance(originPart.Position, targetPart.Position)
end

local function getPlayerTeamNameFromRootPart(rootPart)
	if not HeroService or not rootPart then
		return nil
	end

	local player = HeroService.GetPlayerFromRootPart(rootPart)
	return player and (player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")) or nil
end

local function getTargetTeamName(Constants, targetPart)
	if not targetPart or not targetPart.Parent then
		return nil
	end

	if targetPart:GetAttribute("IsEnemyHero") == true then
		local teamName = targetPart:GetAttribute("TeamSide")
		if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
			return teamName
		end
	end

	if targetPart.Name == "HumanoidRootPart" then
		local teamName = getPlayerTeamNameFromRootPart(targetPart)
		if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
			return teamName
		end
	end

	if targetPart.Name == Constants.Minions.Name then
		return Constants.Teams.Blue
	end

	if targetPart.Name == Constants.Minions.RedName then
		return Constants.Teams.Red
	end

	if targetPart:GetAttribute("IsTower") == true or targetPart:GetAttribute("IsBase") == true then
		local name = targetPart.Name
		if string.find(name, "Blue", 1, true) == 1 then
			return Constants.Teams.Blue
		end
		if string.find(name, "Red", 1, true) == 1 then
			return Constants.Teams.Red
		end
	end

	return nil
end

local function isEnemyTargetForMinion(Constants, minionInfo, targetPart)
	local targetTeamName = getTargetTeamName(Constants, targetPart)
	if not targetTeamName then
		return false
	end

	return targetTeamName ~= minionInfo.TeamName
end

local function getTargetKind(Constants, minionInfo, targetPart)
	if not targetPart or not targetPart.Parent then
		return nil
	end

	if targetPart.Name == minionInfo.EnemyMinionName then
		return "minion"
	end

	if targetPart:GetAttribute("IsEnemyHero") == true or targetPart.Name == "HumanoidRootPart" then
		return "hero"
	end

	if targetPart:GetAttribute("IsTower") == true or targetPart:GetAttribute("IsBase") == true then
		return "objective"
	end

	return nil
end

local function canTargetStillBeAttacked(Constants, minion, minionInfo, targetPart)
	if not targetPart or not targetPart.Parent then
		return false
	end

	local targetKind = getTargetKind(Constants, minionInfo, targetPart)
	if not targetKind then
		return false
	end

	if not isEnemyTargetForMinion(Constants, minionInfo, targetPart) then
		return false
	end

	if targetKind == "hero" and targetPart.Name == "HumanoidRootPart" then
		local player = HeroService and HeroService.GetPlayerFromRootPart(targetPart) or nil
		local humanoid = player and player.Character and player.Character:FindFirstChildOfClass("Humanoid") or nil
		return humanoid ~= nil and humanoid.Health > 0
	end

	local targetHealth = targetPart:GetAttribute("Health")
	if targetHealth ~= nil then
		return targetHealth > 0
	end

	return true
end

local function pruneRecentAggro(Constants, state)
	local now = os.clock()
	local recentAggroDuration = Constants.Minions.RecentAggroDuration or 3.5
	for targetPart, aggroInfo in pairs(state.recentAggro) do
		if not targetPart.Parent or now >= (aggroInfo.expiresAt or 0) then
			state.recentAggro[targetPart] = nil
		end
	end
end

local function addAggroToMinion(Constants, minion, targetPart, bonus)
	if not isMinionAlive(minion) or not targetPart or not targetPart.Parent then
		return
	end

	local state = getMinionState(minion)
	local now = os.clock()
	local existing = state.recentAggro[targetPart]
	state.recentAggro[targetPart] = {
		bonus = math.max((existing and existing.bonus) or 0, bonus or 0),
		expiresAt = now + (Constants.Minions.RecentAggroDuration or 3.5),
	}
end

local function getClosestEnemyHeroTargets(Constants, minion, minionInfo)
	local enemyTargets = {}
	local seenTargets = {}
	local enemyTeamName = minionInfo.TeamName == Constants.Teams.Blue and Constants.Teams.Red or Constants.Teams.Blue

	if HeroService then
		for _, heroInfo in HeroService.GetLivingHeroesInRange(
			Constants,
			Constants.Minions.AggroRange,
			minion.Position,
			enemyTeamName
		) do
			if heroInfo.rootPart and not seenTargets[heroInfo.rootPart] then
				seenTargets[heroInfo.rootPart] = true
				table.insert(enemyTargets, heroInfo.rootPart)
			end
		end
	end

	if EnemyHeroService then
		local enemyHeroTarget = EnemyHeroService.GetClosestEnemyHero(
			Constants,
			minion.Position,
			Constants.Minions.AggroRange,
			minionInfo.TeamName
		)
		if enemyHeroTarget and not seenTargets[enemyHeroTarget] then
			seenTargets[enemyHeroTarget] = true
			table.insert(enemyTargets, enemyHeroTarget)
		end
	end

	return enemyTargets
end

local function buildTargetCandidates(Constants, minion, minionInfo, towerFolder, state)
	local candidates = {}
	local seenTargets = {}

	local function addCandidate(targetPart)
		if not targetPart or seenTargets[targetPart] then
			return
		end
		if canTargetStillBeAttacked(Constants, minion, minionInfo, targetPart) then
			seenTargets[targetPart] = true
			table.insert(candidates, targetPart)
		end
	end

	pruneRecentAggro(Constants, state)
	addCandidate(state.currentTarget)

	for targetPart in pairs(state.recentAggro) do
		addCandidate(targetPart)
	end

	for _, heroTarget in getClosestEnemyHeroTargets(Constants, minion, minionInfo) do
		addCandidate(heroTarget)
	end

	addCandidate(getClosestEnemyMinion(Constants, minion, minionInfo.EnemyMinionName))
	addCandidate(getNextObjective(Constants, towerFolder, minionInfo))

	return candidates
end

local function scoreTargetCandidate(Constants, minion, minionInfo, state, targetPart)
	local targetKind = getTargetKind(Constants, minionInfo, targetPart)
	if not targetKind then
		return -math.huge
	end

	local config = Constants.Minions
	local distance = getTargetDistance(minion, targetPart)
	local score = 0

	if targetKind == "hero" then
		score += config.HeroBaseAggro or 120
	elseif targetKind == "minion" then
		score += config.MinionBaseAggro or 75
	else
		score += config.ObjectiveBaseAggro or 20
	end

	score -= distance * (config.DistanceScoreWeight or 1.5)

	if distance <= getMinionAttackRange(Constants, minion) then
		score += config.InRangeTargetBonus or 20
	end

	if state.currentTarget == targetPart then
		score += config.CurrentTargetBonus or 30
	end

	local aggroInfo = state.recentAggro[targetPart]
	if aggroInfo then
		score += (config.RecentAggroBonus or 100) + (aggroInfo.bonus or 0)
	end

	return score
end

local function selectBestTarget(Constants, minion, minionInfo, towerFolder)
	local state = getMinionState(minion)
	local candidates = buildTargetCandidates(Constants, minion, minionInfo, towerFolder, state)
	if #candidates == 0 then
		state.currentTarget = nil
		return nil
	end

	local bestTarget = nil
	local bestScore = -math.huge
	for _, candidate in ipairs(candidates) do
		local candidateScore = scoreTargetCandidate(Constants, minion, minionInfo, state, candidate)
		if candidateScore > bestScore then
			bestScore = candidateScore
			bestTarget = candidate
		end
	end

	local currentTarget = state.currentTarget
	if currentTarget and canTargetStillBeAttacked(Constants, minion, minionInfo, currentTarget) then
		local currentScore = scoreTargetCandidate(Constants, minion, minionInfo, state, currentTarget)
		local lockDuration = Constants.Minions.TargetLockDuration or 1.25
		local switchDelta = Constants.Minions.TargetSwitchScoreDelta or 35
		if os.clock() - state.lastTargetSwitchTime < lockDuration and currentScore + switchDelta >= bestScore then
			return currentTarget
		end
	end

	if bestTarget ~= currentTarget then
		state.lastTargetSwitchTime = os.clock()
	end
	state.currentTarget = bestTarget
	return bestTarget
end

local function ensureMinionHealthBar(Constants, minion)
	local existingGui = minion:FindFirstChild("MinionHealthBillboard")
	if existingGui then
		return existingGui
	end

	local config = Constants.Minions
	local labelHeight = 12
	local statusLines = 3
	local barTop = (labelHeight * statusLines) + 2
	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Name = "MinionHealthBillboard"
	billboardGui.Size = UDim2.fromOffset(config.HealthBarSize.X, config.HealthBarSize.Y + barTop)
	billboardGui.StudsOffset = config.HealthBarOffset
	billboardGui.AlwaysOnTop = true
	billboardGui.Parent = minion

	local stunLabel = Instance.new("TextLabel")
	stunLabel.Name = "StunLabel"
	stunLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	stunLabel.Position = UDim2.new(0, 0, 0, 0)
	stunLabel.BackgroundTransparency = 1
	stunLabel.TextColor3 = Color3.fromRGB(255, 170, 90)
	stunLabel.TextStrokeTransparency = 0
	stunLabel.TextScaled = false
	stunLabel.TextSize = 10
	stunLabel.Font = Enum.Font.GothamBold
	stunLabel.Text = ""
	stunLabel.Visible = false
	stunLabel.Parent = billboardGui

	local buffLabel = Instance.new("TextLabel")
	buffLabel.Name = "BuffLabel"
	buffLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	buffLabel.Position = UDim2.new(0, 0, 0, labelHeight)
	buffLabel.BackgroundTransparency = 1
	buffLabel.TextColor3 = Color3.fromRGB(95, 205, 120)
	buffLabel.TextStrokeTransparency = 0
	buffLabel.TextScaled = false
	buffLabel.TextSize = 10
	buffLabel.Font = Enum.Font.GothamBold
	buffLabel.Text = ""
	buffLabel.Visible = false
	buffLabel.Parent = billboardGui

	stunLabel.Position = UDim2.new(0, 0, 0, labelHeight * 2)

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 0, config.HealthBarSize.Y)
	background.Position = UDim2.new(0, 0, 0, barTop)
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

	local stunLabel = gui:FindFirstChild("StunLabel")
	if stunLabel then
		local nowTime = Workspace:GetServerTimeNow()
		local lines = {}
		local stunnedRemaining = math.max((minion:GetAttribute("StunnedUntil") or 0) - nowTime, 0)
		local rootedRemaining = math.max((minion:GetAttribute("RootedUntil") or 0) - nowTime, 0)
		local dotRemaining = math.max((minion:GetAttribute("DotUntil") or 0) - nowTime, 0)
		local slowRemaining = math.max((minion:GetAttribute("SlowUntil") or 0) - nowTime, 0)
		local slowFactor = math.max(tonumber(minion:GetAttribute("SlowFactor")) or 0, 0)
		if stunnedRemaining > 0 then
			table.insert(lines, ("Dizzy %.1fs"):format(stunnedRemaining))
		end
		if rootedRemaining > 0 then
			table.insert(lines, ("Root %.1fs"):format(rootedRemaining))
		end
		if slowRemaining > 0 and slowFactor > 0 then
			table.insert(lines, ("Debuff Slow %.1fs"):format(slowRemaining))
		end
		if dotRemaining > 0 then
			table.insert(lines, ("DoT %.1fs"):format(dotRemaining))
		end
		stunLabel.Visible = #lines > 0
		stunLabel.Text = table.concat(lines, "\n")

		local buffLabel = gui:FindFirstChild("BuffLabel")
		if buffLabel then
			local buffLines = {}
			local attackBuffRemaining = math.max((minion:GetAttribute("AttackBuffUntil") or 0) - nowTime, 0)
			local attackBuffValue = math.max(tonumber(minion:GetAttribute("AttackBuffValue")) or 0, 0)
			if attackBuffRemaining > 0 and attackBuffValue > 0 then
				table.insert(buffLines, ("Attack +%d %.1fs"):format(math.floor(attackBuffValue + 0.5), attackBuffRemaining))
			end
			buffLabel.Visible = #buffLines > 0
			buffLabel.Text = table.concat(buffLines, "\n")
		end
	end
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
	minionStates[minion] = nil
	if minion.Parent then
		minion:Destroy()
	end
end

local function getTowerFolder(Constants)
	return Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
end

local function getTowerFolderChildNames(towerFolder)
	local names = {}
	if not towerFolder then
		return "<missing>"
	end

	for _, child in ipairs(towerFolder:GetChildren()) do
		table.insert(names, ("%s<%s>"):format(child.Name, child.ClassName))
	end

	table.sort(names)
	return table.concat(names, ", ")
end

local function resolveRouteParts(spawnFolder, partNames, laneKey, teamName)
	local routeParts = {}
	for _, partName in ipairs(partNames or {}) do
		local routePart = spawnFolder:FindFirstChild(partName)
		if routePart and routePart:IsA("BasePart") then
			table.insert(routeParts, routePart)
		else
			warn(("[MinionService] Missing route part %s for lane=%s team=%s")
				:format(tostring(partName), tostring(laneKey), tostring(teamName)))
		end
	end
	return routeParts
end

local function getSpawnFolderChildNames(spawnFolder)
	local names = {}
	if not spawnFolder then
		return "<missing>"
	end

	for _, child in ipairs(spawnFolder:GetChildren()) do
		table.insert(names, ("%s<%s>"):format(child.Name, child.ClassName))
	end

	table.sort(names)
	return table.concat(names, ", ")
end

local function getLaneDefinitions(Constants)
	local lanes = Constants.Minions.Lanes
	if type(lanes) == "table" and next(lanes) ~= nil then
		return lanes
	end

	return {
		Mid = {
			BlueSpawnPartName = Constants.Minions.BlueSpawnPartName,
			RedSpawnPartName = Constants.Minions.RedSpawnPartName,
			BlueWaypointPartNames = {},
			RedWaypointPartNames = {},
			TargetTowerNames = Constants.Minions.TargetTowerNames,
			RedTargetTowerNames = Constants.Minions.RedTargetTowerNames,
		},
	}
end

local function advanceRouteIndexIfReached(Constants, minion, minionInfo)
	local routeParts = minionInfo.RouteParts
	if type(routeParts) ~= "table" or #routeParts == 0 then
		return
	end

	local state = getMinionState(minion)
	local reachDistance = Constants.Minions.RouteReachDistance or 4
	while state.routeIndex <= #routeParts do
		local routeTarget = routeParts[state.routeIndex]
		if not routeTarget or not routeTarget.Parent then
			state.routeIndex += 1
		else
			local distance = getTargetDistance(minion, routeTarget)
			if distance <= reachDistance then
				state.routeIndex += 1
			else
				break
			end
		end
	end
end

local function getNavigationTarget(Constants, minion, minionInfo, selectedTarget)
	if selectedTarget and selectedTarget.Parent then
		local targetKind = getTargetKind(Constants, minionInfo, selectedTarget)
		if targetKind == "hero" or targetKind == "minion" then
			return selectedTarget
		end
	end

	advanceRouteIndexIfReached(Constants, minion, minionInfo)
	local routeParts = minionInfo.RouteParts
	if type(routeParts) == "table" then
		local state = getMinionState(minion)
		local routeTarget = routeParts[state.routeIndex]
		if routeTarget and routeTarget.Parent then
			return routeTarget
		end
		local warnKey = ("%s:%s:route_complete"):format(
			tostring(minionInfo and minionInfo.LaneKey or "Unknown"),
			tostring(minionInfo and minionInfo.TeamName or "Unknown")
		)
		if not selectedTarget and not warnedLaneObjectiveLookup[warnKey] then
			warnedLaneObjectiveLookup[warnKey] = true
			warn(("[MinionService] Route completed but no combat objective available for lane=%s team=%s")
				:format(tostring(minionInfo and minionInfo.LaneKey or "Unknown"), tostring(minionInfo and minionInfo.TeamName or "Unknown")))
		end
	end

	return selectedTarget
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

getClosestEnemyMinion = function(Constants, minion, enemyMinionName)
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

getMinionAttackRange = function(Constants, minion)
	local _, profile = getMinionClassProfile(Constants, minion)
	return profile.AttackRange or Constants.Minions.AttackRange
end

local function getMinionAttackDamage(Constants, minion)
	local _, profile = getMinionClassProfile(Constants, minion)
	local damage = profile.AttackDamage or Constants.Minions.AttackDamage
	if (minion:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() then
		damage += math.max(tonumber(minion:GetAttribute("AttackBuffValue")) or 0, 0)
	end
	return damage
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

getNextObjective = function(Constants, towerFolder, minionInfo)
	local nextTower = getNextAliveTower(Constants, towerFolder, minionInfo.TargetTowerNames)
	if nextTower then
		return nextTower
	end

	local laneKey = tostring(minionInfo and minionInfo.LaneKey or "Unknown")
	local teamName = tostring(minionInfo and minionInfo.TeamName or "Unknown")
	local warnKey = laneKey .. ":" .. teamName .. ":objective_lookup"
	if not warnedLaneObjectiveLookup[warnKey] then
		warnedLaneObjectiveLookup[warnKey] = true
		warn(("[MinionService] No alive tower objective found for lane=%s team=%s targetNames=%s towers=%s")
			:format(
				laneKey,
				teamName,
				table.concat(minionInfo.TargetTowerNames or {}, ", "),
				getTowerFolderChildNames(towerFolder)
			))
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

local function findMinionVisualFolder()
	local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local assetsMinions = assetsFolder and assetsFolder:FindFirstChild("Minions")
	if assetsMinions and assetsMinions:IsA("Folder") then
		return assetsMinions
	end

	local directFolder = ReplicatedStorage:FindFirstChild("MinionVisuals")
	if directFolder and directFolder:IsA("Folder") then
		return directFolder
	end

	return nil
end

local function getMinionVisualTemplate(_Constants, teamName, minionClass)
	local visualFolder = findMinionVisualFolder()
	if not visualFolder then
		return nil
	end

	local teamPrefix = tostring(teamName or "")
	local classKey = tostring(minionClass or "Melee")
	local candidateNames = {
		teamPrefix .. classKey .. "MinionVisual",
		classKey .. "MinionVisual",
	}

	for _, candidateName in ipairs(candidateNames) do
		local template = visualFolder:FindFirstChild(candidateName)
		if template and (template:IsA("Model") or template:IsA("BasePart")) then
			return template
		end
	end

	return nil
end

local function syncMinionVisual(minion)
	local visual = minion and minion:FindFirstChild("MinionVisual")
	if not visual then
		return
	end

	if visual:IsA("BasePart") then
		visual.CFrame = minion.CFrame
		return
	end

	if visual:IsA("Model") then
		visual:PivotTo(minion.CFrame)
	end
end

local function attachMinionVisual(_Constants, minion, teamName, minionClass)
	local template = getMinionVisualTemplate(_Constants, teamName, minionClass)
	if not template then
		local warnKey = tostring(teamName or "?") .. ":" .. tostring(minionClass or "?")
		if not warnedMissingMinionVisualTemplate[warnKey] then
			warnedMissingMinionVisualTemplate[warnKey] = true
			warn(("[MinionVisual] template not found for team=%s class=%s; checked ReplicatedStorage/Assets/Minions and ReplicatedStorage/MinionVisuals")
				:format(tostring(teamName), tostring(minionClass)))
		end
		return
	end

	print(("[MinionVisual] attaching template=%s to minion=%s team=%s class=%s")
		:format(template:GetFullName(), minion.Name, tostring(teamName), tostring(minionClass)))

	local visualClone = template:Clone()
	visualClone.Name = "MinionVisual"

	if visualClone:IsA("BasePart") then
		visualClone.Anchored = true
		visualClone.CanCollide = false
		visualClone.CanQuery = false
		visualClone.Massless = true
		visualClone.CFrame = minion.CFrame
		visualClone.Parent = minion
	else
		visualClone.Parent = minion

		for _, descendant in ipairs(visualClone:GetDescendants()) do
			if descendant:IsA("BasePart") then
				descendant.Anchored = true
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.Massless = true
			end
		end

		visualClone:PivotTo(minion.CFrame)
	end

	minion.Transparency = 1
	syncMinionVisual(minion)
	print(("[MinionVisual] attached child=%s parent=%s")
		:format(tostring(minion:FindFirstChild("MinionVisual")), minion:GetFullName()))
end

local function isMinionStunned(minion)
	local nowTime = Workspace:GetServerTimeNow()
	return (minion:GetAttribute("StunnedUntil") or 0) > nowTime
		or (minion:GetAttribute("RootedUntil") or 0) > nowTime
end

local function getMinionSlowMultiplier(minion)
	if not minion or not minion.Parent then
		return 1
	end

	if (minion:GetAttribute("SlowUntil") or 0) <= Workspace:GetServerTimeNow() then
		return 1
	end

	local slowFactor = math.clamp(tonumber(minion:GetAttribute("SlowFactor")) or 0, 0, 0.95)
	return 1 - slowFactor
end

local function applyDamageToMinion(Constants, minion, damage, sourcePlayer)
	local config = Constants.Minions
	local visualConfig = getMinionVisualConfig(Constants, minion)
	local currentHealth = minion:GetAttribute("Health") or visualConfig.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local sourceRootPart = nil
	if typeof(sourcePlayer) == "Instance" then
		if sourcePlayer:IsA("Player") then
			local character = sourcePlayer.Character
			sourceRootPart = character and character:FindFirstChild("HumanoidRootPart") or nil
		elseif sourcePlayer:IsA("BasePart") then
			sourceRootPart = sourcePlayer
		end
	end

	if sourceRootPart and sourceRootPart.Parent then
		addAggroToMinion(Constants, minion, sourceRootPart, config.HeroAttackAggroBonus or 140)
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
	local forwardOffset = config.ForwardSpawnOffset or 0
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
	local spawnOffset = (spawnPart.CFrame.RightVector * forwardOffset)
		+ (spawnPart.CFrame.LookVector * lateralOffset)
		- (spawnPart.CFrame.RightVector * backwardOffset)
		+ Vector3.new(0, (config.Size.Y * 0.5) + 0.5, 0)
	minion.Position = spawnPart.Position + spawnOffset
	minion.Parent = minionFolder

	local maxHealth = getMinionMaxHealth(Constants, minionClass)
	minion:SetAttribute("MaxHealth", maxHealth)
	minion:SetAttribute("Health", maxHealth)
	minion:SetAttribute("TeamName", minionInfo.TeamName)
	minion:SetAttribute("MinionClass", minionClass)
	minion:SetAttribute("LaneKey", minionInfo.LaneKey or "Mid")
	minion:SetAttribute("SlowUntil", 0)
	minion:SetAttribute("SlowFactor", 0)
	minion:SetAttribute("AttackBuffUntil", 0)
	minion:SetAttribute("AttackBuffValue", 0)
	attachMinionVisual(Constants, minion, minionInfo.TeamName, minionClass)
	updateMinionHealthBar(Constants, minion)

	activeMinions[minion] = true
	print(minion.Name .. " spawned")

	task.spawn(function()
		local lastAttackTime = 0
		local state = getMinionState(minion)
		local towerFolder = getTowerFolder(Constants)
		local targetTower = getNextObjective(Constants, towerFolder, minionInfo)

		while minion.Parent do
			if BaseService and BaseService.IsMatchEnded() then
				break
			end

			if (minion:GetAttribute("Health") or 0) <= 0 then
				break
			end

			if isMinionStunned(minion) then
				task.wait(0.1)
				continue
			end

			if not towerFolder or not towerFolder.Parent then
				towerFolder = getTowerFolder(Constants)
			end

			local now = os.clock()
			local shouldRescan = now - (state.lastScanTime or 0) >= (Constants.Minions.TargetScanInterval or 0.5)
			if shouldRescan or not canTargetStillBeAttacked(Constants, minion, minionInfo, targetTower) then
				state.lastScanTime = now
				targetTower = selectBestTarget(Constants, minion, minionInfo, towerFolder)
			end

			local targetHealth = targetTower and (targetTower:GetAttribute("Health") or Constants.Towers.MaxHealth) or 0
			if targetTower and targetTower:GetAttribute("Health") ~= nil and targetHealth <= 0 then
				targetTower = getNextObjective(Constants, towerFolder, minionInfo)
				state.currentTarget = targetTower
			end

			if targetTower and not isEnemyTargetForMinion(Constants, minionInfo, targetTower) then
				state.currentTarget = nil
				targetTower = nil
			end

			local navigationTarget = getNavigationTarget(Constants, minion, minionInfo, targetTower)
			if not navigationTarget or not navigationTarget.Parent then
				task.wait(0.1)
				continue
			end

			local offset = navigationTarget.Position - minion.Position
			local planarOffset = Vector3.new(offset.X, 0, offset.Z)
			local distance = planarOffset.Magnitude

			local attackRange = getMinionAttackRange(Constants, minion)
			local attackDamage = getMinionAttackDamage(Constants, minion)
			local attackInterval = getMinionAttackInterval(Constants, minion)
			local minionClassName = minion:GetAttribute("MinionClass") or "Melee"
			local targetDistance = targetTower and getTargetDistance(minion, targetTower) or math.huge

			if not targetTower or not targetTower.Parent or targetDistance > attackRange then
				local forwardDirection = distance > 0 and planarOffset.Unit or Vector3.zero
				local separationVector = getSeparationVector(Constants, minion) * (config.SeparationStrength or 1)
				local moveDirection = forwardDirection + separationVector
				if moveDirection.Magnitude > 0 then
					moveDirection = moveDirection.Unit
				else
					moveDirection = forwardDirection
				end
				moveDirection = getAvoidanceDirection(Constants, minion, moveDirection, targetTower)
				local step = math.min(
					(config.MoveSpeed * 0.1) * getMinionSlowMultiplier(minion),
					math.max(distance, 0)
				)
				minion.Position += Vector3.new(moveDirection.X, 0, moveDirection.Z) * step
				syncMinionVisual(minion)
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
							if EnemyHeroService.NotifyDamagedByMinion then
								EnemyHeroService.NotifyDamagedByMinion(attackDamage, targetTower)
							end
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

	assert(TowerService ~= nil, "[MinionService] Missing TowerService dependency. Call MinionService.BindDependencies() before Start().")
	assert(HeroService ~= nil, "[MinionService] Missing HeroService dependency. Call MinionService.BindDependencies() before Start().")
	assert(EnemyHeroService ~= nil, "[MinionService] Missing EnemyHeroService dependency. Call MinionService.BindDependencies() before Start().")
	assert(BaseService ~= nil, "[MinionService] Missing BaseService dependency. Call MinionService.BindDependencies() before Start().")
	started = true

	if Constants.Rooms and Constants.Rooms.Enabled == true then
		local roomMatchActive = Workspace:GetAttribute("RoomMatchActive") == true
		if not roomMatchActive then
			print("[MinionService] waiting for RoomMatchActive=true before spawning minions")
			while Workspace:GetAttribute("RoomMatchActive") ~= true do
				Workspace:GetAttributeChangedSignal("RoomMatchActive"):Wait()
			end
		end
		print("[MinionService] RoomMatchActive=true, minion spawning enabled")
	end

	local selectionEndsAt = Workspace:GetAttribute("HeroSelectionEndsAt")
	if selectionEndsAt then
		local waitTime = math.max(selectionEndsAt - Workspace:GetServerTimeNow(), 0)
		if waitTime > 0 then
			task.wait(waitTime)
		end
	end

	local config = Constants.Minions
	local spawnFolder = Workspace:WaitForChild(config.SpawnFolderName)
	local minionFolder = ensureWorkspaceFolder(config.MinionFolderName)
	local laneSpawnConfigs = {}
	for laneKey, laneConfig in pairs(getLaneDefinitions(Constants)) do
		local blueSpawnPart = laneConfig.BlueSpawnPartName and spawnFolder:FindFirstChild(laneConfig.BlueSpawnPartName)
		local redSpawnPart = laneConfig.RedSpawnPartName and spawnFolder:FindFirstChild(laneConfig.RedSpawnPartName)
		if blueSpawnPart and redSpawnPart and blueSpawnPart:IsA("BasePart") and redSpawnPart:IsA("BasePart") then
			table.insert(laneSpawnConfigs, {
				LaneKey = laneKey,
				BlueSpawnPart = blueSpawnPart,
				RedSpawnPart = redSpawnPart,
				BlueMinionInfo = {
					Name = config.Name,
					AliveColor = config.AliveColor,
					HitColor = config.HitColor,
					EnemyMinionName = config.RedName,
					TeamName = "Blue",
					LaneKey = laneKey,
					RouteParts = resolveRouteParts(spawnFolder, laneConfig.BlueWaypointPartNames, laneKey, "Blue"),
					TargetTowerNames = laneConfig.TargetTowerNames or config.TargetTowerNames,
				},
				RedMinionInfo = {
					Name = config.RedName,
					AliveColor = config.RedAliveColor,
					HitColor = config.RedHitColor,
					EnemyMinionName = config.Name,
					TeamName = "Red",
					LaneKey = laneKey,
					RouteParts = resolveRouteParts(spawnFolder, laneConfig.RedWaypointPartNames, laneKey, "Red"),
					TargetTowerNames = laneConfig.RedTargetTowerNames or config.RedTargetTowerNames,
				},
			})
		else
			warn(("[MinionService] Skipping lane %s because spawn parts are missing. Blue=%s class=%s isBasePart=%s expected=%s | Red=%s class=%s isBasePart=%s expected=%s")
				:format(
					tostring(laneKey),
					tostring(blueSpawnPart),
					tostring(blueSpawnPart and blueSpawnPart.ClassName or nil),
					tostring(blueSpawnPart and blueSpawnPart:IsA("BasePart") or false),
					tostring(laneConfig.BlueSpawnPartName),
					tostring(redSpawnPart),
					tostring(redSpawnPart and redSpawnPart.ClassName or nil),
					tostring(redSpawnPart and redSpawnPart:IsA("BasePart") or false),
					tostring(laneConfig.RedSpawnPartName)
				))
			warn(("[MinionService] Workspace.Spawns children: %s"):format(getSpawnFolderChildNames(spawnFolder)))
		end
	end

	local function spawnFrontlineWave()
		for _, lane in ipairs(laneSpawnConfigs) do
			spawnMinion(Constants, lane.BlueSpawnPart, minionFolder, 1, lane.BlueMinionInfo)
			spawnMinion(Constants, lane.BlueSpawnPart, minionFolder, 2, lane.BlueMinionInfo)
			spawnMinion(Constants, lane.RedSpawnPart, minionFolder, 1, lane.RedMinionInfo)
			spawnMinion(Constants, lane.RedSpawnPart, minionFolder, 2, lane.RedMinionInfo)
		end
	end

	local function spawnBacklineWave()
		for _, lane in ipairs(laneSpawnConfigs) do
			spawnMinion(Constants, lane.BlueSpawnPart, minionFolder, 3, lane.BlueMinionInfo)
			spawnMinion(Constants, lane.BlueSpawnPart, minionFolder, 4, lane.BlueMinionInfo)
			spawnMinion(Constants, lane.RedSpawnPart, minionFolder, 3, lane.RedMinionInfo)
			spawnMinion(Constants, lane.RedSpawnPart, minionFolder, 4, lane.RedMinionInfo)
		end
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

function MinionService.ApplyHeal(Constants, minion, amount)
	if not minion or not minion.Parent then
		return 0
	end

	local healAmount = math.max(tonumber(amount) or 0, 0)
	if healAmount <= 0 then
		return 0
	end

	local currentHealth = tonumber(minion:GetAttribute("Health")) or 0
	local maxHealth = tonumber(minion:GetAttribute("MaxHealth")) or currentHealth
	if currentHealth <= 0 or maxHealth <= 0 then
		return 0
	end

	local newHealth = math.min(currentHealth + healAmount, maxHealth)
	local healed = math.max(newHealth - currentHealth, 0)
	if healed <= 0 then
		return 0
	end

	minion:SetAttribute("Health", newHealth)
	updateMinionHealthBar(Constants, minion)
	return healed
end

function MinionService.ApplyAttackBuff(Constants, minion, duration, amount)
	if not minion or not minion.Parent or duration <= 0 then
		return false
	end

	if (minion:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local buffValue = math.max(tonumber(amount) or 0, 0)
	if buffValue <= 0 then
		return false
	end

	local buffEndTime = Workspace:GetServerTimeNow() + duration
	minion:SetAttribute("AttackBuffUntil", buffEndTime)
	minion:SetAttribute("AttackBuffValue", buffValue)
	updateMinionHealthBar(Constants, minion)

	task.spawn(function()
		while minion.Parent and (minion:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() do
			updateMinionHealthBar(Constants, minion)
			task.wait(0.1)
		end

		if minion.Parent then
			minion:SetAttribute("AttackBuffUntil", 0)
			minion:SetAttribute("AttackBuffValue", 0)
			updateMinionHealthBar(Constants, minion)
		end
	end)

	return true
end

function MinionService.ApplyStun(_Constants, minion, duration)
	if not minion or not minion.Parent or duration <= 0 then
		return false
	end

	if (minion:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local stunEndTime = Workspace:GetServerTimeNow() + duration
	minion:SetAttribute("StunnedUntil", stunEndTime)
	updateMinionHealthBar(_Constants, minion)

	task.spawn(function()
		while minion.Parent and (minion:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow() do
			updateMinionHealthBar(_Constants, minion)
			task.wait(0.1)
		end

		if minion.Parent then
			updateMinionHealthBar(_Constants, minion)
		end
	end)
	return true
end

function MinionService.ApplyRoot(_Constants, minion, duration)
	if not minion or not minion.Parent or duration <= 0 then
		return false
	end

	if (minion:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local rootEndTime = Workspace:GetServerTimeNow() + duration
	minion:SetAttribute("RootedUntil", rootEndTime)
	updateMinionHealthBar(_Constants, minion)

	task.spawn(function()
		while minion.Parent and (minion:GetAttribute("RootedUntil") or 0) > Workspace:GetServerTimeNow() do
			updateMinionHealthBar(_Constants, minion)
			task.wait(0.1)
		end

		if minion.Parent then
			minion:SetAttribute("RootedUntil", 0)
			updateMinionHealthBar(_Constants, minion)
		end
	end)
	return true
end

function MinionService.ApplySlow(_Constants, minion, duration, slowFactor)
	if not minion or not minion.Parent or duration <= 0 then
		return false
	end

	if (minion:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local appliedSlowFactor = math.clamp(tonumber(slowFactor) or 0, 0, 0.95)
	if appliedSlowFactor <= 0 then
		return false
	end

	local nowTime = Workspace:GetServerTimeNow()
	local slowEndTime = nowTime + duration
	local currentSlowUntil = minion:GetAttribute("SlowUntil") or 0
	local currentSlowFactor = tonumber(minion:GetAttribute("SlowFactor")) or 0
	minion:SetAttribute("SlowUntil", math.max(currentSlowUntil, slowEndTime))
	minion:SetAttribute("SlowFactor", math.max(currentSlowFactor, appliedSlowFactor))
	updateMinionHealthBar(_Constants, minion)

	task.spawn(function()
		while minion.Parent and (minion:GetAttribute("SlowUntil") or 0) > Workspace:GetServerTimeNow() do
			updateMinionHealthBar(_Constants, minion)
			task.wait(0.1)
		end

		if minion.Parent then
			minion:SetAttribute("SlowUntil", 0)
			minion:SetAttribute("SlowFactor", 0)
			updateMinionHealthBar(_Constants, minion)
		end
	end)

	return true
end

function MinionService.RefreshStatusLabel(Constants, minion)
	if not minion or not minion.Parent then
		return
	end

	updateMinionHealthBar(Constants, minion)
end

function MinionService.NotifyHeroAggro(Constants, victimRootPart, attackerTeamName)
	if not victimRootPart or not victimRootPart.Parent then
		return
	end

	local config = Constants.Minions
	for minion in activeMinions do
		if isMinionAlive(minion) and minion:GetAttribute("TeamName") == attackerTeamName then
			local distance = getTargetDistance(minion, victimRootPart)
			if distance <= (config.AggroAssistRange or 24) then
				addAggroToMinion(Constants, minion, victimRootPart, config.HeroAttackAggroBonus or 140)
			end
		end
	end
end

return MinionService
