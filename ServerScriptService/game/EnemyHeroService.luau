local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local EnemyHeroService = {}

local started = false
local enemyHero = nil
local respawning = false
local healthGui = nil
local heroServiceRef = nil
local towerServiceRef = nil
local enemyHeroLevel = nil
local enemyHeroExperience = nil
local enemyHeroExperienceToNextLevel = nil
local currentState = "Push"
local recallToken = nil
local recentPlayerContributors = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local baseServiceModule = gameFolder and (
	gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")
)
local BaseService = baseServiceModule and require(baseServiceModule) or nil

local function getPlanarDistance(a, b)
	local planarA = Vector2.new(a.X, a.Z)
	local planarB = Vector2.new(b.X, b.Z)
	return (planarA - planarB).Magnitude
end

local function getPlanarDirection(fromPosition, toPosition)
	local offset = toPosition - fromPosition
	local planarOffset = Vector3.new(offset.X, 0, offset.Z)
	local distance = planarOffset.Magnitude
	if distance <= 0 then
		return Vector3.zero, 0
	end

	return planarOffset.Unit, distance
end

local function playAbilityBeam(Constants, startPosition, endPosition)
	local midpoint = (startPosition + endPosition) * 0.5
	local length = (endPosition - startPosition).Magnitude

	local beamPart = Instance.new("Part")
	beamPart.Name = "EnemyHeroAbilityBeam"
	beamPart.Anchored = true
	beamPart.CanCollide = false
	beamPart.CanTouch = false
	beamPart.CanQuery = false
	beamPart.Material = Enum.Material.Neon
	beamPart.Color = Constants.EnemyHero.AbilityBeamColor
	beamPart.Size = Vector3.new(
		Constants.EnemyHero.AbilityBeamThickness,
		Constants.EnemyHero.AbilityBeamThickness,
		length
	)
	beamPart.CFrame = CFrame.lookAt(midpoint, endPosition)
	beamPart.Parent = Workspace

	task.delay(Constants.EnemyHero.AbilityBeamDuration, function()
		if beamPart.Parent then
			beamPart:Destroy()
		end
	end)
end

local function getHeroesFolder(Constants)
	local folder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if folder then
		return folder
	end

	folder = Instance.new("Folder")
	folder.Name = Constants.EnemyHero.FolderName
	folder.Parent = Workspace
	return folder
end

local function getSpawnPart(Constants)
	local spawnFolder = Workspace:FindFirstChild(Constants.EnemyHero.SpawnFolderName)
	if not spawnFolder then
		return nil
	end

	return spawnFolder:FindFirstChild(Constants.EnemyHero.SpawnPartName)
end

local function getMinionFolder(Constants)
	return Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
end

local function getTowerFolder(Constants)
	return Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
end

local function removeHealthBar()
	if healthGui and healthGui.Parent then
		healthGui:Destroy()
	end
	healthGui = nil
end

local function getCurrentLevel(Constants)
	return enemyHeroLevel or Constants.EnemyHero.StartingLevel
end

local function getScaledMaxHealth(Constants)
	return Constants.EnemyHero.MaxHealth
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.MaxHealthPerLevel
end

local function getScaledAttackDamage(Constants)
	return Constants.EnemyHero.AttackDamage
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.AttackDamagePerLevel
end

local function getScaledAbilityDamage(Constants)
	return Constants.EnemyHero.AbilityDamage
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.AbilityDamagePerLevel
end

local function initializeProgression(Constants)
	if enemyHeroLevel == nil then
		enemyHeroLevel = Constants.EnemyHero.StartingLevel
	end

	if enemyHeroExperience == nil then
		enemyHeroExperience = Constants.EnemyHero.StartingExperience
	end

	if enemyHeroExperienceToNextLevel == nil then
		enemyHeroExperienceToNextLevel = Constants.EnemyHero.ExperienceToNextLevel
	end
end

