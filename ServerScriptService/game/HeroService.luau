local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")

local HeroService = {}

local started = false
local heroVisualsByPlayer = {}
local matchServiceRef = nil
local selectionEndsAt = nil
local selectionFinalized = false
local selectionFinalizeScheduled = false
local deadPlayers = {}
local lastDamageSourceByPlayer = setmetatable({}, { __mode = "k" })
local heroHealthGuiByRoot = {}
local regenStateByHumanoid = {}
local recallTokensByPlayer = {}
local ultimateTokensByPlayer = {}
local finalizeTeamSelections
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local baseServiceModule = gameFolder and (
	gameFolder:FindFirstChild("BaseService")
	or gameFolder:FindFirstChild("BaseService.legacy")
)
local BaseService = baseServiceModule and require(baseServiceModule) or nil
local matchAnnouncementModule = gameFolder and (
	gameFolder:FindFirstChild("MatchAnnouncementService")
	or gameFolder:FindFirstChild("MatchAnnouncementService.legacy")
)
local MatchAnnouncementService = matchAnnouncementModule and require(matchAnnouncementModule) or nil

local function isRoomModeEnabled(Constants)
	return Constants.Rooms and Constants.Rooms.Enabled == true
end

local function findModelTemplateByName(templateName)
	if not templateName or templateName == "" then
		return nil
	end

	local workspaceHeroesFolder = Workspace:FindFirstChild("Heroes")
	local inWorkspaceHeroes = workspaceHeroesFolder and workspaceHeroesFolder:FindFirstChild(templateName)
	if inWorkspaceHeroes and inWorkspaceHeroes:IsA("Model") then
		return inWorkspaceHeroes
	end

	return nil
end

local function ensureSelectionWindow(Constants)
	if isRoomModeEnabled(Constants) then
		if Workspace:GetAttribute("HeroSelectionEndsAt") == nil then
			Workspace:SetAttribute("HeroSelectionEndsAt", 0)
		end
		return 0
	end

	if matchServiceRef and matchServiceRef.EnsureSelectionWindow then
		return matchServiceRef.EnsureSelectionWindow(Constants)
	end

	local selectionEndsAt = Workspace:GetAttribute("HeroSelectionEndsAt")
	if selectionEndsAt ~= nil then
		return selectionEndsAt
	end

	selectionEndsAt = Workspace:GetServerTimeNow() + Constants.Heroes.HeroSelectionDuration
	Workspace:SetAttribute("HeroSelectionEndsAt", selectionEndsAt)
	return selectionEndsAt
end

local function scheduleSelectionFinalize(Constants)
	if isRoomModeEnabled(Constants) then
		return
	end

	if matchServiceRef and matchServiceRef.EnsureSelectionWindow then
		matchServiceRef.EnsureSelectionWindow(Constants)
		return
	end

	if selectionFinalizeScheduled then
		return
	end

	selectionFinalizeScheduled = true
	local endsAt = ensureSelectionWindow(Constants)
	task.delay(math.max(endsAt - Workspace:GetServerTimeNow(), 0), function()
		finalizeTeamSelections(Constants)
	end)
end

