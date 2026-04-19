local HeroSelectionBindings = {}
local HttpService = game:GetService("HttpService")

function HeroSelectionBindings.BuildHeroSelectButtons(config)
	local constants = config.constants
	local parent = config.parent

	local heroSelectButtons = {}
	local selectableHeroes = type(constants.GetSelectableHeroArchetypes) == "function"
		and constants.GetSelectableHeroArchetypes()
		or constants.HeroArchetypeOrder
	local buttonCount = #selectableHeroes
	local columns = buttonCount >= 3 and 3 or 2
	local buttonWidth = columns == 3 and 130 or 180
	local horizontalGap = 10
	local startX = 20
	local startY = 186
	local rowGap = 32

	for index, archetypeName in selectableHeroes do
		local col = (index - 1) % columns
		local row = math.floor((index - 1) / columns)
		local button = Instance.new("TextButton")
		button.Name = archetypeName .. "SelectButton"
		button.Size = UDim2.fromOffset(buttonWidth, 30)
		button.Position = UDim2.fromOffset(startX + col * (buttonWidth + horizontalGap), startY + row * rowGap)
		button.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
		button.BorderSizePixel = 0
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.TextScaled = true
		button.Font = Enum.Font.GothamBold
		button.Text = constants.HeroArchetypes[archetypeName].DisplayName or archetypeName
		button.Parent = parent
		heroSelectButtons[archetypeName] = button
	end

	return heroSelectButtons
end

