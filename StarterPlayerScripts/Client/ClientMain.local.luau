print("Client Main started")

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")

local function resolveConstantsModule()
	local candidates = {
		sharedFolder:FindFirstChild("Constants"),
		sharedFolder:FindFirstChild("Constants.legacy"),
	}

	for _, candidate in candidates do
		if candidate and candidate:IsA("ModuleScript") then
			return candidate
		end
	end

	for _, candidate in candidates do
		if candidate then
			error(
				("Shared constants object must be a ModuleScript, but '%s' is a %s.")
					:format(candidate.Name, candidate.ClassName)
			)
		end
	end

	error("Missing Shared Constants module. Expected ModuleScript 'Constants' or 'Constants.legacy' under ReplicatedStorage.Shared.")
end

local constantsModule = resolveConstantsModule()
local Constants = require(constantsModule)

local remotes = ReplicatedStorage:WaitForChild(Constants.Remotes.FolderName)
local requestCastAbility = remotes:WaitForChild(Constants.Remotes.RequestCastAbility)
local playAbilityFx = remotes:WaitForChild(Constants.Remotes.PlayAbilityFx)

local function playProjectileFx(abilityKey, startPosition, direction)
	local visualConfig = Constants.AbilityVisuals[abilityKey]
	if not visualConfig then
		return
	end

	local fxPart = Instance.new("Part")
	fxPart.Name = visualConfig.PartName
	fxPart.Size = visualConfig.Size
	fxPart.Color = visualConfig.Color
	fxPart.Material = Enum.Material.Neon
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CFrame = CFrame.new(startPosition, startPosition + direction)
	fxPart.Parent = Workspace

	task.spawn(function()
		for _ = 1, visualConfig.StepCount do
			if not fxPart.Parent then
				return
			end

			fxPart.Position = fxPart.Position + direction * visualConfig.StepDistance
			task.wait(visualConfig.StepTime)
		end

		if fxPart.Parent then
			fxPart:Destroy()
		end
	end)
end

playAbilityFx.OnClientEvent:Connect(function(abilityKey, startPosition, direction)
	playProjectileFx(abilityKey, startPosition, direction)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent then
		return
	end

	if input.KeyCode == Enum.KeyCode.Q then
		print("Client pressed Q")
		requestCastAbility:FireServer(Constants.AbilityKeys.Q)
	end
end)