local function ensureHealthBar(Constants, heroPart)
	if healthGui and healthGui.Parent == heroPart then
		return healthGui
	end

	removeHealthBar()

	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyHeroHealthBillboard"
	gui.Size = UDim2.fromOffset(Constants.EnemyHero.HealthBarSize.X, Constants.EnemyHero.HealthBarSize.Y + 20)
	gui.StudsOffset = Constants.EnemyHero.HealthBarOffset
	gui.AlwaysOnTop = true
	gui.Parent = heroPart

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Size = UDim2.new(1, 0, 0, 16)
	levelLabel.Position = UDim2.new(0, 0, 0, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.TextColor3 = Color3.fromRGB(120, 210, 255)
	levelLabel.TextStrokeTransparency = 0
	levelLabel.TextScaled = true
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.Text = "Lv.1"
	levelLabel.Parent = gui

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 0, Constants.EnemyHero.HealthBarSize.Y)
	background.Position = UDim2.new(0, 0, 0, 18)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
	fill.BorderSizePixel = 0
	fill.Parent = background

	healthGui = gui
	return gui
end

local function updateHealthBar(Constants, heroPart)
	local maxHealth = heroPart:GetAttribute("MaxHealth") or 1
	local currentHealth = heroPart:GetAttribute("Health") or 0
	local ratio = math.clamp(currentHealth / maxHealth, 0, 1)
	local gui = ensureHealthBar(Constants, heroPart)
	local levelLabel = gui:FindFirstChild("LevelLabel")
	local background = gui:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	if levelLabel then
		levelLabel.Text = ("Lv.%d"):format(getCurrentLevel(Constants))
	end
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
end

local function awardExperience(Constants, amount)
	if amount <= 0 then
		return false
	end

	initializeProgression(Constants)

	enemyHeroExperience += amount
	local leveledUp = false

	while enemyHeroExperience >= enemyHeroExperienceToNextLevel do
		enemyHeroExperience -= enemyHeroExperienceToNextLevel
		enemyHeroLevel += 1
		enemyHeroExperienceToNextLevel = math.floor(enemyHeroExperienceToNextLevel * 1.25)
		leveledUp = true
	end

	if leveledUp and enemyHero and enemyHero.Parent then
		local scaledMaxHealth = getScaledMaxHealth(Constants)
		local currentHealth = enemyHero:GetAttribute("Health") or scaledMaxHealth
		enemyHero:SetAttribute("MaxHealth", scaledMaxHealth)
		enemyHero:SetAttribute("Health", math.min(currentHealth, scaledMaxHealth))
		updateHealthBar(Constants, enemyHero)
		print(("EnemyHero leveled up to %d"):format(enemyHeroLevel))
	end

	return leveledUp
end

local function getClosestLivingPlayer()
	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	if not enemyHero or not enemyHero.Parent then
		return nil, nil, nil
	end

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distance = getPlanarDistance(enemyHero.Position, rootPart.Position)
			if distance < bestDistance then
				bestDistance = distance
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
		end
	end

	return bestPlayer, bestHumanoid, bestRootPart
end

local function getClosestLivingPlayerWithinRange(range)
	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	if not enemyHero or not enemyHero.Parent then
		return nil, nil, nil, math.huge
	end

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distance = getPlanarDistance(enemyHero.Position, rootPart.Position)
			if distance <= range and distance < bestDistance then
				bestDistance = distance
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
		end
	end

	return bestPlayer, bestHumanoid, bestRootPart, bestDistance
end

local function getClosestLivingBlueMinion(Constants, position, range)
	local minionFolder = getMinionFolder(Constants)
	if not minionFolder then
		return nil
	end

	local bestMinion = nil
	local bestDistance = math.huge

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == Constants.Minions.Name then
			local health = candidate:GetAttribute("Health") or 0
			if health > 0 then
				local distance = getPlanarDistance(candidate.Position, position)
				if distance <= range and distance < bestDistance then
					bestDistance = distance
					bestMinion = candidate
				end
			end
		end
	end

	return bestMinion
end

local function getNamedAliveStructure(folder, orderedNames)
	if not folder then
		return nil
	end

	for _, structureName in orderedNames do
		local structure = folder:FindFirstChild(structureName)
		if structure and structure:IsA("BasePart") then
			local health = structure:GetAttribute("Health")
			if health == nil or health > 0 then
				return structure
			end
		end
	end

	return nil
end

