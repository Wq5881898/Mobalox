local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local ServerScriptService = game:GetService("ServerScriptService")
local HttpService = game:GetService("HttpService")

local EnemyHeroService = {}

local started = false
local enemyHero = nil
local respawning = false
local healthGuiByHero = {}
local heroServiceRef = nil
local towerServiceRef = nil
local minionServiceRef = nil
local matchServiceRef = nil
local enemyHeroLevel = nil
local enemyHeroExperience = nil
local enemyHeroExperienceToNextLevel = nil
local currentState = "Push"
local recallToken = nil
local recentPlayerContributors = {}
local activeEnemyHeroTeam = nil
local recentMinionDamage = 0
local recentMinionDamageTime = 0
local recentTowerDamageTime = 0
local lastSiegeSupportTime = 0
local roomAiHeroesByUnitId = {}
local roomAiCombatStatsByUnitId = {}
local roomAiProgressByUnitId = {}
local roomAiSyncLoopRunning = false
local lastRoomMatchActive = false
local lastDamageSourceByHeroPart = setmetatable({}, { __mode = "k" })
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
local ENABLE_TEAM_DEBUG = false
local ENABLE_SIEGE_DEBUG = false
local lastSiegeDebugByKey = {}

local function shouldUseUnifiedAbilityConfig(Constants)
	local featureFlags = Constants and Constants.FeatureFlags
	if featureFlags == nil then
		return true
	end

	return featureFlags.UseUnifiedAbilityConfig ~= false
end

local getEnemyHeroConfig
local getEnemyHeroCombatAbilityKeys
local getAbilityCastRangeForKey
local getBlueRetreatAnchor
local getHeroesFolder
local getEnemyHeroArchetypeName
local getScaledMaxHealth
local getScaledMaxMana
local getEnemyHeroAliveColor
local runBehaviorLoop
local initializeRoomAiProgression
local syncRoomAiCombatStatsToWorkspace

local function debugTeamLog(message)
	if ENABLE_TEAM_DEBUG then
		print("[EnemyHeroTeamDebug] " .. message)
	end
end

local function debugSiegeLog(key, message, interval)
	if not ENABLE_SIEGE_DEBUG then
		return
	end

	local now = os.clock()
	local throttleKey = key or "default"
	local minInterval = interval or 0.35
	local lastTime = lastSiegeDebugByKey[throttleKey] or 0
	if now - lastTime < minInterval then
		return
	end

	lastSiegeDebugByKey[throttleKey] = now
	print("[EnemyHeroSiegeDebug] " .. message)
end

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

local function getSpawnPartForTeam(Constants, teamName)
	local spawnFolder = Workspace:FindFirstChild(Constants.EnemyHero.SpawnFolderName)
		or Workspace:FindFirstChild(Constants.Heroes.SpawnFolderName)
	if not spawnFolder then
		return nil
	end
	if teamName == Constants.Teams.Red then
		return spawnFolder:FindFirstChild(Constants.Heroes.RedSpawnPartName)
	end
	return spawnFolder:FindFirstChild(Constants.Heroes.BlueSpawnPartName)
end

local function isRoomAiHeroPart(heroPart)
	if not heroPart or not heroPart.Parent then
		return false
	end
	local unitId = heroPart:GetAttribute("UnitId")
	return type(unitId) == "string" and string.sub(unitId, 1, 8) == "ROOM_AI_"
end

local function getEnemyMinionTargetForRoomAi(Constants, heroPart, teamName)
	local minionFolder = Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
	if not minionFolder then
		return nil
	end
	local bestTarget = nil
	local bestDistance = math.huge
	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") then
			local candidateTeam = candidate:GetAttribute("TeamName")
			local candidateHealth = candidate:GetAttribute("Health") or 0
			if candidateTeam and candidateTeam ~= teamName and candidateHealth > 0 then
				local distance = (candidate.Position - heroPart.Position).Magnitude
				if distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
	end
	return bestTarget, bestDistance
end

local function getRoomAiIndex(unitId)
	if type(unitId) ~= "string" then
		return 1
	end
	local indexText = string.match(unitId, "_(%d+)$")
	return tonumber(indexText) or 1
end

local function ensureRoomAiStatEntry(unitId, teamName, heroArchetype)
	if type(unitId) ~= "string" then
		return nil
	end

	local entry = roomAiCombatStatsByUnitId[unitId]
	if not entry then
		entry = {
			UnitId = unitId,
			Team = teamName,
			HeroArchetype = heroArchetype,
			Kills = 0,
			Deaths = 0,
			Assists = 0,
			Destroy = 0,
		}
		roomAiCombatStatsByUnitId[unitId] = entry
	else
		entry.Team = teamName or entry.Team
		entry.HeroArchetype = heroArchetype or entry.HeroArchetype
	end

	return entry
end

local function saveRoomAiProgress(unitId, heroPart)
	if type(unitId) ~= "string" or not heroPart then
		return
	end

	roomAiProgressByUnitId[unitId] = {
		Level = heroPart:GetAttribute("UnitLevel"),
		Experience = heroPart:GetAttribute("UnitExperience"),
		ExperienceToNextLevel = heroPart:GetAttribute("UnitExperienceToNextLevel"),
	}
end

local function applyRoomAiProgress(Constants, unitId, heroPart)
	if not heroPart then
		return
	end

	local progress = type(unitId) == "string" and roomAiProgressByUnitId[unitId] or nil
	if type(progress) == "table" then
		heroPart:SetAttribute("UnitLevel", tonumber(progress.Level) or Constants.EnemyHero.StartingLevel)
		heroPart:SetAttribute("UnitExperience", tonumber(progress.Experience) or Constants.EnemyHero.StartingExperience)
		heroPart:SetAttribute(
			"UnitExperienceToNextLevel",
			tonumber(progress.ExperienceToNextLevel) or Constants.EnemyHero.ExperienceToNextLevel
		)
		return
	end

	initializeRoomAiProgression(Constants, heroPart)
end

syncRoomAiCombatStatsToWorkspace = function()
	local packed = {}
	for unitId, entry in roomAiCombatStatsByUnitId do
		if type(unitId) == "string" and type(entry) == "table" then
			table.insert(packed, {
				UnitId = unitId,
				Team = entry.Team,
				HeroArchetype = entry.HeroArchetype,
				Kills = tonumber(entry.Kills) or 0,
				Deaths = tonumber(entry.Deaths) or 0,
				Assists = tonumber(entry.Assists) or 0,
				Destroy = tonumber(entry.Destroy) or 0,
			})
		end
	end

	table.sort(packed, function(a, b)
		return tostring(a.UnitId) < tostring(b.UnitId)
	end)

	local ok, encoded = pcall(HttpService.JSONEncode, HttpService, packed)
	if ok then
		Workspace:SetAttribute("RoomAiCombatStatsJson", encoded)
	else
		Workspace:SetAttribute("RoomAiCombatStatsJson", "[]")
	end
end

local function getRoomAiSpawnOffset(unitId)
	-- Deterministic fan-out around spawn so multiple AI do not stack.
	local index = math.max(getRoomAiIndex(unitId), 1)
	local slot = ((index - 1) % 8) + 1
	local ring = math.floor((index - 1) / 8) + 1
	local radius = 5 + (ring - 1) * 3
	local angle = ((slot - 1) / 8) * math.pi * 2
	return Vector3.new(math.cos(angle) * radius, 2, math.sin(angle) * radius)
end

local function resolveRoomAiSpawnCFrame(Constants, heroesFolder, spawnPart, unitId, teamName)
	local baseOffset = getRoomAiSpawnOffset(unitId)
	local spawnPosition = (spawnPart.CFrame + baseOffset).Position
	local candidateCFrame = CFrame.new(spawnPosition) * CFrame.Angles(0, 0, math.rad(90))

	local minSeparation = 4.5
	local pushStep = 2.5
	for _ = 1, 6 do
		local overlapped = false
		for _, existing in heroesFolder:GetChildren() do
			if existing:IsA("BasePart")
				and existing:GetAttribute("IsEnemyHero") == true
				and (existing:GetAttribute("TeamSide") == teamName)
			then
				if (existing.Position - candidateCFrame.Position).Magnitude < minSeparation then
					overlapped = true
					local away = (candidateCFrame.Position - existing.Position)
					if away.Magnitude < 0.1 then
						away = Vector3.new(1, 0, 0)
					end
					candidateCFrame = CFrame.new(candidateCFrame.Position + away.Unit * pushStep) * CFrame.Angles(0, 0, math.rad(90))
					break
				end
			end
		end

		if not overlapped then
			break
		end
	end

	return candidateCFrame
end

local function spawnRoomAiHero(Constants, unitId, teamName)
	local heroesFolder = getHeroesFolder(Constants)
	local spawnPart = getSpawnPartForTeam(Constants, teamName)
	if not heroesFolder or not spawnPart then
		return nil
	end

	local heroPart = Instance.new("Part")
	heroPart.Name = Constants.EnemyHero.Name
	heroPart.Shape = Enum.PartType.Cylinder
	heroPart.Size = Constants.EnemyHero.Size
	heroPart.Color = getEnemyHeroAliveColor and getEnemyHeroAliveColor(Constants, teamName) or Constants.EnemyHero.Color
	heroPart.Material = Enum.Material.SmoothPlastic
	heroPart.Anchored = true
	heroPart.CanCollide = true
	heroPart.CanTouch = true
	heroPart.CanQuery = true
	heroPart.CFrame = resolveRoomAiSpawnCFrame(Constants, heroesFolder, spawnPart, unitId, teamName)
	heroPart.Parent = heroesFolder

	applyRoomAiProgress(Constants, unitId, heroPart)
	local maxHealth = getScaledMaxHealth and getScaledMaxHealth(Constants, heroPart) or (Constants.EnemyHero.MaxHealth or 300)
	local maxMana = getScaledMaxMana and getScaledMaxMana(Constants, heroPart) or (Constants.Heroes.MaxMana or 100)
	local roomAiArchetype = getEnemyHeroArchetypeName and getEnemyHeroArchetypeName(Constants) or Constants.EnemyHero.ArchetypeName
	heroPart:SetAttribute("MaxHealth", maxHealth)
	heroPart:SetAttribute("Health", maxHealth)
	heroPart:SetAttribute("MaxMana", maxMana)
	heroPart:SetAttribute("Mana", maxMana)
	heroPart:SetAttribute("IsEnemyHero", true)
	heroPart:SetAttribute("UnitId", unitId)
	heroPart:SetAttribute("ControllerType", "AI")
	heroPart:SetAttribute("UnitHeroArchetype", roomAiArchetype)
	heroPart:SetAttribute("TeamSide", teamName)
	heroPart:SetAttribute("AIState", "Push")
	heroPart:SetAttribute("LastStableAIState", "Push")
	heroPart:SetAttribute("RecallToken", nil)
	heroPart:SetAttribute("StunnedUntil", 0)
	heroPart:SetAttribute("RootedUntil", 0)
	heroPart:SetAttribute("DotUntil", 0)
	heroPart:SetAttribute("SlowUntil", 0)
	heroPart:SetAttribute("SlowFactor", 0)
	heroPart:SetAttribute("AttackBuffUntil", 0)
	heroPart:SetAttribute("AttackBuffValue", 0)
	heroPart:SetAttribute("RecentMinionDamage", 0)
	heroPart:SetAttribute("RecentMinionDamageTime", 0)
	heroPart:SetAttribute("RecentTowerDamageTime", 0)
	heroPart:SetAttribute("LastSiegeSupportTime", 0)

	roomAiHeroesByUnitId[unitId] = {
		Part = heroPart,
		Team = teamName,
	}
	ensureRoomAiStatEntry(unitId, teamName, roomAiArchetype)
	syncRoomAiCombatStatsToWorkspace()
	if runBehaviorLoop then
		runBehaviorLoop(Constants, heroServiceRef, towerServiceRef, heroPart)
	end
	return heroPart
