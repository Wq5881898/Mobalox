local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local HeroService = {}

local started = false
local deadPlayers = {}
local heroHealthGuiByRoot = {}
local regenStateByHumanoid = {}
local recallTokensByPlayer = {}
local ultimateTokensByPlayer = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local baseServiceModule = gameFolder and (
	gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")
)
local BaseService = baseServiceModule and require(baseServiceModule) or nil

local function getSpawnPart(Constants)
	local heroConfig = Constants.Heroes
	local spawnFolder = Workspace:FindFirstChild(heroConfig.SpawnFolderName)
	if not spawnFolder then
		return nil
	end

	return spawnFolder:FindFirstChild(heroConfig.SpawnPartName)
end

local function getHeroArchetypeName(player, Constants)
	if not player then
		return Constants.Heroes.DefaultArchetype
	end

	local archetypeName = player:GetAttribute("HeroArchetype")
	if archetypeName and Constants.HeroArchetypes[archetypeName] then
		return archetypeName
	end

	return Constants.Heroes.DefaultArchetype
end

local function getHeroConfig(Constants, player)
	return Constants.HeroArchetypes[getHeroArchetypeName(player, Constants)]
		or Constants.HeroArchetypes[Constants.Heroes.DefaultArchetype]
end

local function getAbilityRules(Constants, player, abilityKey)
	local heroConfig = getHeroConfig(Constants, player)
	return heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey] or nil
end

local function getHeroLevel(player, Constants)
	return player:GetAttribute("HeroLevel") or Constants.Heroes.StartingLevel
end

local function getHeroExperience(player, Constants)
	return player:GetAttribute("HeroExperience") or Constants.Heroes.StartingExperience
end

local function getExperienceToNextLevel(player, Constants)
	return player:GetAttribute("HeroExperienceToNextLevel") or Constants.Heroes.ExperienceToNextLevel
end

local function getAbilityLevel(player, abilityKey)
	return player:GetAttribute("AbilityLevel_" .. abilityKey) or 1
end

local function isAbilityUnlocked(Constants, player, abilityKey)
	if abilityKey ~= Constants.AbilityKeys.R then
		return true
	end

	return getHeroLevel(player, Constants) >= 5
end

local function syncUltimateUnlock(Constants, player)
	if not player then
		return
	end

	if not isAbilityUnlocked(Constants, player, Constants.AbilityKeys.R) then
		return
	end

	local hasAbilityRules = getAbilityRules(Constants, player, Constants.AbilityKeys.R) ~= nil
	if not hasAbilityRules then
		return
	end

	if (player:GetAttribute("AbilityLevel_" .. Constants.AbilityKeys.R) or 0) <= 0 then
		player:SetAttribute("AbilityLevel_" .. Constants.AbilityKeys.R, 1)
	end
end

local function getScaledMaxHealth(Constants, heroConfig, level)
	return (heroConfig.MaxHealth or Constants.Heroes.MaxHealth)
		+ math.max(level - 1, 0) * Constants.Heroes.MaxHealthPerLevel
end

local function getScaledBasicAttackDamage(Constants, heroConfig, level)
	return (heroConfig.BasicAttackDamage or Constants.Heroes.BasicAttackDamage)
		+ math.max(level - 1, 0) * Constants.Heroes.BasicAttackDamagePerLevel
end

local function getScaledAbilityDamage(Constants, baseDamage, level)
	return baseDamage + math.max(level - 1, 0) * Constants.Heroes.AbilityDamagePerLevel
end

local function getResolvedBasicAttackRange(Constants, player)
	local heroConfig = getHeroConfig(Constants, player)
	if not heroConfig then
		return Constants.Heroes.BasicAttackRange
	end

	if heroConfig.AttackStyle == Constants.AttackStyles.Ranged then
		local qRules = heroConfig.Abilities and heroConfig.Abilities[Constants.AbilityKeys.Q]
		if qRules and qRules.CastRange then
			return qRules.CastRange
		end
	end

	return heroConfig.BasicAttackRange or Constants.Heroes.BasicAttackRange
