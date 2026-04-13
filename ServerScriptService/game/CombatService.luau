local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local CombatService = {}

local started = false
local playerAbilityCooldowns = {}
local playerBasicAttackTimes = {}
local playerLockedTargets = {}
local respawningTargets = {}
local MinionService = nil
local TowerService = nil
local HeroService = nil
local EnemyHeroService = nil
local BaseService = nil
local StatusService = nil
local MatchStatsService = nil
local activeDotEffects = {}
local activeChannelStateByPlayer = {}
local pendingBasicAttackStateByPlayer = {}
local pendingCastStateByPlayer = {}
local activeActionLockTokenByPlayer = {}
local getResolvedBasicAttackActionConfig
local getResolvedAbilityActionConfig

local function shouldUseUnifiedAbilityConfig(Constants)
	local featureFlags = Constants and Constants.FeatureFlags
	if featureFlags == nil then
		return true
	end

	return featureFlags.UseUnifiedAbilityConfig ~= false
end

local function assertServiceDependency(serviceName, value)
	if value ~= nil and type(value) ~= "table" then
		error(("[CombatService] Invalid dependency '%s': expected table or nil, got %s.")
			:format(serviceName, typeof(value)))
	end
end

function CombatService.BindDependencies(
	minionService,
	towerService,
	heroService,
	enemyHeroService,
	baseService,
	statusService,
	matchStatsService
)
	assertServiceDependency("MinionService", minionService)
	assertServiceDependency("TowerService", towerService)
	assertServiceDependency("HeroService", heroService)
	assertServiceDependency("EnemyHeroService", enemyHeroService)
	assertServiceDependency("BaseService", baseService)
	assertServiceDependency("StatusService", statusService)
	assertServiceDependency("MatchStatsService", matchStatsService)

	if minionService ~= nil then
		MinionService = minionService
	end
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
	if statusService ~= nil then
		StatusService = statusService
	end
	if matchStatsService ~= nil then
		MatchStatsService = matchStatsService
	end
end

local function getPlayerTeamName(Constants, player)
	return HeroService and HeroService.GetPlayerTeam(Constants, player) or nil
end

local function getEnemyTeamName(Constants, teamName)
	if HeroService and HeroService.GetEnemyTeam then
		return HeroService.GetEnemyTeam(Constants, teamName)
	end

	if teamName == Constants.Teams.Blue then
		return Constants.Teams.Red
	elseif teamName == Constants.Teams.Red then
		return Constants.Teams.Blue
	end

	return nil
end

local function getTargetTeamName(Constants, target)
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

	if target:GetAttribute("IsTower") == true or target:GetAttribute("IsBase") == true then
		if string.find(target.Name, "Blue", 1, true) == 1 then
			return Constants.Teams.Blue
		elseif string.find(target.Name, "Red", 1, true) == 1 then
			return Constants.Teams.Red
		end
	end

	return nil
end

local function isEnemyTargetForPlayer(Constants, player, target)
	local playerTeamName = getPlayerTeamName(Constants, player)
	local targetTeamName = getTargetTeamName(Constants, target)
	if not playerTeamName or not targetTeamName then
		return false
	end

	return playerTeamName ~= targetTeamName
end

local function getEnemyMinionNameForPlayer(Constants, player)
	local playerTeamName = getPlayerTeamName(Constants, player)
	if playerTeamName == Constants.Teams.Blue then
		return Constants.Minions.RedName
	elseif playerTeamName == Constants.Teams.Red then
		return Constants.Minions.Name
	end
	return nil
end

local function getEnemyTowerNamesForPlayer(Constants, player)
	local playerTeamName = getPlayerTeamName(Constants, player)
	if playerTeamName == Constants.Teams.Blue then
		return Constants.Towers.RedTowerNames or {}
	elseif playerTeamName == Constants.Teams.Red then
		return Constants.Towers.BlueTowerNames or {}
	end
	return {}
end

local function getEnemyBaseNameForPlayer(Constants, player)
	local playerTeamName = getPlayerTeamName(Constants, player)
	if playerTeamName == Constants.Teams.Blue then
		return Constants.Bases.RedBaseName
	elseif playerTeamName == Constants.Teams.Red then
		return Constants.Bases.BlueBaseName
	end
	return nil
end

local function isAliveCombatTarget(target)
	if not target or not target.Parent or not target:IsA("BasePart") then
		return false
	end

	if target.Name == "HumanoidRootPart" then
		local humanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
		return humanoid ~= nil and humanoid.Health > 0
	end

	local targetHealth = target:GetAttribute("Health")
	return targetHealth ~= nil and targetHealth > 0
end

local function getLivingHumanoidAndRootPart(character)
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return nil, nil
	end

	return humanoid, rootPart
end

local function forEachEnemyHeroTarget(Constants, player, centerPosition, range, callback)
	local enemyTeamName = getEnemyTeamName(Constants, getPlayerTeamName(Constants, player))
	if HeroService and enemyTeamName then
		for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, range, centerPosition, enemyTeamName) do
			if heroInfo.rootPart and isEnemyTargetForPlayer(Constants, player, heroInfo.rootPart) then
				callback(heroInfo.rootPart)
			end
		end
	end

	local enemyHeroFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if enemyHeroFolder then
		for _, enemyHero in enemyHeroFolder:GetChildren() do
			if enemyHero:IsA("BasePart")
				and enemyHero:GetAttribute("IsEnemyHero") == true
				and isAliveCombatTarget(enemyHero)
				and isEnemyTargetForPlayer(Constants, player, enemyHero)
			then
				local distance = (enemyHero.Position - centerPosition).Magnitude
				if distance <= range then
					callback(enemyHero)
				end
			end
		end
	end
end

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

local function playBasicAttackFx(Constants, playCombatFx, rootPart, target, attackStyle, sourceArchetype)
	if not playCombatFx or not rootPart or not target then
		return
	end

	local direction = target.Position - rootPart.Position
	if direction.Magnitude <= 0 then
		direction = rootPart.CFrame.LookVector
	end

	direction = direction.Unit
	local startPosition = rootPart.Position + direction * (Constants.CombatFx.BasicAttack.StartOffset or 2.5)
	if tostring(sourceArchetype or "") == "DeadMage" then
		warn(("[VFX] DeadMage basic attack server-fire start=%s target=%s"):format(tostring(startPosition), tostring(target.Position)))
	end
	playCombatFx:FireAllClients(
		"BasicAttack",
		startPosition,
		target.Position,
		attackStyle or Constants.AttackStyles.Melee,
		sourceArchetype
	)
end

local function isSupportedAbilityKey(Constants, abilityKey)
	for _, supportedKey in Constants.AbilityKeys do
		if supportedKey == abilityKey then
			return true
		end
	end

	return false
end

local function getDummyTargetConfig(Constants)
	return Constants.DummyTarget or {
		MaxHealth = 100,
		RespawnDelay = 3,
		AliveColor = Color3.fromRGB(255, 255, 255),
		HitColor = Color3.fromRGB(255, 0, 0),
		DeadColor = Color3.fromRGB(60, 60, 60),
	}
end

local function getRemainingCooldown(Constants, player, abilityKey)
	local abilityRules = HeroService and HeroService.GetAbilityRules(Constants, player, abilityKey)
	if not abilityRules then
		if shouldUseUnifiedAbilityConfig(Constants) and Constants and type(Constants.GetDefaultAbilityConfig) == "function" then
			abilityRules = Constants.GetDefaultAbilityConfig(abilityKey)
		else
			local defaultArchetypeName = Constants.Heroes and Constants.Heroes.DefaultArchetype
			local defaultArchetype = defaultArchetypeName and Constants.HeroArchetypes and Constants.HeroArchetypes[defaultArchetypeName]
			local defaultAbilities = defaultArchetype and defaultArchetype.Abilities or Constants.AbilityRules or {}
			abilityRules = defaultAbilities[abilityKey]
		end
	end
	if not abilityRules then
		return 0
	end

	local playerCooldowns = playerAbilityCooldowns[player.UserId]
	if not playerCooldowns then
		return 0
	end

	local lastCastTime = playerCooldowns[abilityKey]
	if not lastCastTime then
		return 0
	end

	local elapsed = os.clock() - lastCastTime
	local remaining = abilityRules.CooldownTime - elapsed

	if remaining > 0 then
		return remaining
	end

	return 0
end

local function startCooldown(Constants, player, abilityKey, abilityRules)
	local playerCooldowns = playerAbilityCooldowns[player.UserId]
	if not playerCooldowns then
		playerCooldowns = {}
		playerAbilityCooldowns[player.UserId] = playerCooldowns
	end

	local now = os.clock()
	playerCooldowns[abilityKey] = now
	player:SetAttribute("CooldownEnd_" .. abilityKey, Workspace:GetServerTimeNow() + (abilityRules.CooldownTime or 0))
end

local function getAbilityManaCost(abilityRules)
	return math.max(tonumber(abilityRules and abilityRules.ManaCost) or 0, 0)
end

local function canPlayerCastWithMana(Constants, player, abilityRules)
	if not HeroService or not HeroService.HasEnoughMana then
		return true
	end

	return HeroService.HasEnoughMana(Constants, player, getAbilityManaCost(abilityRules))
end

local function commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules)
	if HeroService and HeroService.TryConsumeMana then
		local ok = HeroService.TryConsumeMana(Constants, player, getAbilityManaCost(abilityRules))
		if ok ~= true then
			return false
		end
	end

	startCooldown(Constants, player, abilityKey, abilityRules)
	return true
end

local function refundAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules)
	if not player or not abilityKey then
		return
	end

	local manaCost = getAbilityManaCost(abilityRules)
	if manaCost > 0 then
		local maxMana = math.max(tonumber(player:GetAttribute("MaxMana")) or 0, 0)
		local currentMana = math.max(tonumber(player:GetAttribute("Mana")) or 0, 0)
		player:SetAttribute("Mana", math.min(currentMana + manaCost, maxMana))
	end

	local playerCooldowns = playerAbilityCooldowns[player.UserId]
	if playerCooldowns then
		playerCooldowns[abilityKey] = nil
	end
	player:SetAttribute("CooldownEnd_" .. abilityKey, 0)
end

local function getRemainingBasicAttackCooldown(Constants, player)
	local lastAttackTime = playerBasicAttackTimes[player.UserId]
	if not lastAttackTime then
		return 0
	end

	local elapsed = os.clock() - lastAttackTime
	local actionConfig = getResolvedBasicAttackActionConfig(Constants, player)
	local basicAttackCooldown = math.max(tonumber(actionConfig and actionConfig.AttackInterval) or 1.0, 0)
	local remaining = basicAttackCooldown - elapsed
	if remaining > 0 then
		return remaining
	end

	return 0
end

local function startBasicAttackCooldown(player, startedAt)
	playerBasicAttackTimes[player.UserId] = startedAt or os.clock()
end

local function stopPendingBasicAttack(player)
	pendingBasicAttackStateByPlayer[player] = nil
end

local function stopPendingCast(player)
	pendingCastStateByPlayer[player] = nil
end

local function hasPendingAction(player)
	return pendingBasicAttackStateByPlayer[player] ~= nil or pendingCastStateByPlayer[player] ~= nil
end

local function initializeDummyTarget(Constants, dummyTarget)
	local dummyTargetConfig = getDummyTargetConfig(Constants)

	if dummyTarget:GetAttribute("MaxHealth") == nil then
		dummyTarget:SetAttribute("MaxHealth", dummyTargetConfig.MaxHealth)
	end

	if dummyTarget:GetAttribute("Health") == nil then
		dummyTarget:SetAttribute("Health", dummyTargetConfig.MaxHealth)
	end

	dummyTarget.Color = dummyTargetConfig.AliveColor
	dummyTarget.Transparency = 0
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
	end)
end

