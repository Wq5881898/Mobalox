local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local EnemyHeroService = {}

local started = false
local enemyHero = nil
local respawning = false
local healthGui = nil
local heroServiceRef = nil
local towerServiceRef = nil
local minionServiceRef = nil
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

local getEnemyHeroConfig
local getEnemyHeroCombatAbilityKeys
local getAbilityCastRangeForKey

local function getMinionService()
	if minionServiceRef then
		return minionServiceRef
	end

	local minionServiceModule = gameFolder and (
		gameFolder:FindFirstChild("MinionService")
		or gameFolder:FindFirstChild("MinionService.legacy")
	)
	if minionServiceModule and minionServiceModule:IsA("ModuleScript") then
		minionServiceRef = require(minionServiceModule)
	end

	return minionServiceRef
end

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

local function isWithinSpawnHealZone(position, spawnPart, extraRadius)
	if not position or not spawnPart then
		return false
	end

	local planarDistance = getPlanarDistance(position, spawnPart.Position)
	if planarDistance <= extraRadius then
		return true
	end

	local localPoint = spawnPart.CFrame:PointToObjectSpace(position)
	local halfX = (spawnPart.Size.X * 0.5) + extraRadius
	local halfZ = (spawnPart.Size.Z * 0.5) + extraRadius
	return math.abs(localPoint.X) <= halfX and math.abs(localPoint.Z) <= halfZ
end

local function playAbilityProjectile(Constants, abilityRules, abilityKey, startPosition, direction)
	local visualConfig = (abilityRules and abilityRules.Visual) or Constants.AbilityVisuals[abilityKey]
	if not visualConfig or direction.Magnitude <= 0 then
		return
	end

	local projectile = Instance.new("Part")
	projectile.Name = "EnemyHeroAbilityProjectile"
	projectile.Size = visualConfig.Size
	projectile.Color = visualConfig.Color
	projectile.Material = Enum.Material.Neon
	projectile.Anchored = true
	projectile.CanCollide = false
	projectile.CanTouch = false
	projectile.CanQuery = false
	projectile.CFrame = CFrame.new(startPosition, startPosition + direction)
	projectile.Parent = Workspace

	task.spawn(function()
		for _ = 1, visualConfig.StepCount do
			if not projectile.Parent then
				return
			end

			projectile.Position += direction * visualConfig.StepDistance
			projectile.CFrame = CFrame.new(projectile.Position, projectile.Position + direction)
			task.wait(visualConfig.StepTime)
		end

		if projectile.Parent then
			projectile:Destroy()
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

local function getCombatFxRemote(Constants)
	local remotes = ReplicatedStorage:FindFirstChild(Constants.Remotes.FolderName)
	if not remotes then
		return nil
	end

	return remotes:FindFirstChild(Constants.Remotes.PlayCombatFx)
end

local function playBasicAttackFx(Constants, heroPart, targetRootPart)
	local playCombatFx = getCombatFxRemote(Constants)
	if not playCombatFx or not heroPart or not targetRootPart then
		return
	end

	local direction = targetRootPart.Position - heroPart.Position
	if direction.Magnitude <= 0 then
		direction = heroPart.CFrame.LookVector
	end

	direction = direction.Unit
	local startPosition = heroPart.Position + direction * (Constants.CombatFx.BasicAttack.StartOffset or 2.5)
	local heroConfig = getEnemyHeroConfig(Constants)
	local attackStyle = heroConfig and heroConfig.AttackStyle or Constants.AttackStyles.Melee
	playCombatFx:FireAllClients("BasicAttack", startPosition, targetRootPart.Position, attackStyle)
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

local function getEnemyHeroArchetypeName(Constants)
	local archetypeName = Constants.EnemyHero.ArchetypeName
	if archetypeName and Constants.HeroArchetypes[archetypeName] then
		return archetypeName
	end

	return Constants.Heroes.DefaultArchetype
end

function getEnemyHeroConfig(Constants)
	return Constants.HeroArchetypes[getEnemyHeroArchetypeName(Constants)]
		or Constants.HeroArchetypes[Constants.Heroes.DefaultArchetype]
end

local function getEnemyHeroPrimaryAbilityKey(Constants)
	local configuredKey = Constants.EnemyHero.PrimaryAbilityKey
	local archetypeName = getEnemyHeroArchetypeName(Constants)

	if configuredKey and archetypeName ~= "OrcWarrior" then
		return configuredKey
	end

	if archetypeName == "OrcWarrior" then
		return Constants.AbilityKeys.E
	end

	return Constants.AbilityKeys.Q
end

local function getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	local heroConfig = getEnemyHeroConfig(Constants)
	return heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey] or nil