end

local function initializeProgressionAttributes(Constants, player)
	if player:GetAttribute("HeroArchetype") == nil then
		player:SetAttribute("HeroArchetype", Constants.Heroes.DefaultArchetype)
	end

	if player:GetAttribute("HeroSelectionEndsAt") == nil then
		player:SetAttribute("HeroSelectionEndsAt", Workspace:GetServerTimeNow() + Constants.Heroes.HeroSelectionDuration)
	end

	if player:GetAttribute("HeroSelectionLocked") == nil then
		player:SetAttribute("HeroSelectionLocked", false)
	end

	if player:GetAttribute("HeroLevel") == nil then
		player:SetAttribute("HeroLevel", Constants.Heroes.StartingLevel)
	end

	if player:GetAttribute("HeroExperience") == nil then
		player:SetAttribute("HeroExperience", Constants.Heroes.StartingExperience)
	end

	if player:GetAttribute("HeroExperienceToNextLevel") == nil then
		player:SetAttribute("HeroExperienceToNextLevel", Constants.Heroes.ExperienceToNextLevel)
	end

	if player:GetAttribute("HeroSkillPoints") == nil then
		player:SetAttribute("HeroSkillPoints", 0)
	end

	if player:GetAttribute("HeroKills") == nil then
		player:SetAttribute("HeroKills", 0)
	end

	if player:GetAttribute("HeroDeaths") == nil then
		player:SetAttribute("HeroDeaths", 0)
	end

	if player:GetAttribute("HeroAssists") == nil then
		player:SetAttribute("HeroAssists", 0)
	end

	for _, abilityKey in Constants.AbilityKeys do
		local attributeName = "AbilityLevel_" .. abilityKey
		if player:GetAttribute(attributeName) == nil then
			player:SetAttribute(attributeName, abilityKey == Constants.AbilityKeys.R and 0 or 1)
		end

		local cooldownEndAttribute = "CooldownEnd_" .. abilityKey
		if player:GetAttribute(cooldownEndAttribute) == nil then
			player:SetAttribute(cooldownEndAttribute, 0)
		end
	end

	if player:GetAttribute("RespawnCountdown") == nil then
		player:SetAttribute("RespawnCountdown", 0)
	end

	if player:GetAttribute("RecallCountdown") == nil then
		player:SetAttribute("RecallCountdown", 0)
	end

	if player:GetAttribute("IsRecalling") == nil then
		player:SetAttribute("IsRecalling", false)
	end

	if player:GetAttribute("OrcUltimateActive") == nil then
		player:SetAttribute("OrcUltimateActive", false)
	end

	if player:GetAttribute("UltimateEndTime") == nil then
		player:SetAttribute("UltimateEndTime", 0)
	end

	if player:GetAttribute("StunnedUntil") == nil then
		player:SetAttribute("StunnedUntil", 0)
	end
end

local function getCharacterParts(character)
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	return humanoid, rootPart
end

local function getPlanarDistance(a, b)
	local planarA = Vector2.new(a.X, a.Z)
	local planarB = Vector2.new(b.X, b.Z)
	return (planarA - planarB).Magnitude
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

local function disableJump(humanoid)
	if not humanoid then
		return
	end

	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
end

local function applyCharacterScale(character, scaleMultiplier)
	if not character then
		return
	end

	pcall(function()
		character:ScaleTo(scaleMultiplier)
	end)
end