local function applyDamageToDummyTarget(Constants, dummyTarget, damage)
	local dummyTargetConfig = getDummyTargetConfig(Constants)
	initializeDummyTarget(Constants, dummyTarget)

	local currentHealth = dummyTarget:GetAttribute("Health") or dummyTargetConfig.MaxHealth
	local newHealth = math.max(currentHealth - damage, 0)
	dummyTarget:SetAttribute("Health", newHealth)

	if newHealth > 0 then
		dummyTarget.Color = dummyTargetConfig.HitColor
		task.delay(0.2, function()
			if dummyTarget.Parent and (dummyTarget:GetAttribute("Health") or 0) > 0 then
				dummyTarget.Color = dummyTargetConfig.AliveColor
			end
		end)
		return
	end

	dummyTarget.Color = dummyTargetConfig.DeadColor
	dummyTarget.Transparency = 0.4
	respawnDummyTarget(Constants, dummyTarget)
end

local function isConfiguredTowerName(Constants, towerName, player)
	for _, configuredName in getEnemyTowerNamesForPlayer(Constants, player) do
		if configuredName == towerName then
			return true
		end
	end

	return false
end

local function isConfiguredBaseName(Constants, baseName, player)
	return baseName == getEnemyBaseNameForPlayer(Constants, player)
end

local function isValidLockedTarget(Constants, player, target)
	return isAliveCombatTarget(target) and isEnemyTargetForPlayer(Constants, player, target)
end

local function isFriendlyHeroTargetForPlayer(Constants, player, target)
	if not isAliveCombatTarget(target) or not target or not target:IsA("BasePart") then
		return false
	end
	if target.Name ~= "HumanoidRootPart" and target:GetAttribute("IsEnemyHero") ~= true then
		return false
	end

	local playerTeamName = getPlayerTeamName(Constants, player)
	local targetTeamName = getTargetTeamName(Constants, target)
	if not playerTeamName or not targetTeamName then
		return false
	end

	return playerTeamName == targetTeamName
end

local function isFriendlyHeroOrMinionTargetForPlayer(Constants, player, target)
	if not isAliveCombatTarget(target) or not target or not target:IsA("BasePart") then
		return false
	end

	local playerTeamName = getPlayerTeamName(Constants, player)
	local targetTeamName = getTargetTeamName(Constants, target)
	if not playerTeamName or not targetTeamName or playerTeamName ~= targetTeamName then
		return false
	end

	if target.Name == "HumanoidRootPart" then
		return true
	end

	if target:GetAttribute("IsEnemyHero") == true then
		return true
	end

	if target.Name == Constants.Minions.Name or target.Name == Constants.Minions.RedName then
		return true
	end

	return false
end

local function isLockableTargetForPlayer(Constants, player, target)
	if not isAliveCombatTarget(target) then
		return false
	end

	local playerTeamName = getPlayerTeamName(Constants, player)
	local targetTeamName = getTargetTeamName(Constants, target)
	if not playerTeamName or not targetTeamName then
		return false
	end

	return true
end

local getEdgeAwareDistanceToTarget
local applyStructureDamageWithContribution

local function getLockedTargetInRange(Constants, player, rootPart)
	local lockedTarget = playerLockedTargets[player.UserId]
	if not isValidLockedTarget(Constants, player, lockedTarget) then
		playerLockedTargets[player.UserId] = nil
		return nil
	end

	local distance = getEdgeAwareDistanceToTarget(Constants, rootPart, lockedTarget)
	if distance > HeroService.GetBasicAttackRange(Constants, player) then
		return nil
	end

	return lockedTarget
end

local function getLockedTargetForAbility(Constants, player)
	local lockedTarget = playerLockedTargets[player.UserId]
	if not isLockableTargetForPlayer(Constants, player, lockedTarget) then
		playerLockedTargets[player.UserId] = nil
		return nil
	end

	return lockedTarget
end

local function getTargetHitRadius(Constants, target)
	if not target or not target:IsA("BasePart") then
		return 0
	end

	if target:GetAttribute("IsTower") == true then
		return math.max(6, math.max(target.Size.X, target.Size.Z) * 0.75)
	end

	if target:GetAttribute("IsEnemyHero") == true then
		return 6
	end

	if target:GetAttribute("IsBase") == true then
		return math.max(7, math.max(target.Size.X, target.Size.Z) * 0.75)
	end

	return 5
end

getEdgeAwareDistanceToTarget = function(Constants, rootPart, target)
	if not rootPart or not target or not rootPart:IsA("BasePart") or not target:IsA("BasePart") then
		return math.huge
	end

	local centerDistance = (
		Vector2.new(rootPart.Position.X, rootPart.Position.Z)
		- Vector2.new(target.Position.X, target.Position.Z)
	).Magnitude
	local targetRadius = getTargetHitRadius(Constants, target)
	local sourceRadius = math.max(2, math.max(rootPart.Size.X, rootPart.Size.Z) * 0.5)
	return math.max(centerDistance - targetRadius - sourceRadius, 0)
end

local function isTargetNearSkillPosition(Constants, target, skillPosition, hitRadiusOverride)
	if not isAliveCombatTarget(target) then
		return false
	end

	local hitRadius = hitRadiusOverride or getTargetHitRadius(Constants, target)
	local distance = (skillPosition - target.Position).Magnitude
	return distance <= hitRadius
end

local function isLockedTargetOnAbilityPath(Constants, abilityKey, startPosition, direction, target)
	if not isAliveCombatTarget(target) then
		return false
	end

	local toTarget = target.Position - startPosition
	local forwardDistance = toTarget:Dot(direction)
	if forwardDistance < 0 then
		return false
	end

	local abilityVisual = Constants.AbilityVisuals and Constants.AbilityVisuals[abilityKey]
	if not abilityVisual or not abilityVisual.StepDistance or not abilityVisual.StepCount then
		return false
	end

	local maxDistance = abilityVisual.StepDistance * abilityVisual.StepCount
	if forwardDistance > maxDistance then
		return false
	end

	local closestPoint = startPosition + direction * forwardDistance
	local lateralDistance = (target.Position - closestPoint).Magnitude
	return lateralDistance <= getTargetHitRadius(Constants, target)
end

local function applyAbilityHit(Constants, playerRootPart, abilityKey, target, damage)
	local sourcePlayer = HeroService and HeroService.GetPlayerFromRootPart(playerRootPart) or nil
	if not sourcePlayer or not isEnemyTargetForPlayer(Constants, sourcePlayer, target) then
		return
	end

	local function recordDamage(context)
		if MatchStatsService and MatchStatsService.RecordDamage then
			MatchStatsService.RecordDamage(Constants, sourcePlayer, target, damage, context)
		end
	end

	if (target.Name == Constants.Minions.Name or target.Name == Constants.Minions.RedName) and MinionService then
		MinionService.ApplyDamage(Constants, target, damage, sourcePlayer)
		recordDamage("hero")
	elseif EnemyHeroService and target:GetAttribute("IsEnemyHero") == true then
		EnemyHeroService.ApplyDamageFromPlayer(Constants, target, damage, sourcePlayer)
		recordDamage("hero")
		TowerService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
		if BaseService then
			BaseService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
		end
	elseif target.Name == "HumanoidRootPart" and HeroService then
		local targetHumanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
		if targetHumanoid and targetHumanoid.Health > 0 then
			local targetHealthBefore = targetHumanoid.Health
			HeroService.ApplyDamage(Constants, targetHumanoid, damage, sourcePlayer)
			recordDamage("hero")
			if targetHealthBefore > 0 and targetHumanoid.Health <= 0 then
				HeroService.RecordKill(sourcePlayer)
				if MatchStatsService and MatchStatsService.RecordKill then
					MatchStatsService.RecordKill(Constants, sourcePlayer)
				end
			end
			if MinionService and MinionService.NotifyHeroAggro then
				local sourceTeamName = getPlayerTeamName(Constants, sourcePlayer)
				if sourceTeamName then
					MinionService.NotifyHeroAggro(Constants, target, sourceTeamName)
				end
			end
			TowerService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
			if BaseService then
				BaseService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
			end
		end
	elseif TowerService and target:GetAttribute("IsTower") == true and isConfiguredTowerName(Constants, target.Name, sourcePlayer) then
		recordDamage("tower")
		if applyStructureDamageWithContribution then
			applyStructureDamageWithContribution(Constants, sourcePlayer, target, damage, function()
				return TowerService.ApplyDamage(Constants, target, damage, sourcePlayer)
			end)
		else
			TowerService.ApplyDamage(Constants, target, damage, sourcePlayer)
		end
		TowerService.NotifyHeroAttackedTower(Constants, target, playerRootPart)
	elseif BaseService and target:GetAttribute("IsBase") == true and isConfiguredBaseName(Constants, target.Name, sourcePlayer) then
		recordDamage("tower")
		if applyStructureDamageWithContribution then
			applyStructureDamageWithContribution(Constants, sourcePlayer, target, damage, function()
				return BaseService.ApplyDamage(Constants, target, damage)
			end)
		else
			BaseService.ApplyDamage(Constants, target, damage)
		end
		BaseService.NotifyHeroAttackedBase(Constants, target, playerRootPart)
	else
		applyDamageToDummyTarget(Constants, target, damage)
	end
end

local function getLockedTargetInCastRange(Constants, player, rootPart, castRange)
	local lockedTarget = getLockedTargetForAbility(Constants, player)
	if not lockedTarget then
		return nil
	end

	local distance = getEdgeAwareDistanceToTarget(Constants, rootPart, lockedTarget)
	if distance > castRange then
		return nil
	end

	return lockedTarget
end

local function getLockedTargetInCastRangeMatching(Constants, player, rootPart, castRange, predicate)
	local lockedTarget = getLockedTargetInCastRange(Constants, player, rootPart, castRange)
	if not lockedTarget then
		return nil
	end
	if predicate and not predicate(lockedTarget) then
		return nil
	end
	return lockedTarget
end

local function getAbilityRules(Constants, player, abilityKey)
	local abilityRules = HeroService and HeroService.GetAbilityRules(Constants, player, abilityKey)
	if abilityRules then
		return abilityRules
	end

	if shouldUseUnifiedAbilityConfig(Constants) and Constants and type(Constants.GetDefaultAbilityConfig) == "function" then
		return Constants.GetDefaultAbilityConfig(abilityKey)
	end

	local defaultArchetypeName = Constants.Heroes and Constants.Heroes.DefaultArchetype
	local defaultArchetype = defaultArchetypeName and Constants.HeroArchetypes and Constants.HeroArchetypes[defaultArchetypeName]
	local defaultAbilities = defaultArchetype and defaultArchetype.Abilities or Constants.AbilityRules or {}
	return defaultAbilities[abilityKey]
end

local function getAbilityVisual(Constants, player, abilityKey)
	local heroConfig = HeroService and HeroService.GetHeroConfig(Constants, player)
	local abilityRules = nil
	if shouldUseUnifiedAbilityConfig(Constants) and Constants and type(Constants.ResolveHeroAbilityConfig) == "function" then
		abilityRules = Constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
	end
	if not abilityRules then
		abilityRules = heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey]
	end
	return abilityRules and abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
end