end

local function getEnemyHeroAbilityRules(Constants)
	local abilityKey = getEnemyHeroPrimaryAbilityKey(Constants)
	return getEnemyHeroAbilityRulesByKey(Constants, abilityKey), abilityKey
end

local function getCurrentLevel(Constants)
	return enemyHeroLevel or Constants.EnemyHero.StartingLevel
end

local function getScaledMaxHealth(Constants)
	local heroConfig = getEnemyHeroConfig(Constants)
	if heroConfig and heroConfig.MaxHealth then
		return heroConfig.MaxHealth
			+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.Heroes.MaxHealthPerLevel
	end

	return Constants.EnemyHero.MaxHealth
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.MaxHealthPerLevel
end

local function getScaledAttackDamage(Constants)
	local heroConfig = getEnemyHeroConfig(Constants)
	if heroConfig and heroConfig.BasicAttackDamage then
		return heroConfig.BasicAttackDamage
			+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.Heroes.BasicAttackDamagePerLevel
	end

	return Constants.EnemyHero.AttackDamage
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.AttackDamagePerLevel
end

local function getScaledAbilityDamage(Constants)
	local abilityRules = getEnemyHeroAbilityRules(Constants)
	if abilityRules and abilityRules.Damage then
		return abilityRules.Damage
			+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.Heroes.AbilityDamagePerLevel
	end

	return Constants.EnemyHero.AbilityDamage
		+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.EnemyHero.AbilityDamagePerLevel
end

local function getScaledAbilityDamageForRules(Constants, abilityRules)
	if abilityRules and abilityRules.Damage then
		return abilityRules.Damage
			+ math.max(getCurrentLevel(Constants) - 1, 0) * Constants.Heroes.AbilityDamagePerLevel
	end

	return getScaledAbilityDamage(Constants)
end

local function getAttackRange(Constants)
	local heroConfig = getEnemyHeroConfig(Constants)
	if heroConfig and heroConfig.AttackStyle == Constants.AttackStyles.Ranged then
		local qRules = heroConfig.Abilities and heroConfig.Abilities[Constants.AbilityKeys.Q]
		if qRules and qRules.CastRange then
			return qRules.CastRange
		end
	end

	return (heroConfig and heroConfig.BasicAttackRange) or Constants.EnemyHero.AttackRange
end

local function getAttackHoldRange(Constants)
	local heroConfig = getEnemyHeroConfig(Constants)
	local attackRange = getAttackRange(Constants)
	if heroConfig and heroConfig.AttackStyle == Constants.AttackStyles.Ranged then
		return math.max(attackRange * 0.65, 12)
	end

	return attackRange
end

local function getAttackCooldown(Constants)
	return Constants.EnemyHero.AttackCooldown or Constants.Heroes.BasicAttackCooldown
end

local function getMaxCombatRange(Constants)
	local maxRange = getAttackRange(Constants)
	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
		if abilityRange > maxRange then
			maxRange = abilityRange
		end
	end
	return maxRange
end

local function getAbilityCastRange(Constants)
	local abilityRules, abilityKey = getEnemyHeroAbilityRules(Constants)
	if not abilityRules then
		return Constants.EnemyHero.AbilityRange
	end

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		return abilityRules.CastRange or Constants.EnemyHero.AbilityRange
	end

	if abilityRules.Type == Constants.AbilityTypes.AoeStun then
		return abilityRules.Radius or Constants.EnemyHero.AbilityRange
	end

	if abilityRules.Type == Constants.AbilityTypes.Dash then
		return abilityRules.DashDistance or Constants.EnemyHero.AbilityRange
	end

	if abilityKey == Constants.AbilityKeys.R then
		return abilityRules.CastRange or Constants.EnemyHero.AbilityRange
	end

	return Constants.EnemyHero.AbilityRange
