local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TutorialService = {}

local started = false
local stateByUserId = {}
local completionStore = nil

local function getOrCreateFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if folder and folder:IsA("Folder") then
		return folder
	end

	if folder then
		folder:Destroy()
	end

	folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function getOrCreateRemoteFunction(parent, name)
	local remote = parent:FindFirstChild(name)
	if remote and remote:IsA("RemoteFunction") then
		return remote
	end

	if remote then
		remote:Destroy()
	end

	remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function getTutorialKey(Constants, player)
	return ("tutorial:%d:v%d"):format(player.UserId, Constants.Tutorial.StateVersion or 1)
end

local function getDefaultState()
	return {
		loaded = false,
		completed = false,
		shouldAutoStart = false,
	}
end

local function applyPlayerAttributes(Constants, player, state)
	local attributes = Constants.Tutorial.PlayerAttributes
	player:SetAttribute(attributes.Completed, state.completed == true)
	player:SetAttribute(attributes.DataLoaded, state.loaded == true)
	player:SetAttribute(attributes.ShouldAutoStart, state.shouldAutoStart == true)
end

local function getPlayerState(Constants, player)
	local state = stateByUserId[player.UserId]
	if state then
		return state
	end

	state = getDefaultState()
	stateByUserId[player.UserId] = state
	applyPlayerAttributes(Constants, player, state)
	return state
end

local function loadPlayerState(Constants, player)
	local state = getPlayerState(Constants, player)

	if RunService:IsStudio() and Constants.Tutorial.StudioTreatAsFirstJoin == true then
		state.loaded = true
		state.completed = false
		state.shouldAutoStart = Constants.Tutorial and Constants.Tutorial.StudioTreatAsFirstJoin == true
		applyPlayerAttributes(Constants, player, state)
		return
	end

	if completionStore == nil then
		state.loaded = true
		state.completed = false
		state.shouldAutoStart = false
		applyPlayerAttributes(Constants, player, state)
		return
	end

	local ok, result = pcall(function()
		return completionStore:GetAsync(getTutorialKey(Constants, player))
	end)

	state.loaded = true
	if ok and type(result) == "table" and result.Completed == true then
		state.completed = true
	else
		state.completed = false
	end
	state.shouldAutoStart = Constants.Tutorial.AutoStartOnFirstJoin ~= false and state.completed == false and ok
	applyPlayerAttributes(Constants, player, state)
end

local function markCompletedInternal(Constants, player)
	local state = getPlayerState(Constants, player)
	if state.completed == true then
		state.shouldAutoStart = false
		applyPlayerAttributes(Constants, player, state)
		return true, "already_completed"
	end

	state.loaded = true
	state.completed = true
	state.shouldAutoStart = false
	applyPlayerAttributes(Constants, player, state)

	if completionStore == nil then
		return true, "local_only"
	end

	local ok, err = pcall(function()
		completionStore:UpdateAsync(getTutorialKey(Constants, player), function(previous)
			local nextState = type(previous) == "table" and previous or {}
			nextState.Completed = true
			nextState.CompletedAt = os.time()
			nextState.Version = Constants.Tutorial.StateVersion or 1
			return nextState
		end)
	end)

	if ok then
		return true, nil
	end

	warn(("[TutorialService] Failed to persist completion for %s (%d): %s")
		:format(player.Name, player.UserId, tostring(err)))
	return false, err
end

function TutorialService.MarkCompleted(Constants, player)
	if not player then
		return false, "invalid_player"
	end

	return markCompletedInternal(Constants, player)
end

function TutorialService.Start(Constants)
	if started then
		return
	end

	started = true

	local storeOk, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(Constants.Tutorial.DataStoreName)
	end)
	if storeOk then
		completionStore = storeOrErr
	else
		warn(("[TutorialService] DataStore unavailable: %s"):format(tostring(storeOrErr)))
		completionStore = nil
	end

	local remotesFolder = getOrCreateFolder(ReplicatedStorage, Constants.Remotes.FolderName)
	local requestCompleteTutorial = getOrCreateRemoteFunction(remotesFolder, Constants.Remotes.RequestCompleteTutorial)

	requestCompleteTutorial.OnServerInvoke = function(player)
		return TutorialService.MarkCompleted(Constants, player)
	end

	Players.PlayerAdded:Connect(function(player)
		local state = getDefaultState()
		stateByUserId[player.UserId] = state
		applyPlayerAttributes(Constants, player, state)
		task.spawn(loadPlayerState, Constants, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		stateByUserId[player.UserId] = nil
	end)

	for _, player in Players:GetPlayers() do
		local state = getDefaultState()
		stateByUserId[player.UserId] = state
		applyPlayerAttributes(Constants, player, state)
		task.spawn(loadPlayerState, Constants, player)
	end
end

return TutorialService