local function getResolvedTeamName(Constants, player)
	if isRoomModeEnabled(Constants) then
		local roomTeamName = player and (player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")) or nil
		if roomTeamName == Constants.Teams.Red or roomTeamName == Constants.Teams.Blue then
			return roomTeamName
		end
		return nil
	end

	if matchServiceRef and matchServiceRef.GetPlayerTeam then
		return matchServiceRef.GetPlayerTeam(Constants, player)
	end

	local teamName = player and (player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")) or nil
	if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
		return teamName
	end

	return nil
end

local function getSpawnPart(Constants, player)
	local heroConfig = Constants.Heroes
	local spawnFolder = Workspace:FindFirstChild(heroConfig.SpawnFolderName)
	if not spawnFolder then
		return nil
	end

	if player and player:GetAttribute("TeamSelectionLocked") ~= true then
		local neutralSpawn = spawnFolder:FindFirstChild(heroConfig.NeutralSpawnPartName)
		if neutralSpawn then
			return neutralSpawn
		end
	end

	local teamName = getResolvedTeamName(Constants, player)
	local spawnPartName = nil
	if teamName == Constants.Teams.Blue then
		spawnPartName = heroConfig.BlueSpawnPartName or "BlueSpawn"
	elseif teamName == Constants.Teams.Red then
		spawnPartName = heroConfig.RedSpawnPartName or heroConfig.SpawnPartName
	else
		spawnPartName = heroConfig.NeutralSpawnPartName
	end

	return spawnFolder:FindFirstChild(spawnPartName)
		or spawnFolder:FindFirstChild(heroConfig.SpawnPartName)
end

local function getSpawnFacingTargetPosition(Constants, player, spawnPart, spawnPosition)
	local teamName = getResolvedTeamName(Constants, player)
	if teamName ~= Constants.Teams.Red and teamName ~= Constants.Teams.Blue then
		local fallbackLook = spawnPart.CFrame.LookVector
		return spawnPosition + Vector3.new(fallbackLook.X, 0, fallbackLook.Z)
	end

	local enemyBaseName = teamName == Constants.Teams.Red
		and Constants.Bases.BlueBaseName
		or Constants.Bases.RedBaseName
	local baseFolderName = (Constants.Bases and Constants.Bases.FolderName)
		or (Constants.Towers and Constants.Towers.TowerFolderName)
		or "Towers"
	local baseFolder = Workspace:FindFirstChild(baseFolderName)
	local enemyBase = baseFolder and baseFolder:FindFirstChild(enemyBaseName)
	if enemyBase and enemyBase:IsA("BasePart") then
		local planarToBase = Vector3.new(
			enemyBase.Position.X - spawnPosition.X,
			0,
			enemyBase.Position.Z - spawnPosition.Z
		)
		if planarToBase.Magnitude > 0.01 then
			return spawnPosition + planarToBase.Unit
		end
	end

	local spawnFolder = Workspace:FindFirstChild(Constants.Heroes.SpawnFolderName)
	local enemySpawnName = teamName == Constants.Teams.Red
		and (Constants.Heroes.BlueSpawnPartName or "BlueSpawn")
		or (Constants.Heroes.RedSpawnPartName or Constants.Heroes.SpawnPartName or "RedSpawn")
	local enemySpawn = spawnFolder and spawnFolder:FindFirstChild(enemySpawnName)
	if enemySpawn and enemySpawn:IsA("BasePart") then
		local planarToSpawn = Vector3.new(
			enemySpawn.Position.X - spawnPosition.X,
			0,
			enemySpawn.Position.Z - spawnPosition.Z
		)
		if planarToSpawn.Magnitude > 0.01 then
			return spawnPosition + planarToSpawn.Unit
		end
	end

	local fallbackLook = spawnPart.CFrame.LookVector
	return spawnPosition + Vector3.new(fallbackLook.X, 0, fallbackLook.Z)
end

local function getSpawnPlacementCFrame(Constants, player, spawnPart)
	local spawnPosition = spawnPart.Position + Vector3.new(0, 4, 0)
	local facingTarget = getSpawnFacingTargetPosition(Constants, player, spawnPart, spawnPosition)
	return CFrame.lookAt(spawnPosition, facingTarget)
end

local function getHeroArchetypeName(player, Constants)
	if not isRoomModeEnabled(Constants) and matchServiceRef and matchServiceRef.GetPlayerHeroArchetype and player then
		local rosterArchetype = Constants.ResolveHeroArchetypeName(matchServiceRef.GetPlayerHeroArchetype(Constants, player))
		if rosterArchetype and Constants.HeroArchetypes[rosterArchetype] then
			return rosterArchetype
		end
	end

	if not player then
		return Constants.Heroes.DefaultArchetype
	end

	local archetypeName = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
	if archetypeName and Constants.HeroArchetypes[archetypeName] then
		return archetypeName
	end

	return Constants.Heroes.DefaultArchetype
end

local function getHeroConfig(Constants, player)
	return Constants.HeroArchetypes[getHeroArchetypeName(player, Constants)]
		or Constants.HeroArchetypes[Constants.Heroes.DefaultArchetype]
end

local function shouldUseUnifiedAbilityConfig(Constants)
	local featureFlags = Constants and Constants.FeatureFlags
	if featureFlags == nil then
		return true
	end

	return featureFlags.UseUnifiedAbilityConfig ~= false
end

local function getAbilityRules(Constants, player, abilityKey)
	local heroConfig = getHeroConfig(Constants, player)
	if shouldUseUnifiedAbilityConfig(Constants) and Constants and type(Constants.ResolveHeroAbilityConfig) == "function" then
		local resolved = Constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
		if resolved then
			return resolved
		end
	end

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

local function isMovementLocked(player)
	if not player then
		return false
	end

	local nowTime = Workspace:GetServerTimeNow()
	return (player:GetAttribute("StunnedUntil") or 0) > nowTime
		or (player:GetAttribute("RootedUntil") or 0) > nowTime
end

local function getPlayerSlowFactor(player)
	if not player then
		return 0
	end

	local nowTime = Workspace:GetServerTimeNow()
	if (player:GetAttribute("SlowUntil") or 0) <= nowTime then
		return 0
	end

	return math.clamp(tonumber(player:GetAttribute("SlowFactor")) or 0, 0, 0.95)
end

local function applyHeroMovementState(Constants, player)
	if not player or not player.Parent then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if isMovementLocked(player) then
		humanoid.WalkSpeed = 0
		return
	end

	local heroConfig = getHeroConfig(Constants, player)
	local baseWalkSpeed = heroConfig.WalkSpeed or Constants.Heroes.AliveWalkSpeed
	local slowFactor = getPlayerSlowFactor(player)
	humanoid.WalkSpeed = baseWalkSpeed * (1 - slowFactor)
end

local function getHeroManaStats(Constants, player)
	local heroConfig = getHeroConfig(Constants, player)
	local maxMana = (heroConfig and heroConfig.MaxMana) or Constants.Heroes.MaxMana or 100
	local manaRegen = (heroConfig and heroConfig.ManaRegen) or Constants.Heroes.ManaRegenPerSecond or 5
	local regenMultiplier = math.max(tonumber(Constants.Heroes.ManaRegenGlobalMultiplier) or 1, 0)
	manaRegen = manaRegen * regenMultiplier
	return math.max(tonumber(maxMana) or 0, 0), math.max(tonumber(manaRegen) or 0, 0)
end

local function syncPlayerManaAttributes(Constants, player, refillToMax)
	if not player then
		return
	end

	local maxMana, manaRegen = getHeroManaStats(Constants, player)
	local currentMana = player:GetAttribute("Mana")
	local resolvedMana = tonumber(currentMana)

	player:SetAttribute("MaxMana", maxMana)
	player:SetAttribute("ManaRegen", manaRegen)

	if refillToMax or resolvedMana == nil then
		player:SetAttribute("Mana", maxMana)
		return
	end

	player:SetAttribute("Mana", math.clamp(resolvedMana, 0, maxMana))
end

local function getResolvedBasicAttackRange(Constants, player)
	local heroConfig = getHeroConfig(Constants, player)
	if not heroConfig then
		return Constants.Heroes.BasicAttackRange
	end

	if heroConfig.AttackStyle == Constants.AttackStyles.Ranged then
		local qRules = getAbilityRules(Constants, player, Constants.AbilityKeys.Q)
		if qRules and qRules.CastRange then
			return qRules.CastRange
		end
	end

	return heroConfig.BasicAttackRange or Constants.Heroes.BasicAttackRange
end

local function initializeProgressionAttributes(Constants, player)
	if isRoomModeEnabled(Constants) then
		player:SetAttribute("HeroSelectionEndsAt", 0)
		player:SetAttribute("HeroSelectionLocked", true)
		player:SetAttribute("TeamSelectionLocked", true)
	else
		local sharedSelectionEndsAt = ensureSelectionWindow(Constants)
		scheduleSelectionFinalize(Constants)

		player:SetAttribute("HeroSelectionEndsAt", sharedSelectionEndsAt)

		if player:GetAttribute("HeroSelectionLocked") == nil then
			player:SetAttribute("HeroSelectionLocked", false)
		end

		if player:GetAttribute("TeamSelectionLocked") == nil then
			player:SetAttribute("TeamSelectionLocked", false)
		end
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

	if player:GetAttribute("HeroDestroy") == nil then
		player:SetAttribute("HeroDestroy", 0)
	end

	if player:GetAttribute("HeroHealingDone") == nil then
		player:SetAttribute("HeroHealingDone", 0)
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
	if player:GetAttribute("RootedUntil") == nil then
		player:SetAttribute("RootedUntil", 0)
	end
	if player:GetAttribute("DotUntil") == nil then
		player:SetAttribute("DotUntil", 0)
	end
	if player:GetAttribute("SlowUntil") == nil then
		player:SetAttribute("SlowUntil", 0)
	end
	if player:GetAttribute("SlowFactor") == nil then
		player:SetAttribute("SlowFactor", 0)
	end
	if player:GetAttribute("AttackBuffUntil") == nil then
		player:SetAttribute("AttackBuffUntil", 0)
	end
	if player:GetAttribute("AttackBuffValue") == nil then
		player:SetAttribute("AttackBuffValue", 0)
	end

	syncPlayerManaAttributes(Constants, player, false)
end

local function getAutoBalancedTeam(Constants, redCount, blueCount)
	if redCount < blueCount then
		return Constants.Teams.Red
	end

	if blueCount < redCount then
		return Constants.Teams.Blue
	end

	return Constants.Teams.Red
end

local function getSelectedTeamCount(teamName, excludePlayer)
	if matchServiceRef and matchServiceRef.CountSelectedPlayers then
		return matchServiceRef.CountSelectedPlayers(nil, teamName, excludePlayer)
	end

	local count = 0
	for _, player in Players:GetPlayers() do
		if player ~= excludePlayer and player:GetAttribute("SelectedTeam") == teamName then
			count += 1
		end
	end

	return count
end

local function getCharacterParts(character)
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	return humanoid, rootPart
end

local function destroyHeroVisual(player)
	local visual = heroVisualsByPlayer[player]
	if visual then
		visual:Destroy()
		heroVisualsByPlayer[player] = nil
	end
end

local function getPlanarDistance(a, b)
	local planarA = Vector2.new(a.X, a.Z)
	local planarB = Vector2.new(b.X, b.Z)
	return (planarA - planarB).Magnitude
end

local function isWithinSpawnHealZone(position, spawnPart)
	if not position or not spawnPart then
		return false
	end

	local localPoint = spawnPart.CFrame:PointToObjectSpace(position)
	local halfX = spawnPart.Size.X * 0.5
	local halfZ = spawnPart.Size.Z * 0.5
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
	local labelHeight = 13
	local barTop = (labelHeight * 2) + 2
	local healthBarHeight = Constants.Heroes.HealthBarSize.Y
	local manaBarHeight = math.max(math.floor(healthBarHeight * 0.7), 4)
	local manaTop = barTop + healthBarHeight + 2
	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Name = "HeroHealthBillboard"
	billboardGui.Size = UDim2.fromOffset(heroConfig.HealthBarSize.X, manaTop + manaBarHeight)
	billboardGui.StudsOffset = heroConfig.HealthBarOffset
	billboardGui.AlwaysOnTop = true
	billboardGui.Parent = rootPart

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 0, healthBarHeight)
	background.Position = UDim2.new(0, 0, 0, barTop)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = billboardGui

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	levelLabel.Position = UDim2.new(0, 0, 0, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.TextColor3 = Color3.fromRGB(255, 230, 120)
	levelLabel.TextStrokeTransparency = 0
	levelLabel.TextScaled = false
	levelLabel.TextSize = 12
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.Text = "Lv.1"
	levelLabel.Parent = billboardGui

	local buffLabel = Instance.new("TextLabel")
	buffLabel.Name = "BuffLabel"
	buffLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	buffLabel.Position = UDim2.new(0, 0, 0, labelHeight)
	buffLabel.BackgroundTransparency = 1
	buffLabel.TextColor3 = Color3.fromRGB(95, 205, 120)
	buffLabel.TextStrokeTransparency = 0
	buffLabel.TextScaled = false
	buffLabel.TextSize = 11
	buffLabel.Font = Enum.Font.GothamBold
	buffLabel.Text = ""
	buffLabel.Visible = false
	buffLabel.Parent = billboardGui

	local stunLabel = Instance.new("TextLabel")
	stunLabel.Name = "StunLabel"
	stunLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	stunLabel.Position = UDim2.new(0, 0, 0, labelHeight * 2)
	stunLabel.BackgroundTransparency = 1
	stunLabel.TextColor3 = Color3.fromRGB(255, 170, 90)
	stunLabel.TextStrokeTransparency = 0
	stunLabel.TextScaled = false
	stunLabel.TextSize = 11
	stunLabel.Font = Enum.Font.GothamBold
	stunLabel.Text = ""
	stunLabel.Visible = false
	stunLabel.Parent = billboardGui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 220, 110)
	fill.BorderSizePixel = 0
	fill.Parent = background

	local manaBackground = Instance.new("Frame")
	manaBackground.Name = "ManaBackground"
	manaBackground.Size = UDim2.new(1, 0, 0, manaBarHeight)
	manaBackground.Position = UDim2.new(0, 0, 0, manaTop)
	manaBackground.BackgroundColor3 = Color3.fromRGB(24, 24, 36)
	manaBackground.BorderSizePixel = 0
	manaBackground.Parent = billboardGui

	local manaFill = Instance.new("Frame")
	manaFill.Name = "ManaFill"
	manaFill.Size = UDim2.fromScale(1, 1)
	manaFill.BackgroundColor3 = Color3.fromRGB(70, 150, 255)
	manaFill.BorderSizePixel = 0
	manaFill.Parent = manaBackground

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
	local manaBackground = billboardGui:FindFirstChild("ManaBackground")
	local manaFill = manaBackground and manaBackground:FindFirstChild("ManaFill")
	local levelLabel = billboardGui:FindFirstChild("LevelLabel")
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	local maxMana = math.max(tonumber(player and player:GetAttribute("MaxMana")) or 0, 0)
	local currentMana = math.max(tonumber(player and player:GetAttribute("Mana")) or 0, 0)
	if manaBackground then
		manaBackground.Visible = maxMana > 0
	end
	if manaFill then
		local manaRatio = maxMana > 0 and math.clamp(currentMana / maxMana, 0, 1) or 0
		manaFill.Size = UDim2.fromScale(manaRatio, 1)
	end
	if levelLabel and player then
		levelLabel.Text = ("%s Lv.%d")
			:format(heroConfig.DisplayName or getHeroArchetypeName(player, Constants), getHeroLevel(player, Constants))
	end
end

local function updateHeroStunLabel(rootPart, player)
	local billboardGui = heroHealthGuiByRoot[rootPart]
	if not billboardGui or not billboardGui.Parent or not player then
		return
	end

	local stunLabel = billboardGui:FindFirstChild("StunLabel")
	if not stunLabel then
		return
	end

	local nowTime = Workspace:GetServerTimeNow()
	local lines = {}
	local stunnedRemaining = math.max((player:GetAttribute("StunnedUntil") or 0) - nowTime, 0)
	local rootedRemaining = math.max((player:GetAttribute("RootedUntil") or 0) - nowTime, 0)
	local dotRemaining = math.max((player:GetAttribute("DotUntil") or 0) - nowTime, 0)
	local slowRemaining = math.max((player:GetAttribute("SlowUntil") or 0) - nowTime, 0)
	local slowFactor = math.max(tonumber(player:GetAttribute("SlowFactor")) or 0, 0)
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

	local buffLabel = billboardGui:FindFirstChild("BuffLabel")
	if buffLabel then
		local buffLines = {}
		local attackBuffRemaining = math.max((player:GetAttribute("AttackBuffUntil") or 0) - nowTime, 0)
		local attackBuffValue = math.max(tonumber(player:GetAttribute("AttackBuffValue")) or 0, 0)
		if attackBuffRemaining > 0 and attackBuffValue > 0 then
			table.insert(buffLines, ("Attack +%d %.1fs"):format(math.floor(attackBuffValue + 0.5), attackBuffRemaining))
		end
		buffLabel.Visible = #buffLines > 0
		buffLabel.Text = table.concat(buffLines, "\n")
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
			local spawnPart = getSpawnPart(Constants, player)
			if player and spawnPart then
				if isWithinSpawnHealZone(rootPart.Position, spawnPart) then
					humanoid.Health = humanoid.MaxHealth
					player:SetAttribute("Mana", player:GetAttribute("MaxMana") or 0)
					updateHeroHealthBar(Constants, humanoid, rootPart)
					updateHeroStunLabel(rootPart, player)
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

			if player and humanoid.Health > 0 then
				local maxMana = player:GetAttribute("MaxMana") or 0
				local currentMana = player:GetAttribute("Mana") or 0
				local manaRegen = player:GetAttribute("ManaRegen") or 0
				if maxMana > 0 and currentMana < maxMana and manaRegen > 0 then
					player:SetAttribute("Mana", math.min(currentMana + (manaRegen * 0.2), maxMana))
				end
				updateHeroStunLabel(rootPart, player)
			end

			task.wait(0.2)
		end

		clearRegenState(humanoid)
	end)