end

function getAbilityCastRangeForKey(Constants, abilityKey)
	local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	if not abilityRules then
		return Constants.EnemyHero.AbilityRange
	end

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		return abilityRules.CastRange or Constants.EnemyHero.AbilityRange
	end

	if abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		if visual then
			return (visual.StepDistance * visual.StepCount)
		end
	end

	if abilityRules.Type == Constants.AbilityTypes.AoeStun then
		return abilityRules.Radius or Constants.EnemyHero.AbilityRange
	end

	return Constants.EnemyHero.AbilityRange
end

local function getAbilityCooldown(Constants)
	local abilityRules = getEnemyHeroAbilityRules(Constants)
	if abilityRules and abilityRules.CooldownTime then
		return abilityRules.CooldownTime
	end

	return Constants.EnemyHero.AbilityCooldown
end

local function getAbilityCooldownForKey(Constants, abilityKey)
	local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	if abilityRules and abilityRules.CooldownTime then
		return abilityRules.CooldownTime
	end

	return Constants.EnemyHero.AbilityCooldown
end

function getEnemyHeroCombatAbilityKeys(Constants)
	local keys = {}
	for _, abilityKey in Constants.AbilityKeys do
		if abilityKey ~= Constants.AbilityKeys.R then
			local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
			if abilityRules then
				local abilityType = abilityRules.Type
				if abilityType == Constants.AbilityTypes.TargetedSingle
					or abilityType == Constants.AbilityTypes.ProjectilePierceAoe
					or abilityType == Constants.AbilityTypes.AoeStun
				then
					table.insert(keys, abilityKey)
				end
			end
		end
	end

	return keys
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
		local heroConfig = getEnemyHeroConfig(Constants)
		local displayName = heroConfig and heroConfig.DisplayName or "EnemyHero"
		levelLabel.Text = ("%s Lv.%d"):format(displayName, getCurrentLevel(Constants))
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

local function getClosestLivingRedMinion(Constants, position, range)
	local minionFolder = getMinionFolder(Constants)
	if not minionFolder then
		return nil
	end

	local bestMinion = nil
	local bestDistance = math.huge

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == Constants.Minions.RedName then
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

local function tryUseAbility(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart, abilityKey)
	local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	if not abilityRules then
		return false
	end

	local direction, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)
	local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
	if distance > abilityRange then
		return false
	end

	heroPart.Color = Constants.EnemyHero.AbilityFlashColor
	local damage = getScaledAbilityDamageForRules(Constants, abilityRules)
	local willKill = targetHumanoid.Health <= damage

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		HeroService.ApplyDamage(Constants, targetHumanoid, damage)
	elseif abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		HeroService.ApplyDamage(Constants, targetHumanoid, damage)
	elseif abilityRules.Type == Constants.AbilityTypes.AoeStun then
		HeroService.ApplyDamage(Constants, targetHumanoid, damage)
		local targetPlayer = Players:GetPlayerFromCharacter(targetHumanoid.Parent)
		if targetPlayer then
			HeroService.ApplyStun(Constants, targetPlayer, abilityRules.StunDuration or 1.5)
		end
	else
		HeroService.ApplyDamage(Constants, targetHumanoid, damage)
	end

	if willKill then
		awardExperience(Constants, Constants.EnemyHero.HeroKillExperience)
	end
	if TowerService then
		TowerService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	if BaseService then
		BaseService.NotifyEnemyHeroAttackedHero(Constants, heroPart)
	end
	print(("EnemyHero used %s on player"):format(abilityKey))
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = Constants.EnemyHero.Color
		end
	end)
	return true
end

local function tryUseBasicAttack(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart)
	local _, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)
	if distance > getAttackRange(Constants) then
		return false
	end

	heroPart.Color = Constants.EnemyHero.HitColor
	playBasicAttackFx(Constants, heroPart, targetRootPart)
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