local function ensureHeroHealthBar(Constants, rootPart)
	local existingGui = heroHealthGuiByRoot[rootPart]
	if existingGui and existingGui.Parent then
		return existingGui
	end

	local heroConfig = Constants.Heroes
	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Name = "HeroHealthBillboard"
	billboardGui.Size = UDim2.fromOffset(heroConfig.HealthBarSize.X, heroConfig.HealthBarSize.Y + 20)
	billboardGui.StudsOffset = heroConfig.HealthBarOffset
	billboardGui.AlwaysOnTop = true
	billboardGui.Parent = rootPart

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 0, Constants.Heroes.HealthBarSize.Y)
	background.Position = UDim2.new(0, 0, 0, 18)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = billboardGui

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Size = UDim2.new(1, 0, 0, 16)
	levelLabel.Position = UDim2.new(0, 0, 0, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.TextColor3 = Color3.fromRGB(255, 230, 120)
	levelLabel.TextStrokeTransparency = 0
	levelLabel.TextScaled = true
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.Text = "Lv.1"
	levelLabel.Parent = billboardGui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 220, 110)
	fill.BorderSizePixel = 0
	fill.Parent = background

	heroHealthGuiByRoot[rootPart] = billboardGui
	return billboardGui
end

local function removeHeroHealthBar(rootPart)
	local existingGui = heroHealthGuiByRoot[rootPart]
	if existingGui and existingGui.Parent then
		existingGui:Destroy()
	end
	heroHealthGuiByRoot[rootPart] = nil
end

local function updateHeroHealthBar(Constants, humanoid, rootPart)
	local maxHealth = humanoid.MaxHealth > 0 and humanoid.MaxHealth or 1
	local ratio = math.clamp(humanoid.Health / maxHealth, 0, 1)
	local billboardGui = ensureHeroHealthBar(Constants, rootPart)
	local player = Players:GetPlayerFromCharacter(rootPart.Parent)
	local heroConfig = getHeroConfig(Constants, player)
	local background = billboardGui:FindFirstChild("Background")
	local fill = background and background:FindFirstChild("Fill")
	local levelLabel = billboardGui:FindFirstChild("LevelLabel")
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	if levelLabel and player then
		levelLabel.Text = ("%s Lv.%d")
			:format(heroConfig.DisplayName or getHeroArchetypeName(player, Constants), getHeroLevel(player, Constants))
	end
end

local function clearRegenState(humanoid)
	regenStateByHumanoid[humanoid] = nil
end

local function recordRecentDamage(humanoid)
	local state = regenStateByHumanoid[humanoid]
	if not state then
		state = {}
		regenStateByHumanoid[humanoid] = state
	end
	state.lastDamageTime = os.clock()
end

local function startRegenLoop(Constants, humanoid, rootPart)
	local state = regenStateByHumanoid[humanoid]
	if state and state.loopStarted then
		return
	end

	if not state then
		state = {}
		regenStateByHumanoid[humanoid] = state
	end
	state.loopStarted = true
	state.lastDamageTime = os.clock()

	task.spawn(function()
		while humanoid.Parent and rootPart.Parent do
			if humanoid.Health <= 0 then
				break
			end

			local currentState = regenStateByHumanoid[humanoid]
			if not currentState then
				break
			end

			local player = Players:GetPlayerFromCharacter(rootPart.Parent)
			local spawnPart = getSpawnPart(Constants)
			if player and spawnPart then
				if isWithinSpawnHealZone(rootPart.Position, spawnPart, Constants.Heroes.SpawnHealRadius or 12) then
					humanoid.Health = humanoid.MaxHealth
					updateHeroHealthBar(Constants, humanoid, rootPart)
				end
			end

			local sinceDamage = os.clock() - (currentState.lastDamageTime or 0)
			if sinceDamage >= Constants.Heroes.HealthRegenDelay and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(
					humanoid.Health + (Constants.Heroes.HealthRegenPerSecond * 0.2),
					humanoid.MaxHealth
				)
				updateHeroHealthBar(Constants, humanoid, rootPart)
			end

			task.wait(0.2)
		end

		clearRegenState(humanoid)
	end)
end