local function isPlayerStunned(player)
	return (player:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function isPlayerRooted(player)
	return (player:GetAttribute("RootedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function isHumanoidMovingByInput(humanoid)
	return humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.05
end

local function restorePlayerWalkSpeed(Constants, player)
	if not player or not player.Parent then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if isPlayerStunned(player) or isPlayerRooted(player) then
		humanoid.WalkSpeed = 0
		return
	end

	local heroConfig = HeroService and HeroService.GetHeroConfig(Constants, player)
	humanoid.WalkSpeed = (heroConfig and heroConfig.WalkSpeed) or Constants.Heroes.AliveWalkSpeed
end

local function clearPlayerActionLock(Constants, player, expectedToken)
	if not player then
		return
	end

	local activeToken = activeActionLockTokenByPlayer[player]
	if expectedToken ~= nil and activeToken ~= expectedToken then
		return
	end

	activeActionLockTokenByPlayer[player] = nil
	player:SetAttribute("IsActionLocked", false)
	player:SetAttribute("IsWindingUp", false)
	player:SetAttribute("CurrentAction", "")
	player:SetAttribute("ActionLockEndsAt", 0)
	player:SetAttribute("WindupEndsAt", 0)
	restorePlayerWalkSpeed(Constants, player)
end

local function applyPlayerActionLock(Constants, player, actionName, duration)
	if not player or duration <= 0 then
		return nil
	end

	local token = tostring(os.clock()) .. ":" .. tostring(player.UserId) .. ":" .. tostring(actionName)
	activeActionLockTokenByPlayer[player] = token

	local lockEndTime = Workspace:GetServerTimeNow() + duration
	player:SetAttribute("IsActionLocked", true)
	player:SetAttribute("IsWindingUp", true)
	player:SetAttribute("CurrentAction", tostring(actionName or ""))
	player:SetAttribute("ActionLockEndsAt", lockEndTime)
	player:SetAttribute("WindupEndsAt", lockEndTime)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.WalkSpeed = 0
	end

	return token
end

getResolvedBasicAttackActionConfig = function(Constants, player)
	local heroConfig = HeroService and HeroService.GetHeroConfig(Constants, player) or nil
	if type(Constants.ResolveHeroBasicAttackActionConfig) == "function" then
		return Constants.ResolveHeroBasicAttackActionConfig(heroConfig)
	end

	return {
		Windup = 0,
		CastPoint = 0,
		AttackInterval = tonumber(heroConfig and heroConfig.BasicAttackCooldown) or Constants.Heroes.BasicAttackCooldown or 1.0,
		HardRecovery = 0,
		CanMoveAfterFire = true,
	}
end

getResolvedAbilityActionConfig = function(Constants, player, abilityKey)
	local heroConfig = HeroService and HeroService.GetHeroConfig(Constants, player) or nil
	if type(Constants.ResolveHeroAbilityActionConfig) == "function" then
		return Constants.ResolveHeroAbilityActionConfig(heroConfig, abilityKey)
	end

	return {
		CastLeadTime = 0,
		CastPoint = 0,
		HardRecovery = 0,
		CanMoveAfterFire = true,
		InterruptOnMoveBeforeCommit = true,
		CooldownStartsAt = "Commit",
	}
end

local function applyRootEffect(Constants, target, duration)
	if duration <= 0 or not target then
		return
	end

	local rootEndTime = Workspace:GetServerTimeNow() + duration
	target:SetAttribute("RootedUntil", rootEndTime)

	if target:GetAttribute("IsEnemyHero") == true and EnemyHeroService and EnemyHeroService.ApplyRoot then
		EnemyHeroService.ApplyRoot(Constants, target, duration)
		return
	end

	if target.Name == "HumanoidRootPart" and HeroService and HeroService.ApplyRoot then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer then
			targetPlayer:SetAttribute("RootedUntil", rootEndTime)
			HeroService.ApplyRoot(Constants, targetPlayer, duration)
		end
		return
	end

	if MinionService and MinionService.ApplyRoot then
		MinionService.ApplyRoot(Constants, target, duration)
		return
	end
end

local function applySlowEffect(Constants, target, duration, slowFactor)
	if duration <= 0 or not target then
		return
	end

	local slowEndTime = Workspace:GetServerTimeNow() + duration
	local appliedSlowFactor = math.clamp(tonumber(slowFactor) or 0, 0, 0.95)
	if appliedSlowFactor <= 0 then
		return
	end

	target:SetAttribute("SlowUntil", math.max(target:GetAttribute("SlowUntil") or 0, slowEndTime))
	target:SetAttribute("SlowFactor", math.max(tonumber(target:GetAttribute("SlowFactor")) or 0, appliedSlowFactor))

	if target:GetAttribute("IsEnemyHero") == true and EnemyHeroService and EnemyHeroService.ApplySlow then
		EnemyHeroService.ApplySlow(Constants, target, duration, appliedSlowFactor)
		return
	end

	if target.Name == "HumanoidRootPart" and HeroService and HeroService.ApplySlow then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer then
			targetPlayer:SetAttribute("SlowUntil", math.max(targetPlayer:GetAttribute("SlowUntil") or 0, slowEndTime))
			targetPlayer:SetAttribute(
				"SlowFactor",
				math.max(tonumber(targetPlayer:GetAttribute("SlowFactor")) or 0, appliedSlowFactor)
			)
			HeroService.ApplySlow(Constants, targetPlayer, duration, appliedSlowFactor)
		end
		return
	end

	if MinionService and MinionService.ApplySlow then
		MinionService.ApplySlow(Constants, target, duration, appliedSlowFactor)
	end
end

local function clearStunOnTarget(target)
	if not target or not target.Parent then
		return
	end

	target:SetAttribute("StunnedUntil", 0)

	if target:GetAttribute("IsEnemyHero") == true then
		if EnemyHeroService and EnemyHeroService.RefreshStatusLabel then
			EnemyHeroService.RefreshStatusLabel(target)
		end
		return
	end

	if target.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer then
			targetPlayer:SetAttribute("StunnedUntil", 0)
		end
	end
end

local function refreshStatusLabelForTarget(Constants, target)
	if not target or not target.Parent then
		return
	end

	if target:GetAttribute("IsEnemyHero") == true then
		if EnemyHeroService and EnemyHeroService.RefreshStatusLabel then
			EnemyHeroService.RefreshStatusLabel(target)
		end
		return
	end

	if target.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer and HeroService and HeroService.RefreshStatusLabel then
			HeroService.RefreshStatusLabel(targetPlayer)
		end
		return
	end

	if MinionService and MinionService.RefreshStatusLabel then
		MinionService.RefreshStatusLabel(Constants, target)
	end
end

local function startDotLabelRefreshLoop(Constants, target)
	if not target or not target.Parent then
		return
	end

	task.spawn(function()
		while target.Parent and (target:GetAttribute("DotUntil") or 0) > Workspace:GetServerTimeNow() do
			refreshStatusLabelForTarget(Constants, target)
			task.wait(0.1)
		end

		if target.Parent then
			refreshStatusLabelForTarget(Constants, target)
		end
	end)
end

local function startDotEffect(Constants, sourceRootPart, abilityKey, target, effectConfig)
	if not target or not sourceRootPart or not sourceRootPart.Parent then
		return
	end

	local duration = math.max(tonumber(effectConfig.Duration) or 0, 0)
	local tickInterval = math.max(tonumber(effectConfig.TickInterval) or 0.25, 0.1)
	local damagePerTick = math.max(tonumber(effectConfig.NumericValue) or 0, 0)
	if duration <= 0 or damagePerTick <= 0 then
		return
	end

	local statusKey = tostring(effectConfig.Key or (abilityKey .. "_DoT"))
	local sourceId = tostring(sourceRootPart) .. ":" .. tostring(abilityKey)
	local token = tostring(os.clock()) .. ":" .. sourceId
	local dotKey = tostring(target) .. ":" .. statusKey .. ":" .. sourceId
	local dotEndTime = Workspace:GetServerTimeNow() + duration
	activeDotEffects[dotKey] = token
	target:SetAttribute("DotUntil", dotEndTime)
	if target.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer then
			targetPlayer:SetAttribute("DotUntil", dotEndTime)
		end
	end
	refreshStatusLabelForTarget(Constants, target)
	startDotLabelRefreshLoop(Constants, target)

	if StatusService and StatusService.ApplyStatus then
		StatusService.ApplyStatus(Constants, target, {
			Key = statusKey,
			StatusType = Constants.StatusTypes.DoT,
			Duration = duration,
			TickInterval = tickInterval,
			NumericValue = damagePerTick,
			MaxStacks = tonumber(effectConfig.MaxStacks) or 1,
			SourceId = sourceId,
		}, sourceRootPart)
	end

	task.spawn(function()
		local startTime = os.clock()
		while activeDotEffects[dotKey] == token do
			if not target.Parent or not sourceRootPart.Parent or not isAliveCombatTarget(target) then
				break
			end
			if os.clock() - startTime > duration then
				break
			end

			applyAbilityHit(Constants, sourceRootPart, abilityKey, target, damagePerTick)
			task.wait(tickInterval)
		end

		local isOwner = activeDotEffects[dotKey] == token
		if isOwner then
			activeDotEffects[dotKey] = nil
			if target.Name == "HumanoidRootPart" then
				local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
				if targetPlayer then
					targetPlayer:SetAttribute("DotUntil", 0)
				end
			end
			target:SetAttribute("DotUntil", 0)
			refreshStatusLabelForTarget(Constants, target)
		end
		if isOwner and StatusService and StatusService.RemoveStatus then
			StatusService.RemoveStatus(Constants, target, statusKey, "expired")
		end
	end)
end

local function applyStatusEffects(Constants, sourceRootPart, abilityKey, target, abilityRules)
	local statusEffects = abilityRules and abilityRules.StatusEffects
	if type(statusEffects) ~= "table" then
		return
	end

	for _, effectConfig in statusEffects do
		if type(effectConfig) == "table" then
			local statusType = tostring(effectConfig.StatusType or effectConfig.Type or ""):lower()
			if statusType == tostring(Constants.StatusTypes.DoT):lower() then
				startDotEffect(Constants, sourceRootPart, abilityKey, target, effectConfig)
			elseif statusType == tostring(Constants.StatusTypes.Root):lower() then
				local duration = math.max(tonumber(effectConfig.Duration) or 0, 0)
				if duration > 0 then
					if effectConfig.ClearStunOnApply == true then
						clearStunOnTarget(target)
					end
					if StatusService and StatusService.ApplyStatus then
						StatusService.ApplyStatus(Constants, target, {
							Key = effectConfig.Key or (abilityKey .. "_Root"),
							StatusType = Constants.StatusTypes.Root,
							Duration = duration,
							MaxStacks = tonumber(effectConfig.MaxStacks) or 1,
						}, sourceRootPart)
					end
					applyRootEffect(Constants, target, duration)
				end
			elseif statusType == tostring(Constants.StatusTypes.Slow):lower() then
				local duration = math.max(tonumber(effectConfig.Duration) or 0, 0)
				local slowFactor = math.max(tonumber(effectConfig.NumericValue) or 0, 0)
				if duration > 0 and slowFactor > 0 then
					if StatusService and StatusService.ApplyStatus then
						StatusService.ApplyStatus(Constants, target, {
							Key = effectConfig.Key or (abilityKey .. "_Slow"),
							StatusType = Constants.StatusTypes.Slow,
							Duration = duration,
							NumericValue = slowFactor,
							MaxStacks = tonumber(effectConfig.MaxStacks) or 1,
						}, sourceRootPart)
					end
					applySlowEffect(Constants, target, duration, slowFactor)
				end
			end
		end
	end
end

local function findVfxTemplate(archetypeName, templateName)
	if not templateName or templateName == "" then
		return nil
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local vfx = assets and assets:FindFirstChild("VFX")
	local archetypeFolder = vfx and archetypeName and vfx:FindFirstChild(archetypeName)
	if not archetypeFolder then
		return nil
	end

	local direct = archetypeFolder:FindFirstChild(templateName)
	if direct then
		return direct
	end

	if archetypeName == "DeadMage" then
		local aliases = {
			DeadMageQFx = "QSkillFx",
			DeadMageEFx = "ESkillFx",
			DeadMageRFx = "RSkillFx",
		}
		local aliasName = aliases[templateName]
		if aliasName then
			return archetypeFolder:FindFirstChild(aliasName)
		end
	end

	return nil
end

local function createChannelBeam(casterRoot, targetPart)
	if not casterRoot or not targetPart or not casterRoot.Parent or not targetPart.Parent then
		return nil
	end

	local casterAttachment = Instance.new("Attachment")
	casterAttachment.Name = "DeadMageChannelFrom"
	casterAttachment.Parent = casterRoot
	casterAttachment.Position = Vector3.new(0, 1.2, 0)

	local targetAttachment = Instance.new("Attachment")
	targetAttachment.Name = "DeadMageChannelTo"
	targetAttachment.Parent = targetPart
	targetAttachment.Position = Vector3.new(0, 1.2, 0)

	local beam = nil

	local customFx = nil
	local customFxConnection = nil
	local customTemplate = findVfxTemplate("DeadMage", "DeadMageRFx")
	if customTemplate then
		customFx = customTemplate:Clone()
		customFx.Name = "DeadMageChannelFx"
		if customFx:IsA("BasePart") then
			customFx.Anchored = true
			customFx.CanCollide = false
			customFx.CanTouch = false
			customFx.CanQuery = false
		end
		customFx.Parent = Workspace

		local function updateCustomFx()
			if not customFx or not customFx.Parent or not casterRoot.Parent or not targetPart.Parent then
				return
			end
			local startPos = casterRoot.Position + Vector3.new(0, 1.2, 0)
			local endPos = targetPart.Position + Vector3.new(0, 1.2, 0)
			local direction = endPos - startPos
			local length = math.max(direction.Magnitude, 0.5)
			local midpoint = startPos + direction * 0.5
			if customFx:IsA("BasePart") then
				local currentSize = customFx.Size
				customFx.Size = Vector3.new(length, currentSize.Y, currentSize.Z)
				customFx.CFrame = CFrame.lookAt(midpoint, endPos) * CFrame.Angles(0, math.rad(90), 0)
				local a0 = customFx:FindFirstChild("A0")
				local a1 = customFx:FindFirstChild("A1")
				if a0 and a0:IsA("Attachment") then
					a0.Position = Vector3.new(-length * 0.5, 0, 0)
				end
				if a1 and a1:IsA("Attachment") then
					a1.Position = Vector3.new(length * 0.5, 0, 0)
				end
			elseif customFx:IsA("Model") then
				customFx:PivotTo(CFrame.lookAt(midpoint, endPos))
			end
		end

		updateCustomFx()
		customFxConnection = RunService.Heartbeat:Connect(updateCustomFx)
	else
		beam = Instance.new("Beam")
		beam.Name = "DeadMageChannelBeam"
		beam.Attachment0 = casterAttachment
		beam.Attachment1 = targetAttachment
		beam.Width0 = 0.35
		beam.Width1 = 0.35
		beam.Brightness = 2
		beam.Segments = 10
		beam.FaceCamera = true
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(Color3.fromRGB(70, 255, 120))
		beam.Parent = casterRoot
	end

	return {
		beam = beam,
		casterAttachment = casterAttachment,
		targetAttachment = targetAttachment,
		customFx = customFx,
		customFxConnection = customFxConnection,
	}
end

local function destroyChannelBeam(beamState)
	if not beamState then
		return
	end
	if beamState.beam and beamState.beam.Parent then
		beamState.beam:Destroy()
	end
	if beamState.casterAttachment and beamState.casterAttachment.Parent then
		beamState.casterAttachment:Destroy()
	end
	if beamState.targetAttachment and beamState.targetAttachment.Parent then
		beamState.targetAttachment:Destroy()
	end
	if beamState.customFxConnection then
		beamState.customFxConnection:Disconnect()
	end
	if beamState.customFx and beamState.customFx.Parent then
		beamState.customFx:Destroy()
	end
end

local function interruptChanneling(Constants, player, reason)
	local state = activeChannelStateByPlayer[player]
	if not state then
		return false
	end

	activeChannelStateByPlayer[player] = nil
	clearPlayerActionLock(Constants, player)
	player:SetAttribute("IsChanneling", false)
	player:SetAttribute("ChannelingEndsAt", 0)
	destroyChannelBeam(state.beamState)
	restorePlayerWalkSpeed(Constants, player)
	if reason ~= "completed" and state.refundOnInterrupt == true then
		refundAbilityManaAndCooldown(Constants, player, state.abilityKey, state.abilityRules)
	end
	if StatusService and StatusService.InterruptChanneling and state.rootPart then
		StatusService.InterruptChanneling(Constants, state.rootPart, reason or "interrupt")
	end
	return true
end

local function healFriendlyHeroesInRange(Constants, sourcePlayer, centerPosition, radius, amount)
	if amount <= 0 or not HeroService or not sourcePlayer then
		return 0
	end

	local teamName = getPlayerTeamName(Constants, sourcePlayer)
	if not teamName then
		return 0
	end

	local totalHealed = 0
	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, radius, centerPosition, teamName) do
		local humanoid = heroInfo.humanoid
		if humanoid and humanoid.Health > 0 then
			local previousHealth = humanoid.Health
			humanoid.Health = math.min(humanoid.Health + amount, humanoid.MaxHealth)
			totalHealed += math.max(humanoid.Health - previousHealth, 0)
		end
	end

	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if heroesFolder and EnemyHeroService and EnemyHeroService.ApplyHeal then
		for _, candidate in heroesFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate:GetAttribute("IsEnemyHero") == true
				and candidate:GetAttribute("TeamSide") == teamName
				and (candidate:GetAttribute("Health") or 0) > 0
				and (candidate.Position - centerPosition).Magnitude <= radius
			then
				totalHealed += EnemyHeroService.ApplyHeal(Constants, candidate, amount)
			end
		end
	end

	if MinionService then
		local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
		if minionsFolder then
			for _, candidate in minionsFolder:GetChildren() do
				if candidate:IsA("BasePart")
					and candidate:GetAttribute("TeamName") == teamName
					and (candidate:GetAttribute("Health") or 0) > 0
					and (candidate.Position - centerPosition).Magnitude <= radius
				then
					totalHealed += MinionService.ApplyHeal(Constants, candidate, amount)
				end
			end
		end
	end

	if totalHealed > 0 and MatchStatsService and MatchStatsService.RecordHeal then
		MatchStatsService.RecordHeal(Constants, sourcePlayer, totalHealed)
	end

	return totalHealed
end

local function healFriendlyHeroesInCone(Constants, sourcePlayer, rootPart, range, coneAngle, amount)
	if amount <= 0 or not HeroService or not sourcePlayer or not rootPart then
		return 0
	end

	local teamName = getPlayerTeamName(Constants, sourcePlayer)
	if not teamName then
		return 0
	end

	local forward = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	if forward.Magnitude <= 0.01 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end

	local halfAngleDegrees = math.max(tonumber(coneAngle) or 45, 1) * 0.5
	local minDot = math.cos(math.rad(halfAngleDegrees))
	local totalHealed = 0

	for _, heroInfo in HeroService.GetLivingHeroesInRange(Constants, range, rootPart.Position, teamName) do
		local targetRoot = heroInfo.rootPart
		local humanoid = heroInfo.humanoid
		if targetRoot and humanoid and humanoid.Health > 0 then
			local planar = Vector3.new(
				targetRoot.Position.X - rootPart.Position.X,
				0,
				targetRoot.Position.Z - rootPart.Position.Z
			)
			local planarMagnitude = planar.Magnitude
			local inCone = false
			if planarMagnitude <= 0.01 then
				inCone = true
			else
				local direction = planar / planarMagnitude
				inCone = direction:Dot(forward) >= minDot
			end

			if inCone then
				local previousHealth = humanoid.Health
				humanoid.Health = math.min(humanoid.Health + amount, humanoid.MaxHealth)
				totalHealed += math.max(humanoid.Health - previousHealth, 0)
			end
		end
	end

	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if heroesFolder and EnemyHeroService and EnemyHeroService.ApplyHeal then
		for _, candidate in heroesFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate:GetAttribute("IsEnemyHero") == true
				and candidate:GetAttribute("TeamSide") == teamName
				and (candidate:GetAttribute("Health") or 0) > 0
			then
				local planar = Vector3.new(
					candidate.Position.X - rootPart.Position.X,
					0,
					candidate.Position.Z - rootPart.Position.Z
				)
				local planarMagnitude = planar.Magnitude
				local inCone = false
				if planarMagnitude <= 0.01 then
					inCone = true
				else
					local direction = planar / planarMagnitude
					inCone = direction:Dot(forward) >= minDot
				end

				if planarMagnitude <= range and inCone then
					totalHealed += EnemyHeroService.ApplyHeal(Constants, candidate, amount)
				end
			end
		end
	end

	if MinionService then
		local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
		if minionsFolder then
			for _, candidate in minionsFolder:GetChildren() do
				if candidate:IsA("BasePart")
					and candidate:GetAttribute("TeamName") == teamName
					and (candidate:GetAttribute("Health") or 0) > 0
				then
					local planar = Vector3.new(
						candidate.Position.X - rootPart.Position.X,
						0,
						candidate.Position.Z - rootPart.Position.Z
					)
					local planarMagnitude = planar.Magnitude
					local inCone = false
					if planarMagnitude <= range then
						if planarMagnitude <= 0.01 then
							inCone = true
						else
							local direction = planar / planarMagnitude
							inCone = direction:Dot(forward) >= minDot
						end
					end
					if inCone then
						totalHealed += MinionService.ApplyHeal(Constants, candidate, amount)
					end
				end
			end
		end
	end

	if totalHealed > 0 and MatchStatsService and MatchStatsService.RecordHeal then
		MatchStatsService.RecordHeal(Constants, sourcePlayer, totalHealed)
	end

	return totalHealed
end

local function handleChannelingAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local requireTarget = abilityRules.RequireTarget ~= false
	local target = requireTarget
		and getLockedTargetInCastRangeMatching(
			Constants,
			player,
			rootPart,
			abilityRules.CastRange or 30,
			function(candidate)
				return isEnemyTargetForPlayer(Constants, player, candidate)
			end
		)
		or nil
	if requireTarget and not target then
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	interruptChanneling(Constants, player, "recast")

	local duration = math.max(tonumber(abilityRules.Duration) or 0, 0)
	local tickInterval = math.max(tonumber(abilityRules.TickInterval) or 0.2, 0.1)
	local damagePerTick = math.max(tonumber(abilityRules.DamagePerTick) or 0, 0)
	local healPerTick = math.max(tonumber(abilityRules.HealPerTick) or 0, 0)
	local burstDamageOnComplete = math.max(tonumber(abilityRules.BurstDamageOnComplete) or 0, 0)
	local healRadius = math.max(tonumber(abilityRules.HealRadius) or 18, 1)
	local linkBreakDistance = math.max(tonumber(abilityRules.LinkBreakDistance) or (abilityRules.CastRange or 30), 1)
	local refundOnInterrupt = abilityRules.RefundOnInterrupt == true
	local startedAt = os.clock()
	local token = tostring(startedAt) .. ":" .. tostring(player.UserId)
	if HeroService.GetHeroArchetypeName(Constants, player) == "DeadMage" and abilityKey == "R" then
		warn(("[VFX] DeadMage R server-enter target=%s"):format(target and target:GetFullName() or "nil"))
	end
	local beamState = target and createChannelBeam(rootPart, target) or nil

	activeChannelStateByPlayer[player] = {
		token = token,
		rootPart = rootPart,
		target = target,
		abilityKey = abilityKey,
		abilityRules = abilityRules,
		refundOnInterrupt = refundOnInterrupt,
		beamState = beamState,
	}
	player:SetAttribute("IsChanneling", true)
	player:SetAttribute("ChannelingEndsAt", Workspace:GetServerTimeNow() + duration)

	if playAbilityFx and not requireTarget then
		playAbilityFx:FireAllClients(abilityKey, rootPart.Position)
	end

	if StatusService and StatusService.ApplyStatus then
		StatusService.ApplyStatus(Constants, rootPart, {
			Key = "Channeling",
			StatusType = Constants.StatusTypes.Buff,
			Duration = duration,
			InterruptOnMove = true,
			InterruptOnStun = true,
			InterruptOnOutOfRange = true,
			SourceId = tostring(player.UserId),
		}, rootPart)
	end

	task.spawn(function()
		while activeChannelStateByPlayer[player] and activeChannelStateByPlayer[player].token == token do
			local state = activeChannelStateByPlayer[player]
			if not state or not rootPart.Parent or (target and not target.Parent) then
				interruptChanneling(Constants, player, "target_lost")
				break
			end
			if humanoid.Health <= 0 or (target and not isAliveCombatTarget(target)) then
				interruptChanneling(Constants, player, "dead")
				break
			end
			if isPlayerStunned(player) then
				interruptChanneling(Constants, player, "stunned")
				break
			end
			if isHumanoidMovingByInput(humanoid) then
				interruptChanneling(Constants, player, "moved")
				break
			end
			if target and (target.Position - rootPart.Position).Magnitude > linkBreakDistance then
				interruptChanneling(Constants, player, "out_of_range")
				break
			end
			if os.clock() - startedAt > duration then
				if target and burstDamageOnComplete > 0 and isAliveCombatTarget(target) then
					applyAbilityHit(Constants, rootPart, abilityKey, target, burstDamageOnComplete)
					if playAbilityFx then
						local releaseDirection = target.Position - rootPart.Position
						if releaseDirection.Magnitude <= 0.01 then
							releaseDirection = rootPart.CFrame.LookVector
						else
							releaseDirection = releaseDirection.Unit
						end
						playAbilityFx:FireAllClients(abilityKey, rootPart.Position, releaseDirection, "ElfArcherRRelease")
					end
				end
				interruptChanneling(Constants, player, "completed")
				break
			end

			if target and damagePerTick > 0 then
				applyAbilityHit(Constants, rootPart, abilityKey, target, damagePerTick)
			end
			if healPerTick > 0 then
				healFriendlyHeroesInRange(Constants, player, rootPart.Position, healRadius, healPerTick)
			end

			task.wait(tickInterval)
		end
	end)
end

local function handleTargetedSingleAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local visualConfig = getAbilityVisual(Constants, player, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local heroArchetypeName = HeroService.GetHeroArchetypeName(Constants, player)
	local target = getLockedTargetInCastRangeMatching(
		Constants,
		player,
		rootPart,
		abilityRules.CastRange or 70,
		function(candidate)
			return isEnemyTargetForPlayer(Constants, player, candidate)
		end
	)
	if not target then
		return
	end

	local startPosition = rootPart.Position
	local toTarget = target.Position - startPosition
	local direction = toTarget.Magnitude > 0 and toTarget.Unit or rootPart.CFrame.LookVector
	local scaledDamage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end
	if heroArchetypeName == "DeadMage" and (abilityKey == "Q" or abilityKey == "E") then
		warn(("[VFX] DeadMage %s server-fire target=%s visualPart=%s hitPart=%s attachPart=%s")
			:format(
				tostring(abilityKey),
				target and target:GetFullName() or "nil",
				tostring(visualConfig and visualConfig.PartName),
				tostring(visualConfig and visualConfig.HitPartName),
				tostring(visualConfig and visualConfig.AttachPartName)
			))
	end
	local impactPosition = target.Position
	local travelTime = 0
	if visualConfig and visualConfig.PartName then
		playAbilityFx:FireAllClients(abilityKey, startPosition, direction, visualConfig.PartName, target.Position)
		local stepDistance = math.max(tonumber(visualConfig.StepDistance) or 0, 0.01)
		local stepTime = math.max(tonumber(visualConfig.StepTime) or 0, 0.01)
		local projectileSpeed = stepDistance / stepTime
		travelTime = math.max((impactPosition - startPosition).Magnitude / projectileSpeed, 0)
	end
	if scaledDamage > 0 then
		applyAbilityHit(Constants, rootPart, abilityKey, target, scaledDamage)
	end
	applyStatusEffects(Constants, rootPart, abilityKey, target, abilityRules)
	if visualConfig and visualConfig.PartName == "QSkillFx" then
		task.delay(travelTime, function()
			playAbilityFx:FireAllClients(abilityKey, impactPosition, nil, "QSkillHit")
		end)
	end
	if visualConfig and visualConfig.AttachPartName == "DeadMageQFx" then
		local attachDuration = 0
		if abilityRules.StatusEffects and abilityRules.StatusEffects[1] then
			attachDuration = tonumber(abilityRules.StatusEffects[1].Duration) or 0
		end
		task.delay(travelTime, function()
			playAbilityFx:FireAllClients(abilityKey, impactPosition, nil, visualConfig.AttachPartName, nil, target, attachDuration)
		end)
	end
	if visualConfig and visualConfig.HitPartName == "DeadMageEFx" then
		local attachDuration = 0
		if abilityRules.StatusEffects and abilityRules.StatusEffects[1] then
			attachDuration = tonumber(abilityRules.StatusEffects[1].Duration) or 0
		end
		playAbilityFx:FireAllClients(abilityKey, impactPosition, nil, visualConfig.HitPartName, nil, target, attachDuration)
	end
end

local function handleProjectilePierceAoeAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local minionsFolder = Workspace:WaitForChild("Minions")
	local visualConfig = getAbilityVisual(Constants, player, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)
	local direction = rootPart.CFrame.LookVector
	local startPosition = (rootPart.CFrame * CFrame.new(0, 0, -visualConfig.StartOffset)).Position
	local skillPosition = startPosition
	local hitTargets = {}
	local scaledDamage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end
	if visualConfig then
		playAbilityFx:FireAllClients(abilityKey, startPosition, direction, visualConfig.PartName)
	end

	for _ = 1, visualConfig.StepCount do
		skillPosition = skillPosition + direction * visualConfig.StepDistance
		for _, candidate in minionsFolder:GetChildren() do
			if candidate:IsA("BasePart") and not hitTargets[candidate] then
				local candidateHealth = candidate:GetAttribute("Health") or 0
				local isDummyTarget = candidate.Name == "DummyTarget"
				local isMinionTarget = candidate.Name == enemyMinionName
				if candidateHealth > 0 and (isDummyTarget or isMinionTarget) then
					if isTargetNearSkillPosition(Constants, candidate, skillPosition, abilityRules.HitRadius) then
						hitTargets[candidate] = true
						applyAbilityHit(Constants, rootPart, abilityKey, candidate, scaledDamage)
					end
				end
			end
		end

		forEachEnemyHeroTarget(Constants, player, skillPosition, abilityRules.HitRadius or 6, function(enemyTarget)
			if not hitTargets[enemyTarget] and isTargetNearSkillPosition(Constants, enemyTarget, skillPosition, abilityRules.HitRadius) then
				hitTargets[enemyTarget] = true
				applyAbilityHit(Constants, rootPart, abilityKey, enemyTarget, scaledDamage)
			end
		end)

		local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
			or Workspace:FindFirstChild("Tower")
			or Workspace:FindFirstChild("Towers")
		if towerFolder then
			for _, towerName in getEnemyTowerNamesForPlayer(Constants, player) do
				local tower = towerFolder:FindFirstChild(towerName)
				if tower and not hitTargets[tower] then
					local towerHealth = tower:GetAttribute("Health") or 0
					if towerHealth > 0 and isTargetNearSkillPosition(Constants, tower, skillPosition, abilityRules.HitRadius) then
						hitTargets[tower] = true
						applyAbilityHit(Constants, rootPart, abilityKey, tower, scaledDamage)
					end
				end
			end
		end

		local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
		if basesFolder then
			local enemyBaseName = getEnemyBaseNameForPlayer(Constants, player)
			local enemyBase = enemyBaseName and basesFolder:FindFirstChild(enemyBaseName)
			if enemyBase and not hitTargets[enemyBase] then
				local baseHealth = enemyBase:GetAttribute("Health") or 0
				if baseHealth > 0 and isTargetNearSkillPosition(Constants, enemyBase, skillPosition, abilityRules.HitRadius) then
					hitTargets[enemyBase] = true
					applyAbilityHit(Constants, rootPart, abilityKey, enemyBase, scaledDamage)
				end
			end
		end

		task.wait(visualConfig.StepTime)
	end
end

applyStructureDamageWithContribution = function(Constants, player, structurePart, damage, applyFn)
	if not player or not structurePart or not structurePart.Parent or not applyFn then
		return false
	end

	local healthBefore = structurePart:GetAttribute("Health") or 0
	if healthBefore <= 0 then
		return false
	end

	local ok = applyFn()
	if ok == true and HeroService and HeroService.RecordDestroy then
		local dealt = math.max(math.min(damage, healthBefore), 0)
		if dealt > 0 then
			HeroService.RecordDestroy(player, dealt)
		end
	end

	return ok == true
end

local function doesInstanceBlockDash(instance)
	local current = instance
	while current and current ~= Workspace do
		if current:GetAttribute("BlocksDash") == true then
			return true
		end
		current = current.Parent
	end

	return false
end

local function doesRaycastResultBlockDash(result)
	if not result then
		return false
	end

	if result.Instance == Workspace.Terrain then
		return true
	end

	return doesInstanceBlockDash(result.Instance)
end

local function getDashDestination(rootPart, dashDirection, dashDistance)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
	raycastParams.IgnoreWater = true

	local filterInstances = { rootPart.Parent }
	local currentOrigin = rootPart.Position
	local remainingDistance = dashDistance
	local safetyGap = 2
	local maxIterations = 12

	for _ = 1, maxIterations do
		raycastParams.FilterDescendantsInstances = filterInstances
		local result = Workspace:Raycast(currentOrigin, dashDirection * remainingDistance, raycastParams)
		if not result then
			return rootPart.Position + dashDirection * dashDistance
		end

		if doesRaycastResultBlockDash(result) then
			local traveledDistance = (result.Position - rootPart.Position).Magnitude
			local allowedDistance = math.max(traveledDistance - safetyGap, 0)
			return rootPart.Position + dashDirection * math.min(allowedDistance, dashDistance)
		end

		table.insert(filterInstances, result.Instance)
		local traveledFromCurrent = (result.Position - currentOrigin).Magnitude
		remainingDistance -= traveledFromCurrent
		if remainingDistance <= 0.1 then
			return rootPart.Position + dashDirection * dashDistance
		end

		currentOrigin = result.Position + dashDirection * 0.1
	end

	return rootPart.Position + dashDirection * dashDistance
end

local function handleDashAbility(Constants, _playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local dashDirection = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	if dashDirection.Magnitude <= 0 then
		return
	end

	dashDirection = dashDirection.Unit
	local dashDistance = abilityRules.DashDistance or 16
	local destination = getDashDestination(rootPart, dashDirection, dashDistance)
	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end
	rootPart.CFrame = CFrame.new(destination, destination + dashDirection)
end

local function handleAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)
	local radius = abilityRules.Radius or 12
	local hitTargets = {}
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	playAbilityFx:FireAllClients(abilityKey, rootPart.Position)

	local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionsFolder then
		for _, candidate in minionsFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate.Name == enemyMinionName
				and not hitTargets[candidate]
				and (candidate:GetAttribute("Health") or 0) > 0
			then
				local distance = (candidate.Position - rootPart.Position).Magnitude
				if distance <= radius then
					hitTargets[candidate] = true
					applyAbilityHit(Constants, rootPart, abilityKey, candidate, damage)
					if MinionService and MinionService.ApplyStun then
						MinionService.ApplyStun(Constants, candidate, abilityRules.StunDuration or 1.5)
					end
				end
			end
		end
	end

	forEachEnemyHeroTarget(Constants, player, rootPart.Position, radius, function(enemyTarget)
		applyAbilityHit(Constants, rootPart, abilityKey, enemyTarget, damage)
		if EnemyHeroService and enemyTarget:GetAttribute("IsEnemyHero") == true then
			EnemyHeroService.ApplyStun(Constants, enemyTarget, abilityRules.StunDuration or 1.5)
		elseif enemyTarget.Name == "HumanoidRootPart" and HeroService then
			local targetHumanoid = enemyTarget.Parent and enemyTarget.Parent:FindFirstChildOfClass("Humanoid")
			local targetPlayer = targetHumanoid and Players:GetPlayerFromCharacter(targetHumanoid.Parent) or nil
			if targetPlayer then
				HeroService.ApplyStun(Constants, targetPlayer, abilityRules.StunDuration or 1.5)
			end
		end
	end)

end

local function handleSelfBuffUltimate(Constants, _playAbilityFx, player, _rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not player
		or not character
		or not humanoid
		or humanoid.Health <= 0
		or HeroService.GetHeroArchetypeName(Constants, player) ~= "OrcWarrior"
	then
		return
	end

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	if not HeroService.ActivateUltimate(Constants, player, abilityRules.Duration or 20) then
		return
	end
end

local function handleGroundTargetDelayedAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local visualConfig = getAbilityVisual(Constants, player, abilityKey)
	if typeof(targetPosition) ~= "Vector3" then
		return
	end

	local planarDistance = (Vector2.new(rootPart.Position.X, rootPart.Position.Z)
		- Vector2.new(targetPosition.X, targetPosition.Z)).Magnitude
	if planarDistance > (abilityRules.CastRange or 70) then
		return
	end

	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)
	local radius = abilityRules.Radius or 14
	local delayTime = abilityRules.DelayTime or 1
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end
	playAbilityFx:FireAllClients(
		abilityKey,
		targetPosition,
		nil,
		visualConfig and visualConfig.IndicatorPartName or nil
	)

	task.delay(delayTime, function()
		playAbilityFx:FireAllClients(
			abilityKey,
			targetPosition,
			nil,
			visualConfig and visualConfig.ImpactPartName or nil
		)

		local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
		if minionsFolder then
			for _, candidate in minionsFolder:GetChildren() do
				if candidate:IsA("BasePart")
					and candidate.Name == enemyMinionName
					and (candidate:GetAttribute("Health") or 0) > 0
					and (candidate.Position - targetPosition).Magnitude <= radius
				then
					applyAbilityHit(Constants, rootPart, abilityKey, candidate, damage)
					if MinionService and MinionService.ApplyStun then
						MinionService.ApplyStun(Constants, candidate, abilityRules.StunDuration or 1.0)
					end
				end
			end
		end

		forEachEnemyHeroTarget(Constants, player, targetPosition, radius, function(enemyTarget)
			applyAbilityHit(Constants, rootPart, abilityKey, enemyTarget, damage)
			if EnemyHeroService and enemyTarget:GetAttribute("IsEnemyHero") == true then
				EnemyHeroService.ApplyStun(Constants, enemyTarget, abilityRules.StunDuration or 1.0)
			elseif enemyTarget.Name == "HumanoidRootPart" and HeroService then
				local targetHumanoid = enemyTarget.Parent and enemyTarget.Parent:FindFirstChildOfClass("Humanoid")
				local targetPlayer = targetHumanoid and Players:GetPlayerFromCharacter(targetHumanoid.Parent) or nil
				if targetPlayer then
					HeroService.ApplyStun(Constants, targetPlayer, abilityRules.StunDuration or 1.0)
				end
			end
		end)
	end)
end

local function handleFacingConeAoeAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local range = math.max(tonumber(abilityRules.CastRange) or 14, 1)
	local halfAngleDegrees = math.max(tonumber(abilityRules.ConeAngle) or 45, 1) * 0.5
	local minDot = math.cos(math.rad(halfAngleDegrees))
	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	local forward = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	if forward.Magnitude <= 0.01 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end

	playAbilityFx:FireAllClients(
		abilityKey,
		rootPart.Position,
		forward,
		(abilityRules.Visual and abilityRules.Visual.PartName) or "FacingConeFx"
	)

	local hitTargets = {}
	local function tryHit(candidate)
		if not candidate or hitTargets[candidate] then
			return
		end
		if not isAliveCombatTarget(candidate) or not isEnemyTargetForPlayer(Constants, player, candidate) then
			return
		end

		local planar = Vector3.new(candidate.Position.X - rootPart.Position.X, 0, candidate.Position.Z - rootPart.Position.Z)
		local planarMagnitude = planar.Magnitude
		local targetRadius = getTargetHitRadius(Constants, candidate)
		if planarMagnitude > (range + targetRadius) then
			return
		end

		local direction = planarMagnitude <= 0.01 and forward or (planar / planarMagnitude)
		local inCone = direction:Dot(forward) >= minDot
		if not inCone and planarMagnitude > targetRadius then
			return
		end

		hitTargets[candidate] = true
		if damage > 0 then
			applyAbilityHit(Constants, rootPart, abilityKey, candidate, damage)
		end
		applyStatusEffects(Constants, rootPart, abilityKey, candidate, abilityRules)
	end

	local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionsFolder then
		local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)
		for _, candidate in minionsFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate.Name == enemyMinionName
				and (candidate:GetAttribute("Health") or 0) > 0
			then
				tryHit(candidate)
			end
		end
	end

	forEachEnemyHeroTarget(Constants, player, rootPart.Position, range + 2, function(enemyTarget)
		tryHit(enemyTarget)
	end)

	local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
	if towerFolder then
		for _, towerName in getEnemyTowerNamesForPlayer(Constants, player) do
			tryHit(towerFolder:FindFirstChild(towerName))
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local enemyBaseName = getEnemyBaseNameForPlayer(Constants, player)
		if enemyBaseName then
			tryHit(basesFolder:FindFirstChild(enemyBaseName))
		end
	end
end

local function handleFacingWaveHealAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local range = math.max(tonumber(abilityRules.CastRange) or 18, 1)
	local coneAngle = math.max(tonumber(abilityRules.ConeAngle) or 70, 5)
	local healAmount = math.max(tonumber(abilityRules.Heal) or 0, 0)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	local forward = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z)
	if forward.Magnitude <= 0.01 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end

	if playAbilityFx then
		if player:GetAttribute("HeroArchetype") == "OrcHealer" then
			warn(("[VFX] OrcHealer E server-fire range=%s angle=%s visualPart=%s"):format(
				tostring(range),
				tostring(coneAngle),
				tostring(abilityRules.Visual and abilityRules.Visual.PartName)
			))
		end
		playAbilityFx:FireAllClients(
			abilityKey,
			rootPart.Position,
			forward,
			(abilityRules.Visual and abilityRules.Visual.PartName) or "OrcHealerQFx"
		)
	end

	healFriendlyHeroesInCone(Constants, player, rootPart, range, coneAngle, healAmount)
end

local function handleSelfCenteredAoeHealAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local radius = math.max(tonumber(abilityRules.Radius) or 14, 1)
	local healAmount = math.max(tonumber(abilityRules.Heal) or 0, 0)

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	if playAbilityFx then
		if player:GetAttribute("HeroArchetype") == "OrcHealer" then
			warn(("[VFX] OrcHealer R server-fire radius=%s visualPart=%s"):format(
				tostring(radius),
				tostring(abilityRules.Visual and abilityRules.Visual.PartName)
			))
		end
		playAbilityFx:FireAllClients(
			abilityKey,
			rootPart.Position,
			nil,
			(abilityRules.Visual and abilityRules.Visual.PartName) or "OrcHealerRSkillFx"
		)
	end

	healFriendlyHeroesInRange(Constants, player, rootPart.Position, radius, healAmount)
end

local function handleTargetedAllyBuffAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local castRange = math.max(tonumber(abilityRules.CastRange) or 24, 1)
	local target = getLockedTargetInCastRangeMatching(
		Constants,
		player,
		rootPart,
		castRange,
		function(candidate)
			return isFriendlyHeroOrMinionTargetForPlayer(Constants, player, candidate)
		end
	)
	if not target then
		return
	end

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	local duration = math.max(tonumber(abilityRules.Duration) or 0, 0)
	local buffAmount = math.max(tonumber(abilityRules.BuffAmount) or 0, 0)

	if target.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer and HeroService and HeroService.GetBasicAttackDamage then
			buffAmount = math.max(buffAmount, HeroService.GetBasicAttackDamage(Constants, targetPlayer))
		end
	elseif target:GetAttribute("IsEnemyHero") == true then
		if EnemyHeroService and EnemyHeroService.GetAttackDamage then
			buffAmount = math.max(buffAmount, EnemyHeroService.GetAttackDamage(Constants, target))
		end
	elseif MinionService and MinionService.GetAttackDamage then
		buffAmount = math.max(buffAmount, MinionService.GetAttackDamage(Constants, target))
	end

	if playAbilityFx then
		local direction = target.Position - rootPart.Position
		if direction.Magnitude <= 0.01 then
			direction = rootPart.CFrame.LookVector
		else
			direction = direction.Unit
		end
		if player:GetAttribute("HeroArchetype") == "OrcHealer" then
			warn(("[VFX] OrcHealer Q server-fire target=%s visualPart=%s duration=%s"):format(
				tostring(target),
				tostring(abilityRules.Visual and abilityRules.Visual.PartName),
				tostring(duration)
			))
		end
		playAbilityFx:FireAllClients(
			abilityKey,
			rootPart.Position,
			direction,
			(abilityRules.Visual and abilityRules.Visual.PartName) or "OrcHealerQSkillFx",
			target.Position
		)
	end

	if playAbilityFx and abilityRules.Visual and abilityRules.Visual.PartName == "OrcHealerQSkillFx" then
		local travelDistance = (target.Position - rootPart.Position).Magnitude
		local stepDistance = math.max(tonumber(abilityRules.Visual.StepDistance) or 0, 0.01)
		local stepTime = math.max(tonumber(abilityRules.Visual.StepTime) or 0.02, 0.01)
		local travelTime = travelDistance / (stepDistance / stepTime)
		task.delay(travelTime, function()
			playAbilityFx:FireAllClients(
				abilityKey,
				target.Position,
				nil,
				abilityRules.Visual.PartName,
				nil,
				target,
				duration
			)
		end)
	end

	if StatusService and StatusService.ApplyStatus then
		StatusService.ApplyStatus(Constants, target, {
			Key = "AttackBuff",
			StatusType = Constants.StatusTypes.Buff,
			Duration = duration,
			NumericValue = buffAmount,
			MaxStacks = 1,
			DisplayPriority = 40,
			SourceId = tostring(player.UserId),
		}, rootPart)
	end

	if target.Name == "HumanoidRootPart" then
		local targetPlayer = Players:GetPlayerFromCharacter(target.Parent)
		if targetPlayer and HeroService and HeroService.ApplyAttackBuff then
			HeroService.ApplyAttackBuff(Constants, targetPlayer, duration, buffAmount)
			HeroService.RefreshStatusLabel(targetPlayer)
		end
	elseif target:GetAttribute("IsEnemyHero") == true then
		if EnemyHeroService and EnemyHeroService.ApplyAttackBuff then
			EnemyHeroService.ApplyAttackBuff(Constants, target, duration, buffAmount)
			EnemyHeroService.RefreshStatusLabel(target)
		end
	elseif MinionService and MinionService.ApplyAttackBuff then
		MinionService.ApplyAttackBuff(Constants, target, duration, buffAmount)
		MinionService.RefreshStatusLabel(Constants, target)
	end
end

local function handleBlinkToTargetAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local castRange = math.max(tonumber(abilityRules.CastRange) or 20, 1)
	local target = getLockedTargetInCastRangeMatching(
		Constants,
		player,
		rootPart,
		castRange,
		function(candidate)
			return isEnemyTargetForPlayer(Constants, player, candidate)
		end
	)
	if not target then
		return
	end

	if not commitAbilityManaAndCooldown(Constants, player, abilityKey, abilityRules) then
		return
	end

	local toTargetPlanar = Vector3.new(target.Position.X - rootPart.Position.X, 0, target.Position.Z - rootPart.Position.Z)
	local facingDirection = toTargetPlanar.Magnitude <= 0.01 and rootPart.CFrame.LookVector or toTargetPlanar.Unit
	facingDirection = Vector3.new(facingDirection.X, 0, facingDirection.Z)
	if facingDirection.Magnitude <= 0.01 then
		facingDirection = Vector3.new(0, 0, -1)
	else
		facingDirection = facingDirection.Unit
	end

	local maxBlinkDistance = math.max(tonumber(abilityRules.BlinkDistance) or castRange, 0)
	local stopDistance = math.max(tonumber(abilityRules.StopDistance) or 1.5, 0)
	local currentDistance = getEdgeAwareDistanceToTarget(Constants, rootPart, target)
	local blinkDistance = math.clamp(currentDistance - stopDistance, 0, maxBlinkDistance)
	if blinkDistance > 0.05 then
		local destination = getDashDestination(rootPart, facingDirection, blinkDistance)
		rootPart.CFrame = CFrame.new(destination, destination + facingDirection)
	else
		rootPart.CFrame = CFrame.new(rootPart.Position, rootPart.Position + facingDirection)
	end

	playAbilityFx:FireAllClients(
		abilityKey,
		rootPart.Position,
		facingDirection,
		(abilityRules.Visual and abilityRules.Visual.PartName) or "BlinkFx"
	)

	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)
	if damage > 0 then
		applyAbilityHit(Constants, rootPart, abilityKey, target, damage)
	end
	applyStatusEffects(Constants, rootPart, abilityKey, target, abilityRules)