function HeroSelectionBindings.CreateHelpers(config)
	local constants = config.constants
	local playersService = config.playersService
	local workspaceService = config.workspaceService
	local localPlayer = config.localPlayer
	local isRoomModeEnabled = config.isRoomModeEnabled
	local isMatchEnded = config.isMatchEnded

	local helpers = {}

	local function shouldUseUnifiedAbilityConfig()
		local featureFlags = constants and constants.FeatureFlags
		if featureFlags == nil then
			return true
		end

		return featureFlags.UseUnifiedAbilityConfig ~= false
	end

	function helpers.getCurrentHeroArchetypeName()
		local archetypeName = constants.ResolveHeroArchetypeName(localPlayer:GetAttribute("HeroArchetype"))
		if archetypeName and constants.HeroArchetypes[archetypeName] then
			return archetypeName
		end
		return constants.Heroes.DefaultArchetype
	end

	function helpers.getCurrentAbilityRules(abilityKey)
		local heroConfig = constants.HeroArchetypes[helpers.getCurrentHeroArchetypeName()]
		if shouldUseUnifiedAbilityConfig() and constants and type(constants.ResolveHeroAbilityConfig) == "function" then
			local resolved = constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
			if resolved then
				return resolved
			end
		end
		return heroConfig.Abilities and heroConfig.Abilities[abilityKey] or nil
	end

	function helpers.isAbilityUnlockedLocally(abilityKey)
		if abilityKey ~= constants.AbilityKeys.R then
			return true
		end
		return (localPlayer:GetAttribute("HeroLevel") or 1) >= 5
	end

	function helpers.getAbilityCooldownRemaining(abilityKey)
		local cooldownEnd = localPlayer:GetAttribute("CooldownEnd_" .. abilityKey) or 0
		return math.max(cooldownEnd - workspaceService:GetServerTimeNow(), 0)
	end

	function helpers.isAbilityReadyLocally(abilityKey)
		local abilityRules = helpers.getCurrentAbilityRules(abilityKey)
		if not abilityRules then
			return false
		end

		if not helpers.isAbilityUnlockedLocally(abilityKey) then
			return false
		end

		local currentMana = math.max(tonumber(localPlayer:GetAttribute("Mana")) or 0, 0)
		local manaCost = math.max(tonumber(abilityRules.ManaCost) or 0, 0)
		if currentMana < manaCost then
			return false
		end

		return helpers.getAbilityCooldownRemaining(abilityKey) <= 0
	end

	function helpers.isPreMatchSelectionOpen()
		if isRoomModeEnabled() then
			return false
		end
		return not isMatchEnded()
			and (localPlayer:GetAttribute("HeroSelectionEndsAt") or 0) > workspaceService:GetServerTimeNow()
	end

	function helpers.canSelectHero()
		return helpers.isPreMatchSelectionOpen()
			and localPlayer:GetAttribute("HeroSelectionLocked") ~= true
	end

	function helpers.canSelectTeam()
		return helpers.isPreMatchSelectionOpen()
			and localPlayer:GetAttribute("TeamSelectionLocked") ~= true
	end

	function helpers.buildTeamListText(teamName)
		local names = {}
		for _, player in playersService:GetPlayers() do
			local selectedTeam = player:GetAttribute("SelectedTeam")
			local archetypeName = constants.ResolveHeroArchetypeName(player:GetAttribute("HeroArchetype"))
			local rosterLabel = player.Name
			if archetypeName and constants.HeroArchetypes[archetypeName] then
				local heroConfig = constants.HeroArchetypes[archetypeName]
				local displayHeroName = heroConfig and (heroConfig.DisplayName or archetypeName) or archetypeName
				rosterLabel = string.format("%s - %s", player.Name, displayHeroName)
			end
			if selectedTeam == teamName then
				table.insert(names, rosterLabel)
			end
		end

		table.sort(names)
		local actualCount = #names
		local slotCount = (type(constants.ResolveTeamSize) == "function" and constants.ResolveTeamSize()) or 1
		while #names < slotCount do
			table.insert(names, "Empty")
		end
		return names, actualCount
	end

	function helpers.getPlayerLiveTeam(player)
		return player:GetAttribute("TeamSide") or player:GetAttribute("SelectedTeam")
	end

	local function escapeRichText(text)
		local escaped = tostring(text)
			:gsub("&", "&amp;")
			:gsub("<", "&lt;")
			:gsub(">", "&gt;")
		return escaped
	end

	local function collectTeamScoreRoster(teamName)
		local roster = {}
		for _, player in playersService:GetPlayers() do
			if helpers.getPlayerLiveTeam(player) == teamName then
				table.insert(roster, {
					name = player.DisplayName or player.Name,
					sortName = string.lower(player.DisplayName or player.Name),
					isLocal = player == localPlayer,
					kills = player:GetAttribute("HeroKills") or 0,
					deaths = player:GetAttribute("HeroDeaths") or 0,
					assists = player:GetAttribute("HeroAssists") or 0,
					destroy = player:GetAttribute("HeroDestroy") or 0,
					healing = player:GetAttribute("HeroHealingDone") or 0,
				})
			end
		end

		local hasRoomAiRoster = false
		local roomAiStatsJson = workspaceService:GetAttribute("RoomAiCombatStatsJson")
		if type(roomAiStatsJson) == "string" and roomAiStatsJson ~= "" then
			local ok, decoded = pcall(HttpService.JSONDecode, HttpService, roomAiStatsJson)
			if ok and type(decoded) == "table" then
				for _, entry in decoded do
					if type(entry) == "table" and entry.Team == teamName then
						hasRoomAiRoster = true
						local archetypeName = tostring(entry.HeroArchetype or "EnemyHero")
						local aiDisplayName = constants.HeroArchetypes[archetypeName]
							and constants.HeroArchetypes[archetypeName].DisplayName
							or archetypeName
						local unitId = tostring(entry.UnitId or "")
						local slotIndex = tonumber(string.match(unitId, "_(%d+)$")) or 0
						local slotSuffix = slotIndex > 0 and (" #" .. tostring(slotIndex)) or ""
						table.insert(roster, {
							name = "AI - " .. aiDisplayName .. slotSuffix,
							sortName = string.lower("AI - " .. aiDisplayName .. slotSuffix),
							isLocal = false,
							kills = tonumber(entry.Kills) or 0,
							deaths = tonumber(entry.Deaths) or 0,
							assists = tonumber(entry.Assists) or 0,
							destroy = tonumber(entry.Destroy) or 0,
							healing = tonumber(entry.HealingDone) or 0,
						})
					end
				end
			end
		end

		if not hasRoomAiRoster then
			local aiTeam = workspaceService:GetAttribute("AiHeroTeamSide")
			if aiTeam == teamName then
				local aiArchetype = workspaceService:GetAttribute("AiHeroArchetype") or "EnemyHero"
				local aiDisplayName = constants.HeroArchetypes[aiArchetype]
					and constants.HeroArchetypes[aiArchetype].DisplayName
					or tostring(aiArchetype)
				table.insert(roster, {
					name = "AI - " .. aiDisplayName,
					sortName = string.lower("AI - " .. aiDisplayName),
					isLocal = false,
					kills = workspaceService:GetAttribute("AiHeroKills") or 0,
					deaths = workspaceService:GetAttribute("AiHeroDeaths") or 0,
					assists = workspaceService:GetAttribute("AiHeroAssists") or 0,
					destroy = workspaceService:GetAttribute("AiHeroDestroy") or 0,
					healing = workspaceService:GetAttribute("AiHeroHealingDone") or 0,
				})
			end
		end

		table.sort(roster, function(a, b)
			if a.isLocal ~= b.isLocal then
				return a.isLocal
			end
			return a.sortName < b.sortName
		end)

		return roster
	end

	local function padRight(value, width)
		local text = tostring(value or "")
		if #text >= width then
			return string.sub(text, 1, width)
		end

		return text .. string.rep(" ", width - #text)
	end

	local function padLeft(value, width)
		local text = tostring(value or "")
		if #text >= width then
			return string.sub(text, 1, width)
		end

		return string.rep(" ", width - #text) .. text
	end

	local function buildScoreTable(teamName, titleColor, roster)
		local columns = {
			{ key = "name", label = "Player", width = 16, align = "left" },
			{ key = "kills", label = "Kill", width = 4, align = "right" },
			{ key = "deaths", label = "Death", width = 5, align = "right" },
			{ key = "assists", label = "Assist", width = 6, align = "right" },
			{ key = "destroy", label = "Distory", width = 7, align = "right" },
			{ key = "healing", label = "Heal", width = 4, align = "right" },
		}

		local function formatCell(column, rawValue)
			local value = rawValue
			if column.key == "healing" and type(rawValue) == "number" then
				value = math.floor((tonumber(rawValue) or 0) + 0.5)
			end
			if column.align == "right" then
				return padLeft(value, column.width)
			end
			return padRight(value, column.width)
		end

		local borderParts = { "  +" }
		local headerParts = { "  |" }
		for _, column in columns do
			table.insert(borderParts, string.rep("-", column.width + 2))
			table.insert(borderParts, "+")
			table.insert(headerParts, " " .. formatCell(column, column.label) .. " |")
		end
		local borderLine = table.concat(borderParts)
		local headerLine = table.concat(headerParts)

		local lines = {
			("<font color=\"%s\"><b>%s Team</b></font>"):format(titleColor, teamName),
			escapeRichText(borderLine),
			("<font color=\"#C7C7C7\">%s</font>"):format(escapeRichText(headerLine)),
			escapeRichText(borderLine),
		}

		for _, entry in roster do
			local rowParts = { "  |" }
			for _, column in columns do
				table.insert(rowParts, " " .. formatCell(column, entry[column.key] or 0) .. " |")
			end
			local rowLine = escapeRichText(table.concat(rowParts))
			if entry.isLocal then
				rowLine = ("<font color=\"#FFD966\">%s</font>"):format(rowLine)
			end
			table.insert(lines, rowLine)
		end

		table.insert(lines, escapeRichText(borderLine))
		return table.concat(lines, "\n")
	end

	function helpers.buildResultPanelTeamBlock(teamName)
		local roster = collectTeamScoreRoster(teamName)

		if #roster == 0 then
			return ("<b>%s Team</b>\n  <font color=\"#B7B7B7\">No players</font>"):format(teamName)
		end

		local teamColor = teamName == constants.Teams.Red and "#FF9A9A" or "#92BBFF"
		return buildScoreTable(teamName, teamColor, roster)
	end

	function helpers.buildInfoScoreboardTeamBlock(teamName)
		local roster = collectTeamScoreRoster(teamName)
		if #roster == 0 then
			return ("<b>%s Team</b>\n  No players"):format(teamName)
		end

		local lines = {
			("<font color=\"#D9D4C7\"><b>%s Team</b></font>"):format(teamName),
			"<font color=\"#BDBDBD\">  Player   Kill/Death/Assist/Destory/Heal</font>",
		}

		for _, entry in roster do
			local line = string.format(
				"  %-14s %d  /  %d  /  %d  /  %d  /  %d",
				entry.name,
				entry.kills,
				entry.deaths,
				entry.assists,
				entry.destroy or 0,
				math.floor((entry.healing or 0) + 0.5)
			)
			line = escapeRichText(line)
			if entry.isLocal then
				line = ("<b><font color=\"#FFD966\">%s</font></b>"):format(line)
			end
			table.insert(lines, line)
		end

		return table.concat(lines, "\n")
	end

	function helpers.buildMatchEndText(winner)
		local localTeam = helpers.getPlayerLiveTeam(localPlayer)
		local didWin = winner ~= nil and localTeam ~= nil and winner == localTeam
		local title = didWin and "Victory" or "Defeat"
		local redBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Red)
		local blueBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Blue)
		return string.format("%s\nWinner: %s\n\n%s\n\n%s", title, tostring(winner), redBlock, blueBlock), didWin
	end

	function helpers.buildMatchEndPanelData(winner)
		local localTeam = helpers.getPlayerLiveTeam(localPlayer)
		local didWin = winner ~= nil and localTeam ~= nil and winner == localTeam
		local title = didWin and "Victory" or "Defeat"
		local subtitle = winner and ("Winner: %s Team"):format(tostring(winner)) or "Winner: Unknown"
		local redBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Red)
		local blueBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Blue)
		return {
			didWin = didWin,
			title = title,
			subtitle = subtitle,
			bodyText = string.format("%s\n\n%s", redBlock, blueBlock),
		}
	end

	function helpers.buildUnfinishedPanelData()
		local redBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Red)
		local blueBlock = helpers.buildResultPanelTeamBlock(constants.Teams.Blue)
		return {
			didWin = nil,
			title = "Unfinished",
			subtitle = "",
			accentColor = Color3.fromRGB(255, 212, 92),
			bodyText = string.format("%s\n\n%s", redBlock, blueBlock),
		}
	end

	return helpers
end

function HeroSelectionBindings.Bind(config)
	local teamRedButton = config.teamRedButton
	local teamBlueButton = config.teamBlueButton
	local canSelectTeam = config.canSelectTeam
	local requestSetTeam = config.requestSetTeam
	local constants = config.constants
	local heroSelectButtons = config.heroSelectButtons
	local canSelectHero = config.canSelectHero
	local requestSetHeroArchetype = config.requestSetHeroArchetype

	teamRedButton.MouseButton1Click:Connect(function()
		if not canSelectTeam() then
			return
		end

		requestSetTeam:FireServer(constants.Teams.Red)
	end)

	teamBlueButton.MouseButton1Click:Connect(function()
		if not canSelectTeam() then
			return
		end

		requestSetTeam:FireServer(constants.Teams.Blue)
	end)

	for archetypeName, button in heroSelectButtons do
		button.MouseButton1Click:Connect(function()
			if not canSelectHero() then
				return
			end

			requestSetHeroArchetype:FireServer(archetypeName)
		end)
	end
end

return HeroSelectionBindings