local function moveCharacterToSpawn(Constants, character)
	local _, rootPart = getCharacterParts(character)
	local spawnPart = getSpawnPart(Constants)
	if not rootPart or not spawnPart then
		return
	end

	rootPart.CFrame = spawnPart.CFrame + Vector3.new(0, 4, 0)
end

local function onHeroDied(Constants, player)
	if deadPlayers[player] then
		return
	end

	if BaseService and BaseService.IsMatchEnded() then
		player:SetAttribute("RespawnCountdown", 0)
		return
	end

	deadPlayers[player] = true
	print(player.Name .. " died")
	HeroService.CancelRecall(player)
	HeroService.RecordDeath(player)

	player:SetAttribute("RespawnCountdown", Constants.Heroes.RespawnDelay)
	task.spawn(function()
		for remaining = Constants.Heroes.RespawnDelay - 1, 0, -1 do
			task.wait(1)
			if not player.Parent or not deadPlayers[player] then
				return
			end
			player:SetAttribute("RespawnCountdown", remaining)
		end
	end)

	task.delay(Constants.Heroes.RespawnDelay, function()
		if not player.Parent then
			deadPlayers[player] = nil
			return
		end

		if BaseService and BaseService.IsMatchEnded() then
			player:SetAttribute("RespawnCountdown", 0)
			deadPlayers[player] = nil
			return
		end

		player:SetAttribute("RespawnCountdown", 0)
		player:LoadCharacter()
		deadPlayers[player] = nil
	end)
end

local function setupCharacter(Constants, player, character)
	local humanoid, rootPart = getCharacterParts(character)
	if not humanoid or not rootPart then
		return
	end

	local defaultHealthScript = character:FindFirstChild("Health")
	if defaultHealthScript and (defaultHealthScript:IsA("Script") or defaultHealthScript:IsA("LocalScript")) then
		defaultHealthScript:Destroy()
	end

	initializeProgressionAttributes(Constants, player)

	local heroConfig = getHeroConfig(Constants, player)
	local level = getHeroLevel(player, Constants)
	local scaledMaxHealth = getScaledMaxHealth(Constants, heroConfig, level)
	ultimateTokensByPlayer[player] = nil

	humanoid.MaxHealth = scaledMaxHealth
	humanoid.Health = scaledMaxHealth
	humanoid.WalkSpeed = heroConfig.WalkSpeed or Constants.Heroes.AliveWalkSpeed
	disableJump(humanoid)
	player:SetAttribute("RespawnCountdown", 0)
	player:SetAttribute("RecallCountdown", 0)
	player:SetAttribute("IsRecalling", false)
	player:SetAttribute("OrcUltimateActive", false)
	player:SetAttribute("UltimateEndTime", 0)
	player:SetAttribute("StunnedUntil", 0)
	applyCharacterScale(character, 1)

	ensureHeroHealthBar(Constants, rootPart)
	updateHeroHealthBar(Constants, humanoid, rootPart)
	moveCharacterToSpawn(Constants, character)
	startRegenLoop(Constants, humanoid, rootPart)

	local lastObservedHealth = humanoid.Health
	humanoid.HealthChanged:Connect(function()
		if humanoid.Health < lastObservedHealth then
			recordRecentDamage(humanoid)
		end
		lastObservedHealth = humanoid.Health
		if rootPart.Parent then
			updateHeroHealthBar(Constants, humanoid, rootPart)
		end
	end)

	humanoid.Died:Connect(function()
		clearRegenState(humanoid)
		removeHeroHealthBar(rootPart)
		onHeroDied(Constants, player)
	end)
end

function HeroService.Start(Constants)
	if started then
		return
	end

	started = true

	Players.PlayerAdded:Connect(function(player)
		initializeProgressionAttributes(Constants, player)

		player.CharacterAdded:Connect(function(character)
			setupCharacter(Constants, player, character)
		end)

		if player.Character then
			setupCharacter(Constants, player, player.Character)
		end
	end)

	for _, player in Players:GetPlayers() do
		initializeProgressionAttributes(Constants, player)

		player.CharacterAdded:Connect(function(character)
			setupCharacter(Constants, player, character)
		end)

		if player.Character then
			setupCharacter(Constants, player, player.Character)
		end
	end