end

local function findHitTarget(Constants, player, minionFolder, skillPosition)
	local bestTarget = nil
	local bestDistance = math.huge
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") then
			local candidateHealth = candidate:GetAttribute("Health") or 0
			local isDummyTarget = candidate.Name == "DummyTarget"
			local isMinionTarget = candidate.Name == enemyMinionName

			if candidateHealth > 0 and (isDummyTarget or isMinionTarget) then
				local distance = (skillPosition - candidate.Position).Magnitude
				if distance <= 5 and distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
	end

	forEachEnemyHeroTarget(Constants, player, skillPosition, 6, function(enemyTarget)
		local distance = (skillPosition - enemyTarget.Position).Magnitude
		if distance <= 6 and distance < bestDistance then
			bestDistance = distance
			bestTarget = enemyTarget
		end
	end)

	local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")

	if towerFolder then
		for _, towerName in getEnemyTowerNamesForPlayer(Constants, player) do
			local tower = towerFolder:FindFirstChild(towerName)
			if tower and tower:IsA("BasePart") then
				local towerHealth = tower:GetAttribute("Health") or 0
				if towerHealth > 0 then
					local hitRadius = math.max(6, math.max(tower.Size.X, tower.Size.Z) * 0.75)
					local distance = (skillPosition - tower.Position).Magnitude
					if distance <= hitRadius and distance < bestDistance then
						bestDistance = distance
						bestTarget = tower
					end
				end
			end
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local enemyBaseName = getEnemyBaseNameForPlayer(Constants, player)
		local enemyBase = enemyBaseName and basesFolder:FindFirstChild(enemyBaseName)
		if enemyBase and enemyBase:IsA("BasePart") then
			local health = enemyBase:GetAttribute("Health") or 0
			if health > 0 then
				local hitRadius = math.max(7, math.max(enemyBase.Size.X, enemyBase.Size.Z) * 0.75)
				local distance = (skillPosition - enemyBase.Position).Magnitude
				if distance <= hitRadius and distance < bestDistance then
					bestDistance = distance
					bestTarget = enemyBase
				end
			end
		end
	end

	return bestTarget