end

local function moveCharacterToSpawn(Constants, character)
	local player = Players:GetPlayerFromCharacter(character)
	local _, rootPart = getCharacterParts(character)
	local spawnPart = getSpawnPart(Constants, player)
	if not rootPart or not spawnPart then
		return
	end

	character:PivotTo(getSpawnPlacementCFrame(Constants, player, spawnPart))
end

local function movePlayerToAssignedSpawn(Constants, player)
	if not player or not player.Character then
		return
	end

	moveCharacterToSpawn(Constants, player.Character)
end

function finalizeTeamSelections(Constants)
	if matchServiceRef and matchServiceRef.IsSelectionFinalized and matchServiceRef.FinalizeSelections then
		matchServiceRef.FinalizeSelections(Constants)
		for _, player in Players:GetPlayers() do
			movePlayerToAssignedSpawn(Constants, player)
		end
		return
	end

	if selectionFinalized then
		return
	end

	selectionFinalized = true

	local redCount = 0
	local blueCount = 0
	local unassignedPlayers = {}

	for _, player in Players:GetPlayers() do
		local selectedTeam = player:GetAttribute("SelectedTeam")
		if selectedTeam == Constants.Teams.Red then
			redCount += 1
		elseif selectedTeam == Constants.Teams.Blue then
			blueCount += 1
		else
			table.insert(unassignedPlayers, player)
		end
	end

	table.sort(unassignedPlayers, function(a, b)
		return a.UserId < b.UserId
	end)

	for _, player in unassignedPlayers do
		local assignedTeam = getAutoBalancedTeam(Constants, redCount, blueCount)
		player:SetAttribute("SelectedTeam", assignedTeam)
		if assignedTeam == Constants.Teams.Red then
			redCount += 1
		else
			blueCount += 1
		end
	end

	for _, player in Players:GetPlayers() do
		local assignedTeam = player:GetAttribute("SelectedTeam") or Constants.Teams.Default
		player:SetAttribute("TeamSide", assignedTeam)
		player:SetAttribute("TeamSelectionLocked", true)
		player:SetAttribute("HeroSelectionLocked", true)
		movePlayerToAssignedSpawn(Constants, player)
	end