end

function HeroService.GetPlayerFromRootPart(rootPart)
	if not rootPart or rootPart.Name ~= "HumanoidRootPart" then
		return nil
	end

	local character = rootPart.Parent
	if not character then
		return nil
	end

	return Players:GetPlayerFromCharacter(character)
end

function HeroService.GetHeroArchetypeName(Constants, player)
	return getHeroArchetypeName(player, Constants)
end

function HeroService.GetHeroConfig(Constants, player)
	return getHeroConfig(Constants, player)
end

function HeroService.GetAbilityRules(Constants, player, abilityKey)
	return getAbilityRules(Constants, player, abilityKey)
end

function HeroService.IsAbilityUnlocked(Constants, player, abilityKey)
	return isAbilityUnlocked(Constants, player, abilityKey)
end

function HeroService.GetClosestLivingHero(range, towerPosition)
	local closestPlayer = nil
	local closestHumanoid = nil
	local closestRootPart = nil
	local closestDistance = range

	for _, player in Players:GetPlayers() do
		local humanoid, rootPart = getCharacterParts(player.Character)
		if humanoid and rootPart and humanoid.Health > 0 then
			local planarA = Vector2.new(rootPart.Position.X, rootPart.Position.Z)
			local planarB = Vector2.new(towerPosition.X, towerPosition.Z)
			local distance = (planarA - planarB).Magnitude
			if distance <= closestDistance then
				closestDistance = distance
				closestPlayer = player
				closestHumanoid = humanoid
				closestRootPart = rootPart
			end
		end
	end

	return closestPlayer, closestHumanoid, closestRootPart
end

function HeroService.GetLivingHeroesInRange(range, towerPosition)
	local heroes = {}

	for _, player in Players:GetPlayers() do
		local humanoid, rootPart = getCharacterParts(player.Character)
		if humanoid and rootPart and humanoid.Health > 0 then
			local distance = getPlanarDistance(rootPart.Position, towerPosition)
			if distance <= range then
				table.insert(heroes, {
					player = player,
					humanoid = humanoid,
					rootPart = rootPart,
					distance = distance,
				})
			end
		end
	end

	return heroes
end

function HeroService.ApplyDamage(_Constants, humanoid, damage)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		HeroService.CancelRecall(player)
	end

	humanoid:TakeDamage(damage)
	return true
end