local function getBlueDefenseAnchor(Constants)
	local towerFolder = getTowerFolder(Constants)
	local tower = getNamedAliveStructure(towerFolder, Constants.Towers.BlueTowerNames or {})
	if tower then
		return tower
	end

	if BaseService then
		return BaseService.GetEnemyBase(Constants, "Red")
	end

	return nil
end

local function getBlueRetreatAnchor(Constants)
	return getSpawnPart(Constants)
end

local function getRedPushObjective(Constants)
	local towerFolder = getTowerFolder(Constants)
	local tower = getNamedAliveStructure(towerFolder, Constants.Towers.RedTowerNames or {})
	if tower then
		return tower
	end

	if BaseService then
		return BaseService.GetEnemyBase(Constants, "Blue")
	end

	return nil
end

local function getClosestThreatNearBlueDefense(Constants)
	local blueDefenseAnchor = getBlueDefenseAnchor(Constants)
	if not blueDefenseAnchor then
		return nil, nil, nil, math.huge
	end

	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distanceToDefense = getPlanarDistance(rootPart.Position, blueDefenseAnchor.Position)
			if distanceToDefense <= Constants.EnemyHero.AI.DefendObjectiveRange and distanceToDefense < bestDistance then
				bestDistance = distanceToDefense
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
		end
	end

	return bestPlayer, bestHumanoid, bestRootPart, bestDistance
end

local function setState(stateName)
	currentState = stateName
	if enemyHero and enemyHero.Parent then
		enemyHero:SetAttribute("AIState", stateName)
	end
end

local function isStunned(heroPart)
	return (heroPart:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function cancelRecall()
	recallToken = nil
	if enemyHero and enemyHero.Parent and enemyHero:GetAttribute("AIState") == "Recall" then
		enemyHero:SetAttribute("AIState", currentState)
	end
end

local function clearExpiredContributors(Constants)
	local cutoff = os.clock() - Constants.Heroes.AssistWindow
	for player, timestamp in recentPlayerContributors do
		if not player.Parent or timestamp < cutoff then
			recentPlayerContributors[player] = nil
		end
	end
end

local function recordPlayerContribution(player)
	if not player then
		return
	end

	recentPlayerContributors[player] = os.clock()
end

local function awardPlayerCombatStatsOnDeath(Constants, sourcePlayer)
	clearExpiredContributors(Constants)

	local killerPlayer = sourcePlayer
	if not killerPlayer then
		local newestTime = -math.huge
		for player, timestamp in recentPlayerContributors do
			if timestamp > newestTime then
				newestTime = timestamp
				killerPlayer = player
			end
		end
	end

	if killerPlayer and heroServiceRef then
		heroServiceRef.RecordKill(killerPlayer)
	end

	if heroServiceRef then
		for player in recentPlayerContributors do
			if player ~= killerPlayer then
				heroServiceRef.RecordAssist(player)
			end
		end
	end

	table.clear(recentPlayerContributors)
end

local function moveToward(Constants, heroPart, targetPosition)
	local direction, distance = getPlanarDirection(heroPart.Position, targetPosition)
	if distance <= 0 then
		return 0
	end

	local step = Constants.EnemyHero.MoveSpeed * Constants.EnemyHero.AI.StepTime
	local moveDistance = math.min(step, distance)
	heroPart.Position += direction * moveDistance
	return distance
end

local function tryUseAbility(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart)
	local direction, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)
	if distance > Constants.EnemyHero.AbilityRange then
		return false
	end

	heroPart.Color = Constants.EnemyHero.AbilityFlashColor
	playAbilityBeam(Constants, heroPart.Position, targetRootPart.Position)
	local willKill = targetHumanoid.Health <= getScaledAbilityDamage(Constants)
	HeroService.ApplyDamage(Constants, targetHumanoid, getScaledAbilityDamage(Constants))
	if willKill then
		awardExperience(Constants, Constants.EnemyHero.HeroKillExperience)
	end
	if TowerService then
		TowerService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	if BaseService then
		BaseService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	print("EnemyHero cast ability on player")
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = Constants.EnemyHero.Color
		end
	end)
	return true
end