end

local function onHeroDied(Constants, player, deadCharacter)
	if deadPlayers[player] then
		return
	end

	-- 如果玩家已经有了新角色，说明是主动换角色（如选英雄）导致旧模型销毁
	-- 不是真正的战斗死亡，直接忽略
	if deadCharacter and player.Character ~= deadCharacter then
		lastDamageSourceByPlayer[player] = nil
		return
	end

	if BaseService and BaseService.IsMatchEnded() then
		lastDamageSourceByPlayer[player] = nil
		player:SetAttribute("RespawnCountdown", 0)
		return
	end

	deadPlayers[player] = true
	local deadCharacter = deadCharacter or player.Character
	local killerActor = lastDamageSourceByPlayer[player]
	lastDamageSourceByPlayer[player] = nil
	HeroService.CancelRecall(player)
	HeroService.RecordDeath(player)
	if killerActor and MatchAnnouncementService then
		MatchAnnouncementService.AnnounceHeroKill(Constants, killerActor, player)
	end

	player:SetAttribute("RespawnCountdown", Constants.Heroes.RespawnDelay)
	task.spawn(function()
		for remaining = Constants.Heroes.RespawnDelay - 1, 0, -1 do
			task.wait(1)
			-- If Roblox auto-respawned this player already, stop this death-cycle countdown.
			if player.Character and player.Character ~= deadCharacter then
				player:SetAttribute("RespawnCountdown", 0)
				deadPlayers[player] = nil
				return
			end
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

		-- Character already replaced means respawn happened via engine auto-respawn path.
		if player.Character and player.Character ~= deadCharacter then
			player:SetAttribute("RespawnCountdown", 0)
			deadPlayers[player] = nil
			return
		end

		if BaseService and BaseService.IsMatchEnded() then
			player:SetAttribute("RespawnCountdown", 0)
			deadPlayers[player] = nil
			return
		end

		player:SetAttribute("RespawnCountdown", 0)
		-- Respect Roblox CharacterAutoLoads to avoid duplicate respawn/teleport races.
		if Players.CharacterAutoLoads == false then
			player:LoadCharacter()
		end
		deadPlayers[player] = nil
	end)