end

local function destroyRoomAiHero(unitId)
	local entry = roomAiHeroesByUnitId[unitId]
	if not entry then
		return
	end
	if entry.Part and entry.Part.Parent then
		entry.Part:Destroy()
	end
	roomAiHeroesByUnitId[unitId] = nil
	roomAiProgressByUnitId[unitId] = nil
	syncRoomAiCombatStatsToWorkspace()
end

local function syncRoomAiHeroes(Constants)
	local roomMatchActive = Workspace:GetAttribute("RoomMatchActive") == true
	if roomMatchActive and not lastRoomMatchActive then
		table.clear(roomAiCombatStatsByUnitId)
		table.clear(roomAiProgressByUnitId)
		syncRoomAiCombatStatsToWorkspace()
	end
	lastRoomMatchActive = roomMatchActive

	local desiredRed = tonumber(Workspace:GetAttribute("RoomAiRedSlots")) or 0
	local desiredBlue = tonumber(Workspace:GetAttribute("RoomAiBlueSlots")) or 0
	if not roomMatchActive then
		desiredRed = 0
		desiredBlue = 0
	end

	local function syncTeam(teamName, desiredCount)
		for index = 1, desiredCount do
			local unitId = ("ROOM_AI_%s_%d"):format(teamName, index)
			local entry = roomAiHeroesByUnitId[unitId]
			if not entry or not entry.Part or not entry.Part.Parent then
				spawnRoomAiHero(Constants, unitId, teamName)
			end
		end

		local toDestroy = {}
		for unitId, entry in roomAiHeroesByUnitId do
			if entry.Team == teamName then
				local expectedPrefix = ("ROOM_AI_%s_"):format(teamName)
				local numberText = string.match(unitId, "^" .. expectedPrefix .. "(%d+)$")
				local index = tonumber(numberText) or math.huge
				if index > desiredCount then
					table.insert(toDestroy, unitId)
				end
			end
		end
		for _, unitId in toDestroy do
			destroyRoomAiHero(unitId)
		end
	end

	syncTeam(Constants.Teams.Red, desiredRed)
	syncTeam(Constants.Teams.Blue, desiredBlue)
end

local function getPlayerTeam(Constants, player)
	if matchServiceRef and matchServiceRef.GetPlayerTeam then
		return matchServiceRef.GetPlayerTeam(Constants, player)
	end

	if heroServiceRef and heroServiceRef.GetPlayerTeam then
		return heroServiceRef.GetPlayerTeam(Constants, player)
	end

	local teamName = player and (player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")) or nil
	if teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue then
		return teamName
	end

	return nil
end

local function getEnemyHeroTeam(Constants, heroPart)
	if heroPart and heroPart.Parent then
		local liveTeam = heroPart:GetAttribute("TeamSide")
		if liveTeam == Constants.Teams.Red or liveTeam == Constants.Teams.Blue then
			return liveTeam
		end
	end

	if activeEnemyHeroTeam == Constants.Teams.Red or activeEnemyHeroTeam == Constants.Teams.Blue then
		return activeEnemyHeroTeam
	end

	if matchServiceRef and matchServiceRef.GetAiTeam then
		local rosterTeam = matchServiceRef.GetAiTeam(Constants)
		if rosterTeam == Constants.Teams.Red or rosterTeam == Constants.Teams.Blue then
			return rosterTeam
		end
	end

	if enemyHero and enemyHero.Parent then
		local liveTeam = enemyHero:GetAttribute("TeamSide")
		if liveTeam == Constants.Teams.Red or liveTeam == Constants.Teams.Blue then
			return liveTeam
		end
	end

	local redCount = 0
	local blueCount = 0
	for _, player in Players:GetPlayers() do
		local teamName = getPlayerTeam(Constants, player)
		if teamName == Constants.Teams.Red then
			redCount += 1
		elseif teamName == Constants.Teams.Blue then
			blueCount += 1
		end
	end

	if redCount < blueCount then
		return Constants.Teams.Red
	end

	if blueCount < redCount then
		return Constants.Teams.Blue
	end

	return Constants.Teams.Blue
end

local function getEnemyHeroEnemyTeam(Constants, heroPart)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	if enemyHeroTeam == Constants.Teams.Red then
		return Constants.Teams.Blue
	end

	if enemyHeroTeam == Constants.Teams.Blue then
		return Constants.Teams.Red
	end

	return nil
end

getEnemyHeroAliveColor = function(Constants, teamName)
	if teamName == Constants.Teams.Red then
		return Constants.EnemyHero.RedColor or Color3.fromRGB(255, 110, 110)
	end

	return Constants.EnemyHero.BlueColor or Constants.EnemyHero.Color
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

local function isWithinSpawnHealZone(position, spawnPart)
	if not position or not spawnPart then
		return false
	end

	local localPoint = spawnPart.CFrame:PointToObjectSpace(position)
	local halfX = spawnPart.Size.X * 0.5
	local halfZ = spawnPart.Size.Z * 0.5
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

getHeroesFolder = function(Constants)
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
	local sourceArchetype = getEnemyHeroArchetypeName(Constants)
	playCombatFx:FireAllClients("BasicAttack", startPosition, targetRootPart.Position, attackStyle, sourceArchetype)
end

local function getSpawnPart(Constants, heroPart)
	local spawnFolder = Workspace:FindFirstChild(Constants.EnemyHero.SpawnFolderName)
	if not spawnFolder then
		return nil
	end

	local teamName = getEnemyHeroTeam(Constants, heroPart)
	local spawnPartName = teamName == Constants.Teams.Red
		and (Constants.Heroes.RedSpawnPartName or "RedSpawn")
		or (Constants.Heroes.BlueSpawnPartName or Constants.EnemyHero.SpawnPartName)

	return spawnFolder:FindFirstChild(spawnPartName)
		or spawnFolder:FindFirstChild(Constants.EnemyHero.SpawnPartName)
end

local function getMinionFolder(Constants)
	return Workspace:FindFirstChild(Constants.Minions.MinionFolderName)
end

local function getTowerFolder(Constants)
	return Workspace:FindFirstChild(Constants.Towers.TowerFolderName)
end

local function removeHealthBar(heroPart)
	if heroPart then
		local existingGui = healthGuiByHero[heroPart]
		if existingGui and existingGui.Parent then
			existingGui:Destroy()
		else
			local attachedGui = heroPart:FindFirstChild("EnemyHeroHealthBillboard")
			if attachedGui then
				attachedGui:Destroy()
			end
		end
		healthGuiByHero[heroPart] = nil
		return
	end

	for trackedHeroPart, existingGui in healthGuiByHero do
		if existingGui and existingGui.Parent then
			existingGui:Destroy()
		end
		healthGuiByHero[trackedHeroPart] = nil
	end
end

getEnemyHeroArchetypeName = function(Constants)
	if matchServiceRef and matchServiceRef.GetAiEntry then
		local aiEntry = matchServiceRef.GetAiEntry(Constants)
		if aiEntry and aiEntry.HeroArchetype and Constants.HeroArchetypes[aiEntry.HeroArchetype] then
			return aiEntry.HeroArchetype
		end
	end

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
	if shouldUseUnifiedAbilityConfig(Constants) and Constants and type(Constants.ResolveHeroAbilityConfig) == "function" then
		local resolved = Constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
		if resolved then
			return resolved
		end
	end

	return heroConfig and heroConfig.Abilities and heroConfig.Abilities[abilityKey] or nil
end

local function getEnemyHeroAbilityRules(Constants)
	local abilityKey = getEnemyHeroPrimaryAbilityKey(Constants)
	return getEnemyHeroAbilityRulesByKey(Constants, abilityKey), abilityKey
end

local function getCurrentLevelForHeroPart(Constants, heroPart)
	if heroPart and heroPart.Parent and isRoomAiHeroPart(heroPart) then
		return heroPart:GetAttribute("UnitLevel") or Constants.EnemyHero.StartingLevel
	end

	return enemyHeroLevel or Constants.EnemyHero.StartingLevel
end

initializeRoomAiProgression = function(Constants, heroPart)
	if not heroPart or not heroPart.Parent or not isRoomAiHeroPart(heroPart) then
		return
	end

	if heroPart:GetAttribute("UnitLevel") == nil then
		heroPart:SetAttribute("UnitLevel", Constants.EnemyHero.StartingLevel)
	end
	if heroPart:GetAttribute("UnitExperience") == nil then
		heroPart:SetAttribute("UnitExperience", Constants.EnemyHero.StartingExperience)
	end
	if heroPart:GetAttribute("UnitExperienceToNextLevel") == nil then
		heroPart:SetAttribute("UnitExperienceToNextLevel", Constants.EnemyHero.ExperienceToNextLevel)
	end
end

getScaledMaxHealth = function(Constants, heroPart)
	local heroConfig = getEnemyHeroConfig(Constants)
	local level = getCurrentLevelForHeroPart(Constants, heroPart)
	if heroConfig and heroConfig.MaxHealth then
		return heroConfig.MaxHealth
			+ math.max(level - 1, 0) * Constants.Heroes.MaxHealthPerLevel
	end

	return Constants.EnemyHero.MaxHealth
		+ math.max(level - 1, 0) * Constants.EnemyHero.MaxHealthPerLevel
end

getScaledMaxMana = function(Constants, _heroPart)
	local heroConfig = getEnemyHeroConfig(Constants)
	if heroConfig and heroConfig.MaxMana ~= nil then
		return math.max(tonumber(heroConfig.MaxMana) or 0, 0)
	end

	return math.max(tonumber(Constants.Heroes.MaxMana) or 0, 0)
end

local function getScaledAttackDamage(Constants, heroPart)
	local heroConfig = getEnemyHeroConfig(Constants)
	local level = getCurrentLevelForHeroPart(Constants, heroPart)
	local damage = nil
	if heroConfig and heroConfig.BasicAttackDamage then
		damage = heroConfig.BasicAttackDamage
			+ math.max(level - 1, 0) * Constants.Heroes.BasicAttackDamagePerLevel
	else
		damage = Constants.EnemyHero.AttackDamage
			+ math.max(level - 1, 0) * Constants.EnemyHero.AttackDamagePerLevel
	end

	if (heroPart:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() then
		damage += math.max(tonumber(heroPart:GetAttribute("AttackBuffValue")) or 0, 0)
	end

	return damage
end

local function getScaledAbilityDamage(Constants, heroPart)
	local abilityRules = getEnemyHeroAbilityRules(Constants)
	local level = getCurrentLevelForHeroPart(Constants, heroPart)
	if abilityRules and abilityRules.Damage then
		return abilityRules.Damage
			+ math.max(level - 1, 0) * Constants.Heroes.AbilityDamagePerLevel
	end

	return Constants.EnemyHero.AbilityDamage
		+ math.max(level - 1, 0) * Constants.EnemyHero.AbilityDamagePerLevel
end

local function getScaledAbilityDamageForRules(Constants, abilityRules, heroPart)
	local level = getCurrentLevelForHeroPart(Constants, heroPart)
	if abilityRules and abilityRules.Damage then
		return abilityRules.Damage
			+ math.max(level - 1, 0) * Constants.Heroes.AbilityDamagePerLevel
	end

	return getScaledAbilityDamage(Constants, heroPart)
end

local function getAttackRange(Constants)
	local heroConfig = getEnemyHeroConfig(Constants)
	if heroConfig and heroConfig.AttackStyle == Constants.AttackStyles.Ranged then
		local qRules = getEnemyHeroAbilityRulesByKey(Constants, Constants.AbilityKeys.Q)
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

local function syncEnemyHeroMatchStatsToWorkspace(Constants)
	Workspace:SetAttribute("AiHeroTeamSide", activeEnemyHeroTeam or getEnemyHeroTeam(Constants))
	Workspace:SetAttribute("AiHeroArchetype", getEnemyHeroArchetypeName(Constants))
	Workspace:SetAttribute("AiHeroLevel", enemyHeroLevel or Constants.EnemyHero.StartingLevel)
	Workspace:SetAttribute("AiHeroExperience", enemyHeroExperience or Constants.EnemyHero.StartingExperience)
	Workspace:SetAttribute("AiHeroKills", Workspace:GetAttribute("AiHeroKills") or 0)
	Workspace:SetAttribute("AiHeroDeaths", Workspace:GetAttribute("AiHeroDeaths") or 0)
	Workspace:SetAttribute("AiHeroAssists", Workspace:GetAttribute("AiHeroAssists") or 0)
	Workspace:SetAttribute("AiHeroDestroy", Workspace:GetAttribute("AiHeroDestroy") or 0)
end

local function ensureHealthBar(Constants, heroPart)
	local existingGui = healthGuiByHero[heroPart]
	if existingGui and existingGui.Parent == heroPart then
		return existingGui
	end

	local attachedGui = heroPart:FindFirstChild("EnemyHeroHealthBillboard")
	if attachedGui and attachedGui:IsA("BillboardGui") then
		healthGuiByHero[heroPart] = attachedGui
		return attachedGui
	end

	local labelHeight = 13
	local barTop = (labelHeight * 2) + 2
	local healthBarHeight = Constants.EnemyHero.HealthBarSize.Y
	local manaBarHeight = math.max(math.floor(healthBarHeight * 0.7), 4)
	local manaTop = barTop + healthBarHeight + 2
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyHeroHealthBillboard"
	gui.Size = UDim2.fromOffset(Constants.EnemyHero.HealthBarSize.X, manaTop + manaBarHeight)
	gui.StudsOffset = Constants.EnemyHero.HealthBarOffset
	gui.AlwaysOnTop = true
	gui.Parent = heroPart

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	levelLabel.Position = UDim2.new(0, 0, 0, 0)
	levelLabel.BackgroundTransparency = 1
	levelLabel.TextColor3 = Color3.fromRGB(120, 210, 255)
	levelLabel.TextStrokeTransparency = 0
	levelLabel.TextScaled = false
	levelLabel.TextSize = 12
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.Text = "Lv.1"
	levelLabel.Parent = gui

	local stunLabel = Instance.new("TextLabel")
	stunLabel.Name = "StunLabel"
	stunLabel.Size = UDim2.new(1, 0, 0, labelHeight)
	stunLabel.Position = UDim2.new(0, 0, 0, labelHeight)
	stunLabel.BackgroundTransparency = 1
	stunLabel.TextColor3 = Color3.fromRGB(255, 170, 90)
	stunLabel.TextStrokeTransparency = 0
	stunLabel.TextScaled = false
	stunLabel.TextSize = 11
	stunLabel.Font = Enum.Font.GothamBold
	stunLabel.Text = ""
	stunLabel.Visible = false
	stunLabel.Parent = gui

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 0, healthBarHeight)
	background.Position = UDim2.new(0, 0, 0, barTop)
	background.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	background.BorderSizePixel = 0
	background.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 170, 255)
	fill.BorderSizePixel = 0
	fill.Parent = background

	local manaBackground = Instance.new("Frame")
	manaBackground.Name = "ManaBackground"
	manaBackground.Size = UDim2.new(1, 0, 0, manaBarHeight)
	manaBackground.Position = UDim2.new(0, 0, 0, manaTop)
	manaBackground.BackgroundColor3 = Color3.fromRGB(24, 24, 36)
	manaBackground.BorderSizePixel = 0
	manaBackground.Parent = gui

	local manaFill = Instance.new("Frame")
	manaFill.Name = "ManaFill"
	manaFill.Size = UDim2.fromScale(1, 1)
	manaFill.BackgroundColor3 = Color3.fromRGB(70, 150, 255)
	manaFill.BorderSizePixel = 0
	manaFill.Parent = manaBackground

	healthGuiByHero[heroPart] = gui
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
	local manaBackground = gui:FindFirstChild("ManaBackground")
	local manaFill = manaBackground and manaBackground:FindFirstChild("ManaFill")
	if levelLabel then
		local heroConfig = getEnemyHeroConfig(Constants)
		local displayName = heroConfig and heroConfig.DisplayName or "EnemyHero"
		levelLabel.Text = ("%s Lv.%d"):format(displayName, getCurrentLevelForHeroPart(Constants, heroPart))
	end
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
	end
	local defaultMaxMana = getScaledMaxMana and getScaledMaxMana(Constants, heroPart) or (Constants.Heroes.MaxMana or 0)
	local maxMana = math.max(tonumber(heroPart:GetAttribute("MaxMana")) or defaultMaxMana or 0, 0)
	local currentMana = math.max(tonumber(heroPart:GetAttribute("Mana")) or maxMana, 0)
	if heroPart:GetAttribute("MaxMana") == nil then
		heroPart:SetAttribute("MaxMana", maxMana)
	end
	if heroPart:GetAttribute("Mana") == nil then
		heroPart:SetAttribute("Mana", currentMana)
	end
	if manaBackground then
		manaBackground.Visible = maxMana > 0
	end
	if manaFill then
		local manaRatio = maxMana > 0 and math.clamp(currentMana / maxMana, 0, 1) or 0
		manaFill.Size = UDim2.fromScale(manaRatio, 1)
	end
