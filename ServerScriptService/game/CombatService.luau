local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local CombatService = {}

local started = false
local playerAbilityCooldowns = {}
local playerBasicAttackTimes = {}
local playerLockedTargets = {}
local respawningTargets = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local minionServiceModule = gameFolder and (
	gameFolder:FindFirstChild("MinionService")
	or gameFolder:FindFirstChild("MinionService.legacy")
)
local MinionService = minionServiceModule and require(minionServiceModule) or nil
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

function CombatService.BindDependencies(minionService, towerService, heroService, enemyHeroService, baseService)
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

local function playBasicAttackFx(Constants, playCombatFx, rootPart, target, attackStyle)
	if not playCombatFx or not rootPart or not target then
		return
	end

	local direction = target.Position - rootPart.Position
	if direction.Magnitude <= 0 then
		direction = rootPart.CFrame.LookVector
	end

	direction = direction.Unit
	local startPosition = rootPart.Position + direction * (Constants.CombatFx.BasicAttack.StartOffset or 2.5)
	playCombatFx:FireAllClients("BasicAttack", startPosition, target.Position, attackStyle or Constants.AttackStyles.Melee)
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
		local defaultArchetypeName = Constants.Heroes and Constants.Heroes.DefaultArchetype
		local defaultArchetype = defaultArchetypeName and Constants.HeroArchetypes and Constants.HeroArchetypes[defaultArchetypeName]
		local defaultAbilities = defaultArchetype and defaultArchetype.Abilities or Constants.AbilityRules or {}
		abilityRules = defaultAbilities[abilityKey]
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

local function getRemainingBasicAttackCooldown(Constants, player)
	local lastAttackTime = playerBasicAttackTimes[player.UserId]
	if not lastAttackTime then
		return 0
	end

	local elapsed = os.clock() - lastAttackTime
	local remaining = Constants.Heroes.BasicAttackCooldown - elapsed
	if remaining > 0 then
		return remaining
	end

	return 0
end

local function startBasicAttackCooldown(player)
	playerBasicAttackTimes[player.UserId] = os.clock()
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
		print("DummyTarget respawned with full health")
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
		print(("DummyTarget took %d damage. Health: %d/%d")
			:format(damage, newHealth, dummyTarget:GetAttribute("MaxHealth") or dummyTargetConfig.MaxHealth))
		task.delay(0.2, function()
			if dummyTarget.Parent and (dummyTarget:GetAttribute("Health") or 0) > 0 then
				dummyTarget.Color = dummyTargetConfig.AliveColor
			end
		end)
		return
	end

	dummyTarget.Color = dummyTargetConfig.DeadColor
	dummyTarget.Transparency = 0.4
	print("DummyTarget died")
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
	if not isValidLockedTarget(Constants, player, lockedTarget) then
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

	if (target.Name == Constants.Minions.Name or target.Name == Constants.Minions.RedName) and MinionService then
		print(("%s skill hit: %s"):format(abilityKey, target.Name))
		MinionService.ApplyDamage(Constants, target, damage, sourcePlayer)
	elseif EnemyHeroService and target:GetAttribute("IsEnemyHero") == true then
		print(("%s skill hit: EnemyHero"):format(abilityKey))
		EnemyHeroService.ApplyDamageFromPlayer(Constants, target, damage, sourcePlayer)
		TowerService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
		if BaseService then
			BaseService.NotifyHeroAttackedEnemyHero(Constants, playerRootPart)
		end
	elseif target.Name == "HumanoidRootPart" and HeroService then
		local targetHumanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
		if targetHumanoid and targetHumanoid.Health > 0 then
			local targetHealthBefore = targetHumanoid.Health
			HeroService.ApplyDamage(Constants, targetHumanoid, damage)
			if targetHealthBefore > 0 and targetHumanoid.Health <= 0 then
				HeroService.RecordKill(sourcePlayer)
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
		print(("%s skill hit: %s"):format(abilityKey, target.Name))
		if applyStructureDamageWithContribution then
			applyStructureDamageWithContribution(Constants, sourcePlayer, target, damage, function()
				return TowerService.ApplyDamage(Constants, target, damage)
			end)
		else
			TowerService.ApplyDamage(Constants, target, damage)
		end
		TowerService.NotifyHeroAttackedTower(Constants, target, playerRootPart)
	elseif BaseService and target:GetAttribute("IsBase") == true and isConfiguredBaseName(Constants, target.Name, sourcePlayer) then
		print(("%s skill hit: %s"):format(abilityKey, target.Name))
		if applyStructureDamageWithContribution then
			applyStructureDamageWithContribution(Constants, sourcePlayer, target, damage, function()
				return BaseService.ApplyDamage(Constants, target, damage)
			end)
		else
			BaseService.ApplyDamage(Constants, target, damage)
		end
		BaseService.NotifyHeroAttackedBase(Constants, target, playerRootPart)
	else
		print(("%s skill hit: DummyTarget"):format(abilityKey))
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

