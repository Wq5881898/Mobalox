local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MinionVisualBindings = {}

local clientVisualsFolder = nil
local visualEntries = {}
local renderConnection = nil
local folderConnections = {}
local warnedMinionVisualIssue = {}

local function warnOnce(key, message)
	if warnedMinionVisualIssue[key] then
		return
	end
	warnedMinionVisualIssue[key] = true
	warn(message)
end

local function hashString(value)
	local hash = 2166136261
	for index = 1, #value do
		hash = bit32.bxor(hash, string.byte(value, index))
		hash = (hash * 16777619) % 4294967296
	end
	return hash
end

local function hashToUnitFloat(hash, salt)
	local mixed = (hash + (salt * 1013904223)) % 4294967296
	return mixed / 4294967295
end

local function setVisualVisible(visualModel, isVisible)
	for _, descendant in ipairs(visualModel:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = isVisible and 0 or 1
		elseif descendant:IsA("Decal") or descendant:IsA("Texture") then
			descendant.Transparency = isVisible and 0 or 1
		elseif descendant:IsA("BillboardGui") or descendant:IsA("Highlight") then
			descendant.Enabled = isVisible
		end
	end
end

local function computeVisualYOffset(logicMinion, visualModel)
	local bboxCFrame, bboxSize = visualModel:GetBoundingBox()
	local visualBottomY = bboxCFrame.Position.Y - (bboxSize.Y * 0.5)
	local logicBottomY = logicMinion.Position.Y - (logicMinion.Size.Y * 0.5)
	return logicBottomY - visualBottomY
end

local function ensureClientVisualsFolder()
	if clientVisualsFolder and clientVisualsFolder.Parent then
		return clientVisualsFolder
	end

	local existing = Workspace:FindFirstChild("ClientMinionVisuals")
	if existing and existing:IsA("Folder") then
		clientVisualsFolder = existing
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "ClientMinionVisuals"
	folder.Parent = Workspace
	clientVisualsFolder = folder
	return folder
end

local function findTemplateFolder()
	local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
	local assetsMinions = assetsFolder and assetsFolder:FindFirstChild("Minions")
	if assetsMinions and assetsMinions:IsA("Folder") then
		return assetsMinions
	end

	local directFolder = ReplicatedStorage:FindFirstChild("MinionVisuals")
	if directFolder and directFolder:IsA("Folder") then
		return directFolder
	end

	return nil
end

local function getMinionVisualTemplate(teamName, minionClass)
	local templateFolder = findTemplateFolder()
	if not templateFolder then
		return nil
	end

	local candidateNames = {
		("%s%sMinionVisual"):format(tostring(teamName or ""), tostring(minionClass or "Melee")),
		("%sMinionVisual"):format(tostring(minionClass or "Melee")),
	}

	for _, candidateName in ipairs(candidateNames) do
		local template = templateFolder:FindFirstChild(candidateName)
		if template and template:IsA("Model") then
			return template
		end
	end

	return nil
end

local function getAnimationTrack(model, animationName)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local animationsFolder = model:FindFirstChild("Animations")
	local animation = animationsFolder and animationsFolder:FindFirstChild(animationName)
	if not animation or not animation:IsA("Animation") then
		local warnKey = model.Name .. ":" .. animationName .. ":missing"
		warnOnce(warnKey, ("[MinionVisual] missing animation '%s' in %s.Animations"):format(animationName, model.Name))
		return nil
	end
	if animation.AnimationId == "" or animation.AnimationId == "rbxassetid://0" then
		local warnKey = model.Name .. ":" .. animationName .. ":invalid"
		warnOnce(warnKey, ("[MinionVisual] invalid AnimationId for '%s' in %s"):format(animationName, model.Name))
		return nil
	end

	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok then
		local warnKey = model.Name .. ":" .. animationName .. ":load_failed"
		warnOnce(warnKey, ("[MinionVisual] failed to load animation '%s' in %s"):format(animationName, model.Name))
		return nil
	end

	if animationName == "Attack" then
		track.Priority = Enum.AnimationPriority.Action
		track.Looped = false
	else
		track.Priority = Enum.AnimationPriority.Movement
		track.Looped = true
	end

	return track
end

local function stopLoopTracks(entry)
	for _, name in ipairs({ "Idle", "Walk" }) do
		local track = entry.tracks[name]
		if track and track.IsPlaying then
			track:Stop(0.1)
		end
	end
end

local function playLoopTrack(entry, name)
	if entry.currentLoopTrackName == name then
		return
	end

	stopLoopTracks(entry)
	entry.currentLoopTrackName = name

	local track = entry.tracks[name]
	if track and not track.IsPlaying then
		track:Play(0.1)
		local speedScale = entry.loopSpeedScales[name] or 1
		track:AdjustSpeed(speedScale)
		local phaseRatio = entry.loopPhaseRatios[name] or 0
		if track.Length > 0 then
			track.TimePosition = math.clamp(track.Length * phaseRatio, 0, math.max(track.Length - 0.03, 0))
		end
	end
end

local function playAttackTrack(entry)
	local track = entry.tracks.Attack
	if not track then
		return
	end

	if track.IsPlaying then
		track:Stop(0)
	end
	track:Play(0.05)
	track:AdjustSpeed(entry.attackSpeedScale or 1)
end

local function destroyEntry(logicMinion)
	local entry = visualEntries[logicMinion]
	if not entry then
		return
	end

	local healthBillboard = logicMinion:FindFirstChild("MinionHealthBillboard")
	if healthBillboard and healthBillboard:IsA("BillboardGui") then
		healthBillboard.Adornee = nil
	end

	for _, track in pairs(entry.tracks) do
		if track and track.IsPlaying then
			track:Stop(0)
		end
	end

	if entry.visualModel then
		entry.visualModel:Destroy()
	end

	visualEntries[logicMinion] = nil
end

local function createEntry(logicMinion)
	if visualEntries[logicMinion] then
		return
	end
	if not logicMinion or not logicMinion:IsA("BasePart") then
		return
	end

	local minionClass = logicMinion:GetAttribute("MinionClass") or "Melee"
	local teamName = logicMinion:GetAttribute("TeamName") or "Blue"
	local template = getMinionVisualTemplate(teamName, minionClass)
	if not template then
		return
	end

	local visualModel = template:Clone()
	visualModel.Name = ("%s_Visual"):format(logicMinion.Name)
	visualModel.Parent = ensureClientVisualsFolder()
	local visualScaleMultiplier = tonumber(logicMinion:GetAttribute("VisualScaleMultiplier")) or 1
	if math.abs(visualScaleMultiplier - 1) > 0.001 then
		visualModel:ScaleTo(visualScaleMultiplier)
	end
	local variationSeed = table.concat({
		tostring(logicMinion.Name),
		tostring(logicMinion:GetAttribute("TeamName") or ""),
		tostring(logicMinion:GetAttribute("MinionClass") or ""),
		tostring(logicMinion:GetAttribute("LaneKey") or ""),
		tostring(logicMinion.Position.X),
		tostring(logicMinion.Position.Z),
	}, "|")
	local variationHash = hashString(variationSeed)

	local humanoid = visualModel:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.NameDisplayDistance = 0
		humanoid.HealthDisplayDistance = 0
	end

	local logicRef = Instance.new("ObjectValue")
	logicRef.Name = "LogicMinionRef"
	logicRef.Value = logicMinion
	logicRef.Parent = visualModel

	local primaryPart = visualModel.PrimaryPart or visualModel:FindFirstChild("HumanoidRootPart")
	if primaryPart and primaryPart:IsA("BasePart") then
		visualModel.PrimaryPart = primaryPart
	end

	for _, descendant in ipairs(visualModel:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.CanCollide = false
			descendant.CanQuery = true
			descendant.CanTouch = false
			descendant.Massless = true
			descendant.Anchored = false

			local partLogicRef = Instance.new("ObjectValue")
			partLogicRef.Name = "LogicMinionRef"
			partLogicRef.Value = logicMinion
			partLogicRef.Parent = descendant
		end
	end

	if primaryPart and primaryPart:IsA("BasePart") then
		primaryPart.Anchored = true
	else
		warnOnce(
			visualModel.Name .. ":missing_primary_part",
			("[MinionVisual] model %s has no PrimaryPart or HumanoidRootPart; animation/movement may fail")
				:format(visualModel.Name)
		)
	end
	visualModel:PivotTo(logicMinion.CFrame)
	local visualYOffset = computeVisualYOffset(logicMinion, visualModel)
	visualModel:PivotTo(logicMinion.CFrame * CFrame.new(0, visualYOffset, 0))

	local healthBillboard = logicMinion:FindFirstChild("MinionHealthBillboard")
	if healthBillboard and healthBillboard:IsA("BillboardGui") then
		local overheadAnchor = visualModel:FindFirstChild("OverheadAnchor", true)
		if overheadAnchor and overheadAnchor:IsA("Attachment") then
			healthBillboard.Adornee = overheadAnchor
		elseif primaryPart and primaryPart:IsA("BasePart") then
			healthBillboard.Adornee = primaryPart
		end
	end

	local entry = {
		logicMinion = logicMinion,
		visualModel = visualModel,
		tracks = {
			Idle = getAnimationTrack(visualModel, "Idle"),
			Walk = getAnimationTrack(visualModel, "Walk"),
			Attack = getAnimationTrack(visualModel, "Attack"),
		},
		currentLoopTrackName = nil,
		lastPosition = logicMinion.Position,
		lastAttackAt = 0,
		pendingAttackVisualAt = 0,
		visualYOffset = visualYOffset,
		lastVisible = true,
		loopPhaseRatios = {
			Idle = hashToUnitFloat(variationHash, 1) * 0.85,
			Walk = hashToUnitFloat(variationHash, 2) * 0.9,
		},
		loopSpeedScales = {
			Idle = 0.96 + (hashToUnitFloat(variationHash, 3) * 0.08),
			Walk = 0.94 + (hashToUnitFloat(variationHash, 4) * 0.12),
		},
		attackSpeedScale = 0.96 + (hashToUnitFloat(variationHash, 5) * 0.08),
		attackVisualDelay = hashToUnitFloat(variationHash, 6) * 0.08,
	}

	setVisualVisible(visualModel, true)
	visualEntries[logicMinion] = entry
	playLoopTrack(entry, "Idle")
end

local function updateEntry(entry, dt)
	local logicMinion = entry.logicMinion
	if not logicMinion or not logicMinion.Parent then
		destroyEntry(logicMinion)
		return
	end

	local visualModel = entry.visualModel
	if not visualModel or not visualModel.Parent then
		destroyEntry(logicMinion)
		return
	end

	local isVisible = logicMinion.LocalTransparencyModifier < 1
	if isVisible ~= entry.lastVisible then
		setVisualVisible(visualModel, isVisible)
		entry.lastVisible = isVisible
	end

	visualModel:PivotTo(logicMinion.CFrame * CFrame.new(0, entry.visualYOffset or 0, 0))

	local currentPosition = logicMinion.Position
	local planarDelta = Vector3.new(
		currentPosition.X - entry.lastPosition.X,
		0,
		currentPosition.Z - entry.lastPosition.Z
	)
	local planarSpeed = planarDelta.Magnitude / math.max(dt, 1 / 60)
	entry.lastPosition = currentPosition

	local attackAt = tonumber(logicMinion:GetAttribute("LastAttackAt")) or 0
	if attackAt > entry.lastAttackAt then
		entry.lastAttackAt = attackAt
		entry.pendingAttackVisualAt = os.clock() + (entry.attackVisualDelay or 0)
	end

	if entry.pendingAttackVisualAt > 0 and os.clock() >= entry.pendingAttackVisualAt then
		entry.pendingAttackVisualAt = 0
		playAttackTrack(entry)
	end

	local health = tonumber(logicMinion:GetAttribute("Health")) or 0
	local state = tostring(logicMinion:GetAttribute("State") or "")
	if health <= 0 or state == "Dead" then
		stopLoopTracks(entry)
		return
	end

	local attackWindow = (Workspace:GetServerTimeNow() - entry.lastAttackAt) <= 0.35
	if attackWindow then
		return
	end

	if planarSpeed > 0.4 or state == "Move" then
		playLoopTrack(entry, "Walk")
	else
		playLoopTrack(entry, "Idle")
	end
end

function MinionVisualBindings.Start(constants)
	local minionFolderName = constants.Minions and constants.Minions.MinionFolderName or "Minions"
	local minionFolder = Workspace:WaitForChild(minionFolderName)

	local function onChildAdded(child)
		createEntry(child)
	end

	local function onChildRemoved(child)
		destroyEntry(child)
	end

	for _, child in ipairs(minionFolder:GetChildren()) do
		createEntry(child)
	end

	table.insert(folderConnections, minionFolder.ChildAdded:Connect(onChildAdded))
	table.insert(folderConnections, minionFolder.ChildRemoved:Connect(onChildRemoved))

	renderConnection = RunService.RenderStepped:Connect(function(dt)
		for _, entry in pairs(visualEntries) do
			updateEntry(entry, dt)
		end
	end)
end

return MinionVisualBindings