end

local function handleAbilityCast(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	if not abilityRules then
		warn(("Ability request rejected: missing rules for %s"):format(abilityKey))
		return
	end

	local abilityType = abilityRules.AbilityType or abilityRules.Type or Constants.AbilityTypes.TargetedSingle

	if abilityType == Constants.AbilityTypes.TargetedSingle then
		handleTargetedSingleAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.ProjectilePierceAoe then
		handleProjectilePierceAoeAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.Dash then
		handleDashAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.AoeStun then
		handleAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.SelfBuffUltimate then
		handleSelfBuffUltimate(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.GroundTargetDelayedAoeStun then
		handleGroundTargetDelayedAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
		return
	end

	if abilityType == Constants.AbilityTypes.Channeling then
		handleChannelingAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.FacingConeAoe then
		handleFacingConeAoeAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.FacingWaveHeal then
		handleFacingWaveHealAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.SelfCenteredAoeHeal then
		handleSelfCenteredAoeHealAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.TargetedAllyBuff then
		handleTargetedAllyBuffAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.BlinkToTarget then
		handleBlinkToTargetAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
		return
	end

	if abilityType == Constants.AbilityTypes.FacingWaveHeal
		or abilityType == Constants.AbilityTypes.Buff
		or abilityType == Constants.AbilityTypes.Shield
	then
		warn(("[Phase5:A] Ability type '%s' for %s is registered but deferred to stage C implementation.")
			:format(tostring(abilityType), tostring(abilityKey)))
		return
	end

	warn(("Ability request rejected: unsupported ability type for %s"):format(abilityKey))
end

local function collectPiercingLineTargets(Constants, player, rootPart, primaryTarget, maxTargets, lineWidth)
	local attackRange = HeroService.GetBasicAttackRange(Constants, player)
	local toPrimary = primaryTarget.Position - rootPart.Position
	local direction = toPrimary.Magnitude > 0 and toPrimary.Unit or rootPart.CFrame.LookVector
	local candidates = {}
	local seen = {}

	local function addCandidate(candidate)
		if not candidate or seen[candidate] or not isAliveCombatTarget(candidate) then
			return
		end
		if not isEnemyTargetForPlayer(Constants, player, candidate) then
			return
		end

		local toCandidate = candidate.Position - rootPart.Position
		local forwardDistance = toCandidate:Dot(direction)
		if forwardDistance < 0 or forwardDistance > attackRange then
			return
		end

		local closestPoint = rootPart.Position + direction * forwardDistance
		local lateralDistance = (candidate.Position - closestPoint).Magnitude
		local allowedWidth = lineWidth + getTargetHitRadius(Constants, candidate)
		if lateralDistance > allowedWidth then
			return
		end

		seen[candidate] = true
		table.insert(candidates, {
			target = candidate,
			forwardDistance = forwardDistance,
			lateralDistance = lateralDistance,
		})
	end

	addCandidate(primaryTarget)

	local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionsFolder then
		local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)
		for _, candidate in minionsFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate.Name == enemyMinionName
				and (candidate:GetAttribute("Health") or 0) > 0
			then
				addCandidate(candidate)
			end
		end
	end

	forEachEnemyHeroTarget(Constants, player, rootPart.Position, attackRange + 2, function(enemyTarget)
		addCandidate(enemyTarget)
	end)

	local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
	if towerFolder then
		for _, towerName in getEnemyTowerNamesForPlayer(Constants, player) do
			local tower = towerFolder:FindFirstChild(towerName)
			if tower and tower:IsA("BasePart") and (tower:GetAttribute("Health") or 0) > 0 then
				addCandidate(tower)
			end
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local enemyBaseName = getEnemyBaseNameForPlayer(Constants, player)
		local enemyBase = enemyBaseName and basesFolder:FindFirstChild(enemyBaseName)
		if enemyBase and enemyBase:IsA("BasePart") and (enemyBase:GetAttribute("Health") or 0) > 0 then
			addCandidate(enemyBase)
		end
	end

	table.sort(candidates, function(a, b)
		if math.abs(a.forwardDistance - b.forwardDistance) > 0.05 then
			return a.forwardDistance < b.forwardDistance
		end
		return a.lateralDistance < b.lateralDistance
	end)

	local results = {}
	for _, entry in candidates do
		table.insert(results, entry.target)
		if #results >= maxTargets then
			break
		end
	end
	return results
end

local function applyPiercingMeleeBasicAttack(Constants, player, rootPart, primaryTarget, heroConfig, applyToTarget)
	local maxTargets = math.max(tonumber(heroConfig and heroConfig.BasicAttackPierceMaxTargets) or 2, 1)
	local lineWidth = math.max(tonumber(heroConfig and heroConfig.BasicAttackPierceWidth) or 3.5, 0.5)
	local lineTargets = collectPiercingLineTargets(Constants, player, rootPart, primaryTarget, maxTargets, lineWidth)
	if #lineTargets == 0 then
		applyToTarget(primaryTarget)
		return
	end

	for _, lineTarget in lineTargets do
		applyToTarget(lineTarget)
	end
end

local function getPriorityAutoBasicAttackTarget(Constants, player, rootPart, attackRange)
	local range = math.max(tonumber(attackRange) or 0, 0)
	if range <= 0 then
		return nil
	end

	local function getNearestTargetFromCandidates(candidates)
		local bestTarget = nil
		local bestDistance = math.huge
		for _, candidate in candidates do
			if candidate
				and candidate:IsA("BasePart")
				and isAliveCombatTarget(candidate)
				and isEnemyTargetForPlayer(Constants, player, candidate)
			then
				local distance = getEdgeAwareDistanceToTarget(Constants, rootPart, candidate)
				if distance <= range and distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
		return bestTarget
	end

	local heroCandidates = {}
	forEachEnemyHeroTarget(Constants, player, rootPart.Position, range, function(enemyTarget)
		table.insert(heroCandidates, enemyTarget)
	end)
	local heroTarget = getNearestTargetFromCandidates(heroCandidates)
	if heroTarget then
		return heroTarget
	end

	local structureCandidates = {}
	local towerFolder = Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
		or Workspace:FindFirstChild("Tower")
		or Workspace:FindFirstChild("Towers")
	if towerFolder then
		for _, towerName in getEnemyTowerNamesForPlayer(Constants, player) do
			table.insert(structureCandidates, towerFolder:FindFirstChild(towerName))
		end
	end

	local basesFolder = Workspace:FindFirstChild(Constants.Bases.FolderName)
	if basesFolder then
		local enemyBaseName = getEnemyBaseNameForPlayer(Constants, player)
		if enemyBaseName then
			table.insert(structureCandidates, basesFolder:FindFirstChild(enemyBaseName))
		end
	end

	local structureTarget = getNearestTargetFromCandidates(structureCandidates)
	if structureTarget then
		return structureTarget
	end

	local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if not minionsFolder then
		return nil
	end

	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)
	if not enemyMinionName then
		return nil
	end

	local minionCandidates = {}
	for _, candidate in minionsFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate.Name == enemyMinionName then
			table.insert(minionCandidates, candidate)
		end
	end
	return getNearestTargetFromCandidates(minionCandidates)
