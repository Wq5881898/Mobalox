local HeroHealthWatcherBindings = {}

function HeroHealthWatcherBindings.Bind(localPlayer, refreshHud)
	if localPlayer.Character then
		local humanoid = localPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.HealthChanged:Connect(refreshHud)
			humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(refreshHud)
		end
	end

	localPlayer.CharacterAdded:Connect(function(character)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.HealthChanged:Connect(refreshHud)
			humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(refreshHud)
		end
	end)
end

return HeroHealthWatcherBindings
