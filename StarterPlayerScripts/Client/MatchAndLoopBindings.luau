local TweenService = game:GetService("TweenService")

local MatchAndLoopBindings = {}

function MatchAndLoopBindings.CreateVisionHelpers(config)
	local constants = config.constants
	local playersService = config.playersService
	local workspaceService = config.workspaceService
	local localPlayer = config.localPlayer
	local getCurrentHeroConfig = config.getCurrentHeroConfig
	local getLocalTeamName = config.getLocalTeamName
	local getEnemyMinionName = config.getEnemyMinionName
	local getEnemyTowerNames = config.getEnemyTowerNames
	local getEnemyBaseName = config.getEnemyBaseName
	local isEnemyVisionHero = config.isEnemyVisionHero
	local isEnemyPlayerHeroRootPart = config.isEnemyPlayerHeroRootPart
	local isLockableTarget = config.isLockableTarget
	local setTargetAndSync = config.setTargetAndSync
	local clearTargetAndSync = config.clearTargetAndSync
	local getCurrentTargetInstance = config.getCurrentTargetInstance
	local getMatchEnded = config.getMatchEnded
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local requestBasicAttack = config.requestBasicAttack
	local playBasicAttackAnimation = config.playBasicAttackAnimation
	local preserveMovementIfRecent = config.preserveMovementIfRecent
	local hiddenVisionTargets = config.hiddenVisionTargets
	local getVisionEnabled = config.getVisionEnabled

	local helpers = {}

	local function getPlanarDistance(a, b)
		local a2 = Vector2.new(a.X, a.Z)
		local b2 = Vector2.new(b.X, b.Z)
		return (a2 - b2).Magnitude
	end

	local function isPositionInsidePart(part, position)
		if not part or not part:IsA("BasePart") then
			return false
		end
		local localPosition = part.CFrame:PointToObjectSpace(position)
		local halfSize = part.Size * 0.5
		return math.abs(localPosition.X) <= halfSize.X
			and math.abs(localPosition.Z) <= halfSize.Z
	end

	local function getContainingBrush(position)
		local brushFolder = workspaceService:FindFirstChild(constants.Vision.BrushFolderName)
		if not brushFolder then
			return nil
		end
		for _, candidate in brushFolder:GetChildren() do
			if candidate:IsA("BasePart") and isPositionInsidePart(candidate, position) then
				return candidate
			end
		end
		return nil
	end

	local function getAlliedMinionName()
		return getLocalTeamName() == constants.Teams.Red and constants.Minions.RedName or constants.Minions.Name
	end

	local function getAlliedTowerNames()
		return getLocalTeamName() == constants.Teams.Red
			and (constants.Towers.RedTowerNames or {})
			or (constants.Towers.BlueTowerNames or {})
	end

	local function getAlliedBaseName()
		return getLocalTeamName() == constants.Teams.Red and constants.Bases.RedBaseName or constants.Bases.BlueBaseName
	end

	local function getAllEnemyVisionHeroes()
		local targets = {}
		local heroesFolder = workspaceService:FindFirstChild(constants.EnemyHero.FolderName)
		if not heroesFolder then
			return targets
		end

		for _, candidate in heroesFolder:GetChildren() do
			if candidate:IsA("BasePart")
				and candidate:GetAttribute("IsEnemyHero") == true
				and (candidate:GetAttribute("Health") or 0) > 0
				and isEnemyVisionHero(candidate)
			then
				table.insert(targets, candidate)
			end
		end

		return targets
	end

	local function getAlliedVisionSources()
		local sources = {}
		local character = localPlayer.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if rootPart and humanoid and humanoid.Health > 0 then
			table.insert(sources, { position = rootPart.Position, brush = getContainingBrush(rootPart.Position) })
		end

		local minionFolder = workspaceService:FindFirstChild(constants.Minions.MinionFolderName)
		if minionFolder then
			for _, minion in minionFolder:GetChildren() do
				if minion:IsA("BasePart") and minion.Name == getAlliedMinionName() then
					local health = minion:GetAttribute("Health") or 0
					if health > 0 then
						table.insert(sources, { position = minion.Position, brush = getContainingBrush(minion.Position) })
					end
				end
			end
		end

		local towersFolder = workspaceService:FindFirstChild(constants.Towers.TowerFolderName)
		if towersFolder then
			for _, towerName in getAlliedTowerNames() do
				local tower = towersFolder:FindFirstChild(towerName)
				if tower and tower:IsA("BasePart") then
					local health = tower:GetAttribute("Health") or 0
					if health > 0 then
						table.insert(sources, { position = tower.Position, brush = getContainingBrush(tower.Position) })
					end
				end
			end
			local alliedBase = towersFolder:FindFirstChild(getAlliedBaseName())
			if alliedBase and alliedBase:IsA("BasePart") then
				local health = alliedBase:GetAttribute("Health") or 0
				if health > 0 then
					table.insert(sources, { position = alliedBase.Position, brush = getContainingBrush(alliedBase.Position) })
				end
			end
		end

		return sources
	end

	local function getEnemyVisionTargets()
		local targets = {}

		local minionFolder = workspaceService:FindFirstChild(constants.Minions.MinionFolderName)
		if minionFolder then
			for _, minion in minionFolder:GetChildren() do
				if minion:IsA("BasePart") and minion.Name == getEnemyMinionName() then
					local health = minion:GetAttribute("Health") or 0
					if health > 0 then
						table.insert(targets, minion)
					end
				end
			end
		end

		for _, enemyHero in getAllEnemyVisionHeroes() do
			table.insert(targets, enemyHero)
		end

		for _, player in playersService:GetPlayers() do
			if player ~= localPlayer then
				local teamName = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
				if (teamName == constants.Teams.Red or teamName == constants.Teams.Blue) and teamName ~= getLocalTeamName() then
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					local rootPart = character and character:FindFirstChild("HumanoidRootPart")
					if rootPart and humanoid and humanoid.Health > 0 then
						table.insert(targets, rootPart)
					end
				end
			end
		end

		local towersFolder = workspaceService:FindFirstChild(constants.Towers.TowerFolderName)
		if towersFolder then
			for _, towerName in getEnemyTowerNames() do
				local tower = towersFolder:FindFirstChild(towerName)
				if tower and tower:IsA("BasePart") and (tower:GetAttribute("Health") or 0) > 0 then
					table.insert(targets, tower)
				end
			end
			local enemyBase = towersFolder:FindFirstChild(getEnemyBaseName())
			if enemyBase and enemyBase:IsA("BasePart") and (enemyBase:GetAttribute("Health") or 0) > 0 then
				table.insert(targets, enemyBase)
			end
		end

		return targets
	end

	local function isTargetCurrentlyVisible(target)
		return target and target.Parent and not hiddenVisionTargets[target] and target.LocalTransparencyModifier < 1
	end

	local function isTargetVisibleToLocalHero(target)
		if not target or not target.Parent or not target:IsA("BasePart") then
			return false
		end
		local character = localPlayer.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not rootPart or not humanoid or humanoid.Health <= 0 then
			return false
		end
		local sourceBrush = getContainingBrush(rootPart.Position)
		local targetBrush = getContainingBrush(target.Position)
		if sourceBrush and targetBrush and sourceBrush == targetBrush then
			return true
		end
		return getPlanarDistance(rootPart.Position, target.Position) <= constants.Vision.Radius
	end

	local function isTargetAliveForSelection(target)
		if not target or not target.Parent or not target:IsA("BasePart") then
			return false
		end
		if target.Name == "HumanoidRootPart" and isEnemyPlayerHeroRootPart(target) then
			local humanoid = target.Parent and target.Parent:FindFirstChildOfClass("Humanoid")
			return humanoid and humanoid.Health > 0
		end
		if target.Name == constants.EnemyHero.Name and isEnemyVisionHero(target) then
			return (target:GetAttribute("Health") or 0) > 0
		end
		if target.Name == getEnemyMinionName() then
			return (target:GetAttribute("Health") or 0) > 0
		end
		if target:GetAttribute("IsTower") == true or target:GetAttribute("IsBase") == true then
			return (target:GetAttribute("Health") or 0) > 0
		end
		return false
	end

	local function getClientTargetInteractionRadius(target)
		if not target or not target:IsA("BasePart") then
			return 0
		end
		if target:GetAttribute("IsTower") == true then
			return math.max(6, math.max(target.Size.X, target.Size.Z) * 0.75)
		end
		if target:GetAttribute("IsBase") == true then
			return math.max(7, math.max(target.Size.X, target.Size.Z) * 0.75)
		end
		return math.max(3, math.max(target.Size.X, target.Size.Z) * 0.5)
	end

	local function getClientEdgeAwareDistance(rootPart, target)
		if not rootPart or not target or not rootPart:IsA("BasePart") or not target:IsA("BasePart") then
			return math.huge
		end
		local centerDistance = getPlanarDistance(rootPart.Position, target.Position)
		local sourceRadius = math.max(2, math.max(rootPart.Size.X, rootPart.Size.Z) * 0.5)
		local targetRadius = getClientTargetInteractionRadius(target)
		return math.max(centerDistance - sourceRadius - targetRadius, 0)
	end

	local function getTargetCycleRange()
		local heroConfig = getCurrentHeroConfig()
		if heroConfig and heroConfig.VisionRadius then
			return heroConfig.VisionRadius
		end
		return constants.Vision.Radius
	end

	local function getEnemyHeroTargetsForSelection()
		local targets = {}
		for _, player in playersService:GetPlayers() do
			if player ~= localPlayer then
				local teamName = player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
				if (teamName == constants.Teams.Red or teamName == constants.Teams.Blue) and teamName ~= getLocalTeamName() then
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					local rootPart = character and character:FindFirstChild("HumanoidRootPart")
					if rootPart and humanoid and humanoid.Health > 0 then
						table.insert(targets, rootPart)
					end
				end
			end
		end

		for _, enemyHero in getAllEnemyVisionHeroes() do
			table.insert(targets, enemyHero)
		end
		return targets
	end

	local function getPrioritizedVisibleTargets(includeMinions, useLocalHeroVisionOnly, maxInteractionRange)
		local character = localPlayer.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if not rootPart then
			return {}
		end

		local heroTargets, towerTargets, minionTargets = {}, {}, {}
		local seenTargets = {}

		for _, target in getEnemyHeroTargetsForSelection() do
			if not seenTargets[target]
				and isLockableTarget(target)
				and isTargetAliveForSelection(target)
				and (not maxInteractionRange or getClientEdgeAwareDistance(rootPart, target) <= maxInteractionRange)
				and (
					(useLocalHeroVisionOnly and isTargetVisibleToLocalHero(target))
					or (not useLocalHeroVisionOnly and (target.Name == "HumanoidRootPart" or isTargetCurrentlyVisible(target)))
				)
			then
				seenTargets[target] = true
				table.insert(heroTargets, { target = target, distance = getPlanarDistance(rootPart.Position, target.Position) })
			end
		end

		for _, target in getEnemyVisionTargets() do
			if not seenTargets[target]
				and isLockableTarget(target)
				and isTargetAliveForSelection(target)
				and (not maxInteractionRange or getClientEdgeAwareDistance(rootPart, target) <= maxInteractionRange)
				and (
					(useLocalHeroVisionOnly and isTargetVisibleToLocalHero(target))
					or (not useLocalHeroVisionOnly and isTargetCurrentlyVisible(target))
				)
			then
				seenTargets[target] = true
				local distance = getPlanarDistance(rootPart.Position, target.Position)
				if (target.Name == constants.EnemyHero.Name and isEnemyVisionHero(target))
					or (target.Name == "HumanoidRootPart" and isEnemyPlayerHeroRootPart(target))
				then
					table.insert(heroTargets, { target = target, distance = distance })
				elseif target:GetAttribute("IsTower") == true or target:GetAttribute("IsBase") == true then
					table.insert(towerTargets, { target = target, distance = distance })
				elseif includeMinions and target.Name == getEnemyMinionName() then
					table.insert(minionTargets, { target = target, distance = distance })
				end
			end
		end

		table.sort(heroTargets, function(a, b) return a.distance < b.distance end)
		table.sort(towerTargets, function(a, b) return a.distance < b.distance end)
		table.sort(minionTargets, function(a, b) return a.distance < b.distance end)

		local orderedTargets = {}
		for _, entry in heroTargets do table.insert(orderedTargets, entry.target) end
		for _, entry in towerTargets do table.insert(orderedTargets, entry.target) end
		for _, entry in minionTargets do table.insert(orderedTargets, entry.target) end
		return orderedTargets
	end

	function helpers.cycleVisiblePriorityTarget()
		if getMatchEnded() or getActiveGroundTargetAbilityKey() then
			return
		end
		local orderedTargets = getPrioritizedVisibleTargets(false, true, getTargetCycleRange())
		if #orderedTargets == 0 then
			clearTargetAndSync()
			return
		end
		local nextIndex = 1
		for index, target in orderedTargets do
			if target == getCurrentTargetInstance() then
				nextIndex = (index % #orderedTargets) + 1
				break
			end
		end
		setTargetAndSync(orderedTargets[nextIndex])
	end

	function helpers.triggerAutoBasicAttack()
		if getMatchEnded() or getActiveGroundTargetAbilityKey() then
			return
		end
		local currentTarget = getCurrentTargetInstance()
		if currentTarget and not isTargetAliveForSelection(currentTarget) then
			clearTargetAndSync()
		end
		if playBasicAttackAnimation and playBasicAttackAnimation() == false then
			return
		end
		requestBasicAttack:FireServer()
	end

	local function setTargetVisibleForVision(target, isVisible)
		if not target or not target:IsA("BasePart") then
			return
		end

		local function applyVisibilityToDescendants(container)
			if not container or not container.Parent then
				return
			end
			for _, descendant in container:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant.LocalTransparencyModifier = isVisible and 0 or 1
				elseif descendant:IsA("Decal") or descendant:IsA("Texture") then
					descendant.Transparency = isVisible and 0 or 1
				elseif descendant:IsA("BillboardGui") or descendant:IsA("Highlight") then
					descendant.Enabled = isVisible
				end
			end
		end

		target.LocalTransparencyModifier = isVisible and 0 or 1
		if target.Name == "HumanoidRootPart" then
			applyVisibilityToDescendants(target.Parent)
		end
		for _, child in target:GetChildren() do
			if child:IsA("BillboardGui") or child:IsA("Highlight") then
				child.Enabled = isVisible
			elseif child:IsA("Model") then
				applyVisibilityToDescendants(child)
			end
		end
		if not isVisible then
			hiddenVisionTargets[target] = true
			if getCurrentTargetInstance() == target then
				clearTargetAndSync()
			end
		else
			hiddenVisionTargets[target] = nil
		end
	end

	local function clearAllVisionHiding()
		for target in hiddenVisionTargets do
			if target and target.Parent and target:IsA("BasePart") then
				local function clearVisibilityOnDescendants(container)
					if not container or not container.Parent then
						return
					end
					for _, descendant in container:GetDescendants() do
						if descendant:IsA("BasePart") then
							descendant.LocalTransparencyModifier = 0
						elseif descendant:IsA("Decal") or descendant:IsA("Texture") then
							descendant.Transparency = 0
						elseif descendant:IsA("BillboardGui") or descendant:IsA("Highlight") then
							descendant.Enabled = true
						end
					end
				end

				target.LocalTransparencyModifier = 0
				if target.Name == "HumanoidRootPart" then
					clearVisibilityOnDescendants(target.Parent)
				end
				for _, child in target:GetChildren() do
					if child:IsA("BillboardGui") or child:IsA("Highlight") then
						child.Enabled = true
					elseif child:IsA("Model") then
						clearVisibilityOnDescendants(child)
					end
				end
			end
		end
		table.clear(hiddenVisionTargets)
	end

	function helpers.refreshVisionState()
		if not getVisionEnabled() then
			clearAllVisionHiding()
			return
		end
		clearAllVisionHiding()
		local visionSources = getAlliedVisionSources()
		local enemyTargets = getEnemyVisionTargets()
		for _, target in enemyTargets do
			local isVisible = false
			local targetBrush = getContainingBrush(target.Position)
			for _, sourceInfo in visionSources do
				if targetBrush then
					if sourceInfo.brush == targetBrush then
						isVisible = true
						break
					end
				elseif getPlanarDistance(sourceInfo.position, target.Position) <= constants.Vision.Radius then
					isVisible = true
					break
				end
			end
			setTargetVisibleForVision(target, isVisible)
		end
	end

	return helpers
end

function MatchAndLoopBindings.CreateHudHelpers(config)
	local constants = config.constants
	local localPlayer = config.localPlayer
	local workspaceService = config.workspaceService
	local roomModeEnabled = config.roomModeEnabled
	local getCurrentHeroConfig = config.getCurrentHeroConfig
	local getCurrentHeroArchetypeName = config.getCurrentHeroArchetypeName
	local isAbilityUnlockedLocally = config.isAbilityUnlockedLocally
	local isPreMatchSelectionOpen = config.isPreMatchSelectionOpen
	local canSelectTeam = config.canSelectTeam
	local canSelectHero = config.canSelectHero
	local buildTeamListText = config.buildTeamListText
	local buildInfoScoreboardTeamBlock = config.buildInfoScoreboardTeamBlock
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local isMatchEnded = config.isMatchEnded
	local statsPanel = config.statsPanel
	local statsLabel = config.statsLabel
	local respawnLabel = config.respawnLabel
	local heroSelectFrame = config.heroSelectFrame
	local heroSelectTimer = config.heroSelectTimer
	local heroSelectTitle = config.heroSelectTitle
	local heroSelectMode = config.heroSelectMode
	local redTeamListLabel = config.redTeamListLabel
	local blueTeamListLabel = config.blueTeamListLabel
	local unassignedPlayersLabel = config.unassignedPlayersLabel
	local teamRedButton = config.teamRedButton
	local teamBlueButton = config.teamBlueButton
	local heroSelectButtons = config.heroSelectButtons
	local basicAttackButton = config.basicAttackButton
	local cycleTargetButton = config.cycleTargetButton
	local recallButton = config.recallButton
	local skillButtons = config.skillButtons
	local matchTimerLabel = config.matchTimerLabel
	local selfBarsTitle = config.selfBarsTitle
	local healthBarFrame = config.healthBarFrame
	local healthBarFill = config.healthBarFill
	local healthBarLabel = config.healthBarLabel
	local manaBarFrame = config.manaBarFrame
	local manaBarFill = config.manaBarFill
	local manaBarLabel = config.manaBarLabel
	local targetBarsTitle = config.targetBarsTitle
	local targetHealthBarFrame = config.targetHealthBarFrame
	local targetManaBarFrame = config.targetManaBarFrame
	local infoToggleButton = config.infoToggleButton
	local visionToggleButtonTopLeft = config.visionToggleButtonTopLeft
	local exitMatchButton = config.exitMatchButton
	local exitConfirmFrame = config.exitConfirmFrame

	local helpers = {}

	local function escapeRichText(text)
		return tostring(text)
			:gsub("&", "&amp;")
			:gsub("<", "&lt;")
			:gsub(">", "&gt;")
	end

	local function refreshStatsPanelCanvas()
		if not statsPanel or not statsLabel then
			return
		end
		local textHeight = math.max(statsLabel.AbsoluteSize.Y + 16, statsPanel.AbsoluteSize.Y)
		statsPanel.CanvasSize = UDim2.fromOffset(0, textHeight)
	end

	function helpers.refreshHud()
		local heroConfig = getCurrentHeroConfig()
		local selectionOpen = isPreMatchSelectionOpen()
		local currentBattleRoomState = getCurrentBattleRoomState()
		local roomStatus = currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status
		local blockCombatHudByRoomState = roomModeEnabled and roomStatus ~= "playing"
		local shouldShowCombatHud = (not selectionOpen) and (not blockCombatHudByRoomState)
		local level = localPlayer:GetAttribute("HeroLevel") or 1
		local xp = localPlayer:GetAttribute("HeroExperience") or 0
		local xpToNext = localPlayer:GetAttribute("HeroExperienceToNextLevel") or constants.Heroes.ExperienceToNextLevel
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local maxHealth = humanoid and math.max(humanoid.MaxHealth, 1) or 1
		local health = humanoid and math.max(humanoid.Health, 0) or 0
		local healthRatio = math.clamp(health / maxHealth, 0, 1)
		local mana = math.max(tonumber(localPlayer:GetAttribute("Mana")) or 0, 0)
		local maxMana = math.max(tonumber(localPlayer:GetAttribute("MaxMana")) or 0, 0)
		local manaRatio = maxMana > 0 and math.clamp(mana / maxMana, 0, 1) or 0

		local personalInfo = string.format(
			"<b>Hero:</b> %s\n<b>Level / XP:</b> %d   %d / %d",
			escapeRichText(heroConfig.DisplayName or getCurrentHeroArchetypeName()),
			level,
			xp,
			xpToNext
		)
		local redScoreBlock = buildInfoScoreboardTeamBlock
			and buildInfoScoreboardTeamBlock(constants.Teams.Red)
			or "<b>Red Team</b>\n  No scoreboard data"
		local blueScoreBlock = buildInfoScoreboardTeamBlock
			and buildInfoScoreboardTeamBlock(constants.Teams.Blue)
			or "<b>Blue Team</b>\n  No scoreboard data"
		statsLabel.Text = table.concat({
			personalInfo,
			"",
			redScoreBlock,
			"",
			blueScoreBlock,
		}, "\n")
		task.defer(refreshStatsPanelCanvas)

		if selfBarsTitle then
			selfBarsTitle.Visible = shouldShowCombatHud
			selfBarsTitle.Text = string.format(
				"Self - %s Lv.%d EXP %d/%d",
				heroConfig.DisplayName or getCurrentHeroArchetypeName(),
				level,
				xp,
				xpToNext
			)
		end
		if healthBarFrame and healthBarFill and healthBarLabel then
			healthBarFrame.Visible = shouldShowCombatHud
			healthBarFill.Size = UDim2.fromScale(healthRatio, 1)
			healthBarLabel.Text = ("HP %d / %d"):format(math.floor(health + 0.5), math.floor(maxHealth + 0.5))
		end

		if manaBarFrame and manaBarFill and manaBarLabel then
			manaBarFrame.Visible = shouldShowCombatHud and maxMana > 0
			manaBarFill.Size = UDim2.fromScale(manaRatio, 1)
			manaBarLabel.Text = ("MP %d / %d"):format(math.floor(mana + 0.5), math.floor(maxMana + 0.5))
		end

		if targetBarsTitle and not shouldShowCombatHud then
			targetBarsTitle.Visible = false
		end
		if targetHealthBarFrame and not shouldShowCombatHud then
			targetHealthBarFrame.Visible = false
		end
		if targetManaBarFrame and not shouldShowCombatHud then
			targetManaBarFrame.Visible = false
		end
		if infoToggleButton then
			infoToggleButton.Visible = shouldShowCombatHud
		end
		if visionToggleButtonTopLeft then
			visionToggleButtonTopLeft.Visible = shouldShowCombatHud
		end
		if matchTimerLabel then
			matchTimerLabel.Visible = shouldShowCombatHud
		end
		if exitMatchButton then
			exitMatchButton.Visible = shouldShowCombatHud
		end
		if exitConfirmFrame and not shouldShowCombatHud then
			exitConfirmFrame.Visible = false
		end

		local respawnCountdown = localPlayer:GetAttribute("RespawnCountdown") or 0
		local recallCountdown = localPlayer:GetAttribute("RecallCountdown") or 0
		local isRecalling = localPlayer:GetAttribute("IsRecalling") == true
		local channelingEndsAt = tonumber(localPlayer:GetAttribute("ChannelingEndsAt")) or 0
		local channelingCountdown = math.max(channelingEndsAt - workspaceService:GetServerTimeNow(), 0)
		local isChanneling = localPlayer:GetAttribute("IsChanneling") == true and channelingCountdown > 0
		recallButton.Text = "B\nRecall"
		if respawnCountdown > 0 then
			respawnLabel.TextScaled = false
			respawnLabel.TextSize = 26
			respawnLabel.Text = ("Respawn\n%ds"):format(respawnCountdown)
		elseif isChanneling then
			respawnLabel.TextScaled = false
			respawnLabel.TextSize = 26
			respawnLabel.Text = ("Channeling\n%.1fs"):format(channelingCountdown)
		elseif isRecalling and recallCountdown > 0 then
			respawnLabel.TextScaled = false
			respawnLabel.TextSize = 26
			respawnLabel.Text = ("Recalling\n%ds"):format(recallCountdown)
		else
			respawnLabel.TextScaled = true
			respawnLabel.Text = ""
		end
	end

	function helpers.refreshHeroSelectionUi()
		local selectionEndTime = localPlayer:GetAttribute("HeroSelectionEndsAt") or 0
		local remaining = math.max(selectionEndTime - workspaceService:GetServerTimeNow(), 0)
		local isOpen = isPreMatchSelectionOpen()
		heroSelectFrame.Visible = isOpen
		if not isOpen then
			return
		end

		heroSelectTimer.Text = ("%.1fs"):format(remaining)
		heroSelectTitle.Text = "Select Team & Hero"
		heroSelectMode.Text = string.format(
			"%s  |  Team: %s",
			(type(constants.ResolveModeLabel) == "function" and constants.ResolveModeLabel()) or "1v1",
			localPlayer:GetAttribute("SelectedTeam") or "Unassigned"
		)

		local redNames, redCount = buildTeamListText(constants.Teams.Red)
		local blueNames, blueCount = buildTeamListText(constants.Teams.Blue)
		redTeamListLabel.Text = "Red\n" .. table.concat(redNames, "\n")
		blueTeamListLabel.Text = "Blue\n" .. table.concat(blueNames, "\n")
		unassignedPlayersLabel.Visible = false

		local selectedTeam = localPlayer:GetAttribute("SelectedTeam")
		teamRedButton.BackgroundColor3 = selectedTeam == constants.Teams.Red
			and Color3.fromRGB(170, 80, 80)
			or Color3.fromRGB(130, 60, 60)
		teamBlueButton.BackgroundColor3 = selectedTeam == constants.Teams.Blue
			and Color3.fromRGB(85, 110, 180)
			or Color3.fromRGB(60, 80, 140)
		local resolvedTeamSize = (type(constants.ResolveTeamSize) == "function" and constants.ResolveTeamSize()) or 1
		local redFull = redCount >= resolvedTeamSize and selectedTeam ~= constants.Teams.Red
		local blueFull = blueCount >= resolvedTeamSize and selectedTeam ~= constants.Teams.Blue
		teamRedButton.Active = canSelectTeam() and not redFull
		teamRedButton.AutoButtonColor = canSelectTeam() and not redFull
		teamBlueButton.Active = canSelectTeam() and not blueFull
		teamBlueButton.AutoButtonColor = canSelectTeam() and not blueFull
		teamRedButton.Text = not canSelectTeam() and "Red Locked" or (redFull and "Red Full" or "Join Red")
		teamBlueButton.Text = not canSelectTeam() and "Blue Locked" or (blueFull and "Blue Full" or "Join Blue")

		local currentArchetype = getCurrentHeroArchetypeName()
		for archetypeName, button in heroSelectButtons do
			button.Active = canSelectHero()
			button.AutoButtonColor = canSelectHero()
			button.BackgroundColor3 = archetypeName == currentArchetype
				and Color3.fromRGB(90, 120, 70)
				or Color3.fromRGB(45, 45, 45)
		end
	end

	function helpers.refreshSkillButtons()
		local heroConfig = getCurrentHeroConfig()
		local selectionOpen = isPreMatchSelectionOpen()
		local currentBattleRoomState = getCurrentBattleRoomState()
		local roomStatus = currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status
		local blockCombatHudByRoomState = roomModeEnabled and roomStatus ~= "playing"
		local currentMana = math.max(tonumber(localPlayer:GetAttribute("Mana")) or 0, 0)

		basicAttackButton.Visible = (not selectionOpen) and (not blockCombatHudByRoomState)
		cycleTargetButton.Visible = (not selectionOpen) and (not blockCombatHudByRoomState)
		recallButton.Visible = (not selectionOpen) and (not blockCombatHudByRoomState)

		for _, abilityKey in constants.AbilityKeys do
			local button = skillButtons[abilityKey]
			local abilityRules = heroConfig.Abilities and heroConfig.Abilities[abilityKey]
			local buttonColor = abilityRules and abilityRules.ButtonColor or Color3.fromRGB(45, 45, 45)
			local cooldownEnd = localPlayer:GetAttribute("CooldownEnd_" .. abilityKey) or 0
			local remaining = math.max(cooldownEnd - workspaceService:GetServerTimeNow(), 0)
			local level = localPlayer:GetAttribute("AbilityLevel_" .. abilityKey) or 0
			local unlocked = isAbilityUnlockedLocally(abilityKey)
			local manaCost = math.max(tonumber(abilityRules and abilityRules.ManaCost) or 0, 0)
			local hasEnoughMana = currentMana >= manaCost

			if selectionOpen or blockCombatHudByRoomState or not abilityRules or not unlocked then
				button.Visible = false
			else
				button.Visible = true
				button.BackgroundColor3 = hasEnoughMana and buttonColor or Color3.fromRGB(70, 70, 70)
				button.AutoButtonColor = not isMatchEnded()
				button.Active = not isMatchEnded()
				local bottomLine = remaining > 0 and ("%.1f"):format(remaining) or (hasEnoughMana and (level > 0 and "Ready" or "Learn") or "NoMana")
				button.Text = string.format("%s\nLv.%d\n%s\nM:%d", abilityKey, math.max(level, 0), bottomLine, manaCost)
			end
		end
	end

	function helpers.refreshMatchTimer()
		local now = workspaceService:GetServerTimeNow()
		local timerStartTime = nil

		local currentBattleRoomState = getCurrentBattleRoomState()
		local roomSummary = currentBattleRoomState and currentBattleRoomState.Summary or nil
		local roomStatus = roomSummary and roomSummary.Status or nil
		local roomStartedAt = roomSummary and tonumber(roomSummary.StartedAt) or nil
		if roomModeEnabled and roomStatus == "playing" and roomStartedAt and roomStartedAt > 0 then
			timerStartTime = roomStartedAt
		else
			local selectionEndTime = localPlayer:GetAttribute("HeroSelectionEndsAt") or 0
			if selectionEndTime > 0 and now >= selectionEndTime then
				timerStartTime = selectionEndTime
			end
		end

		if not timerStartTime then
			matchTimerLabel.Text = "00:00"
			return
		end

		local elapsed = math.max(math.floor(now - timerStartTime), 0)
		local minutes = math.floor(elapsed / 60)
		local seconds = elapsed % 60
		matchTimerLabel.Text = string.format("%02d:%02d", minutes, seconds)
	end

	return helpers
end

function MatchAndLoopBindings.BindPlayerAttributeWatches(config)
	local localPlayer = config.localPlayer
	local constants = config.constants
	local refreshHud = config.refreshHud
	local refreshSkillButtons = config.refreshSkillButtons
	local refreshHeroSelectionUi = config.refreshHeroSelectionUi

	local function bindAttributeWatch(attributeName)
		localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshHud)
		localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshSkillButtons)
		localPlayer:GetAttributeChangedSignal(attributeName):Connect(refreshHeroSelectionUi)
	end

	local watchedAttributes = {
		"HeroArchetype",
		"HeroSelectionEndsAt",
		"HeroSelectionLocked",
		"SelectedTeam",
		"TeamSelectionLocked",
		"HeroLevel",
		"HeroExperience",
		"HeroExperienceToNextLevel",
		"HeroSkillPoints",
		"HeroKills",
		"HeroDeaths",
		"HeroAssists",
		"RespawnCountdown",
		"RecallCountdown",
		"IsRecalling",
		"Mana",
		"MaxMana",
		"IsChanneling",
		"ChannelingEndsAt",
	}
	for _, attributeName in watchedAttributes do
		bindAttributeWatch(attributeName)
	end

	bindAttributeWatch("AbilityLevel_" .. constants.AbilityKeys.Q)
	bindAttributeWatch("AbilityLevel_" .. constants.AbilityKeys.E)
	bindAttributeWatch("AbilityLevel_" .. constants.AbilityKeys.R)
	bindAttributeWatch("CooldownEnd_" .. constants.AbilityKeys.Q)
	bindAttributeWatch("CooldownEnd_" .. constants.AbilityKeys.E)
	bindAttributeWatch("CooldownEnd_" .. constants.AbilityKeys.R)
