local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local CombatService = {}

local started = false
local playerAbilityCooldowns = {}
local respawningTargets = {}
local gameFolder = ServerScriptService:FindFirstChild("Game")
	or ServerScriptService:FindFirstChild("game")
local minionServiceModule = gameFolder and (
	gameFolder:FindFirstChild("MinionService")
	or gameFolder:FindFirstChild("MinionService.legacy")
)
local MinionService = minionServiceModule and require(minionServiceModule) or nil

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
	local abilityRules = Constants.AbilityRules[abilityKey]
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

local function startCooldown(player, abilityKey)
	local playerCooldowns = playerAbilityCooldowns[player.UserId]
	if not playerCooldowns then
		playerCooldowns = {}
		playerAbilityCooldowns[player.UserId] = playerCooldowns
	end

	playerCooldowns[abilityKey] = os.clock()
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

local function findHitTarget(Constants, minionFolder, skillPosition)
	local bestTarget = nil
	local bestDistance = math.huge

	for _, candidate in minionFolder:GetChildren() do
		if candidate:IsA("BasePart") then
			local candidateHealth = candidate:GetAttribute("Health") or 0
			local isDummyTarget = candidate.Name == "DummyTarget"
			local isMinionTarget = candidate.Name == Constants.Minions.Name

			if candidateHealth > 0 and (isDummyTarget or isMinionTarget) then
				local distance = (skillPosition - candidate.Position).Magnitude
				if distance <= 5 and distance < bestDistance then
					bestDistance = distance
					bestTarget = candidate
				end
			end
		end
	end

	return bestTarget
end

local function handleQAbility(Constants, playAbilityFx, player, rootPart)
	local minionsFolder = Workspace:WaitForChild("Minions")

	local visualConfig = Constants.AbilityVisuals[Constants.AbilityKeys.Q]
	local abilityRules = Constants.AbilityRules[Constants.AbilityKeys.Q]
	local direction = rootPart.CFrame.LookVector
	local startPosition = (rootPart.CFrame * CFrame.new(0, 0, -visualConfig.StartOffset)).Position
	local skillPosition = startPosition
	local hasHit = false

	startCooldown(player, Constants.AbilityKeys.Q)
	playAbilityFx:FireAllClients(Constants.AbilityKeys.Q, startPosition, direction)

	for _ = 1, visualConfig.StepCount do
		if hasHit then
			break
		end

		skillPosition = skillPosition + direction * visualConfig.StepDistance
		local target = findHitTarget(Constants, minionsFolder, skillPosition)

		if not target then
			task.wait(visualConfig.StepTime)
			continue
		end

		hasHit = true

		if target.Name == Constants.Minions.Name and MinionService then
			print("Q skill hit: BlueMinion")
			MinionService.ApplyDamage(Constants, target, abilityRules.Damage)
		else
			print("Q skill hit: DummyTarget")
			applyDamageToDummyTarget(Constants, target, abilityRules.Damage)
		end

		break
	end
end

function CombatService.Start(Constants)
	if started then
		return
	end

	started = true

	local remotes = getOrCreateRemotesFolder(Constants.Remotes.FolderName)
	local requestCastAbility = getOrCreateRemoteEvent(remotes, Constants.Remotes.RequestCastAbility)
	local playAbilityFx = getOrCreateRemoteEvent(remotes, Constants.Remotes.PlayAbilityFx)

	Players.PlayerRemoving:Connect(function(player)
		playerAbilityCooldowns[player.UserId] = nil
	end)

	requestCastAbility.OnServerEvent:Connect(function(player, abilityKey)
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

		local remainingCooldown = getRemainingCooldown(Constants, player, abilityKey)
		if remainingCooldown > 0 then
			warn(
				("Ability request rejected: cooldown active for %s on %s (%.2fs remaining)")
					:format(player.Name, abilityKey, remainingCooldown)
			)
			return
		end

		if abilityKey == Constants.AbilityKeys.Q then
			handleQAbility(Constants, playAbilityFx, player, rootPart)
		end
	end)
end

return CombatService