local function getAbilityRules(Constants, player, abilityKey)
	local abilityRules = HeroService and HeroService.GetAbilityRules(Constants, player, abilityKey)
	if abilityRules then
		return abilityRules
	end

	local defaultArchetypeName = Constants.Heroes and Constants.Heroes.DefaultArchetype
	local defaultArchetype = defaultArchetypeName and Constants.HeroArchetypes and Constants.HeroArchetypes[defaultArchetypeName]
	local defaultAbilities = defaultArchetype and defaultArchetype.Abilities or Constants.AbilityRules or {}
	return defaultAbilities[abilityKey]
end

local function getAbilityVisual(Constants, player, abilityKey)
	local heroConfig = HeroService and HeroService.GetHeroConfig(Constants, player)
	local abilityRules = heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey]
	return abilityRules and abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
end

local function isPlayerStunned(player)
	return (player:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function handleTargetedSingleAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local visualConfig = getAbilityVisual(Constants, player, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local target = getLockedTargetInCastRange(Constants, player, rootPart, abilityRules.CastRange or 70)
	if not target then
		warn(("Ability request rejected: %s requires a locked target in range"):format(abilityKey))
		return
	end

	local startPosition = rootPart.Position
	local toTarget = target.Position - startPosition
	local direction = toTarget.Magnitude > 0 and toTarget.Unit or rootPart.CFrame.LookVector
	local scaledDamage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage)

	startCooldown(Constants, player, abilityKey, abilityRules)
	if visualConfig then
		playAbilityFx:FireAllClients(abilityKey, startPosition, direction)
	end
	applyAbilityHit(Constants, rootPart, abilityKey, target, scaledDamage)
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

	startCooldown(Constants, player, abilityKey, abilityRules)
	if visualConfig then
		playAbilityFx:FireAllClients(abilityKey, startPosition, direction)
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

		if doesInstanceBlockDash(result.Instance) then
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
	rootPart.CFrame = CFrame.new(destination, destination + dashDirection)
	startCooldown(Constants, player, abilityKey, abilityRules)
end

local function handleAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)
	local radius = abilityRules.Radius or 12
	local hitTargets = {}
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)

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

	startCooldown(Constants, player, abilityKey, abilityRules)
end

local function handleSelfBuffUltimate(Constants, _playAbilityFx, player, _rootPart, abilityKey)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	if not HeroService.ActivateUltimate(Constants, player, abilityRules.Duration or 20) then
		return
	end

	startCooldown(Constants, player, abilityKey, abilityRules)
end