local function tryUseBasicAttack(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart)
	local _, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)
	if distance > Constants.EnemyHero.AttackRange then
		return false
	end

	heroPart.Color = Constants.EnemyHero.HitColor
	local willKill = targetHumanoid.Health <= getScaledAttackDamage(Constants)
	HeroService.ApplyDamage(Constants, targetHumanoid, getScaledAttackDamage(Constants))
	if willKill then
		awardExperience(Constants, Constants.EnemyHero.HeroKillExperience)
	end
	if TowerService then
		TowerService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	if BaseService then
		BaseService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = Constants.EnemyHero.Color
		end
	end)
	return true
end

local function determineState(Constants)
	if not enemyHero or not enemyHero.Parent then
		return "Push", nil, nil
	end

	local maxHealth = enemyHero:GetAttribute("MaxHealth") or getScaledMaxHealth(Constants)
	local currentHealth = enemyHero:GetAttribute("Health") or maxHealth
	local healthRatio = maxHealth > 0 and (currentHealth / maxHealth) or 1

	local _, defendHumanoid, defendRootPart = getClosestThreatNearBlueDefense(Constants)
	if healthRatio <= Constants.EnemyHero.AI.RetreatHealthRatio then
		return "Retreat", defendHumanoid, defendRootPart
	end

	if currentState == "Retreat" and healthRatio < Constants.EnemyHero.AI.RetreatRecoverHealthRatio then
		return "Retreat", defendHumanoid, defendRootPart
	end

	if defendRootPart then
		return "Defend", defendHumanoid, defendRootPart
	end

	local _, fightHumanoid, fightRootPart = getClosestLivingPlayerWithinRange(
		currentState == "Fight" and Constants.EnemyHero.AI.DisengageRange or Constants.EnemyHero.AI.EngageRange
	)
	if fightRootPart then
		return "Fight", fightHumanoid, fightRootPart
	end

	return "Push", nil, nil
end

local function executeFightBehavior(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart, lastAttackTime, lastAbilityTime)
	if not targetHumanoid or not targetRootPart then
		return lastAttackTime, lastAbilityTime
	end

	local now = os.clock()
	local _, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)

	if distance <= Constants.EnemyHero.AbilityRange and now - lastAbilityTime >= Constants.EnemyHero.AbilityCooldown then
		if tryUseAbility(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart) then
			return lastAttackTime, now
		end
	end

	if distance <= Constants.EnemyHero.AttackRange and now - lastAttackTime >= Constants.EnemyHero.AttackCooldown then
		if tryUseBasicAttack(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart) then
			return now, lastAbilityTime
		end
	end

	-- Once the target is inside basic attack range, hold position instead of body-pushing.
	if distance > Constants.EnemyHero.AttackRange then
		moveToward(Constants, heroPart, targetRootPart.Position)
	end
	return lastAttackTime, lastAbilityTime
end

local function executeRetreatBehavior(Constants, heroPart)
	local retreatAnchor = getBlueRetreatAnchor(Constants)
	if not retreatAnchor then
		return
	end

	local _, _, retreatTargetRootPart = getClosestLivingPlayer()
	local retreatTargetDistance = math.huge
	if retreatTargetRootPart then
		retreatTargetDistance = getPlanarDistance(heroPart.Position, retreatTargetRootPart.Position)
	end

	if recallToken then
		if retreatTargetRootPart and retreatTargetDistance < Constants.EnemyHero.AI.RecallSafeDistance then
			cancelRecall()
		else
			return
		end
	end

	if retreatTargetRootPart and retreatTargetDistance < Constants.EnemyHero.AI.RecallSafeDistance then
		moveToward(Constants, heroPart, retreatAnchor.Position)
		return
	end

	local token = tostring(os.clock())
	recallToken = token
	heroPart:SetAttribute("AIState", "Recall")

	task.delay(Constants.EnemyHero.AI.RecallDuration, function()
		if recallToken ~= token then
			return
		end

		recallToken = nil
		if not heroPart.Parent then
			return
		end

		local maxHealth = getScaledMaxHealth(Constants)
		heroPart:SetAttribute("MaxHealth", maxHealth)
		heroPart.Position = retreatAnchor.Position + Vector3.new(0, (Constants.EnemyHero.Size.Y * 0.5), 0)
		heroPart:SetAttribute("Health", maxHealth)
		heroPart.Color = Constants.EnemyHero.Color
		heroPart.Transparency = 0
		updateHealthBar(Constants, heroPart)
		setState("Push")
	end)