end

local function setupCharacterInternal(Constants, player, character, spawnPart)
	if character:GetAttribute("HeroSetupDone") == true then
		return
	end

	local humanoid, rootPart = getCharacterParts(character)
	if not humanoid or not rootPart then
		return
	end
	character:SetAttribute("HeroSetupDone", true)
	lastDamageSourceByPlayer[player] = nil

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
	humanoid.PlatformStand = false
	humanoid.Sit = false
	humanoid.AutoRotate = true
	disableJump(humanoid)
	player:SetAttribute("RespawnCountdown", 0)
	player:SetAttribute("RecallCountdown", 0)
	player:SetAttribute("IsRecalling", false)
	player:SetAttribute("OrcUltimateActive", false)
	player:SetAttribute("UltimateEndTime", 0)
	player:SetAttribute("StunnedUntil", 0)
	player:SetAttribute("RootedUntil", 0)
	player:SetAttribute("DotUntil", 0)
	player:SetAttribute("SlowUntil", 0)
	player:SetAttribute("SlowFactor", 0)
	syncPlayerManaAttributes(Constants, player, true)
	applyCharacterScale(character, 1)

	ensureHeroHealthBar(Constants, rootPart)
	updateHeroHealthBar(Constants, humanoid, rootPart)
	if not spawnPart then
		moveCharacterToSpawn(Constants, character)
	end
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

	local thisCharacter = character
	humanoid.Died:Connect(function()
		clearRegenState(humanoid)
		removeHeroHealthBar(rootPart)
		destroyHeroVisual(player)
		onHeroDied(Constants, player, thisCharacter)
	end)

end

local function resolveHeroModelTemplate(modelConfig)
	if not modelConfig or not modelConfig.TemplateName then
		return nil
	end

	return findModelTemplateByName(modelConfig.TemplateName)
end

local function normalizeCharacterPhysics(character)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = false
			if descendant.Name == "HumanoidRootPart" then
				descendant.CanCollide = false
				descendant.Massless = false
			else
				descendant.CanCollide = false
				descendant.Massless = true
			end
		end
	end
end