end

local function updateEnemyHeroStunLabel(heroPart)
	local gui = healthGuiByHero[heroPart]
	if (not gui or not gui.Parent or gui.Parent ~= heroPart) and heroPart then
		local attachedGui = heroPart:FindFirstChild("EnemyHeroHealthBillboard")
		if attachedGui and attachedGui:IsA("BillboardGui") then
			gui = attachedGui
			healthGuiByHero[heroPart] = attachedGui
		end
	end
	if not gui or not gui.Parent or gui.Parent ~= heroPart then
		return
	end

	local stunLabel = gui:FindFirstChild("StunLabel")
	if not stunLabel then
		return
	end

	local nowTime = Workspace:GetServerTimeNow()
	local lines = {}
	local stunnedRemaining = math.max((heroPart:GetAttribute("StunnedUntil") or 0) - nowTime, 0)
	local rootedRemaining = math.max((heroPart:GetAttribute("RootedUntil") or 0) - nowTime, 0)
	local dotRemaining = math.max((heroPart:GetAttribute("DotUntil") or 0) - nowTime, 0)
	local slowRemaining = math.max((heroPart:GetAttribute("SlowUntil") or 0) - nowTime, 0)
	local slowFactor = math.max(tonumber(heroPart:GetAttribute("SlowFactor")) or 0, 0)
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
end

local function awardExperience(Constants, amount, heroPart)
	if amount <= 0 then
		return false
	end

	if heroPart and heroPart.Parent and isRoomAiHeroPart(heroPart) then
		initializeRoomAiProgression(Constants, heroPart)
		local currentExperience = heroPart:GetAttribute("UnitExperience") or Constants.EnemyHero.StartingExperience
		local currentLevel = heroPart:GetAttribute("UnitLevel") or Constants.EnemyHero.StartingLevel
		local toNext = heroPart:GetAttribute("UnitExperienceToNextLevel") or Constants.EnemyHero.ExperienceToNextLevel
		currentExperience += amount
		local leveledUp = false
		while currentExperience >= toNext do
			currentExperience -= toNext
			currentLevel += 1
			toNext = math.floor(toNext * 1.25)
			leveledUp = true
		end
		heroPart:SetAttribute("UnitExperience", currentExperience)
		heroPart:SetAttribute("UnitLevel", currentLevel)
		heroPart:SetAttribute("UnitExperienceToNextLevel", toNext)
		saveRoomAiProgress(heroPart:GetAttribute("UnitId"), heroPart)
		if leveledUp then
			local scaledMaxHealth = getScaledMaxHealth(Constants, heroPart)
			local currentHealth = heroPart:GetAttribute("Health") or scaledMaxHealth
			heroPart:SetAttribute("MaxHealth", scaledMaxHealth)
			heroPart:SetAttribute("Health", math.min(currentHealth, scaledMaxHealth))
			updateHealthBar(Constants, heroPart)
		end
		return leveledUp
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
		local scaledMaxHealth = getScaledMaxHealth(Constants, enemyHero)
		local currentHealth = enemyHero:GetAttribute("Health") or scaledMaxHealth
		enemyHero:SetAttribute("MaxHealth", scaledMaxHealth)
		enemyHero:SetAttribute("Health", math.min(currentHealth, scaledMaxHealth))
		updateHealthBar(Constants, enemyHero)
	end
	Workspace:SetAttribute("AiHeroLevel", enemyHeroLevel)
	Workspace:SetAttribute("AiHeroExperience", enemyHeroExperience)

	return leveledUp
end

local function getClosestLivingPlayer(Constants, heroPart)
	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	local observerHero = heroPart
	if not observerHero or not observerHero.Parent then
		observerHero = enemyHero
	end
	if not observerHero or not observerHero.Parent then
		return nil, nil, nil
	end

	for _, player in Players:GetPlayers() do
		if getPlayerTeam(Constants, player) == getEnemyHeroEnemyTeam(Constants, observerHero) then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distance = getPlanarDistance(observerHero.Position, rootPart.Position)
			if distance < bestDistance then
				bestDistance = distance
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
		end
		end
	end

	return bestPlayer, bestHumanoid, bestRootPart
end

local function getClosestLivingPlayerWithinRange(Constants, range, heroPart)
	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	local observerHero = heroPart
	if not observerHero or not observerHero.Parent then
		observerHero = enemyHero
	end
	if not observerHero or not observerHero.Parent then
		return nil, nil, nil, math.huge
	end

	for _, player in Players:GetPlayers() do
		if getPlayerTeam(Constants, player) == getEnemyHeroEnemyTeam(Constants, observerHero) then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distance = getPlanarDistance(observerHero.Position, rootPart.Position)
			if distance <= range and distance < bestDistance then
				bestDistance = distance
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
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

local function getClosestAlliedMinion(Constants, heroPart, range)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	if enemyHeroTeam == Constants.Teams.Red then
		return getClosestLivingRedMinion(Constants, heroPart.Position, range)
	end

	return getClosestLivingBlueMinion(Constants, heroPart.Position, range)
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