local function tryUseBasicAttackAgainstMinion(Constants, heroPart, targetMinion)
	local _, distance = getPlanarDirection(heroPart.Position, targetMinion.Position)
	if distance > getAttackRange(Constants) then
		return false
	end

	heroPart.Color = Constants.EnemyHero.HitColor
	playBasicAttackFx(Constants, heroPart, targetMinion)
	local minionService = getMinionService()
	if minionService then
		minionService.ApplyDamage(Constants, targetMinion, getScaledAttackDamage(Constants))
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = Constants.EnemyHero.Color
		end
	end)
	return true
end

local function tryUseAbilityAgainstMinion(Constants, heroPart, targetMinion, abilityKey)
	local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	local minionService = getMinionService()
	if not abilityRules or not minionService then
		return false
	end

	local direction, distance = getPlanarDirection(heroPart.Position, targetMinion.Position)
	local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
	if distance > abilityRange then
		return false
	end

	heroPart.Color = Constants.EnemyHero.AbilityFlashColor
	local damage = getScaledAbilityDamageForRules(Constants, abilityRules)

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		minionService.ApplyDamage(Constants, targetMinion, damage)
	elseif abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		minionService.ApplyDamage(Constants, targetMinion, damage)
	elseif abilityRules.Type == Constants.AbilityTypes.AoeStun then
		if distance <= (abilityRules.Radius or 12) then
			minionService.ApplyDamage(Constants, targetMinion, damage)
		end
	else
		minionService.ApplyDamage(Constants, targetMinion, damage)
	end

	print(("EnemyHero used %s on minion %s"):format(abilityKey, targetMinion.Name))

	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = Constants.EnemyHero.Color
		end
	end)
	return true
end

local function executePushCombatBehavior(Constants, heroPart, targetMinion, lastAttackTime, lastAbilityTimes)
	if not targetMinion or not targetMinion.Parent or (targetMinion:GetAttribute("Health") or 0) <= 0 then
		return lastAttackTime, lastAbilityTimes, false
	end

	local now = os.clock()
	local _, distance = getPlanarDirection(heroPart.Position, targetMinion.Position)
	local planarTarget = Vector3.new(targetMinion.Position.X, heroPart.Position.Y, targetMinion.Position.Z)
	if (planarTarget - heroPart.Position).Magnitude > 0.05 then
		heroPart.CFrame = CFrame.lookAt(heroPart.Position, planarTarget) * CFrame.Angles(0, 0, math.rad(90))
	end

	local hasReadyAbility = false

	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
		local abilityCooldown = getAbilityCooldownForKey(Constants, abilityKey)
		local lastAbilityTime = lastAbilityTimes[abilityKey] or 0
		if now - lastAbilityTime >= abilityCooldown then
			hasReadyAbility = true
			if distance <= abilityRange and tryUseAbilityAgainstMinion(Constants, heroPart, targetMinion, abilityKey) then
				lastAbilityTimes[abilityKey] = now
				return lastAttackTime, lastAbilityTimes, true
			end
		end
	end

	if hasReadyAbility then
		moveToward(Constants, heroPart, targetMinion.Position)
		return lastAttackTime, lastAbilityTimes, true
	end

	if distance <= getAttackRange(Constants) and now - lastAttackTime >= getAttackCooldown(Constants) then
		if tryUseBasicAttackAgainstMinion(Constants, heroPart, targetMinion) then
			return now, lastAbilityTimes, true
		end
	end

	local holdRange = getAttackHoldRange(Constants)
	local pushHoldRange = math.max(10, holdRange * 0.7)
	if distance > pushHoldRange then
		moveToward(Constants, heroPart, targetMinion.Position)
	end

	return lastAttackTime, lastAbilityTimes, true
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

