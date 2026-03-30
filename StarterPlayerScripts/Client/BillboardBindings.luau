local BillboardBindings = {}

function BillboardBindings.CreateController(config)
	local constants = config.constants
	local playersService = config.playersService
	local workspaceService = config.workspaceService
	local localPlayer = config.localPlayer
	local getLocalTeamName = config.getLocalTeamName

	local FRIENDLY_HEALTH_COLOR = Color3.fromRGB(90, 220, 110)
	local ENEMY_HEALTH_COLOR = Color3.fromRGB(255, 80, 80)
	local UNITS_MANA_COLOR = Color3.fromRGB(70, 150, 255)
	local HEALTH_BILLBOARD_NAMES = {
		HeroHealthBillboard = true,
		EnemyHeroHealthBillboard = true,
		MinionHealthBillboard = true,
		TowerHealthBillboard = true,
		BaseHealthBillboard = true,
	}

	local function isTrackedBillboard(descendant)
		return descendant:IsA("BillboardGui") and HEALTH_BILLBOARD_NAMES[descendant.Name]
	end

	local function getUnitTeamFromBillboard(billboardGui)
		if not billboardGui or not billboardGui.Parent or not billboardGui.Parent:IsA("BasePart") then
			return nil
		end

		local unitPart = billboardGui.Parent
		local unitTeam = unitPart:GetAttribute("TeamSide")
		if unitTeam == constants.Teams.Red or unitTeam == constants.Teams.Blue then
			return unitTeam
		end

		if billboardGui.Name == "HeroHealthBillboard" and unitPart.Name == "HumanoidRootPart" then
			local unitPlayer = playersService:GetPlayerFromCharacter(unitPart.Parent)
			if unitPlayer then
				local teamName = unitPlayer:GetAttribute("TeamSide") or unitPlayer:GetAttribute("SelectedTeam")
				if teamName == constants.Teams.Red or teamName == constants.Teams.Blue then
					return teamName
				end
			end
		end

		if billboardGui.Name == "EnemyHeroHealthBillboard" then
			local aiTeam = workspaceService:GetAttribute("AiHeroTeamSide")
			if aiTeam == constants.Teams.Red or aiTeam == constants.Teams.Blue then
				return aiTeam
			end
		end

		if billboardGui.Name == "MinionHealthBillboard" then
			if unitPart.Name == constants.Minions.Name then
				return constants.Teams.Blue
			end
			if unitPart.Name == constants.Minions.RedName then
				return constants.Teams.Red
			end
		end

		if billboardGui.Name == "TowerHealthBillboard" then
			for _, towerName in (constants.Towers.RedTowerNames or {}) do
				if unitPart.Name == towerName then
					return constants.Teams.Red
				end
			end
			for _, towerName in (constants.Towers.BlueTowerNames or {}) do
				if unitPart.Name == towerName then
					return constants.Teams.Blue
				end
			end
		end

		if billboardGui.Name == "BaseHealthBillboard" then
			if unitPart.Name == constants.Bases.RedBaseName then
				return constants.Teams.Red
			end
			if unitPart.Name == constants.Bases.BlueBaseName then
				return constants.Teams.Blue
			end
		end

		return nil
	end

	local function refreshBillboardRelationColor(billboardGui)
		if not billboardGui or not billboardGui.Parent then
			return
		end

		local unitTeam = getUnitTeamFromBillboard(billboardGui)
		if unitTeam ~= constants.Teams.Red and unitTeam ~= constants.Teams.Blue then
			return
		end

		local isFriendly = unitTeam == getLocalTeamName()
		local healthColor = isFriendly and FRIENDLY_HEALTH_COLOR or ENEMY_HEALTH_COLOR
		local background = billboardGui:FindFirstChild("Background")
		local fill = background and background:FindFirstChild("Fill")
		if fill and fill:IsA("Frame") then
			fill.BackgroundColor3 = healthColor
		end

		local manaBackground = billboardGui:FindFirstChild("ManaBackground")
		local manaFill = manaBackground and manaBackground:FindFirstChild("ManaFill")
		if manaFill and manaFill:IsA("Frame") then
			manaFill.BackgroundColor3 = UNITS_MANA_COLOR
		end
	end

	local function refreshAllUnitHealthBarColors()
		for _, descendant in workspaceService:GetDescendants() do
			if isTrackedBillboard(descendant) then
				refreshBillboardRelationColor(descendant)
			end
		end
	end

	local function getStatusTimesFromBillboard(billboardGui)
		if not billboardGui or not billboardGui.Parent or not billboardGui.Parent:IsA("BasePart") then
			return 0, 0, 0, 0, 0
		end

		local unitPart = billboardGui.Parent
		if billboardGui.Name == "HeroHealthBillboard" and unitPart.Name == "HumanoidRootPart" then
			local unitPlayer = playersService:GetPlayerFromCharacter(unitPart.Parent)
			if unitPlayer then
				return unitPlayer:GetAttribute("StunnedUntil") or 0,
					unitPlayer:GetAttribute("RootedUntil") or 0,
					unitPlayer:GetAttribute("DotUntil") or 0,
					unitPlayer:GetAttribute("SlowUntil") or 0,
					tonumber(unitPlayer:GetAttribute("SlowFactor")) or 0
			end
		end

		return unitPart:GetAttribute("StunnedUntil") or 0,
			unitPart:GetAttribute("RootedUntil") or 0,
			unitPart:GetAttribute("DotUntil") or 0,
			unitPart:GetAttribute("SlowUntil") or 0,
			tonumber(unitPart:GetAttribute("SlowFactor")) or 0
	end

	local function refreshBillboardStatusLabel(billboardGui)
		if not billboardGui or not billboardGui.Parent then
			return
		end

		local stunLabel = billboardGui:FindFirstChild("StunLabel")
		if not stunLabel or not stunLabel:IsA("TextLabel") then
			return
		end

		local nowTime = workspaceService:GetServerTimeNow()
		local stunnedUntil, rootedUntil, dotUntil, slowUntil, slowFactor = getStatusTimesFromBillboard(billboardGui)
		local stunnedRemaining = math.max(stunnedUntil - nowTime, 0)
		local rootedRemaining = math.max(rootedUntil - nowTime, 0)
		local dotRemaining = math.max(dotUntil - nowTime, 0)
		local slowRemaining = math.max(slowUntil - nowTime, 0)

		local lines = {}
		if stunnedRemaining > 0 then
			table.insert(lines, ("Dizzy %.1fs"):format(stunnedRemaining))
		end
		if rootedRemaining > 0 then
			table.insert(lines, ("Root %.1fs"):format(rootedRemaining))
		end
		if slowRemaining > 0 and (tonumber(slowFactor) or 0) > 0 then
			table.insert(lines, ("Debuff Slow %.1fs"):format(slowRemaining))
		end
		if dotRemaining > 0 then
			table.insert(lines, ("DoT %.1fs"):format(dotRemaining))
		end

		stunLabel.Visible = #lines > 0
		stunLabel.Text = table.concat(lines, "\n")
	end

	local function refreshAllUnitStatusLabels()
		for _, descendant in workspaceService:GetDescendants() do
			if isTrackedBillboard(descendant) then
				refreshBillboardStatusLabel(descendant)
			end
		end
	end

	local function bind(hudGui)
		workspaceService.DescendantAdded:Connect(function(descendant)
			if isTrackedBillboard(descendant) then
				task.defer(function()
					refreshBillboardRelationColor(descendant)
					refreshBillboardStatusLabel(descendant)
				end)
			end
		end)

		localPlayer:GetAttributeChangedSignal("TeamSide"):Connect(refreshAllUnitHealthBarColors)
		localPlayer:GetAttributeChangedSignal("SelectedTeam"):Connect(refreshAllUnitHealthBarColors)

		task.spawn(function()
			while hudGui and hudGui.Parent do
				refreshAllUnitHealthBarColors()
				task.wait(0.5)
			end
		end)

		task.spawn(function()
			while hudGui and hudGui.Parent do
				refreshAllUnitStatusLabels()
				task.wait(0.1)
			end
		end)
	end

	return {
		bind = bind,
		refreshAllUnitHealthBarColors = refreshAllUnitHealthBarColors,
		refreshAllUnitStatusLabels = refreshAllUnitStatusLabels,
	}
end

return BillboardBindings