end

local function executePushBehavior(Constants, heroPart)
	local followMinion = getClosestLivingBlueMinion(Constants, heroPart.Position, Constants.EnemyHero.AI.FollowWaveRange)
	if followMinion then
		moveToward(Constants, heroPart, followMinion.Position)
		return
	end

	local objective = getRedPushObjective(Constants)
	if objective then
		local _, distance = getPlanarDirection(heroPart.Position, objective.Position)
		if distance > Constants.EnemyHero.AI.ObjectiveArriveRange then
			moveToward(Constants, heroPart, objective.Position)
		end
	end
end

local function tryHealAtBlueSpawn(Constants, heroPart)
	local spawnPart = getSpawnPart(Constants)
	if not spawnPart or not heroPart or not heroPart.Parent then
		return
	end

	local distanceToSpawn = getPlanarDistance(heroPart.Position, spawnPart.Position)
	if distanceToSpawn > (Constants.EnemyHero.SpawnHealRadius or 12) then
		return
	end

	local maxHealth = getScaledMaxHealth(Constants)
	heroPart:SetAttribute("MaxHealth", maxHealth)
	if (heroPart:GetAttribute("Health") or 0) < maxHealth then
		heroPart:SetAttribute("Health", maxHealth)
		heroPart.Color = Constants.EnemyHero.Color
		heroPart.Transparency = 0
		updateHealthBar(Constants, heroPart)
	end
end

local function scheduleRespawn(Constants, HeroService, TowerService)
	if respawning then
		return
	end

	if BaseService and BaseService.IsMatchEnded() then
		return
	end

	respawning = true
	task.delay(Constants.EnemyHero.RespawnDelay, function()
		respawning = false
		if BaseService and BaseService.IsMatchEnded() then
			return
		end
		EnemyHeroService.Start(Constants, HeroService, TowerService)
	end)
end

local function runBehaviorLoop(Constants, HeroService, TowerService, heroPart)
	task.spawn(function()
		local lastAttackTime = 0
		local lastAbilityTime = 0

		while heroPart.Parent do
			if BaseService and BaseService.IsMatchEnded() then
				break
			end

			local currentHealth = heroPart:GetAttribute("Health") or 0
			if currentHealth <= 0 then
				break
			end

			tryHealAtBlueSpawn(Constants, heroPart)

			if isStunned(heroPart) then
				cancelRecall()
				heroPart.Color = Constants.EnemyHero.HitColor
				heroPart:SetAttribute("AIState", "Stunned")
				task.wait(Constants.EnemyHero.AI.StepTime)
				continue
			elseif heroPart:GetAttribute("AIState") == "Stunned" then
				heroPart.Color = Constants.EnemyHero.Color
			end

			local nextState, targetHumanoid, targetRootPart = determineState(Constants)
			setState(nextState)

			if nextState == "Fight" or nextState == "Defend" then
				cancelRecall()
				lastAttackTime, lastAbilityTime = executeFightBehavior(
					Constants,
					HeroService,
					TowerService,
					heroPart,
					targetHumanoid,
					targetRootPart,
					lastAttackTime,
					lastAbilityTime
				)
			elseif nextState == "Retreat" then
				executeRetreatBehavior(Constants, heroPart)
			else
				cancelRecall()
				executePushBehavior(Constants, heroPart)
			end

			task.wait(Constants.EnemyHero.AI.StepTime)
		end
	end)
end