local function executeFightBehavior(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart, lastAttackTime, lastAbilityTimes)
	if not targetHumanoid or not targetRootPart then
		return lastAttackTime, lastAbilityTimes
	end

	local now = os.clock()
	local _, distance = getPlanarDirection(heroPart.Position, targetRootPart.Position)
	local planarTarget = Vector3.new(targetRootPart.Position.X, heroPart.Position.Y, targetRootPart.Position.Z)
	if (planarTarget - heroPart.Position).Magnitude > 0.05 then
		heroPart.CFrame = CFrame.lookAt(heroPart.Position, planarTarget) * CFrame.Angles(0, 0, math.rad(90))
	end

	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
		local abilityCooldown = getAbilityCooldownForKey(Constants, abilityKey)
		local lastAbilityTime = lastAbilityTimes[abilityKey] or 0
		if distance <= abilityRange and now - lastAbilityTime >= abilityCooldown then
			if tryUseAbility(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart, abilityKey) then
				lastAbilityTimes[abilityKey] = now
				return lastAttackTime, lastAbilityTimes
			end
		end
	end

	if distance <= getAttackRange(Constants) and now - lastAttackTime >= getAttackCooldown(Constants) then
		if tryUseBasicAttack(Constants, HeroService, TowerService, heroPart, targetHumanoid, targetRootPart) then
			return now, lastAbilityTimes
		end
	end

	-- Ranged heroes should still creep closer before fully committing to stand-still attacks.
	if distance > getAttackHoldRange(Constants) then
		moveToward(Constants, heroPart, targetRootPart.Position)
	end
	return lastAttackTime, lastAbilityTimes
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

local function executePushBehavior(Constants, heroPart, lastAttackTime, lastAbilityTimes)
	local now = os.clock()
	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityCooldown = getAbilityCooldownForKey(Constants, abilityKey)
		local lastAbilityTime = lastAbilityTimes[abilityKey] or 0
		if now - lastAbilityTime >= abilityCooldown then
			local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
			local inRangeMinion = getClosestLivingRedMinion(Constants, heroPart.Position, abilityRange)
			if inRangeMinion and tryUseAbilityAgainstMinion(Constants, heroPart, inRangeMinion, abilityKey) then
				lastAbilityTimes[abilityKey] = now
				return lastAttackTime, lastAbilityTimes
			end
		end
	end

	local pushSearchRange = Constants.EnemyHero.AI.FollowWaveRange + getMaxCombatRange(Constants)
	local redMinion = getClosestLivingRedMinion(
		Constants,
		heroPart.Position,
		pushSearchRange
	)
	if redMinion then
		return executePushCombatBehavior(Constants, heroPart, redMinion, lastAttackTime, lastAbilityTimes)
	end

	local followMinion = getClosestLivingBlueMinion(Constants, heroPart.Position, Constants.EnemyHero.AI.FollowWaveRange)
	if followMinion then
		moveToward(Constants, heroPart, followMinion.Position)
		return lastAttackTime, lastAbilityTimes
	end

	local objective = getRedPushObjective(Constants)
	if objective then
		local _, distance = getPlanarDirection(heroPart.Position, objective.Position)
		if distance > Constants.EnemyHero.AI.ObjectiveArriveRange then
			moveToward(Constants, heroPart, objective.Position)
		end
	end

	return lastAttackTime, lastAbilityTimes
end

local function tryHealAtBlueSpawn(Constants, heroPart)
	local spawnPart = getSpawnPart(Constants)
	if not spawnPart or not heroPart or not heroPart.Parent then
		return
	end

	local distanceToSpawn = getPlanarDistance(heroPart.Position, spawnPart.Position)
	if not isWithinSpawnHealZone(heroPart.Position, spawnPart, Constants.EnemyHero.SpawnHealRadius or 12) then
		return
	end

	local maxHealth = getScaledMaxHealth(Constants)
	heroPart:SetAttribute("MaxHealth", maxHealth)
	heroPart:SetAttribute("Health", maxHealth)
	heroPart.Color = Constants.EnemyHero.Color
	heroPart.Transparency = 0
	updateHealthBar(Constants, heroPart)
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
		local lastAbilityTimes = {}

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
				lastAttackTime, lastAbilityTimes = executeFightBehavior(
					Constants,
					HeroService,
					TowerService,
					heroPart,
					targetHumanoid,
					targetRootPart,
					lastAttackTime,
					lastAbilityTimes
				)
			elseif nextState == "Retreat" then
				executeRetreatBehavior(Constants, heroPart)
			else
				cancelRecall()
				lastAttackTime, lastAbilityTimes = executePushBehavior(Constants, heroPart, lastAttackTime, lastAbilityTimes)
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

function EnemyHeroService.BindDependencies(HeroService, TowerService, MinionService)
	heroServiceRef = HeroService
	towerServiceRef = TowerService
	minionServiceRef = MinionService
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