end

function MatchAndLoopBindings.Bind(config)
	local matchEvent = config.matchEvent
	local setMatchEnded = config.setMatchEnded
	local clearTargetAndSync = config.clearTargetAndSync
	local buildMatchEndPanelData = config.buildMatchEndPanelData
	local buildUnfinishedPanelData = config.buildUnfinishedPanelData
	local matchResultFrame = config.matchResultFrame
	local matchResultTitle = config.matchResultTitle
	local matchResultSubtitle = config.matchResultSubtitle
	local matchResultAccent = config.matchResultAccent
	local matchResultStroke = config.matchResultStroke
	local matchResultBodyScroll = config.matchResultBodyScroll
	local matchResultBodyLabel = config.matchResultBodyLabel
	local matchResultPlayAgainButton = config.matchResultPlayAgainButton
	local combatAnnouncementLabel = config.combatAnnouncementLabel
	local cancelGroundTargeting = config.cancelGroundTargeting
	local visionToggleButton = config.visionToggleButton
	local heroSelectFrame = config.heroSelectFrame
	local refreshSkillButtons = config.refreshSkillButtons
	local hudGui = config.hudGui
	local refreshVisionState = config.refreshVisionState
	local refreshHud = config.refreshHud
	local refreshHeroSelectionUi = config.refreshHeroSelectionUi
	local refreshMatchTimer = config.refreshMatchTimer
	local roomModeEnabled = config.roomModeEnabled
	local roomSystemAvailable = config.roomSystemAvailable
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local refreshCurrentBattleState = config.refreshCurrentBattleState
	local refreshBattleRoomLists = config.refreshBattleRoomLists
	local refreshBattlePanel = config.refreshBattlePanel
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local updateGroundTargetIndicator = config.updateGroundTargetIndicator
	local getCurrentGroundTargetPosition = config.getCurrentGroundTargetPosition
	local updateInterval = config.updateInterval
	local requestPlayAgain = config.requestPlayAgain
	local requestRestartBattle = config.requestRestartBattle
	local invokeRemote = config.invokeRemote
	local setCurrentBattleRoomState = config.setCurrentBattleRoomState
	local setSelectedModeKey = config.setSelectedModeKey
	local setSelectedWaitingTeam = config.setSelectedWaitingTeam
	local setSelectedWaitingHeroArchetype = config.setSelectedWaitingHeroArchetype
	local setSelectedClaimSlotId = config.setSelectedClaimSlotId
	local setSelectedJoinRoomId = config.setSelectedJoinRoomId
	local setBattlePanelManuallyClosed = config.setBattlePanelManuallyClosed
	local refreshVisionButton = config.refreshVisionButton
	local getLocalTeamName = config.getLocalTeamName
	local setTriggerLocalExitResult = config.setTriggerLocalExitResult
	local pendingResultAction = "play_again"
	local activeAnnouncementToken = 0

	local function refreshMatchResultCanvas()
		if not matchResultBodyScroll or not matchResultBodyLabel then
			return
		end
		local canvasHeight = math.max(math.floor(matchResultBodyLabel.AbsoluteSize.Y + 20), matchResultBodyScroll.AbsoluteWindowSize.Y)
		matchResultBodyScroll.CanvasSize = UDim2.fromOffset(0, canvasHeight)
	end

	local function hideMatchResult()
		if matchResultFrame then
			matchResultFrame.Visible = false
		end
	end

	local function showMatchResult(panelData, allowPlayAgain, resultAction)
		local accentColor = panelData.accentColor
			or (panelData.didWin and Color3.fromRGB(120, 255, 140) or Color3.fromRGB(255, 120, 120))
		pendingResultAction = resultAction or "play_again"
		matchResultTitle.Text = panelData.title
		matchResultTitle.TextColor3 = accentColor
		matchResultSubtitle.Text = panelData.subtitle
		matchResultSubtitle.Visible = panelData.subtitle ~= nil and panelData.subtitle ~= ""
		matchResultBodyLabel.Text = panelData.bodyText
		matchResultAccent.BackgroundColor3 = accentColor
		matchResultStroke.Color = accentColor
		matchResultPlayAgainButton.Visible = allowPlayAgain == true
			and roomModeEnabled
			and ((resultAction == "restart" and requestRestartBattle ~= nil) or requestPlayAgain ~= nil)
		matchResultFrame.Visible = true
		task.defer(refreshMatchResultCanvas)
	end

	local function showCombatAnnouncement(message)
		if not combatAnnouncementLabel or type(message) ~= "string" or message == "" then
			return
		end

		activeAnnouncementToken += 1
		local token = activeAnnouncementToken
		combatAnnouncementLabel.Text = message
		combatAnnouncementLabel.Visible = true
		combatAnnouncementLabel.TextTransparency = 1
		combatAnnouncementLabel.TextStrokeTransparency = 1

		local fadeIn = TweenService:Create(
			combatAnnouncementLabel,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				TextTransparency = 0,
				TextStrokeTransparency = 0.4,
			}
		)
		fadeIn:Play()

		task.delay(3.8, function()
			if activeAnnouncementToken ~= token then
				return
			end

			local fadeOut = TweenService:Create(
				combatAnnouncementLabel,
				TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{
					TextTransparency = 1,
					TextStrokeTransparency = 1,
				}
			)
			fadeOut:Play()
			fadeOut.Completed:Connect(function()
				if activeAnnouncementToken ~= token then
					return
				end
				combatAnnouncementLabel.Visible = false
			end)
		end)
	end

	if matchResultBodyLabel then
		matchResultBodyLabel:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshMatchResultCanvas)
	end

	if setTriggerLocalExitResult then
		setTriggerLocalExitResult(function()
			if not buildUnfinishedPanelData then
				return
			end

			local unfinishedPanelData = buildUnfinishedPanelData()
			showMatchResult(unfinishedPanelData, true, "restart")
		end)
	end

	local playAgainBusy = false
	if matchResultPlayAgainButton then
		matchResultPlayAgainButton.MouseButton1Click:Connect(function()
			if playAgainBusy or not invokeRemote then
				return
			end

			playAgainBusy = true
			local isRestartFlow = pendingResultAction == "restart"
			matchResultPlayAgainButton.Text = isRestartFlow and "Leaving..." or "Returning..."
			matchResultPlayAgainButton.Active = false
			matchResultPlayAgainButton.AutoButtonColor = false

			local ok, payload, extra
			if isRestartFlow then
				if not requestRestartBattle then
					ok, payload = false, "remote_unavailable"
				else
					ok, payload = invokeRemote(requestRestartBattle)
				end
			else
				if not requestPlayAgain then
					ok, payload = false, "remote_unavailable"
				else
					ok, payload, extra = invokeRemote(requestPlayAgain)
				end
			end

			if ok == true then
				if isRestartFlow then
					if setCurrentBattleRoomState then
						setCurrentBattleRoomState(nil)
					end
					if setSelectedWaitingTeam then
						setSelectedWaitingTeam(nil)
					end
					if setSelectedWaitingHeroArchetype then
						setSelectedWaitingHeroArchetype(nil)
					end
					if setSelectedClaimSlotId then
						setSelectedClaimSlotId(nil)
					end
					if setSelectedJoinRoomId then
						setSelectedJoinRoomId(nil)
					end
					if setBattlePanelManuallyClosed then
						setBattlePanelManuallyClosed(false)
					end
				else
					if setCurrentBattleRoomState then
						setCurrentBattleRoomState(payload)
					end
					if setSelectedModeKey and extra and extra.ModeKey then
						setSelectedModeKey(extra.ModeKey)
					end
					if setSelectedWaitingTeam then
						setSelectedWaitingTeam(extra and extra.Team or nil)
					end
					if setSelectedWaitingHeroArchetype then
						setSelectedWaitingHeroArchetype(extra and extra.HeroArchetype or nil)
					end
					if setSelectedClaimSlotId then
						setSelectedClaimSlotId(nil)
					end
					if setSelectedJoinRoomId then
						setSelectedJoinRoomId(nil)
					end
					if setBattlePanelManuallyClosed then
						setBattlePanelManuallyClosed(false)
					end
				end

				setMatchEnded(false)
				hideMatchResult()
				visionToggleButton.Active = true
				visionToggleButton.AutoButtonColor = true
				refreshVisionButton()
				refreshVisionState()
				refreshSkillButtons()
				refreshHud()
				refreshHeroSelectionUi()
				refreshMatchTimer()
				refreshCurrentBattleState()
				refreshBattleRoomLists()
				refreshBattlePanel()
			else
				if matchResultSubtitle then
					matchResultSubtitle.Text = (isRestartFlow and "Restart failed: %s" or "Play Again failed: %s"):format(tostring(payload))
					matchResultSubtitle.Visible = true
				end
			end

			playAgainBusy = false
			matchResultPlayAgainButton.Text = "Play Again"
			matchResultPlayAgainButton.Active = true
			matchResultPlayAgainButton.AutoButtonColor = true
		end)
	end

	matchEvent.OnClientEvent:Connect(function(eventName, winner)
		if eventName == "match_end" then
			if roomModeEnabled and getCurrentBattleRoomState then
				local currentBattleRoomState = getCurrentBattleRoomState()
				local roomStatus = currentBattleRoomState and currentBattleRoomState.Summary and currentBattleRoomState.Summary.Status
				if roomStatus ~= "playing" then
					return
				end
			end
			if setCurrentBattleRoomState then
				setCurrentBattleRoomState(nil)
			end
			setMatchEnded(true)
			clearTargetAndSync()
			local panelData = buildMatchEndPanelData(winner)
			showMatchResult(panelData, true, "play_again")
			cancelGroundTargeting()
			visionToggleButton.Active = false
			visionToggleButton.AutoButtonColor = false
			visionToggleButton.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
			heroSelectFrame.Visible = false
			refreshSkillButtons()
		elseif eventName == "combat_announcement" then
			local payload = winner
			local message = type(payload) == "table" and payload.Message or tostring(payload or "")
			showCombatAnnouncement(message)
		end
	end)

	task.spawn(function()
		local lastRoomPollTime = 0
		while hudGui.Parent do
			if refreshHud then
				refreshHud()
			end
			refreshVisionState()
			refreshSkillButtons()
			refreshHeroSelectionUi()
			refreshMatchTimer()
			if roomModeEnabled then
				local now = os.clock()
				if roomSystemAvailable and now - lastRoomPollTime >= 1.0 then
					refreshCurrentBattleState()
					refreshBattleRoomLists()
					lastRoomPollTime = now
				end
				refreshBattlePanel()
			end
			if getActiveGroundTargetAbilityKey() then
				updateGroundTargetIndicator(getCurrentGroundTargetPosition())
			end
			task.wait(updateInterval)
		end
	end)
end

return MatchAndLoopBindings