function EnemyHeroService.Start(Constants, HeroService, TowerService)
	if enemyHero and enemyHero.Parent and (enemyHero:GetAttribute("Health") or 0) > 0 then
		return
	end

	initializeProgression(Constants)
	currentState = "Push"
	recallToken = nil
	table.clear(recentPlayerContributors)

	local spawnPart = getSpawnPart(Constants)
	if not spawnPart then
		error("Missing BlueSpawn for enemy hero.")
	end

	local heroesFolder = getHeroesFolder(Constants)

	enemyHero = Instance.new("Part")
	enemyHero.Name = Constants.EnemyHero.Name
	enemyHero.Shape = Enum.PartType.Cylinder
	enemyHero.Size = Constants.EnemyHero.Size
	enemyHero.Color = Constants.EnemyHero.Color
	enemyHero.Material = Enum.Material.SmoothPlastic
	enemyHero.Anchored = true
	enemyHero.CanCollide = true
	enemyHero.Orientation = Vector3.new(0, 0, 90)
	enemyHero.Position = spawnPart.Position + Vector3.new(0, (Constants.EnemyHero.Size.Y * 0.5), 0)
	enemyHero.Parent = heroesFolder

	enemyHero:SetAttribute("MaxHealth", getScaledMaxHealth(Constants))
	enemyHero:SetAttribute("Health", getScaledMaxHealth(Constants))
	enemyHero:SetAttribute("IsEnemyHero", true)
	enemyHero:SetAttribute("AIState", currentState)
	enemyHero:SetAttribute("StunnedUntil", 0)

	updateHealthBar(Constants, enemyHero)
	runBehaviorLoop(Constants, HeroService, TowerService, enemyHero)
	started = true
end

function EnemyHeroService.ApplyDamage(Constants, heroPart, damage)
	return EnemyHeroService.ApplyDamageFromPlayer(Constants, heroPart, damage, nil)
end

function EnemyHeroService.ApplyDamageFromPlayer(Constants, heroPart, damage, sourcePlayer)
	if not heroPart or not heroPart.Parent then
		return false
	end

	local currentHealth = heroPart:GetAttribute("Health") or Constants.EnemyHero.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local newHealth = math.max(currentHealth - damage, 0)
	heroPart:SetAttribute("Health", newHealth)
	updateHealthBar(Constants, heroPart)
	cancelRecall()
	recordPlayerContribution(sourcePlayer)

	if newHealth > 0 then
		heroPart.Color = Constants.EnemyHero.HitColor
		task.delay(0.2, function()
			if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
				heroPart.Color = Constants.EnemyHero.Color
			end
		end)
		return true
	end

	heroPart.Color = Constants.EnemyHero.DeadColor
	heroPart.Transparency = 0.3
	setState("Dead")
	awardPlayerCombatStatsOnDeath(Constants, sourcePlayer)
	if heroServiceRef then
		heroServiceRef.AwardExperienceToNearbyHeroes(Constants, heroPart.Position, Constants.Heroes.EnemyHeroKillExperience)
	end
	removeHealthBar()
	task.delay(0.1, function()
		if heroPart.Parent then
			heroPart:Destroy()
		end
	end)

	scheduleRespawn(Constants, heroServiceRef, towerServiceRef)
	return true
end

function EnemyHeroService.GetClosestEnemyHero(Constants, position, range)
	if not enemyHero or not enemyHero.Parent then
		return nil
	end

	local health = enemyHero:GetAttribute("Health") or 0
	if health <= 0 then
		return nil
	end

	local distance = getPlanarDistance(enemyHero.Position, position)
	if distance > range then
		return nil
	end

	return enemyHero
end

function EnemyHeroService.ApplyStun(_Constants, heroPart, duration)
	if not heroPart or not heroPart.Parent or duration <= 0 then
		return false
	end

	local health = heroPart:GetAttribute("Health") or 0
	if health <= 0 then
		return false
	end

	cancelRecall()
	heroPart:SetAttribute("StunnedUntil", Workspace:GetServerTimeNow() + duration)
	heroPart:SetAttribute("AIState", "Stunned")
	return true
end

function EnemyHeroService.BindDependencies(HeroService, TowerService)
	heroServiceRef = HeroService
	towerServiceRef = TowerService
end

function EnemyHeroService.AwardExperienceNearPosition(Constants, position, amount)
	if not position or not enemyHero or not enemyHero.Parent then
		return
	end

	local health = enemyHero:GetAttribute("Health") or 0
	if health <= 0 then
		return
	end

	if getPlanarDistance(enemyHero.Position, position) <= Constants.EnemyHero.ExperienceShareRange then
		awardExperience(Constants, amount)
	end
end

return EnemyHeroService