end

local function handleBasicAttack(Constants, playCombatFx, player, rootPart, attackStartedAt)
	if not HeroService then
		return
	end

	local attackRange = HeroService.GetBasicAttackRange(Constants, player)
	local target = getLockedTargetInRange(Constants, player, rootPart)
		or getPriorityAutoBasicAttackTarget(Constants, player, rootPart, attackRange)
	if not target then
		return
	end

	local basicAttackDamage = HeroService.GetBasicAttackDamage(Constants, player)
	local splashRadius = HeroService.IsBasicAttackSplashActive(player)
		and HeroService.GetBasicAttackSplashRadius(Constants, player)
		or 0
	local hitTargets = {}

	local function applyToTarget(targetToHit)
		if not targetToHit or hitTargets[targetToHit] then
			return
		end
		if not isEnemyTargetForPlayer(Constants, player, targetToHit) then
			return
		end
		hitTargets[targetToHit] = true

		if (targetToHit.Name == Constants.Minions.Name or targetToHit.Name == Constants.Minions.RedName) and MinionService then
			MinionService.ApplyDamage(Constants, targetToHit, basicAttackDamage, player)
		elseif EnemyHeroService and targetToHit:GetAttribute("IsEnemyHero") == true then
			EnemyHeroService.ApplyDamageFromPlayer(Constants, targetToHit, basicAttackDamage, player)
			TowerService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
			if BaseService then
				BaseService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
			end
		elseif targetToHit.Name == "HumanoidRootPart" and HeroService then
			local targetHumanoid = targetToHit.Parent and targetToHit.Parent:FindFirstChildOfClass("Humanoid")
			if targetHumanoid and targetHumanoid.Health > 0 then
				local targetHealthBefore = targetHumanoid.Health
				HeroService.ApplyDamage(Constants, targetHumanoid, basicAttackDamage, player)
				if targetHealthBefore > 0 and targetHumanoid.Health <= 0 then
					HeroService.RecordKill(player)
				end
				if MinionService and MinionService.NotifyHeroAggro then
					local sourceTeamName = getPlayerTeamName(Constants, player)
					if sourceTeamName then
						MinionService.NotifyHeroAggro(Constants, targetToHit, sourceTeamName)
					end
				end
				TowerService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
				if BaseService then
					BaseService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
				end
			end
		elseif TowerService and targetToHit:GetAttribute("IsTower") == true and isConfiguredTowerName(Constants, targetToHit.Name, player) then
			applyStructureDamageWithContribution(Constants, player, targetToHit, basicAttackDamage, function()
				return TowerService.ApplyDamage(Constants, targetToHit, basicAttackDamage, player)
			end)
			TowerService.NotifyHeroAttackedTower(Constants, targetToHit, rootPart)
		elseif BaseService and targetToHit:GetAttribute("IsBase") == true and isConfiguredBaseName(Constants, targetToHit.Name, player) then
			applyStructureDamageWithContribution(Constants, player, targetToHit, basicAttackDamage, function()
				return BaseService.ApplyDamage(Constants, targetToHit, basicAttackDamage)
			end)
			BaseService.NotifyHeroAttackedBase(Constants, targetToHit, rootPart)
		end
	end

	startBasicAttackCooldown(player, attackStartedAt)
	local heroConfig = HeroService.GetHeroConfig(Constants, player)
	local attackStyle = heroConfig and heroConfig.AttackStyle or Constants.AttackStyles.Melee
	local sourceArchetype = HeroService.GetHeroArchetypeName and HeroService.GetHeroArchetypeName(Constants, player) or nil
	playBasicAttackFx(Constants, playCombatFx, rootPart, target, attackStyle, sourceArchetype)

	local archetypeName = HeroService.GetHeroArchetypeName(Constants, player)
	if archetypeName == "OrcWarrior" then
		applyPiercingMeleeBasicAttack(Constants, player, rootPart, target, heroConfig, applyToTarget)
	else
		applyToTarget(target)
	end

	if splashRadius <= 0 then
		return
	end

	local center = target.Position
	local minionsFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if minionsFolder then
		local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)
		for _, candidate in minionsFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate.Name == enemyMinionName
				and (candidate:GetAttribute("Health") or 0) > 0
				and (candidate.Position - center).Magnitude <= splashRadius
			then
				applyToTarget(candidate)
			end
		end
	end

	forEachEnemyHeroTarget(Constants, player, center, splashRadius, function(enemyTarget)
		applyToTarget(enemyTarget)
	end)