function HeroService.ApplyStun(Constants, player, duration)
	if not player or duration <= 0 then
		return false
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local heroConfig = getHeroConfig(Constants, player)
	local stunEndTime = Workspace:GetServerTimeNow() + duration
	player:SetAttribute("StunnedUntil", stunEndTime)
	HeroService.CancelRecall(player)
	humanoid.WalkSpeed = 0

	task.delay(duration, function()
		if not player.Parent then
			return
		end

		local currentCharacter = player.Character
		local currentHumanoid = currentCharacter and currentCharacter:FindFirstChildOfClass("Humanoid")
		if not currentHumanoid or currentHumanoid.Health <= 0 then
			return
		end

		if (player:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow() then
			return
		end

		currentHumanoid.WalkSpeed = heroConfig.WalkSpeed or Constants.Heroes.AliveWalkSpeed
	end)

	return true
end

function HeroService.CancelRecall(player)
	if not player then
		return
	end

	recallTokensByPlayer[player] = nil
	player:SetAttribute("IsRecalling", false)
	player:SetAttribute("RecallCountdown", 0)
end

function HeroService.StartRecall(Constants, player)
	if not player or deadPlayers[player] then
		return false, "dead"
	end

	if BaseService and BaseService.IsMatchEnded() then
		return false, "match_ended"
	end

	local character = player.Character
	local humanoid, rootPart = getCharacterParts(character)
	if not humanoid or not rootPart or humanoid.Health <= 0 then
		return false, "invalid_character"
	end

	local token = tostring(os.clock())
	recallTokensByPlayer[player] = token
	player:SetAttribute("IsRecalling", true)
	player:SetAttribute("RecallCountdown", Constants.Heroes.RecallDuration)

	task.spawn(function()
		for remaining = Constants.Heroes.RecallDuration - 1, 0, -1 do
			task.wait(1)
			if recallTokensByPlayer[player] ~= token then
				return
			end
			player:SetAttribute("RecallCountdown", remaining)
		end
	end)

	task.delay(Constants.Heroes.RecallDuration, function()
		if recallTokensByPlayer[player] ~= token then
			return
		end

		recallTokensByPlayer[player] = nil
		player:SetAttribute("IsRecalling", false)
		player:SetAttribute("RecallCountdown", 0)

		local activeCharacter = player.Character
		local activeHumanoid, activeRootPart = getCharacterParts(activeCharacter)
		if not activeHumanoid or not activeRootPart or activeHumanoid.Health <= 0 then
			return
		end

		local spawnPart = getSpawnPart(Constants)
		if not spawnPart then
			return
		end

		activeRootPart.CFrame = spawnPart.CFrame + Vector3.new(0, 4, 0)
		activeHumanoid.Health = activeHumanoid.MaxHealth
	end)

	return true, "ok"
end

function HeroService.GetBasicAttackDamage(Constants, player)
	if not player then
		return Constants.Heroes.BasicAttackDamage
	end

	local heroConfig = getHeroConfig(Constants, player)
	return getScaledBasicAttackDamage(Constants, heroConfig, getHeroLevel(player, Constants))
end

function HeroService.GetAbilityDamage(Constants, player, abilityKey, baseDamage)
	if not player then
		return baseDamage
	end

	local heroScaled = getScaledAbilityDamage(Constants, baseDamage, getHeroLevel(player, Constants))
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local abilityLevel = getAbilityLevel(player, abilityKey)
	local abilityBonus = 0
	if abilityRules then
		abilityBonus = math.max(abilityLevel - 1, 0) * (abilityRules.DamagePerLevel or 0)
	end

	return heroScaled + abilityBonus
end

function HeroService.GetAbilityLevel(_Constants, player, abilityKey)
	if not player then
		return 1
	end

	return getAbilityLevel(player, abilityKey)
end

function HeroService.GetSkillPoints(player)
	if not player then
		return 0
	end

	return player:GetAttribute("HeroSkillPoints") or 0
end

function HeroService.TryUpgradeAbility(Constants, player, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	if not player or not abilityRules then
		return false, "invalid_ability"
	end

	if not isAbilityUnlocked(Constants, player, abilityKey) then
		return false, "ability_locked"
	end

	initializeProgressionAttributes(Constants, player)

	local currentLevel = getAbilityLevel(player, abilityKey)
	if currentLevel >= (abilityRules.MaxLevel or 5) then
		return false, "max_level"
	end

	local currentPoints = HeroService.GetSkillPoints(player)
	if currentPoints <= 0 then
		return false, "no_skill_points"
	end

	player:SetAttribute("HeroSkillPoints", currentPoints - 1)
	player:SetAttribute("AbilityLevel_" .. abilityKey, currentLevel + 1)
	print(("%s upgraded %s to level %d"):format(player.Name, abilityKey, currentLevel + 1))
	return true, "ok"
end

function HeroService.AwardExperience(Constants, player, amount)
	if not player or amount <= 0 then
		return false
	end

	initializeProgressionAttributes(Constants, player)

	local currentXp = getHeroExperience(player, Constants) + amount
	local currentLevel = getHeroLevel(player, Constants)
	local xpToNext = getExperienceToNextLevel(player, Constants)
	local leveledUp = false

	while currentXp >= xpToNext do
		currentXp -= xpToNext
		currentLevel += 1
		xpToNext = math.floor(xpToNext * 1.25)
		leveledUp = true
		player:SetAttribute(
			"HeroSkillPoints",
			(player:GetAttribute("HeroSkillPoints") or 0) + Constants.Heroes.SkillPointsPerLevel
		)
	end

	player:SetAttribute("HeroExperience", currentXp)
	player:SetAttribute("HeroLevel", currentLevel)
	player:SetAttribute("HeroExperienceToNextLevel", xpToNext)
	syncUltimateUnlock(Constants, player)

	if leveledUp and player.Character then
		local humanoid, rootPart = getCharacterParts(player.Character)
		if humanoid and rootPart then
			local heroConfig = getHeroConfig(Constants, player)
			local scaledMaxHealth = getScaledMaxHealth(Constants, heroConfig, currentLevel)
			local currentHealth = humanoid.Health
			humanoid.MaxHealth = scaledMaxHealth
			humanoid.Health = math.min(currentHealth, scaledMaxHealth)
			updateHeroHealthBar(Constants, humanoid, rootPart)
		end
		print(("%s leveled up to %d"):format(player.Name, currentLevel))
	end

	return leveledUp
end

function HeroService.AwardExperienceToNearbyHeroes(Constants, position, amount)
	if not position or amount <= 0 then
		return
	end

	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants.Heroes.ExperienceShareRange, position) do
		HeroService.AwardExperience(Constants, heroInfo.player, amount)
	end
end

function HeroService.RecordKill(player)
	if not player then
		return
	end

	player:SetAttribute("HeroKills", (player:GetAttribute("HeroKills") or 0) + 1)
end

function HeroService.RecordDeath(player)
	if not player then
		return
	end

	player:SetAttribute("HeroDeaths", (player:GetAttribute("HeroDeaths") or 0) + 1)
end

function HeroService.RecordAssist(player)
	if not player then
		return
	end

	player:SetAttribute("HeroAssists", (player:GetAttribute("HeroAssists") or 0) + 1)
end

function HeroService.GetBasicAttackTarget(Constants, rootPart)
	if not rootPart then
		return nil
	end

	local ownerPlayer = Players:GetPlayerFromCharacter(rootPart.Parent)
	local range = getResolvedBasicAttackRange(Constants, ownerPlayer)
	local bestHeroTarget = nil
	local bestHeroDistance = math.huge
	local bestStructureTarget = nil
	local bestStructureDistance = math.huge

	local function considerHeroTarget(candidate)
		if not candidate or not candidate:IsA("BasePart") then
			return
		end

		local health = candidate:GetAttribute("Health") or 0
		if health <= 0 then
			return
		end

		local distance = getPlanarDistance(rootPart.Position, candidate.Position)
		if distance <= range and distance < bestHeroDistance then
			bestHeroDistance = distance
			bestHeroTarget = candidate
		end
	end

	local function considerStructureTarget(candidate)
		if not candidate or not candidate:IsA("BasePart") then
			return
		end

		local health = candidate:GetAttribute("Health") or 0
		if health <= 0 then
			return
		end

		local distance = getPlanarDistance(rootPart.Position, candidate.Position)
		if distance <= range and distance < bestStructureDistance then
			bestStructureDistance = distance
			bestStructureTarget = candidate
		end
	end

	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	local enemyHeroFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if enemyHeroFolder then
		local enemyHero = enemyHeroFolder:FindFirstChild(Constants.EnemyHero.Name)
		considerHeroTarget(enemyHero)
	end

	if minionFolder then
		for _, candidate in minionFolder:GetChildren() do
			if candidate:IsA("BasePart") and candidate.Name == Constants.Minions.Name then
				considerStructureTarget(candidate)
			end
		end
	end

	if bestHeroTarget then
		return bestHeroTarget
	end

	local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
	if towerFolder then
		for _, towerName in Constants.Towers.BlueTowerNames or {} do
			local tower = towerFolder:FindFirstChild(towerName)
			considerStructureTarget(tower)
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local blueBase = basesFolder:FindFirstChild(Constants.Bases.BlueBaseName)
		considerStructureTarget(blueBase)
	end

	return bestStructureTarget
end

function HeroService.GetBasicAttackRange(Constants, player)
	return getResolvedBasicAttackRange(Constants, player)
end

function HeroService.IsBasicAttackSplashActive(player)
	return player and player:GetAttribute("OrcUltimateActive") == true
end

function HeroService.GetBasicAttackSplashRadius(Constants, player)
	local heroConfig = getHeroConfig(Constants, player)
	return heroConfig.UltimateAttackSplashRadius or 0
end

function HeroService.ActivateUltimate(Constants, player, duration)
	if not player or not player.Character then
		return false
	end

	local heroConfig = getHeroConfig(Constants, player)
	if getHeroArchetypeName(player, Constants) ~= "OrcWarrior" then
		return false
	end

	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local token = tostring(os.clock())
	ultimateTokensByPlayer[player] = token
	player:SetAttribute("OrcUltimateActive", true)
	player:SetAttribute("UltimateEndTime", Workspace:GetServerTimeNow() + duration)
	local bonusHealth = heroConfig.UltimateBonusHealth or 0
	if bonusHealth > 0 then
		humanoid.MaxHealth += bonusHealth
		humanoid.Health = math.min(humanoid.Health + bonusHealth, humanoid.MaxHealth)
	end
	applyCharacterScale(player.Character, heroConfig.UltimateScaleMultiplier or 2)

	task.delay(duration, function()
		if ultimateTokensByPlayer[player] ~= token then
			return
		end

		ultimateTokensByPlayer[player] = nil
		if not player.Parent then
			return
		end

		player:SetAttribute("OrcUltimateActive", false)
		player:SetAttribute("UltimateEndTime", 0)
		if player.Character then
			local currentHumanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if currentHumanoid and bonusHealth > 0 then
				currentHumanoid.MaxHealth = math.max(currentHumanoid.MaxHealth - bonusHealth, 1)
				currentHumanoid.Health = math.min(currentHumanoid.Health, currentHumanoid.MaxHealth)
			end
			applyCharacterScale(player.Character, 1)
		end
	end)

	return true
end

function HeroService.SetHeroArchetype(Constants, player, archetypeName)
	if not player or not Constants.HeroArchetypes[archetypeName] then
		return false, "invalid_archetype"
	end

	if player:GetAttribute("HeroSelectionLocked") == true then
		return false, "selection_locked"
	end

	if (player:GetAttribute("HeroSelectionEndsAt") or 0) <= Workspace:GetServerTimeNow() then
		return false, "selection_locked"
	end

	initializeProgressionAttributes(Constants, player)
	player:SetAttribute("HeroArchetype", archetypeName)
	player:SetAttribute("HeroSelectionLocked", true)
	player:SetAttribute("OrcUltimateActive", false)
	player:SetAttribute("UltimateEndTime", 0)
	ultimateTokensByPlayer[player] = nil

	for _, abilityKey in Constants.AbilityKeys do
		local levelValue = 0
		if getAbilityRules(Constants, player, abilityKey) then
			if abilityKey == Constants.AbilityKeys.R then
				levelValue = isAbilityUnlocked(Constants, player, abilityKey) and 1 or 0
			else
				levelValue = 1
			end
		end
		player:SetAttribute("AbilityLevel_" .. abilityKey, levelValue)
		player:SetAttribute("CooldownEnd_" .. abilityKey, 0)
	end

	local level = getHeroLevel(player, Constants)
	player:SetAttribute("HeroSkillPoints", math.max(level - 1, 0))
	player:LoadCharacter()
	return true, "ok"
end

return HeroService