local function ensureHumanoidAnimator(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if not humanoid:FindFirstChildOfClass("Animator") then
		local animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
end

local function ensureAnimateScript(sourceCharacter, targetCharacter)
	if not targetCharacter then
		return
	end
	if targetCharacter:FindFirstChild("Animate") then
		return
	end

	local sourceAnimate = sourceCharacter and sourceCharacter:FindFirstChild("Animate")
	if sourceAnimate and sourceAnimate:IsA("LocalScript") then
		sourceAnimate:Clone().Parent = targetCharacter
		return
	end
end

local function isCharacterUsingTemplate(character, templateName)
	if not character or not templateName then
		return false
	end
	return character:GetAttribute("HeroTemplateName") == templateName
end

local function setupCharacter(Constants, player, character)
	if player:GetAttribute("TeamSelectionLocked") ~= true then
		setupCharacterInternal(Constants, player, character)
		return
	end

	-- Replace the default character with the configured hero template before other initialization runs.
	local archetypeName = Constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
	local modelConfig = archetypeName
		and Constants.HeroModels
		and Constants.HeroModels[archetypeName]
	if modelConfig and modelConfig.TemplateName then
		-- 防止 CharacterAdded 重入时无限替换（会导致相机/控制器失效）
		if isCharacterUsingTemplate(character, modelConfig.TemplateName) then
			if character:GetAttribute("HeroSetupDone") ~= true then
				setupCharacterInternal(Constants, player, character)
			end
			return
		end

		local template = resolveHeroModelTemplate(modelConfig)
		if template then
			local newChar = template:Clone()
			newChar.Name = player.Name
			newChar:SetAttribute("HeroTemplateName", modelConfig.TemplateName)
			newChar:SetAttribute("HeroArchetype", archetypeName)
			local newHumanoid = newChar:FindFirstChildOfClass("Humanoid")
			local newRootPart = newChar:FindFirstChild("HumanoidRootPart")
			if newHumanoid and newRootPart then
				if not newChar.PrimaryPart then
					newChar.PrimaryPart = newRootPart
				end
				normalizeCharacterPhysics(newChar)
				ensureHumanoidAnimator(newChar)
				ensureAnimateScript(character, newChar)

				local spawnPart = getSpawnPart(Constants, player)
				if spawnPart then
					newChar:PivotTo(getSpawnPlacementCFrame(Constants, player, spawnPart))
				end
				pcall(function()
					newRootPart:SetNetworkOwner(player)
				end)
				newHumanoid.Health = newHumanoid.MaxHealth > 0 and newHumanoid.MaxHealth or 100
				newChar.Parent = Workspace
				player.Character = newChar
				if character and character ~= newChar then
					character:Destroy()
				end
				-- 直接用新角色进入内部初始化，传入 spawnPart 避免重复移动
				setupCharacterInternal(Constants, player, newChar, spawnPart)
				return
			else
				warn("[HeroService] Custom model missing Humanoid or HumanoidRootPart: " .. modelConfig.TemplateName)
				newChar:Destroy()
			end
		else
			warn("[HeroService] Model template not found: " .. tostring(modelConfig.TemplateName))
		end
	end

	-- 没有自定义模型，直接进入内部初始化
	setupCharacterInternal(Constants, player, character)
end

local function bindSelectionLockTeleport(Constants, player)
	player:GetAttributeChangedSignal("TeamSelectionLocked"):Connect(function()
		if player:GetAttribute("TeamSelectionLocked") == true then
			movePlayerToAssignedSpawn(Constants, player)
		end
	end)
end

function HeroService.Start(Constants)
	if started then
		return
	end

	started = true
	Players.RespawnTime = Constants.Heroes.RespawnDelay

	Players.PlayerAdded:Connect(function(player)
		initializeProgressionAttributes(Constants, player)
		bindSelectionLockTeleport(Constants, player)
		if matchServiceRef and matchServiceRef.IsSelectionFinalized and matchServiceRef.IsSelectionFinalized() then
			local assignedTeam = getResolvedTeamName(Constants, player) or Constants.Teams.Default
			player:SetAttribute("SelectedTeam", assignedTeam)
			player:SetAttribute("TeamSide", assignedTeam)
			player:SetAttribute("TeamSelectionLocked", true)
			player:SetAttribute("HeroSelectionLocked", true)
		end

		player.CharacterAdded:Connect(function(character)
			setupCharacter(Constants, player, character)
		end)

		player.CharacterRemoving:Connect(function(character)
			local _, rootPart = getCharacterParts(character)
			if rootPart then
				removeHeroHealthBar(rootPart)
			end
			destroyHeroVisual(player)
		end)

		if player.Character then
			setupCharacter(Constants, player, player.Character)
		end
	end)

	for _, player in Players:GetPlayers() do
		initializeProgressionAttributes(Constants, player)
		bindSelectionLockTeleport(Constants, player)
		if matchServiceRef and matchServiceRef.IsSelectionFinalized and matchServiceRef.IsSelectionFinalized() then
			local assignedTeam = getResolvedTeamName(Constants, player) or Constants.Teams.Default
			player:SetAttribute("SelectedTeam", assignedTeam)
			player:SetAttribute("TeamSide", assignedTeam)
			player:SetAttribute("TeamSelectionLocked", true)
			player:SetAttribute("HeroSelectionLocked", true)
		end

		player.CharacterAdded:Connect(function(character)
			setupCharacter(Constants, player, character)
		end)

		player.CharacterRemoving:Connect(function(character)
			local _, rootPart = getCharacterParts(character)
			if rootPart then
				removeHeroHealthBar(rootPart)
			end
			destroyHeroVisual(player)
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

function HeroService.GetPlayerTeam(Constants, player)
	return getResolvedTeamName(Constants, player)
end

function HeroService.GetTeamFromRootPart(Constants, rootPart)
	if not rootPart then
		return nil
	end

	local player = Players:GetPlayerFromCharacter(rootPart.Parent)
	if not player then
		return nil
	end

	return getResolvedTeamName(Constants, player)
end

function HeroService.GetEnemyTeam(Constants, teamName)
	if matchServiceRef and matchServiceRef.GetEnemyTeam then
		return matchServiceRef.GetEnemyTeam(Constants, teamName)
	end

	if teamName == Constants.Teams.Red then
		return Constants.Teams.Blue
	end

	if teamName == Constants.Teams.Blue then
		return Constants.Teams.Red
	end

	return nil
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

function HeroService.GetClosestLivingHero(Constants, range, towerPosition, targetTeamName)
	local closestPlayer = nil
	local closestHumanoid = nil
	local closestRootPart = nil
	local closestDistance = range

	for _, player in Players:GetPlayers() do
		local playerTeam = getResolvedTeamName(Constants, player)
		if targetTeamName == nil or playerTeam == targetTeamName then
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
	end

	return closestPlayer, closestHumanoid, closestRootPart
end

function HeroService.GetLivingHeroesInRange(Constants, range, towerPosition, targetTeamName)
	local heroes = {}

	for _, player in Players:GetPlayers() do
		local playerTeam = getResolvedTeamName(Constants, player)
		if targetTeamName == nil or playerTeam == targetTeamName then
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
	end

	return heroes
end

function HeroService.ApplyDamage(_Constants, humanoid, damage, sourceActor)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		HeroService.CancelRecall(player)
		lastDamageSourceByPlayer[player] = sourceActor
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

	local stunEndTime = Workspace:GetServerTimeNow() + duration
	player:SetAttribute("StunnedUntil", stunEndTime)
	HeroService.CancelRecall(player)
	applyHeroMovementState(Constants, player)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		updateHeroStunLabel(rootPart, player)
	end

	task.spawn(function()
		while player.Parent and (player:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow() do
			local currentCharacter = player.Character
			local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
			if not currentRootPart then
				return
			end
			updateHeroStunLabel(currentRootPart, player)
			task.wait(0.1)
		end

		local currentCharacter = player.Character
		local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
		if currentRootPart then
			updateHeroStunLabel(currentRootPart, player)
		end
	end)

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

		applyHeroMovementState(Constants, player)
		local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
		if currentRootPart then
			updateHeroStunLabel(currentRootPart, player)
		end
	end)

	return true
end

function HeroService.ApplyRoot(Constants, player, duration)
	if not player or duration <= 0 then
		return false
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local rootEndTime = Workspace:GetServerTimeNow() + duration
	player:SetAttribute("RootedUntil", rootEndTime)
	HeroService.CancelRecall(player)
	applyHeroMovementState(Constants, player)

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		updateHeroStunLabel(rootPart, player)
	end

	task.spawn(function()
		while player.Parent and (player:GetAttribute("RootedUntil") or 0) > Workspace:GetServerTimeNow() do
			local currentCharacter = player.Character
			local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
			if currentRootPart then
				updateHeroStunLabel(currentRootPart, player)
			end
			task.wait(0.1)
		end

		local currentCharacter = player.Character
		local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
		if currentRootPart then
			updateHeroStunLabel(currentRootPart, player)
		end
		applyHeroMovementState(Constants, player)
	end)

	return true
end

function HeroService.ApplySlow(Constants, player, duration, slowFactor)
	if not player or duration <= 0 then
		return false
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	local nowTime = Workspace:GetServerTimeNow()
	local newSlowUntil = nowTime + duration
	local currentSlowUntil = player:GetAttribute("SlowUntil") or 0
	local currentSlowFactor = tonumber(player:GetAttribute("SlowFactor")) or 0
	local appliedSlowFactor = math.clamp(tonumber(slowFactor) or 0, 0, 0.95)
	if appliedSlowFactor <= 0 then
		return false
	end

	player:SetAttribute("SlowUntil", math.max(currentSlowUntil, newSlowUntil))
	player:SetAttribute("SlowFactor", math.max(currentSlowFactor, appliedSlowFactor))
	HeroService.CancelRecall(player)
	applyHeroMovementState(Constants, player)

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		updateHeroStunLabel(rootPart, player)
	end

	task.spawn(function()
		while player.Parent and (player:GetAttribute("SlowUntil") or 0) > Workspace:GetServerTimeNow() do
			local currentCharacter = player.Character
			local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
			if currentRootPart then
				updateHeroStunLabel(currentRootPart, player)
			end
			task.wait(0.1)
		end

		if not player.Parent then
			return
		end

		player:SetAttribute("SlowUntil", 0)
		player:SetAttribute("SlowFactor", 0)
		applyHeroMovementState(Constants, player)

		local currentCharacter = player.Character
		local currentRootPart = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
		if currentRootPart then
			updateHeroStunLabel(currentRootPart, player)
		end
	end)

	return true
end

function HeroService.RefreshStatusLabel(player)
	if not player then
		return
	end

	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		updateHeroStunLabel(rootPart, player)
	end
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
	local recallStartPosition = rootPart.Position
	recallTokensByPlayer[player] = token
	player:SetAttribute("IsRecalling", true)
	player:SetAttribute("RecallCountdown", Constants.Heroes.RecallDuration)

	task.spawn(function()
		while recallTokensByPlayer[player] == token do
			local activeCharacter = player.Character
			local activeHumanoid, activeRootPart = getCharacterParts(activeCharacter)
			if not activeHumanoid or not activeRootPart or activeHumanoid.Health <= 0 then
				HeroService.CancelRecall(player)
				return
			end

			local movedDistance = (activeRootPart.Position - recallStartPosition).Magnitude
			if activeHumanoid.MoveDirection.Magnitude > 0.05 or movedDistance > 1.5 then
				HeroService.CancelRecall(player)
				return
			end

			task.wait(0.1)
		end
	end)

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

		local spawnPart = getSpawnPart(Constants, player)
		if not spawnPart then
			return
		end

		player.Character:PivotTo(getSpawnPlacementCFrame(Constants, player, spawnPart))
		activeHumanoid.Health = activeHumanoid.MaxHealth
		player:SetAttribute("Mana", player:GetAttribute("MaxMana") or 0)
	end)

	return true, "ok"
end

function HeroService.GetBasicAttackDamage(Constants, player)
	if not player then
		return Constants.Heroes.BasicAttackDamage
	end

	local heroConfig = getHeroConfig(Constants, player)
	local damage = getScaledBasicAttackDamage(Constants, heroConfig, getHeroLevel(player, Constants))
	if getHeroArchetypeName(player, Constants) == "OrcWarrior" and player:GetAttribute("OrcUltimateActive") == true then
		damage += heroConfig.UltimateBonusAttackDamage or 0
	end
	if (player:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() then
		damage += math.max(tonumber(player:GetAttribute("AttackBuffValue")) or 0, 0)
	end
	return damage
end

function HeroService.ApplyAttackBuff(_Constants, player, duration, amount)
	if not player or duration <= 0 then
		return false
	end

	local buffValue = math.max(tonumber(amount) or 0, 0)
	if buffValue <= 0 then
		return false
	end

	local buffEndTime = Workspace:GetServerTimeNow() + duration
	player:SetAttribute("AttackBuffUntil", buffEndTime)
	player:SetAttribute("AttackBuffValue", buffValue)
	HeroService.RefreshStatusLabel(player)

	task.spawn(function()
		while player.Parent and (player:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() do
			HeroService.RefreshStatusLabel(player)
			task.wait(0.1)
		end

		if player.Parent then
			player:SetAttribute("AttackBuffUntil", 0)
			player:SetAttribute("AttackBuffValue", 0)
			HeroService.RefreshStatusLabel(player)
		end
	end)

	return true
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
	end

	return leveledUp
end

function HeroService.AwardExperienceToNearbyHeroes(Constants, position, amount)
	if not position or amount <= 0 then
		return
	end

	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, Constants.Heroes.ExperienceShareRange, position) do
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

function HeroService.GetAbilityManaCost(Constants, player, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	return math.max(tonumber(abilityRules and abilityRules.ManaCost) or 0, 0)
end

function HeroService.HasEnoughMana(_Constants, player, manaCost)
	if not player then
		return false
	end

	local cost = math.max(tonumber(manaCost) or 0, 0)
	local currentMana = math.max(tonumber(player:GetAttribute("Mana")) or 0, 0)
	return currentMana >= cost
end

function HeroService.TryConsumeMana(_Constants, player, manaCost)
	if not player then
		return false, "missing_player"
	end

	local cost = math.max(tonumber(manaCost) or 0, 0)
	if cost <= 0 then
		return true, "free"
	end

	local currentMana = math.max(tonumber(player:GetAttribute("Mana")) or 0, 0)
	if currentMana < cost then
		return false, "not_enough_mana"
	end

	player:SetAttribute("Mana", currentMana - cost)
	return true, "ok"
end

function HeroService.RecordDestroy(player, amount)
	if not player then
		return
	end

	local value = tonumber(amount) or 0
	if value <= 0 then
		return
	end

	player:SetAttribute("HeroDestroy", (player:GetAttribute("HeroDestroy") or 0) + value)
end

function HeroService.GetBasicAttackTarget(Constants, rootPart)
	if not rootPart then
		return nil
	end

	local ownerPlayer = Players:GetPlayerFromCharacter(rootPart.Parent)
	local ownerTeam = getResolvedTeamName(Constants, ownerPlayer)
	local enemyTeam = HeroService.GetEnemyTeam(Constants, ownerTeam)
	if ownerTeam == nil or enemyTeam == nil then
		return nil
	end
	local range = getResolvedBasicAttackRange(Constants, ownerPlayer)
	local bestHeroTarget = nil
	local bestHeroDistance = math.huge
	local bestStructureTarget = nil
	local bestStructureDistance = math.huge

	local function considerHeroTarget(candidate)
		if not candidate or not candidate:IsA("BasePart") then
			return
		end

		local health = candidate:GetAttribute("Health")
		if candidate.Name == "HumanoidRootPart" then
			local humanoid = candidate.Parent and candidate.Parent:FindFirstChildOfClass("Humanoid")
			health = humanoid and humanoid.Health or 0
		else
			health = health or 0
		end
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
		for _, candidate in enemyHeroFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate:GetAttribute("IsEnemyHero") == true
				and candidate:GetAttribute("TeamSide") == enemyTeam then
				considerHeroTarget(candidate)
			end
		end
	end

	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, range, rootPart.Position, enemyTeam) do
		considerHeroTarget(heroInfo.rootPart)
	end

	if minionFolder then
		local targetMinionName = ownerTeam == Constants.Teams.Blue and Constants.Minions.RedName or Constants.Minions.Name
		for _, candidate in minionFolder:GetChildren() do
			if candidate:IsA("BasePart") and candidate.Name == targetMinionName then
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
	local targetTowerNames = ownerTeam == Constants.Teams.Blue
		and (Constants.Towers.RedTowerNames or {})
		or (Constants.Towers.BlueTowerNames or {})
	if towerFolder then
		for _, towerName in targetTowerNames do
			local tower = towerFolder:FindFirstChild(towerName)
			considerStructureTarget(tower)
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local baseName = ownerTeam == Constants.Teams.Blue and Constants.Bases.RedBaseName or Constants.Bases.BlueBaseName
		local enemyBase = basesFolder:FindFirstChild(baseName)
		considerStructureTarget(enemyBase)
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
	archetypeName = Constants.ResolveHeroArchetypeName(archetypeName)
	if not player or not Constants.CanUseHeroArchetype(archetypeName) then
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
	if matchServiceRef and matchServiceRef.SetPlayerHeroArchetype then
		matchServiceRef.SetPlayerHeroArchetype(Constants, player, archetypeName)
	end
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

	-- 加载角色，CharacterAdded 会触发 setupCharacter
	-- setupCharacter 里会检测 archetype 并自动替换模型
	player:LoadCharacter()
	return true, "ok"
end

function HeroService.SetSelectedTeam(Constants, player, teamName)
	if matchServiceRef and matchServiceRef.SetSelectedTeam then
		return matchServiceRef.SetSelectedTeam(Constants, player, teamName)
	end

	if not player then
		return false, "invalid_player"
	end

	if teamName ~= Constants.Teams.Red and teamName ~= Constants.Teams.Blue then
		return false, "invalid_team"
	end

	if selectionFinalized or (player:GetAttribute("HeroSelectionEndsAt") or 0) <= Workspace:GetServerTimeNow() then
		return false, "selection_locked"
	end

	initializeProgressionAttributes(Constants, player)
	if player:GetAttribute("SelectedTeam") ~= teamName
		and getSelectedTeamCount(teamName, player) >= ((type(Constants.ResolveTeamSize) == "function" and Constants.ResolveTeamSize()) or math.huge)
	then
		return false, "team_full"
	end

	player:SetAttribute("SelectedTeam", teamName)
	player:SetAttribute("TeamSide", teamName)
	return true, "ok"
end

function HeroService.BindDependencies(matchService)
	matchServiceRef = matchService
end

return HeroService