end

local function beginPendingBasicAttack(Constants, playCombatFx, player, rootPart)
	local humanoid = rootPart.Parent and rootPart.Parent:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local actionConfig = getResolvedBasicAttackActionConfig(Constants, player)
	local windup = math.max(tonumber(actionConfig and (actionConfig.CastPoint or actionConfig.Windup)) or 0, 0)
	local startedAt = os.clock()
	if windup <= 0 then
		handleBasicAttack(Constants, playCombatFx, player, rootPart, startedAt)
		return
	end

	local token = tostring(startedAt) .. ":basic:" .. tostring(player.UserId)
	local lockToken = applyPlayerActionLock(Constants, player, "BasicAttack", windup)
	pendingBasicAttackStateByPlayer[player] = {
		token = token,
		lockToken = lockToken,
		rootPart = rootPart,
		humanoid = humanoid,
		startedAt = startedAt,
	}

	task.spawn(function()
		local commitAt = startedAt + windup
		while pendingBasicAttackStateByPlayer[player]
			and pendingBasicAttackStateByPlayer[player].token == token
			and os.clock() < commitAt
		do
			if not rootPart.Parent or humanoid.Health <= 0 then
				clearPlayerActionLock(Constants, player, lockToken)
				stopPendingBasicAttack(player)
				return
			end
			if isPlayerStunned(player) or activeChannelStateByPlayer[player] then
				clearPlayerActionLock(Constants, player, lockToken)
				stopPendingBasicAttack(player)
				return
			end

			task.wait(0.03)
		end

		local pendingState = pendingBasicAttackStateByPlayer[player]
		if not pendingState or pendingState.token ~= token then
			return
		end
		stopPendingBasicAttack(player)
		clearPlayerActionLock(Constants, player, lockToken)

		local character = player.Character
		local _, liveRootPart = getLivingHumanoidAndRootPart(character)
		if not liveRootPart then
			return
		end
		if isPlayerStunned(player) or activeChannelStateByPlayer[player] then
			return
		end

		handleBasicAttack(Constants, playCombatFx, player, liveRootPart, startedAt)
	end)