local function handleGroundTargetDelayedAoeStunAbility(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	local abilityRules = getAbilityRules(Constants, player, abilityKey)
	if typeof(targetPosition) ~= "Vector3" then
		warn(("Ability request rejected: %s requires ground target position"):format(abilityKey))
		return
	end

	local planarDistance = (Vector2.new(rootPart.Position.X, rootPart.Position.Z)
		- Vector2.new(targetPosition.X, targetPosition.Z)).Magnitude
	if planarDistance > (abilityRules.CastRange or 70) then
		warn(("Ability request rejected: %s target out of range"):format(abilityKey))
		return
	end

	local damage = HeroService.GetAbilityDamage(Constants, player, abilityKey, abilityRules.Damage or 0)
	local radius = abilityRules.Radius or 14
	local delayTime = abilityRules.DelayTime or 1
	local enemyMinionName = getEnemyMinionNameForPlayer(Constants, player)

	startCooldown(Constants, player, abilityKey, abilityRules)
	playAbilityFx:FireAllClients(abilityKey, targetPosition)

	task.delay(delayTime, function()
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

	local abilityType = abilityRules.Type or Constants.AbilityTypes.TargetedSingle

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

	warn(("Ability request rejected: unsupported ability type for %s"):format(abilityKey))
end

local function handleBasicAttack(Constants, playCombatFx, player, rootPart)
	if not HeroService then
		return
	end

	local target = getLockedTargetInRange(Constants, player, rootPart)
		or HeroService.GetBasicAttackTarget(Constants, rootPart)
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
			print(("Basic attack hit: %s"):format(targetToHit.Name))
			MinionService.ApplyDamage(Constants, targetToHit, basicAttackDamage, player)
		elseif EnemyHeroService and targetToHit:GetAttribute("IsEnemyHero") == true then
			print("Basic attack hit: EnemyHero")
			EnemyHeroService.ApplyDamageFromPlayer(Constants, targetToHit, basicAttackDamage, player)
			TowerService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
			if BaseService then
				BaseService.NotifyHeroAttackedEnemyHero(Constants, rootPart)
			end
		elseif targetToHit.Name == "HumanoidRootPart" and HeroService then
			local targetHumanoid = targetToHit.Parent and targetToHit.Parent:FindFirstChildOfClass("Humanoid")
			if targetHumanoid and targetHumanoid.Health > 0 then
				local targetHealthBefore = targetHumanoid.Health
				HeroService.ApplyDamage(Constants, targetHumanoid, basicAttackDamage)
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
			print(("Basic attack hit: %s"):format(targetToHit.Name))
			applyStructureDamageWithContribution(Constants, player, targetToHit, basicAttackDamage, function()
				return TowerService.ApplyDamage(Constants, targetToHit, basicAttackDamage)
			end)
			TowerService.NotifyHeroAttackedTower(Constants, targetToHit, rootPart)
		elseif BaseService and targetToHit:GetAttribute("IsBase") == true and isConfiguredBaseName(Constants, targetToHit.Name, player) then
			print(("Basic attack hit: %s"):format(targetToHit.Name))
			applyStructureDamageWithContribution(Constants, player, targetToHit, basicAttackDamage, function()
				return BaseService.ApplyDamage(Constants, targetToHit, basicAttackDamage)
			end)
			BaseService.NotifyHeroAttackedBase(Constants, targetToHit, rootPart)
		end
	end

	startBasicAttackCooldown(player)
	local heroConfig = HeroService.GetHeroConfig(Constants, player)
	local attackStyle = heroConfig and heroConfig.AttackStyle or Constants.AttackStyles.Melee
	playBasicAttackFx(Constants, playCombatFx, rootPart, target, attackStyle)
	applyToTarget(target)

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

function CombatService.Start(Constants)
	if started then
		return
	end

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

	Players.PlayerRemoving:Connect(function(player)
		playerAbilityCooldowns[player.UserId] = nil
		playerBasicAttackTimes[player.UserId] = nil
		playerLockedTargets[player.UserId] = nil
	end)

	requestCastAbility.OnServerEvent:Connect(function(player, abilityKey, targetPosition)
		print("Server received ability request from:", player.Name, "ability:", abilityKey)

		local character = player.Character
		if not character then
			warn("Ability request rejected: character missing for player", player.Name)
			return
		end

		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if not rootPart then
			warn("Ability request rejected: HumanoidRootPart missing for player", player.Name)
			return
		end

		if not isSupportedAbilityKey(Constants, abilityKey) then
			warn("Ability request rejected: unsupported ability key", abilityKey)
			return
		end

		if HeroService and not HeroService.IsAbilityUnlocked(Constants, player, abilityKey) then
			warn(("Ability request rejected: %s is not unlocked for %s"):format(abilityKey, player.Name))
			return
		end

		if HeroService and HeroService.GetAbilityLevel(Constants, player, abilityKey) <= 0 then
			warn(("Ability request rejected: %s has not been learned by %s"):format(abilityKey, player.Name))
			return
		end

		if isPlayerStunned(player) then
			warn("Ability request rejected: player is stunned", player.Name)
			return
		end

		local remainingCooldown = getRemainingCooldown(Constants, player, abilityKey)
		if remainingCooldown > 0 then
			warn(
				("Ability request rejected: cooldown active for %s on %s (%.2fs remaining)")
					:format(player.Name, abilityKey, remainingCooldown)
			)
			return
		end

		handleAbilityCast(Constants, playAbilityFx, player, rootPart, abilityKey, targetPosition)
	end)

	requestBasicAttack.OnServerEvent:Connect(function(player)
		local character = player.Character
		if not character then
			return
		end

		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if not rootPart then
			return
		end

		if isPlayerStunned(player) then
			return
		end

		local remainingCooldown = getRemainingBasicAttackCooldown(Constants, player)
		if remainingCooldown > 0 then
			return
		end

		handleBasicAttack(Constants, playCombatFx, player, rootPart)
	end)

	requestSetTarget.OnServerEvent:Connect(function(player, target)
		if typeof(target) ~= "Instance" then
			playerLockedTargets[player.UserId] = nil
			return
		end

		if isValidLockedTarget(Constants, player, target) then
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