local function getHomeDefenseAnchor(Constants, heroPart)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	local towerFolder = getTowerFolder(Constants)
	local towerNames = enemyHeroTeam == Constants.Teams.Red
		and (Constants.Towers.RedTowerNames or {})
		or (Constants.Towers.BlueTowerNames or {})
	local tower = getNamedAliveStructure(towerFolder, towerNames)
	if tower then
		return tower
	end

	if BaseService then
		return BaseService.GetEnemyBase(Constants, getEnemyHeroEnemyTeam(Constants, heroPart))
	end

	return nil
end

function getBlueRetreatAnchor(Constants, heroPart)
	return getSpawnPart(Constants, heroPart)
end

local function getPushObjective(Constants, heroPart)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	local towerFolder = getTowerFolder(Constants)
	local towerNames = enemyHeroTeam == Constants.Teams.Red
		and (Constants.Towers.BlueTowerNames or {})
		or (Constants.Towers.RedTowerNames or {})
	local tower = getNamedAliveStructure(towerFolder, towerNames)
	if tower then
		return tower
	end

	if BaseService then
		return BaseService.GetEnemyBase(Constants, enemyHeroTeam)
	end

	return nil
end

local function getClosestThreatNearDefense(Constants, heroPart)
	local defenseAnchor = getHomeDefenseAnchor(Constants, heroPart)
	if not defenseAnchor then
		return nil, nil, nil, math.huge
	end

	local bestPlayer = nil
	local bestHumanoid = nil
	local bestRootPart = nil
	local bestDistance = math.huge

	for _, player in Players:GetPlayers() do
		if getPlayerTeam(Constants, player) == getEnemyHeroEnemyTeam(Constants, heroPart) then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and rootPart and humanoid.Health > 0 then
			local distanceToDefense = getPlanarDistance(rootPart.Position, defenseAnchor.Position)
			if distanceToDefense <= Constants.EnemyHero.AI.DefendObjectiveRange and distanceToDefense < bestDistance then
				bestDistance = distanceToDefense
				bestPlayer = player
				bestHumanoid = humanoid
				bestRootPart = rootPart
			end
		end
		end
	end

	return bestPlayer, bestHumanoid, bestRootPart, bestDistance
end

local function getEnemyTowerNames(Constants, heroPart)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	if enemyHeroTeam == Constants.Teams.Red then
		return Constants.Towers.BlueTowerNames or {}
	end

	return Constants.Towers.RedTowerNames or {}
end

local function getClosestEnemyTowerInRange(Constants, heroPart, range)
	local towerFolder = getTowerFolder(Constants)
	if not towerFolder then
		return nil, math.huge
	end

	local bestTower = nil
	local bestDistance = math.huge
	for _, towerName in getEnemyTowerNames(Constants, heroPart) do
		local tower = towerFolder:FindFirstChild(towerName)
		if tower and tower:IsA("BasePart") and (tower:GetAttribute("Health") or 0) > 0 then
			local distance = getPlanarDistance(heroPart.Position, tower.Position)
			if distance <= range and distance < bestDistance then
				bestTower = tower
				bestDistance = distance
			end
		end
	end

	return bestTower, bestDistance
end

local function hasAlliedMinionNearTower(Constants, heroPart, tower)
	local minionFolder = getMinionFolder(Constants)
	if not minionFolder or not tower then
		return false
	end

	local alliedMinionName = getEnemyHeroTeam(Constants, heroPart) == Constants.Teams.Red
		and Constants.Minions.RedName
		or Constants.Minions.Name

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart")
			and candidate.Name == alliedMinionName
			and (candidate:GetAttribute("Health") or 0) > 0
			and getPlanarDistance(candidate.Position, tower.Position)
				<= (Constants.Towers.AttackRange + (Constants.EnemyHero.AI.AlliedMinionTowerTankRadius or 10))
		then
			return true
		end
	end

	return false
end

local function hasAlliedMinionNearObjective(Constants, heroPart, objective)
	if not objective then
		return false
	end

	if objective:GetAttribute("IsTower") == true then
		return hasAlliedMinionNearTower(Constants, heroPart, objective)
	end

	local minionFolder = getMinionFolder(Constants)
	if not minionFolder then
		return false
	end

	local alliedMinionName = getEnemyHeroTeam(Constants, heroPart) == Constants.Teams.Red
		and Constants.Minions.RedName
		or Constants.Minions.Name
	local tankRange = (Constants.Bases.AttackRange or 38)
		+ (Constants.EnemyHero.AI.AlliedMinionTowerTankRadius or 10)

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart")
			and candidate.Name == alliedMinionName
			and (candidate:GetAttribute("Health") or 0) > 0
			and getPlanarDistance(candidate.Position, objective.Position) <= tankRange
		then
			return true
		end
	end

	return false
end

local function hasRecentSiegeSupport(Constants, heroPart)
	local lastSupportTime = heroPart and (heroPart:GetAttribute("LastSiegeSupportTime") or 0) or 0
	return (os.clock() - lastSupportTime) <= (Constants.EnemyHero.AI.SiegeSupportGraceTime or 1.0)
end

local function isTargetProtectedByEnemyTower(Constants, heroPart, targetPosition)
	if not targetPosition then
		return false, nil
	end

	local enemyTower, _ = getClosestEnemyTowerInRange(Constants, heroPart, Constants.Towers.AttackRange + 12)
	if not enemyTower then
		return false, nil
	end

	if getPlanarDistance(targetPosition, enemyTower.Position) <= Constants.Towers.AttackRange then
		return true, enemyTower
	end

	return false, enemyTower
end

local function getRetreatAnchorAwayFromTower(Constants, heroPart, tower, retreatDistance)
	local retreatAnchor = getBlueRetreatAnchor(Constants, heroPart)
	if retreatAnchor and retreatAnchor.Position then
		local direction, distance = getPlanarDirection(heroPart.Position, retreatAnchor.Position)
		if distance <= 0 then
			return retreatAnchor.Position
		end

		return heroPart.Position + direction * math.min(retreatDistance, distance)
	end

	if not tower then
		return heroPart.Position
	end

	local direction, distance = getPlanarDirection(tower.Position, heroPart.Position)
	if distance <= 0 then
		direction = -heroPart.CFrame.RightVector
	end

	return heroPart.Position + direction * retreatDistance
end

local function decayDamagePressure(Constants, heroPart)
	if not heroPart or not heroPart.Parent then
		return
	end
	local minionWindow = Constants.EnemyHero.AI.MinionPressureWindow or 2
	local recentMinionDamageTimeValue = heroPart:GetAttribute("RecentMinionDamageTime") or 0
	if os.clock() - recentMinionDamageTimeValue > minionWindow then
		heroPart:SetAttribute("RecentMinionDamage", 0)
	end
end

local function evaluateLaneRisk(Constants, heroPart)
	decayDamagePressure(Constants, heroPart)

	local maxHealth = heroPart:GetAttribute("MaxHealth") or getScaledMaxHealth(Constants, heroPart)
	local currentHealth = heroPart:GetAttribute("Health") or maxHealth
	local healthRatio = maxHealth > 0 and (currentHealth / maxHealth) or 1
	local enemyTower, towerDistance = getClosestEnemyTowerInRange(Constants, heroPart, Constants.Towers.AttackRange + 8)
	local inEnemyTowerRange = enemyTower ~= nil and towerDistance <= Constants.Towers.AttackRange
	local alliedMinionTank = enemyTower and hasAlliedMinionNearTower(Constants, heroPart, enemyTower) or false
	local recentTowerDamageTimeValue = heroPart:GetAttribute("RecentTowerDamageTime") or 0
	local recentMinionDamageValue = heroPart:GetAttribute("RecentMinionDamage") or 0
	local tookTowerDamageRecently = (os.clock() - recentTowerDamageTimeValue)
		<= (Constants.EnemyHero.AI.TowerDamageRetreatWindow or 3)
	local tookHeavyMinionDamageRecently = recentMinionDamageValue
		>= (Constants.EnemyHero.AI.MinionPressureRetreatDamage or 35)

	if tookTowerDamageRecently then
		return "HardRetreat", enemyTower, getRetreatAnchorAwayFromTower(
			Constants,
			heroPart,
			enemyTower,
			Constants.EnemyHero.AI.HardRetreatDistance or 18
		)
	end

	if inEnemyTowerRange and not alliedMinionTank then
		return "HardRetreat", enemyTower, getRetreatAnchorAwayFromTower(
			Constants,
			heroPart,
			enemyTower,
			Constants.EnemyHero.AI.HardRetreatDistance or 18
		)
	end

	if inEnemyTowerRange and healthRatio < (Constants.EnemyHero.AI.TowerRespectHealthRatio or 0.55) then
		return "HardRetreat", enemyTower, getRetreatAnchorAwayFromTower(
			Constants,
			heroPart,
			enemyTower,
			Constants.EnemyHero.AI.HardRetreatDistance or 18
		)
	end

	if tookHeavyMinionDamageRecently then
		return "SoftRetreat", enemyTower, getRetreatAnchorAwayFromTower(
			Constants,
			heroPart,
			enemyTower,
			Constants.EnemyHero.AI.SoftRetreatDistance or 10
		)
	end

	return "Safe", enemyTower, nil
end

local function setState(heroPart, stateName)
	if heroPart and heroPart.Parent then
		heroPart:SetAttribute("AIState", stateName)
	end
	if heroPart == enemyHero then
		currentState = stateName
	end
end