end

local function beginPendingAbilityCast(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	local humanoid = rootPart.Parent and rootPart.Parent:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local actionConfig = getResolvedAbilityActionConfig(Constants, player, abilityKey)
	local castLeadTime = math.max(tonumber(actionConfig and (actionConfig.CastPoint or actionConfig.CastLeadTime)) or 0, 0)
	if castLeadTime <= 0 then
		handleAbilityCast(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
		return
	end

	local token = tostring(os.clock()) .. ":cast:" .. tostring(player.UserId) .. ":" .. tostring(abilityKey)
	local lockToken = applyPlayerActionLock(Constants, player, "Cast_" .. tostring(abilityKey), castLeadTime)
	pendingCastStateByPlayer[player] = {
		token = token,
		lockToken = lockToken,
		rootPart = rootPart,
		humanoid = humanoid,
		abilityKey = abilityKey,
		targetPosition = targetPosition,
		interruptOnMoveBeforeCommit = actionConfig.InterruptOnMoveBeforeCommit ~= false,
	}

	task.spawn(function()
		local startedAt = os.clock()
		local commitAt = startedAt + castLeadTime
		while pendingCastStateByPlayer[player]
			and pendingCastStateByPlayer[player].token == token
			and os.clock() < commitAt
		do
			if not rootPart.Parent or humanoid.Health <= 0 then
				clearPlayerActionLock(Constants, player, lockToken)
				stopPendingCast(player)
				return
			end
			if isPlayerStunned(player) or activeChannelStateByPlayer[player] then
				clearPlayerActionLock(Constants, player, lockToken)
				stopPendingCast(player)
				return
			end

			task.wait(0.03)
		end

		local pendingState = pendingCastStateByPlayer[player]
		if not pendingState or pendingState.token ~= token then
			return
		end
		stopPendingCast(player)
		clearPlayerActionLock(Constants, player, lockToken)

		local character = player.Character
		local _, liveRootPart = getLivingHumanoidAndRootPart(character)
		if not liveRootPart then
			return
		end
		if isPlayerStunned(player) or activeChannelStateByPlayer[player] then
			return
		end

		handleAbilityCast(Constants, playAbilityFx, player, liveRootPart, abilityKey, targetPosition)
	end)
end

function CombatService.Start(Constants)
	if started then
		return
	end

	assert(MinionService ~= nil, "[CombatService] Missing MinionService dependency. Call CombatService.BindDependencies() before Start().")
	assert(TowerService ~= nil, "[CombatService] Missing TowerService dependency. Call CombatService.BindDependencies() before Start().")
	assert(HeroService ~= nil, "[CombatService] Missing HeroService dependency. Call CombatService.BindDependencies() before Start().")
	assert(EnemyHeroService ~= nil, "[CombatService] Missing EnemyHeroService dependency. Call CombatService.BindDependencies() before Start().")
	assert(BaseService ~= nil, "[CombatService] Missing BaseService dependency. Call CombatService.BindDependencies() before Start().")
	started = true

	local remotes = getOrCreateRemotesFolder(Constants.Remotes.FolderName)
	local requestCastAbility = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestCastAbility)
	local requestBasicAttack = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestBasicAttack)
	local requestSetTarget = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestSetTarget)
	local requestUpgradeAbility = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestUpgradeAbility)
	local requestRecall = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestRecall)
	local requestSetHeroArchetype = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestSetHeroArchetype)
	local requestSetTeam = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestSetTeam)
	local playAbilityFx = getOrCreateRemoteEvent(remotes, Constants.Remotes.PlayAbilityFx)
	local playCombatFx = getOrCreateRemoteEvent(remotes, Constants.Remotes.PlayCombatFx)
	getOrCreateRemoteEvent(remotes, Constants.Remotes.MatchEvent)

	local function initializeChannelingState(player)
		if player:GetAttribute("IsChanneling") == nil then
			player:SetAttribute("IsChanneling", false)
		end
		if player:GetAttribute("ChannelingEndsAt") == nil then
			player:SetAttribute("ChannelingEndsAt", 0)
		end
		if player:GetAttribute("IsActionLocked") == nil then
			player:SetAttribute("IsActionLocked", false)
		end
		if player:GetAttribute("IsWindingUp") == nil then
			player:SetAttribute("IsWindingUp", false)
		end
		if player:GetAttribute("CurrentAction") == nil then
			player:SetAttribute("CurrentAction", "")
		end
		if player:GetAttribute("ActionLockEndsAt") == nil then
			player:SetAttribute("ActionLockEndsAt", 0)
		end
		if player:GetAttribute("WindupEndsAt") == nil then
			player:SetAttribute("WindupEndsAt", 0)
		end
	end
	for _, player in Players:GetPlayers() do
		initializeChannelingState(player)
	end
	Players.PlayerAdded:Connect(initializeChannelingState)

	Players.PlayerRemoving:Connect(function(player)
		playerAbilityCooldowns[player.UserId] = nil
		playerBasicAttackTimes[player.UserId] = nil
		playerLockedTargets[player.UserId] = nil
		clearPlayerActionLock(Constants, player)
		stopPendingBasicAttack(player)
		stopPendingCast(player)
		interruptChanneling(Constants, player, "left")
	end)

	requestCastAbility.OnServerEvent:Connect(function(player, abilityKey, targetPosition)
		local character = player.Character
		local humanoid, rootPart = getLivingHumanoidAndRootPart(character)
		if not humanoid then
			return
		end

		if not isSupportedAbilityKey(Constants, abilityKey) then
			return
		end

		if HeroService and not HeroService.IsAbilityUnlocked(Constants, player, abilityKey) then
			return
		end

		if HeroService and HeroService.GetAbilityLevel(Constants, player, abilityKey) <= 0 then
			return
		end

		if isPlayerStunned(player) then
			return
		end
		if hasPendingAction(player) then
			return
		end
		if activeChannelStateByPlayer[player] then
			return
		end

		local remainingCooldown = getRemainingCooldown(Constants, player, abilityKey)
		if remainingCooldown > 0 then
			return
		end

		local abilityRules = getAbilityRules(Constants, player, abilityKey)
		if not abilityRules then
			warn(("Ability request rejected: missing rules for %s"):format(abilityKey))
			return
		end
		if not canPlayerCastWithMana(Constants, player, abilityRules) then
			return
		end

		beginPendingAbilityCast(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	end)

requestBasicAttack.OnServerEvent:Connect(function(player)
		local character = player.Character
		local _, rootPart = getLivingHumanoidAndRootPart(character)
		if not rootPart then
			return
		end

		if isPlayerStunned(player) then
			return
		end
		if hasPendingAction(player) then
			return
		end
		if activeChannelStateByPlayer[player] then
			return
		end

		local remainingCooldown = getRemainingBasicAttackCooldown(Constants, player)
		if remainingCooldown > 0 then
			return
		end

		beginPendingBasicAttack(Constants, playCombatFx, player, rootPart)
	end)

requestSetTarget.OnServerEvent:Connect(function(player, target)
		if typeof(target) ~= "Instance" then
			playerLockedTargets[player.UserId] = nil
			return
		end

		if isLockableTargetForPlayer(Constants, player, target) then
			playerLockedTargets[player.UserId] = target
		else
			playerLockedTargets[player.UserId] = nil
		end
	end)

	requestUpgradeAbility.OnServerEvent:Connect(function(player, abilityKey)
		if not HeroService then
			return
		end

		if isPlayerStunned(player) then
			return
		end

		HeroService.TryUpgradeAbility(Constants, player, abilityKey)
	end)

	requestRecall.OnServerEvent:Connect(function(player)
		if not HeroService then
			return
		end

		if isPlayerStunned(player) then
			return
		end
		if activeChannelStateByPlayer[player] then
			return
		end

		if player:GetAttribute("IsRecalling") == true then
			HeroService.CancelRecall(player)
			return
		end

		HeroService.StartRecall(Constants, player)
	end)

	requestSetHeroArchetype.OnServerEvent:Connect(function(player, archetypeName)
		if not HeroService or type(archetypeName) ~= "string" then
			return
		end

		HeroService.SetHeroArchetype(Constants, player, archetypeName)
	end)

	requestSetTeam.OnServerEvent:Connect(function(player, teamName)
		if not HeroService or type(teamName) ~= "string" then
			return
		end

		HeroService.SetSelectedTeam(Constants, player, teamName)
	end)
end

return CombatService