local function isStunned(heroPart)
	return (heroPart:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function isRooted(heroPart)
	return (heroPart:GetAttribute("RootedUntil") or 0) > Workspace:GetServerTimeNow()
end

local function getSlowMultiplier(heroPart)
	if not heroPart or not heroPart.Parent then
		return 1
	end

	if (heroPart:GetAttribute("SlowUntil") or 0) <= Workspace:GetServerTimeNow() then
		return 1
	end

	local slowFactor = math.clamp(tonumber(heroPart:GetAttribute("SlowFactor")) or 0, 0, 0.95)
	return 1 - slowFactor
end

local function cancelRecall(heroPart)
	if not heroPart or not heroPart.Parent then
		return
	end

	heroPart:SetAttribute("RecallToken", nil)
	if heroPart == enemyHero then
		recallToken = nil
	end

	if heroPart:GetAttribute("AIState") == "Recall" then
		local restoreState = heroPart:GetAttribute("LastStableAIState") or "Push"
		heroPart:SetAttribute("AIState", restoreState)
		if heroPart == enemyHero then
			currentState = restoreState
		end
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

local function getPlayerFromActor(actor)
	if typeof(actor) ~= "Instance" then
		return nil
	end
	if actor:IsA("Player") then
		return actor
	end
	if actor:IsA("Model") then
		return Players:GetPlayerFromCharacter(actor)
	end
	if actor:IsA("BasePart") and actor.Name == "HumanoidRootPart" then
		return Players:GetPlayerFromCharacter(actor.Parent)
	end
	return nil
end

local function recordRoomAiKill(heroPart)
	if not isRoomAiHeroPart(heroPart) then
		return
	end

	local unitId = heroPart:GetAttribute("UnitId")
	local teamName = heroPart:GetAttribute("TeamSide")
	local heroArchetype = heroPart:GetAttribute("UnitHeroArchetype")
	local entry = ensureRoomAiStatEntry(unitId, teamName, heroArchetype)
	if not entry then
		return
	end
	entry.Kills = (tonumber(entry.Kills) or 0) + 1
	syncRoomAiCombatStatsToWorkspace()
end

local function recordRoomAiDeath(heroPart)
	if not isRoomAiHeroPart(heroPart) then
		return
	end

	local unitId = heroPart:GetAttribute("UnitId")
	local teamName = heroPart:GetAttribute("TeamSide")
	local heroArchetype = heroPart:GetAttribute("UnitHeroArchetype")
	local entry = ensureRoomAiStatEntry(unitId, teamName, heroArchetype)
	if not entry then
		return
	end
	entry.Deaths = (tonumber(entry.Deaths) or 0) + 1
	syncRoomAiCombatStatsToWorkspace()
end

local function recordRoomAiDestroyDamage(Constants, heroPart, damageAmount)
	if not isRoomAiHeroPart(heroPart) then
		local value = tonumber(damageAmount) or 0
		if value > 0 then
			Workspace:SetAttribute("AiHeroDestroy", (Workspace:GetAttribute("AiHeroDestroy") or 0) + value)
		end
		return
	end

	local value = tonumber(damageAmount) or 0
	if value <= 0 then
		return
	end

	local unitId = heroPart:GetAttribute("UnitId")
	local teamName = heroPart:GetAttribute("TeamSide")
	local heroArchetype = heroPart:GetAttribute("UnitHeroArchetype")
	local entry = ensureRoomAiStatEntry(unitId, teamName, heroArchetype)
	if not entry then
		return
	end
	entry.Destroy = (tonumber(entry.Destroy) or 0) + value
	syncRoomAiCombatStatsToWorkspace()
end

local function moveToward(Constants, heroPart, targetPosition)
	if isStunned(heroPart) or isRooted(heroPart) then
		return 0
	end

	local direction, distance = getPlanarDirection(heroPart.Position, targetPosition)
	if distance <= 0 then
		return 0
	end

	local step = Constants.EnemyHero.MoveSpeed * Constants.EnemyHero.AI.StepTime * getSlowMultiplier(heroPart)
	local moveDistance = math.min(step, distance)
	heroPart.Position += direction * moveDistance
	return distance
end

local function applyRoomAiSeparation(Constants, heroPart)
	if not isRoomAiHeroPart(heroPart) then
		return
	end

	local heroesFolder = heroPart.Parent
	if not heroesFolder then
		return
	end

	local myTeam = heroPart:GetAttribute("TeamSide")
	if myTeam ~= Constants.Teams.Red and myTeam ~= Constants.Teams.Blue then
		return
	end

	local repel = Vector3.zero
	local desiredSpacing = 6
	for _, candidate in heroesFolder:GetChildren() do
		if candidate ~= heroPart
			and candidate:IsA("BasePart")
			and candidate:GetAttribute("IsEnemyHero") == true
			and candidate:GetAttribute("TeamSide") == myTeam
		then
			local offset = heroPart.Position - candidate.Position
			local planarOffset = Vector3.new(offset.X, 0, offset.Z)
			local distance = planarOffset.Magnitude
			if distance > 0 and distance < desiredSpacing then
				repel += planarOffset.Unit * ((desiredSpacing - distance) / desiredSpacing)
			end
		end
	end

	if repel.Magnitude > 0 then
		local separationStep = Constants.EnemyHero.MoveSpeed * Constants.EnemyHero.AI.StepTime * 0.45 * getSlowMultiplier(heroPart)
		heroPart.Position += repel.Unit * separationStep
	end
end

local function getStructureEdgeDistance(heroPart, targetStructure)
	if not heroPart or not targetStructure then
		return math.huge
	end

	local centerDistance = getPlanarDistance(heroPart.Position, targetStructure.Position)
	local structureRadius = math.max(targetStructure.Size.X, targetStructure.Size.Z) * 0.5
	local heroRadius = math.max(heroPart.Size.X, heroPart.Size.Z) * 0.5
	return math.max(centerDistance - structureRadius - heroRadius, 0)
end

local function getStructureSiegePosition(Constants, heroPart, targetStructure, desiredEdgeDistance)
	if not heroPart or not targetStructure then
		return heroPart and heroPart.Position or Vector3.zero
	end

	local heroRadius = math.max(heroPart.Size.X, heroPart.Size.Z) * 0.5
	local structureRadius = math.max(targetStructure.Size.X, targetStructure.Size.Z) * 0.5
	local desiredCenterDistance = structureRadius + heroRadius + math.max(desiredEdgeDistance, 0)
	local outwardDirection, centerDistance = getPlanarDirection(targetStructure.Position, heroPart.Position)

	if centerDistance <= 0 then
		local retreatAnchor = getBlueRetreatAnchor(Constants, heroPart)
		if retreatAnchor then
			outwardDirection = heroPart.Position - retreatAnchor.Position
		else
			outwardDirection = Vector3.zero
		end
		if outwardDirection.Magnitude <= 0 then
			outwardDirection = Vector3.new(1, 0, 0)
		else
			outwardDirection = Vector3.new(outwardDirection.X, 0, outwardDirection.Z).Unit
		end
	end

	return targetStructure.Position + outwardDirection * desiredCenterDistance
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
	local damage = getScaledAbilityDamageForRules(Constants, abilityRules, heroPart)
	local willKill = targetHumanoid.Health <= damage

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		HeroService.ApplyDamage(Constants, targetHumanoid, damage, heroPart)
	elseif abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		HeroService.ApplyDamage(Constants, targetHumanoid, damage, heroPart)
	elseif abilityRules.Type == Constants.AbilityTypes.AoeStun then
		HeroService.ApplyDamage(Constants, targetHumanoid, damage, heroPart)
		local targetPlayer = Players:GetPlayerFromCharacter(targetHumanoid.Parent)
		if targetPlayer then
			HeroService.ApplyStun(Constants, targetPlayer, abilityRules.StunDuration or 1.5)
		end
	else
		HeroService.ApplyDamage(Constants, targetHumanoid, damage, heroPart)
	end

	if willKill then
		awardExperience(Constants, Constants.EnemyHero.HeroKillExperience, heroPart)
		recordRoomAiKill(heroPart)
		Workspace:SetAttribute("AiHeroKills", (Workspace:GetAttribute("AiHeroKills") or 0) + 1)
	end
	syncEnemyHeroMatchStatsToWorkspace(Constants)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	if TowerService then
		TowerService.NotifyEnemyHeroAttackedHero(Constants, heroPart, enemyHeroTeam)
	end
	if BaseService then
		BaseService.NotifyEnemyHeroAttackedHero(Constants, heroPart, enemyHeroTeam)
	end
	local minionService = getMinionService()
	if minionService and minionService.NotifyHeroAggro then
		minionService.NotifyHeroAggro(Constants, targetRootPart, enemyHeroTeam)
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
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
	local attackDamage = getScaledAttackDamage(Constants, heroPart)
	local willKill = targetHumanoid.Health <= attackDamage
	HeroService.ApplyDamage(Constants, targetHumanoid, attackDamage, heroPart)
	if willKill then
		awardExperience(Constants, Constants.EnemyHero.HeroKillExperience, heroPart)
		recordRoomAiKill(heroPart)
		Workspace:SetAttribute("AiHeroKills", (Workspace:GetAttribute("AiHeroKills") or 0) + 1)
	end
	syncEnemyHeroMatchStatsToWorkspace(Constants)
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	if TowerService then
		TowerService.NotifyEnemyHeroAttackedHero(Constants, heroPart, enemyHeroTeam)
	end
	if BaseService then
		BaseService.NotifyEnemyHeroAttackedHero(Constants, heroPart, enemyHeroTeam)
	end
	local minionService = getMinionService()
	if minionService and minionService.NotifyHeroAggro then
		minionService.NotifyHeroAggro(Constants, targetRootPart, enemyHeroTeam)
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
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
		minionService.ApplyDamage(Constants, targetMinion, getScaledAttackDamage(Constants, heroPart), heroPart)
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
		end
	end)
	return true
end

local function tryUseBasicAttackAgainstStructure(Constants, heroPart, targetStructure)
	if not targetStructure or not targetStructure.Parent then
		return false
	end

	local distance = getStructureEdgeDistance(heroPart, targetStructure)
	if distance > getAttackRange(Constants) then
		return false
	end

	heroPart.Color = Constants.EnemyHero.HitColor
	playBasicAttackFx(Constants, heroPart, targetStructure)

	local damage = getScaledAttackDamage(Constants, heroPart)
	local healthBefore = targetStructure:GetAttribute("Health") or 0
	local didDamage = false
	if targetStructure:GetAttribute("IsTower") == true and towerServiceRef then
		didDamage = towerServiceRef.ApplyDamage(Constants, targetStructure, damage, heroPart) == true
	elseif targetStructure:GetAttribute("IsBase") == true and BaseService then
		didDamage = BaseService.ApplyDamage(Constants, targetStructure, damage) == true
	else
		return false
	end
	if didDamage then
		recordRoomAiDestroyDamage(Constants, heroPart, math.max(math.min(damage, healthBefore), 0))
	end

	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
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
	local damage = getScaledAbilityDamageForRules(Constants, abilityRules, heroPart)

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		minionService.ApplyDamage(Constants, targetMinion, damage, heroPart)
	elseif abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
		minionService.ApplyDamage(Constants, targetMinion, damage, heroPart)
	elseif abilityRules.Type == Constants.AbilityTypes.AoeStun then
		if distance <= (abilityRules.Radius or 12) then
			minionService.ApplyDamage(Constants, targetMinion, damage, heroPart)
		end
	else
		minionService.ApplyDamage(Constants, targetMinion, damage, heroPart)
	end
	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
		end
	end)
	return true
end

local function tryUseAbilityAgainstStructure(Constants, heroPart, targetStructure, abilityKey)
	local abilityRules = getEnemyHeroAbilityRulesByKey(Constants, abilityKey)
	if not abilityRules or not targetStructure or not targetStructure.Parent then
		return false
	end

	if abilityRules.Type == Constants.AbilityTypes.Dash then
		return false
	end

	local direction, _ = getPlanarDirection(heroPart.Position, targetStructure.Position)
	local distance = getStructureEdgeDistance(heroPart, targetStructure)
	local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
	if distance > abilityRange then
		return false
	end

	heroPart.Color = Constants.EnemyHero.AbilityFlashColor
	local damage = getScaledAbilityDamageForRules(Constants, abilityRules, heroPart)

	if abilityRules.Type == Constants.AbilityTypes.TargetedSingle
		or abilityRules.Type == Constants.AbilityTypes.ProjectilePierceAoe
	then
		local visual = abilityRules.Visual or Constants.AbilityVisuals[abilityKey]
		local projectileStart = heroPart.Position + direction * ((visual and visual.StartOffset) or 6)
		playAbilityProjectile(Constants, abilityRules, abilityKey, projectileStart, direction)
	elseif abilityRules.Type == Constants.AbilityTypes.AoeStun then
		if distance > (abilityRules.Radius or 12) then
			return false
		end
	end

	local healthBefore = targetStructure:GetAttribute("Health") or 0
	local didDamage = false
	if targetStructure:GetAttribute("IsTower") == true and towerServiceRef then
		didDamage = towerServiceRef.ApplyDamage(Constants, targetStructure, damage, heroPart) == true
	elseif targetStructure:GetAttribute("IsBase") == true and BaseService then
		didDamage = BaseService.ApplyDamage(Constants, targetStructure, damage) == true
	else
		return false
	end
	if didDamage then
		recordRoomAiDestroyDamage(Constants, heroPart, math.max(math.min(damage, healthBefore), 0))
	end

	task.delay(0.15, function()
		if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
			heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
		end
	end)
	return true
end

local function executePushCombatBehavior(Constants, heroPart, targetMinion, lastAttackTime, lastAbilityTimes)
	if not targetMinion or not targetMinion.Parent or (targetMinion:GetAttribute("Health") or 0) <= 0 then
		return lastAttackTime, lastAbilityTimes, false
	end

	local minionUnderEnemyTower, blockingTower = isTargetProtectedByEnemyTower(Constants, heroPart, targetMinion.Position)
	if minionUnderEnemyTower then
		moveToward(
			Constants,
			heroPart,
			getRetreatAnchorAwayFromTower(Constants, heroPart, blockingTower, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes, true
	end

	local laneRisk, enemyTower, retreatPosition = evaluateLaneRisk(Constants, heroPart)
	if laneRisk == "HardRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.HardRetreatDistance or 18)
		)
		return lastAttackTime, lastAbilityTimes, true
	end

	if laneRisk == "SoftRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes, true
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

local function executeSiegeBehavior(Constants, heroPart, objective, lastAttackTime, lastAbilityTimes)
	if not objective or not objective.Parent then
		return lastAttackTime, lastAbilityTimes, false
	end

	local objectiveHealth = objective:GetAttribute("Health")
	if objectiveHealth ~= nil and objectiveHealth <= 0 then
		return lastAttackTime, lastAbilityTimes, false
	end

	local laneRisk, enemyTower, retreatPosition = evaluateLaneRisk(Constants, heroPart)
	if laneRisk == "HardRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.HardRetreatDistance or 18)
		)
		return lastAttackTime, lastAbilityTimes, true
	end

	local hasLiveSupport = hasAlliedMinionNearObjective(Constants, heroPart, objective)
		if hasLiveSupport then
			heroPart:SetAttribute("LastSiegeSupportTime", os.clock())
		end

	debugSiegeLog("siege_state", ("state=Siege objective=%s support=%s recentSupport=%s laneRisk=%s tower=%s")
		:format(
			objective.Name,
			tostring(hasLiveSupport),
				tostring(hasRecentSiegeSupport(Constants, heroPart)),
			tostring(laneRisk),
			tostring(enemyTower and enemyTower.Name or "nil")
		), 0.2)

	if not hasLiveSupport and not hasRecentSiegeSupport(Constants, heroPart) then
		debugSiegeLog("siege_nosupport", ("action=RetreatNoSupport objective=%s"):format(objective.Name), 0.15)
		moveToward(
			Constants,
			heroPart,
			getRetreatAnchorAwayFromTower(Constants, heroPart, objective, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes, true
	end

	if laneRisk == "SoftRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower or objective, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes, true
	end

	local now = os.clock()
	local distance = getStructureEdgeDistance(heroPart, objective)
	local planarTarget = Vector3.new(objective.Position.X, heroPart.Position.Y, objective.Position.Z)
	debugSiegeLog(
		"siege_eval",
		("action=EvaluateAttack objective=%s distance=%.2f attackRange=%.2f attackCd=%.2f")
			:format(objective.Name, distance, getAttackRange(Constants), getAttackCooldown(Constants)),
		0.2
	)
	if (planarTarget - heroPart.Position).Magnitude > 0.05 then
		heroPart.CFrame = CFrame.lookAt(heroPart.Position, planarTarget) * CFrame.Angles(0, 0, math.rad(90))
	end

	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
		local abilityCooldown = getAbilityCooldownForKey(Constants, abilityKey)
		local lastAbilityTime = lastAbilityTimes[abilityKey] or 0
		if distance <= abilityRange and now - lastAbilityTime >= abilityCooldown then
			if tryUseAbilityAgainstStructure(Constants, heroPart, objective, abilityKey) then
				debugSiegeLog("siege_use_ability", ("action=UseAbility objective=%s ability=%s"):format(objective.Name, abilityKey), 0.05)
				lastAbilityTimes[abilityKey] = now
				return lastAttackTime, lastAbilityTimes, true
			end
		end
	end

	if distance <= getAttackRange(Constants) and now - lastAttackTime >= getAttackCooldown(Constants) then
		if tryUseBasicAttackAgainstStructure(Constants, heroPart, objective) then
			debugSiegeLog("siege_basic_attack", ("action=BasicAttack objective=%s"):format(objective.Name), 0.05)
			return now, lastAbilityTimes, true
		end
	end

	local attackRange = getAttackRange(Constants)
	if distance > attackRange then
		local siegePosition = getStructureSiegePosition(Constants, heroPart, objective, attackRange - 0.25)
		debugSiegeLog(
			"siege_move_closer",
			("action=MoveCloser objective=%s distance=%.2f hold=%.2f target=(%.1f,%.1f,%.1f)")
				:format(objective.Name, distance, attackRange, siegePosition.X, siegePosition.Y, siegePosition.Z),
			0.15
		)
		moveToward(Constants, heroPart, siegePosition)
	else
		debugSiegeLog(
			"siege_idle_window",
			("action=IdleInRange objective=%s distance=%.2f attackReady=%s")
				:format(
					objective.Name,
					distance,
					tostring(now - lastAttackTime >= getAttackCooldown(Constants))
				),
			0.15
		)
	end

	return lastAttackTime, lastAbilityTimes, true
end

local function determineState(Constants, heroPart)
	if not heroPart or not heroPart.Parent then
		return "Push", nil, nil
	end

	local maxHealth = heroPart:GetAttribute("MaxHealth") or getScaledMaxHealth(Constants, heroPart)
	local currentHealth = heroPart:GetAttribute("Health") or maxHealth
	local healthRatio = maxHealth > 0 and (currentHealth / maxHealth) or 1
	local currentAiState = heroPart:GetAttribute("AIState") or "Push"

	local _, defendHumanoid, defendRootPart = getClosestThreatNearDefense(Constants, heroPart)
	if healthRatio <= Constants.EnemyHero.AI.RetreatHealthRatio then
		return "Retreat", defendHumanoid, defendRootPart
	end

	if currentAiState == "Retreat" and healthRatio < Constants.EnemyHero.AI.RetreatRecoverHealthRatio then
		return "Retreat", defendHumanoid, defendRootPart
	end

	if defendRootPart then
		return "Defend", defendHumanoid, defendRootPart
	end

	local _, fightHumanoid, fightRootPart = getClosestLivingPlayerWithinRange(
		Constants,
		currentAiState == "Fight" and Constants.EnemyHero.AI.DisengageRange or Constants.EnemyHero.AI.EngageRange,
		heroPart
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

	local laneRisk, enemyTower, retreatPosition = evaluateLaneRisk(Constants, heroPart)
	if laneRisk == "HardRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.HardRetreatDistance or 18)
		)
		return lastAttackTime, lastAbilityTimes
	end

	if enemyTower and getPlanarDistance(targetRootPart.Position, enemyTower.Position) <= Constants.Towers.AttackRange then
		moveToward(
			Constants,
			heroPart,
			getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes
	end

	if laneRisk == "SoftRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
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
	local retreatAnchor = getBlueRetreatAnchor(Constants, heroPart)
	if not retreatAnchor then
		return
	end

	local _, _, retreatTargetRootPart = getClosestLivingPlayer(Constants, heroPart)
	local retreatTargetDistance = math.huge
	if retreatTargetRootPart then
		retreatTargetDistance = getPlanarDistance(heroPart.Position, retreatTargetRootPart.Position)
	end
	local recallSafeDistance = Constants.EnemyHero.AI.RecallSafeDistance or 28
	local recallAnchorDistance = Constants.EnemyHero.AI.RecallAnchorDistance or 12
	local retreatAnchorDistance = getPlanarDistance(heroPart.Position, retreatAnchor.Position)
	local laneRisk = evaluateLaneRisk(Constants, heroPart)
	local enemyTooClose = retreatTargetRootPart and retreatTargetDistance < recallSafeDistance
	local isSafeToRecall = (not enemyTooClose) and laneRisk == "Safe" and retreatAnchorDistance <= recallAnchorDistance

	local activeRecallToken = heroPart:GetAttribute("RecallToken")
	if activeRecallToken then
		if not isSafeToRecall then
			cancelRecall(heroPart)
		else
			return
		end
	end

	if not isSafeToRecall then
		moveToward(Constants, heroPart, retreatAnchor.Position)
		return
	end

	local token = tostring(os.clock())
	heroPart:SetAttribute("RecallToken", token)
	heroPart:SetAttribute("LastStableAIState", "Retreat")
	if heroPart == enemyHero then
		recallToken = token
	end
	heroPart:SetAttribute("AIState", "Recall")

	task.delay(Constants.EnemyHero.AI.RecallDuration, function()
		if not heroPart.Parent then
			return
		end
		if heroPart:GetAttribute("RecallToken") ~= token then
			return
		end

		heroPart:SetAttribute("RecallToken", nil)
		if heroPart == enemyHero then
			recallToken = nil
		end

		local maxHealth = getScaledMaxHealth(Constants, heroPart)
		local maxMana = getScaledMaxMana(Constants, heroPart)
		heroPart:SetAttribute("MaxHealth", maxHealth)
		heroPart:SetAttribute("MaxMana", maxMana)
		heroPart.Position = retreatAnchor.Position + Vector3.new(0, (Constants.EnemyHero.Size.Y * 0.5), 0)
		heroPart:SetAttribute("Health", maxHealth)
		heroPart:SetAttribute("Mana", maxMana)
		heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
		heroPart.Transparency = 0
		updateHealthBar(Constants, heroPart)
		setState(heroPart, "Push")
	end)
end

local function executePushBehavior(Constants, heroPart, lastAttackTime, lastAbilityTimes)
	local now = os.clock()
	local enemyHeroTeam = getEnemyHeroTeam(Constants, heroPart)
	local laneRisk, enemyTower, retreatPosition = evaluateLaneRisk(Constants, heroPart)

	if laneRisk == "HardRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.HardRetreatDistance or 18)
		)
		return lastAttackTime, lastAbilityTimes
	end

	if laneRisk == "SoftRetreat" then
		moveToward(
			Constants,
			heroPart,
			retreatPosition or getRetreatAnchorAwayFromTower(Constants, heroPart, enemyTower, Constants.EnemyHero.AI.SoftRetreatDistance or 10)
		)
		return lastAttackTime, lastAbilityTimes
	end

	for _, abilityKey in getEnemyHeroCombatAbilityKeys(Constants) do
		local abilityCooldown = getAbilityCooldownForKey(Constants, abilityKey)
		local lastAbilityTime = lastAbilityTimes[abilityKey] or 0
		if now - lastAbilityTime >= abilityCooldown then
			local abilityRange = getAbilityCastRangeForKey(Constants, abilityKey)
			local inRangeMinion = nil
			if enemyHeroTeam == Constants.Teams.Red then
				inRangeMinion = getClosestLivingBlueMinion(Constants, heroPart.Position, abilityRange)
			else
				inRangeMinion = getClosestLivingRedMinion(Constants, heroPart.Position, abilityRange)
			end
			if inRangeMinion and tryUseAbilityAgainstMinion(Constants, heroPart, inRangeMinion, abilityKey) then
				lastAbilityTimes[abilityKey] = now
				return lastAttackTime, lastAbilityTimes
			end
		end
	end

	local enemyMinion = nil
	if enemyHeroTeam == Constants.Teams.Red then
		enemyMinion = getClosestLivingBlueMinion(
			Constants,
			heroPart.Position,
			Constants.EnemyHero.AI.FollowWaveRange + getMaxCombatRange(Constants)
		)
	else
		enemyMinion = getClosestLivingRedMinion(
			Constants,
			heroPart.Position,
			Constants.EnemyHero.AI.FollowWaveRange + getMaxCombatRange(Constants)
		)
	end
	debugTeamLog(("PushBehavior team=%s enemyMinion=%s"):format(
		tostring(enemyHeroTeam),
		enemyMinion and enemyMinion.Name or "nil"
	))
	if enemyMinion then
		return executePushCombatBehavior(Constants, heroPart, enemyMinion, lastAttackTime, lastAbilityTimes)
	end

	local objective = getPushObjective(Constants, heroPart)
	if objective and (hasAlliedMinionNearObjective(Constants, heroPart, objective) or hasRecentSiegeSupport(Constants, heroPart)) then
		debugSiegeLog(
			"push_enter_siege",
			("push=EnterSiege objective=%s recentSupport=%s")
				:format(objective.Name, tostring(hasRecentSiegeSupport(Constants, heroPart))),
			0.15
		)
		return executeSiegeBehavior(Constants, heroPart, objective, lastAttackTime, lastAbilityTimes)
	end

	local followMinion = nil
	followMinion = getClosestAlliedMinion(Constants, heroPart, Constants.EnemyHero.AI.FollowWaveRange)
	debugTeamLog(("PushBehavior team=%s followMinion=%s"):format(
		tostring(enemyHeroTeam),
		followMinion and followMinion.Name or "nil"
	))
	if followMinion then
		moveToward(Constants, heroPart, followMinion.Position)
		return lastAttackTime, lastAbilityTimes
	end

	local rallyMinion = getClosestAlliedMinion(Constants, heroPart, math.huge)
	if rallyMinion then
		moveToward(Constants, heroPart, rallyMinion.Position)
		return lastAttackTime, lastAbilityTimes
	end

	if objective then
		if not hasAlliedMinionNearObjective(Constants, heroPart, objective) then
			debugSiegeLog("push_hold_no_support", ("push=HoldNoSupport objective=%s"):format(objective.Name), 0.15)
			return lastAttackTime, lastAbilityTimes
		end

		local _, distance = getPlanarDirection(heroPart.Position, objective.Position)
		if distance > Constants.EnemyHero.AI.ObjectiveArriveRange then
			debugSiegeLog(
				"push_move_objective",
				("push=MoveObjective objective=%s distance=%.2f arrive=%.2f")
					:format(objective.Name, distance, Constants.EnemyHero.AI.ObjectiveArriveRange),
				0.15
			)
			moveToward(Constants, heroPart, objective.Position)
		end
	end

	return lastAttackTime, lastAbilityTimes
end

local function tryHealAtHomeSpawn(Constants, heroPart)
	local spawnPart = getSpawnPart(Constants, heroPart)
	if not spawnPart or not heroPart or not heroPart.Parent then
		return
	end

	local distanceToSpawn = getPlanarDistance(heroPart.Position, spawnPart.Position)
	if not isWithinSpawnHealZone(heroPart.Position, spawnPart) then
		return
	end

	local maxHealth = getScaledMaxHealth(Constants, heroPart)
	local maxMana = getScaledMaxMana(Constants, heroPart)
	heroPart:SetAttribute("MaxHealth", maxHealth)
	heroPart:SetAttribute("Health", maxHealth)
	heroPart:SetAttribute("MaxMana", maxMana)
	heroPart:SetAttribute("Mana", maxMana)
	heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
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

runBehaviorLoop = function(Constants, HeroService, TowerService, heroPart)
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

			tryHealAtHomeSpawn(Constants, heroPart)

			if isStunned(heroPart) then
				cancelRecall(heroPart)
				heroPart.Color = Constants.EnemyHero.HitColor
				heroPart:SetAttribute("AIState", "Stunned")
				task.wait(Constants.EnemyHero.AI.StepTime)
				continue
			elseif heroPart:GetAttribute("AIState") == "Stunned" then
				heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
			end

				local nextState, targetHumanoid, targetRootPart = determineState(Constants, heroPart)
				setState(heroPart, nextState)
				if nextState ~= "Retreat" then
					heroPart:SetAttribute("LastStableAIState", nextState)
				end

			if nextState == "Fight" or nextState == "Defend" then
					cancelRecall(heroPart)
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
					cancelRecall(heroPart)
					lastAttackTime, lastAbilityTimes = executePushBehavior(Constants, heroPart, lastAttackTime, lastAbilityTimes)
				end

				applyRoomAiSeparation(Constants, heroPart)
				task.wait(Constants.EnemyHero.AI.StepTime)
			end
		end)
	end

function EnemyHeroService.Start(Constants, HeroService, TowerService)
	local roomModeEnabled = Constants.Rooms and Constants.Rooms.Enabled == true
	if roomModeEnabled then
		if enemyHero and enemyHero.Parent then
			enemyHero:Destroy()
		end
		enemyHero = nil
		activeEnemyHeroTeam = nil
		removeHealthBar()
		if not roomAiSyncLoopRunning then
			roomAiSyncLoopRunning = true
			task.spawn(function()
				while roomAiSyncLoopRunning do
					syncRoomAiHeroes(Constants)
					task.wait(0.5)
				end
			end)
		end
		syncRoomAiCombatStatsToWorkspace()
		started = true
		return
	end

	if (not roomModeEnabled) and matchServiceRef and matchServiceRef.IsAiEnabled and not matchServiceRef.IsAiEnabled(Constants) then
		if enemyHero and enemyHero.Parent then
			enemyHero:Destroy()
		end
		enemyHero = nil
		activeEnemyHeroTeam = nil
		removeHealthBar()
		Workspace:SetAttribute("RoomAiCombatStatsJson", "[]")
		return
	end

	if enemyHero and enemyHero.Parent and (enemyHero:GetAttribute("Health") or 0) > 0 then
		return
	end

	initializeProgression(Constants)
	currentState = "Push"
	recallToken = nil
	table.clear(recentPlayerContributors)
	recentMinionDamage = 0
	recentMinionDamageTime = 0
	recentTowerDamageTime = 0
	lastSiegeSupportTime = 0

	local spawnPart = getSpawnPart(Constants)
	if not spawnPart then
		error("Missing team spawn for enemy hero.")
	end

	local heroesFolder = getHeroesFolder(Constants)
	local enemyHeroTeam = getEnemyHeroTeam(Constants)
	debugTeamLog(("Start enemy hero with team=%s activeTeam=%s aiRoster=%s"):format(
		tostring(enemyHeroTeam),
		tostring(activeEnemyHeroTeam),
		tostring(matchServiceRef and matchServiceRef.GetAiTeam and matchServiceRef.GetAiTeam(Constants) or nil)
	))
	activeEnemyHeroTeam = enemyHeroTeam
	Workspace:SetAttribute("AiHeroTeamSide", enemyHeroTeam)
	Workspace:SetAttribute("AiHeroArchetype", getEnemyHeroArchetypeName(Constants))
	Workspace:SetAttribute("AiHeroLevel", enemyHeroLevel or Constants.EnemyHero.StartingLevel)
	Workspace:SetAttribute("AiHeroExperience", enemyHeroExperience or Constants.EnemyHero.StartingExperience)
	Workspace:SetAttribute("AiHeroKills", Workspace:GetAttribute("AiHeroKills") or 0)
	Workspace:SetAttribute("AiHeroDeaths", Workspace:GetAttribute("AiHeroDeaths") or 0)
	Workspace:SetAttribute("AiHeroAssists", Workspace:GetAttribute("AiHeroAssists") or 0)
	Workspace:SetAttribute("AiHeroDestroy", Workspace:GetAttribute("AiHeroDestroy") or 0)

	enemyHero = Instance.new("Part")
	enemyHero.Name = Constants.EnemyHero.Name
	enemyHero.Shape = Enum.PartType.Cylinder
	enemyHero.Size = Constants.EnemyHero.Size
	enemyHero.Color = getEnemyHeroAliveColor(Constants, enemyHeroTeam)
	enemyHero.Material = Enum.Material.SmoothPlastic
	enemyHero.Anchored = true
	enemyHero.CanCollide = true
	enemyHero.Orientation = Vector3.new(0, 0, 90)
	enemyHero.Position = spawnPart.Position + Vector3.new(0, (Constants.EnemyHero.Size.Y * 0.5), 0)
	enemyHero.Parent = heroesFolder

	enemyHero:SetAttribute("MaxHealth", getScaledMaxHealth(Constants))
	enemyHero:SetAttribute("Health", getScaledMaxHealth(Constants))
	enemyHero:SetAttribute("MaxMana", getScaledMaxMana(Constants))
	enemyHero:SetAttribute("Mana", getScaledMaxMana(Constants))
	enemyHero:SetAttribute("IsEnemyHero", true)
	enemyHero:SetAttribute("UnitId", matchServiceRef and matchServiceRef.GetAiEntry and matchServiceRef.GetAiEntry(Constants).UnitId or "AI_1")
	enemyHero:SetAttribute("ControllerType", "AI")
	enemyHero:SetAttribute("UnitHeroArchetype", getEnemyHeroArchetypeName(Constants))
		enemyHero:SetAttribute("TeamSide", enemyHeroTeam)
		debugTeamLog(("Spawned enemy hero at %s with TeamSide=%s"):format(spawnPart.Name, tostring(enemyHeroTeam)))
		enemyHero:SetAttribute("AIState", currentState)
		enemyHero:SetAttribute("LastStableAIState", currentState)
		enemyHero:SetAttribute("RecallToken", nil)
		enemyHero:SetAttribute("StunnedUntil", 0)
		enemyHero:SetAttribute("RootedUntil", 0)
		enemyHero:SetAttribute("DotUntil", 0)
		enemyHero:SetAttribute("SlowUntil", 0)
		enemyHero:SetAttribute("SlowFactor", 0)
		enemyHero:SetAttribute("RecentMinionDamage", 0)
		enemyHero:SetAttribute("RecentMinionDamageTime", 0)
		enemyHero:SetAttribute("RecentTowerDamageTime", 0)
		enemyHero:SetAttribute("LastSiegeSupportTime", 0)

	updateHealthBar(Constants, enemyHero)
	runBehaviorLoop(Constants, HeroService, TowerService, enemyHero)
	started = true
end

function EnemyHeroService.ApplyDamage(Constants, heroPart, damage, sourceActor)
	local targetHeroPart = heroPart
	local now = os.clock()
	if targetHeroPart and targetHeroPart.Parent then
		targetHeroPart:SetAttribute("RecentMinionDamage", (targetHeroPart:GetAttribute("RecentMinionDamage") or 0) + (damage or 0))
		targetHeroPart:SetAttribute("RecentMinionDamageTime", now)
	end
	recentMinionDamage += damage
	recentMinionDamageTime = now
	return EnemyHeroService.ApplyDamageFromPlayer(Constants, heroPart, damage, sourceActor)
end

function EnemyHeroService.NotifyDamagedByTower(heroPart)
	local targetHeroPart = heroPart or enemyHero
	local now = os.clock()
	if targetHeroPart and targetHeroPart.Parent then
		targetHeroPart:SetAttribute("RecentTowerDamageTime", now)
	end
	recentTowerDamageTime = now
end

function EnemyHeroService.NotifyDamagedByMinion(damage, heroPart)
	local now = os.clock()
	local targetHeroPart = heroPart or enemyHero
	if targetHeroPart and targetHeroPart.Parent then
		targetHeroPart:SetAttribute("RecentMinionDamage", (targetHeroPart:GetAttribute("RecentMinionDamage") or 0) + (damage or 0))
		targetHeroPart:SetAttribute("RecentMinionDamageTime", now)
	end
	recentMinionDamage += damage or 0
	recentMinionDamageTime = now
end

function EnemyHeroService.ApplyDamageFromPlayer(Constants, heroPart, damage, sourceActor)
	if not heroPart or not heroPart.Parent then
		return false
	end

	local currentHealth = heroPart:GetAttribute("Health") or Constants.EnemyHero.MaxHealth
	if currentHealth <= 0 then
		return false
	end

	local sourcePlayer = getPlayerFromActor(sourceActor)
	lastDamageSourceByHeroPart[heroPart] = sourceActor
	local newHealth = math.max(currentHealth - damage, 0)
	heroPart:SetAttribute("Health", newHealth)
	updateHealthBar(Constants, heroPart)
	cancelRecall(heroPart)
	recordPlayerContribution(sourcePlayer)

	if newHealth > 0 then
		heroPart.Color = Constants.EnemyHero.HitColor
		task.delay(0.2, function()
			if heroPart.Parent and (heroPart:GetAttribute("Health") or 0) > 0 then
				heroPart.Color = getEnemyHeroAliveColor(Constants, getEnemyHeroTeam(Constants, heroPart))
			end
		end)
		return true
	end

	heroPart.Color = Constants.EnemyHero.DeadColor
	heroPart.Transparency = 0.3
	setState(heroPart, "Dead")
	local killerActor = lastDamageSourceByHeroPart[heroPart]
	lastDamageSourceByHeroPart[heroPart] = nil
	recordRoomAiDeath(heroPart)
	awardPlayerCombatStatsOnDeath(Constants, sourcePlayer)
	if killerActor and MatchAnnouncementService then
		MatchAnnouncementService.AnnounceHeroKill(Constants, killerActor, heroPart)
	end
	Workspace:SetAttribute("AiHeroDeaths", (Workspace:GetAttribute("AiHeroDeaths") or 0) + 1)
	syncEnemyHeroMatchStatsToWorkspace(Constants)
	if heroServiceRef then
		heroServiceRef.AwardExperienceToNearbyHeroes(Constants, heroPart.Position, Constants.Heroes.EnemyHeroKillExperience)
	end
	removeHealthBar(heroPart)
	task.delay(0.1, function()
		if heroPart.Parent then
			heroPart:Destroy()
		end
	end)
	activeEnemyHeroTeam = heroPart:GetAttribute("TeamSide") or activeEnemyHeroTeam

	if isRoomAiHeroPart(heroPart) then
		local unitId = heroPart:GetAttribute("UnitId")
		local teamName = heroPart:GetAttribute("TeamSide")
		saveRoomAiProgress(unitId, heroPart)
		if type(unitId) == "string" and (teamName == Constants.Teams.Red or teamName == Constants.Teams.Blue) then
			task.delay(Constants.EnemyHero.RespawnDelay or 5, function()
				if Workspace:GetAttribute("RoomMatchActive") ~= true then
					return
				end
				local existing = roomAiHeroesByUnitId[unitId]
				if existing and existing.Part and existing.Part.Parent then
					return
				end
				spawnRoomAiHero(Constants, unitId, teamName)
			end)
		end
		return true
	end

	scheduleRespawn(Constants, heroServiceRef, towerServiceRef)
	return true
end

function EnemyHeroService.GetClosestEnemyHero(Constants, position, range, requestingTeamName)
	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if not heroesFolder then
		return nil
	end

	local bestTarget = nil
	local bestDistance = math.huge
	for _, candidate in heroesFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate:GetAttribute("IsEnemyHero") == true then
			local teamName = candidate:GetAttribute("TeamSide")
			local health = candidate:GetAttribute("Health") or 0
			if health > 0 and (not requestingTeamName or teamName ~= requestingTeamName) then
				local distance = getPlanarDistance(candidate.Position, position)
				if distance <= range and distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
	end

	return bestTarget
end

function EnemyHeroService.ApplyStun(_Constants, heroPart, duration)
	if not heroPart or not heroPart.Parent or duration <= 0 then
		return false
	end

	local health = heroPart:GetAttribute("Health") or 0
	if health <= 0 then
		return false
	end

	cancelRecall(heroPart)
	heroPart:SetAttribute("StunnedUntil", Workspace:GetServerTimeNow() + duration)
	heroPart:SetAttribute("AIState", "Stunned")
	updateEnemyHeroStunLabel(heroPart)

	task.spawn(function()
		while heroPart.Parent and (heroPart:GetAttribute("StunnedUntil") or 0) > Workspace:GetServerTimeNow() do
			updateEnemyHeroStunLabel(heroPart)
			task.wait(0.1)
		end
		if heroPart.Parent then
			updateEnemyHeroStunLabel(heroPart)
		end
	end)
	return true
end

function EnemyHeroService.ApplyRoot(_Constants, heroPart, duration)
	if not heroPart or not heroPart.Parent or duration <= 0 then
		return false
	end

	local health = heroPart:GetAttribute("Health") or 0
	if health <= 0 then
		return false
	end

	cancelRecall(heroPart)
	local rootEndTime = Workspace:GetServerTimeNow() + duration
	heroPart:SetAttribute("RootedUntil", rootEndTime)
	updateEnemyHeroStunLabel(heroPart)
	task.spawn(function()
		while heroPart.Parent and (heroPart:GetAttribute("RootedUntil") or 0) > Workspace:GetServerTimeNow() do
			updateEnemyHeroStunLabel(heroPart)
			task.wait(0.1)
		end
		if heroPart.Parent then
			heroPart:SetAttribute("RootedUntil", 0)
			updateEnemyHeroStunLabel(heroPart)
		end
	end)
	return true
end

function EnemyHeroService.ApplySlow(_Constants, heroPart, duration, slowFactor)
	if not heroPart or not heroPart.Parent or duration <= 0 then
		return false
	end

	if (heroPart:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local appliedSlowFactor = math.clamp(tonumber(slowFactor) or 0, 0, 0.95)
	if appliedSlowFactor <= 0 then
		return false
	end

	local nowTime = Workspace:GetServerTimeNow()
	local slowEndTime = nowTime + duration
	local currentSlowUntil = heroPart:GetAttribute("SlowUntil") or 0
	local currentSlowFactor = tonumber(heroPart:GetAttribute("SlowFactor")) or 0
	heroPart:SetAttribute("SlowUntil", math.max(currentSlowUntil, slowEndTime))
	heroPart:SetAttribute("SlowFactor", math.max(currentSlowFactor, appliedSlowFactor))
	updateEnemyHeroStunLabel(heroPart)

	task.spawn(function()
		while heroPart.Parent and (heroPart:GetAttribute("SlowUntil") or 0) > Workspace:GetServerTimeNow() do
			updateEnemyHeroStunLabel(heroPart)
			task.wait(0.1)
		end

		if heroPart.Parent then
			heroPart:SetAttribute("SlowUntil", 0)
			heroPart:SetAttribute("SlowFactor", 0)
			updateEnemyHeroStunLabel(heroPart)
		end
	end)

	return true
end

function EnemyHeroService.ApplyHeal(Constants, heroPart, amount)
	if not heroPart or not heroPart.Parent then
		return 0
	end

	local healAmount = math.max(tonumber(amount) or 0, 0)
	if healAmount <= 0 then
		return 0
	end

	local maxHealth = math.max(tonumber(heroPart:GetAttribute("MaxHealth")) or 0, 0)
	local currentHealth = math.max(tonumber(heroPart:GetAttribute("Health")) or 0, 0)
	if maxHealth <= 0 or currentHealth <= 0 then
		return 0
	end

	local healed = math.min(healAmount, maxHealth - currentHealth)
	if healed <= 0 then
		return 0
	end

	heroPart:SetAttribute("Health", currentHealth + healed)
	updateHealthBar(Constants, heroPart)
	return healed
end

function EnemyHeroService.ApplyAttackBuff(_Constants, heroPart, duration, amount)
	if not heroPart or not heroPart.Parent or duration <= 0 then
		return false
	end

	local buffValue = math.max(tonumber(amount) or 0, 0)
	if buffValue <= 0 or (heroPart:GetAttribute("Health") or 0) <= 0 then
		return false
	end

	local buffEndTime = Workspace:GetServerTimeNow() + duration
	heroPart:SetAttribute("AttackBuffUntil", buffEndTime)
	heroPart:SetAttribute("AttackBuffValue", buffValue)
	updateEnemyHeroStunLabel(heroPart)

	task.spawn(function()
		while heroPart.Parent and (heroPart:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() do
			updateEnemyHeroStunLabel(heroPart)
			task.wait(0.1)
		end

		if heroPart.Parent then
			heroPart:SetAttribute("AttackBuffUntil", 0)
			heroPart:SetAttribute("AttackBuffValue", 0)
			updateEnemyHeroStunLabel(heroPart)
		end
	end)

	return true
end

function EnemyHeroService.GetAttackDamage(Constants, heroPart)
	if not heroPart or not heroPart.Parent then
		return 0
	end

	local damage = getScaledAttackDamage(Constants, heroPart)
	if (heroPart:GetAttribute("AttackBuffUntil") or 0) > Workspace:GetServerTimeNow() then
		damage -= math.max(tonumber(heroPart:GetAttribute("AttackBuffValue")) or 0, 0)
	end

	return math.max(damage, 0)
end

function EnemyHeroService.RefreshStatusLabel(heroPart)
	if heroPart and heroPart.Parent then
		updateEnemyHeroStunLabel(heroPart)
	end
end

function EnemyHeroService.BindDependencies(HeroService, TowerService, MinionService, MatchService)
	heroServiceRef = HeroService
	towerServiceRef = TowerService
	minionServiceRef = MinionService
	matchServiceRef = MatchService
end

function EnemyHeroService.AwardExperienceNearPosition(Constants, position, amount)
	if not position then
		return
	end
	local heroesFolder = Workspace:FindFirstChild(Constants.EnemyHero.FolderName)
	if not heroesFolder then
		return
	end

	for _, candidate in heroesFolder:GetChildren() do
		if candidate:IsA("BasePart") and candidate:GetAttribute("IsEnemyHero") == true then
			local health = candidate:GetAttribute("Health") or 0
			if health > 0 and getPlanarDistance(candidate.Position, position) <= Constants.EnemyHero.ExperienceShareRange then
				awardExperience(Constants, amount, candidate)
			end
		end
	end
end

return EnemyHeroService
