local SkillInputBindings = {}
local ReplicatedStorage = game:GetService("ReplicatedStorage")

function SkillInputBindings.BuildSkillButtons(config)
	local constants = config.constants
	local parent = config.parent
	local skillButtons = {}

	for index, abilityKey in { constants.AbilityKeys.Q, constants.AbilityKeys.E, constants.AbilityKeys.R } do
		local button = Instance.new("TextButton")
		button.Name = abilityKey .. "SkillButton"
		button.Size = UDim2.fromOffset(82, 82)
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -(16 + ((3 - index) * 94)), 1, -16)
		button.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
		button.BorderSizePixel = 0
		button.ZIndex = 5
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.TextScaled = true
		button.Font = Enum.Font.GothamBold
		button.Parent = parent

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = button

		skillButtons[abilityKey] = button
	end

	return skillButtons
end

function SkillInputBindings.CreateFxHelpers(config)
	local constants = config.constants
	local workspaceService = config.workspaceService
	local getCurrentAbilityRules = config.getCurrentAbilityRules

	local helpers = {}

	local function shouldUseUnifiedAbilityConfig()
		local featureFlags = constants and constants.FeatureFlags
		if featureFlags == nil then
			return true
		end

		return featureFlags.UseUnifiedAbilityConfig ~= false
	end

	local function getDefaultAbilityRules(abilityKey)
		if shouldUseUnifiedAbilityConfig() and constants and type(constants.GetDefaultAbilityConfig) == "function" then
			return constants.GetDefaultAbilityConfig(abilityKey)
		end

		local defaultArchetypeName = constants.Heroes and constants.Heroes.DefaultArchetype
		local defaultArchetype = defaultArchetypeName
			and constants.HeroArchetypes
			and constants.HeroArchetypes[defaultArchetypeName]
		local defaultAbilities = defaultArchetype and defaultArchetype.Abilities or constants.AbilityRules or {}
		return defaultAbilities[abilityKey]
	end

	local function getVfxRoot()
		local assetsFolder = ReplicatedStorage:FindFirstChild("Assets")
		if not assetsFolder then
			return nil
		end

		return assetsFolder:FindFirstChild("VFX")
	end

	local vfxLookupWarnings = {}

	local function warnMissingVfx(archetypeName, templateName, reason, folder)
		local key = tostring(archetypeName) .. ":" .. tostring(templateName) .. ":" .. tostring(reason)
		if vfxLookupWarnings[key] then
			return
		end
		vfxLookupWarnings[key] = true
		local available = "-"
		if folder then
			local names = {}
			for _, child in folder:GetChildren() do
				table.insert(names, child.Name)
			end
			table.sort(names)
			available = #names > 0 and table.concat(names, ", ") or "-"
		end
		warn(("[VFX] Missing template archetype=%s template=%s reason=%s available=%s")
			:format(tostring(archetypeName), tostring(templateName), tostring(reason), tostring(available)))
	end

	local function findVfxTemplate(archetypeName, templateName)
		if not templateName or templateName == "" then
			return nil
		end

		local vfxRoot = getVfxRoot()
		if not vfxRoot then
			warnMissingVfx(archetypeName, templateName, "missing_vfx_root", nil)
			return nil
		end

		local archetypeFolder = archetypeName and vfxRoot:FindFirstChild(archetypeName)
		if archetypeFolder then
			local archetypeTemplate = archetypeFolder:FindFirstChild(templateName)
			if archetypeTemplate then
				return archetypeTemplate
			end
			if archetypeName == "DeadMage" then
				local aliases = {
					DeadMageQFx = "QSkillFx",
					DeadMageEFx = "ESkillFx",
					DeadMageRFx = "RSkillFx",
				}
				local aliasName = aliases[templateName]
				if aliasName then
					local aliasTemplate = archetypeFolder:FindFirstChild(aliasName)
					if aliasTemplate then
						return aliasTemplate
					end
				end
			elseif archetypeName == "OrcHealer" then
				local aliases = {
					OrcHealerQSkillFx = "QSkillFx",
					OrcHealerESkillFx = "ESkillFx",
					OrcHealerRSkillFx = "RSkillFx",
				}
				local aliasName = aliases[templateName]
				if aliasName then
					local aliasTemplate = archetypeFolder:FindFirstChild(aliasName)
					if aliasTemplate then
						return aliasTemplate
					end
				end
			end
			warnMissingVfx(archetypeName, templateName, "not_found_in_archetype_folder", archetypeFolder)
		else
			warnMissingVfx(archetypeName, templateName, "missing_archetype_folder", vfxRoot)
		end

		local sharedTemplate = vfxRoot:FindFirstChild(templateName)
		if sharedTemplate then
			return sharedTemplate
		end

		return nil
	end

	local function getFxPivot(instance)
		if instance:IsA("BasePart") then
			return instance.CFrame
		end
		if instance:IsA("Model") then
			return instance:GetPivot()
		end
		return nil
	end

	local function setFxTransform(instance, position, direction)
		local facing = direction.Magnitude <= 0.01 and Vector3.new(0, 0, -1) or direction.Unit
		local targetCFrame = CFrame.new(position, position + facing)
		if instance:IsA("BasePart") then
			instance.CFrame = targetCFrame
			return
		end
		if instance:IsA("Model") then
			local currentPivot = instance:GetPivot()
			local offset = currentPivot:ToObjectSpace(targetCFrame)
			instance:PivotTo(targetCFrame * offset)
		end
	end

	local function spawnTemplateProjectile(template, name, startPosition, direction)
		if not template then
			return nil
		end

		local clone = template:Clone()
		clone.Name = name
		if clone:IsA("BasePart") then
			clone.Anchored = true
			clone.CanCollide = false
			clone.CanTouch = false
			clone.CanQuery = false
		end
		clone.Parent = workspaceService
		setFxTransform(clone, startPosition, direction)
		return clone
	end

	local function emitTemplateParticles(instance)
		for _, descendant in instance:GetDescendants() do
			if descendant:IsA("ParticleEmitter") then
				local emitCount = descendant:GetAttribute("EmitCount")
				if typeof(emitCount) ~= "number" then
					emitCount = 12
				end
				descendant:Emit(emitCount)
			end
		end
	end

	function helpers.playProjectileFx(abilityKey, startPosition, direction, fxTag, endPosition)
		local abilityRules = getCurrentAbilityRules(abilityKey) or getDefaultAbilityRules(abilityKey)
		local visualConfig = (abilityRules and abilityRules.Visual)
			or (constants.AbilityVisuals and constants.AbilityVisuals[abilityKey])
		local resolvedFxTag = tostring(fxTag or (visualConfig and visualConfig.PartName) or "")
		if resolvedFxTag == "DeadMageQFx" then
			warn(("[VFX] DeadMage projectile client-recv ability=%s fxTag=%s"):format(tostring(abilityKey), resolvedFxTag))
		elseif resolvedFxTag == "OrcHealerQSkillFx" or resolvedFxTag == "OrcHealerESkillFx" then
			warn(("[VFX] OrcHealer projectile client-recv ability=%s fxTag=%s"):format(tostring(abilityKey), resolvedFxTag))
		end
		if not visualConfig and resolvedFxTag == "" then
			return
		end

		local isElfArcherProjectile = string.find(resolvedFxTag, "ElfArcher", 1, true) ~= nil
			or resolvedFxTag == "ElfArcherRRelease"
		if isElfArcherProjectile and resolvedFxTag ~= "ElfArcherRRelease" then
			local function spawnElfArrow(flightDirection, nameSuffix)
				local projectile = Instance.new("Part")
				projectile.Name = (resolvedFxTag ~= "" and resolvedFxTag or "ElfArcherArrowFx") .. (nameSuffix or "")
				projectile.Anchored = true
				projectile.CanCollide = false
				projectile.CanTouch = false
				projectile.CanQuery = false
				projectile.Material = Enum.Material.Neon
				projectile.Color = (visualConfig and visualConfig.Color) or Color3.fromRGB(120, 220, 255)
				projectile.Size = Vector3.new(0.4, 0.4, 4.6)
				projectile.CFrame = CFrame.new(startPosition, startPosition + flightDirection)
				projectile.Parent = workspaceService

				task.spawn(function()
					local stepCount = (visualConfig and visualConfig.StepCount) or 8
					local stepDistance = (visualConfig and visualConfig.StepDistance) or 3.2
					local stepTime = (visualConfig and visualConfig.StepTime) or 0.02
					for _ = 1, stepCount do
						if not projectile.Parent then
							return
						end
						projectile.Position += flightDirection * stepDistance
						projectile.CFrame = CFrame.new(projectile.Position, projectile.Position + flightDirection)
						task.wait(stepTime)
					end

					if projectile.Parent then
						projectile:Destroy()
					end
				end)
			end

			if resolvedFxTag == "ElfArcherEFx" then
				local forwardPlanar = Vector3.new(direction.X, 0, direction.Z)
				if forwardPlanar.Magnitude <= 0.01 then
					forwardPlanar = Vector3.new(0, 0, -1)
				else
					forwardPlanar = forwardPlanar.Unit
				end

				local spreadAngles = { -30, -15, 0, 15, 30 }
				for _, degrees in spreadAngles do
					local radians = math.rad(degrees)
					local rotatedPlanar = CFrame.fromAxisAngle(Vector3.new(0, 1, 0), radians):VectorToWorldSpace(forwardPlanar)
					local flightDirection = Vector3.new(rotatedPlanar.X, direction.Y, rotatedPlanar.Z).Unit
					spawnElfArrow(flightDirection, "_" .. tostring(degrees))
				end
			else
				spawnElfArrow(direction, "")
			end
			return
		end

		if resolvedFxTag == "ElfArcherRRelease" then
			local slashLength = 26
			local slash = Instance.new("Part")
			slash.Name = "ElfArcherRReleaseFx"
			slash.Anchored = true
			slash.CanCollide = false
			slash.CanTouch = false
			slash.CanQuery = false
			slash.Material = Enum.Material.Neon
			slash.Color = Color3.fromRGB(255, 70, 70)
			slash.Transparency = 0.06
			slash.Size = Vector3.new(0.8, 3.4, slashLength)
			slash.CFrame = CFrame.lookAt(startPosition, startPosition + direction) * CFrame.new(0, 0, -slashLength * 0.5)
			slash.Parent = workspaceService

			task.delay(0.2, function()
				if slash.Parent then
					slash:Destroy()
				end
			end)
			return
		end

		if abilityRules and abilityRules.Type == constants.AbilityTypes.FacingConeAoe then
			local radius = math.max(tonumber(abilityRules.CastRange) or 14, 1)
			local coneAngle = math.max(tonumber(abilityRules.ConeAngle) or 45, 5)
			local halfAngle = math.rad(coneAngle * 0.5)
			local segmentCount = 9
			local sectorFolder = Instance.new("Folder")
			sectorFolder.Name = "FacingConeFx"
			sectorFolder.Parent = workspaceService

			local baseY = startPosition.Y + 0.18
			local forward = Vector3.new(direction.X, 0, direction.Z)
			if forward.Magnitude <= 0.01 then
				forward = Vector3.new(0, 0, -1)
			else
				forward = forward.Unit
			end
			local baseAngle = math.atan2(forward.X, forward.Z)
			for index = 0, segmentCount - 1 do
				local alpha = (segmentCount <= 1) and 0.5 or (index / (segmentCount - 1))
				local angleOffset = -halfAngle + (halfAngle * 2 * alpha)
				local segmentAngle = baseAngle + angleOffset
				local segmentDirection = Vector3.new(math.sin(segmentAngle), 0, math.cos(segmentAngle))
				local segmentLength = radius
				local segmentThickness = math.max(radius * 0.12, 1.6)

				local segment = Instance.new("Part")
				segment.Name = "FacingConeFxSegment"
				segment.Anchored = true
				segment.CanCollide = false
				segment.CanTouch = false
				segment.CanQuery = false
				segment.Material = Enum.Material.Neon
				segment.Color = Color3.fromRGB(255, 220, 70)
				segment.Transparency = 0.35
				segment.Size = Vector3.new(segmentThickness, 0.25, segmentLength)
				segment.CFrame = CFrame.lookAt(
					Vector3.new(startPosition.X, baseY, startPosition.Z),
					Vector3.new(startPosition.X, baseY, startPosition.Z) + segmentDirection
				) * CFrame.new(0, 0, -segmentLength * 0.5)
				segment.Parent = sectorFolder
			end

			task.delay(0.25, function()
				if sectorFolder.Parent then
					sectorFolder:Destroy()
				end
			end)
			return
		end

		if abilityRules and abilityRules.Type == constants.AbilityTypes.SelfCenteredAoeHeal then
			local radius = math.max(tonumber(abilityRules.Radius) or 14, 1)
			local pulse = Instance.new("Part")
			pulse.Name = abilityKey .. "SelfHealPulseFx"
			pulse.Shape = Enum.PartType.Cylinder
			pulse.Anchored = true
			pulse.CanCollide = false
			pulse.CanTouch = false
			pulse.CanQuery = false
			pulse.Material = Enum.Material.Neon
			pulse.Color = abilityRules.ImpactColor or abilityRules.ButtonColor or Color3.fromRGB(110, 255, 170)
			pulse.Transparency = 0.2
			pulse.Size = Vector3.new(0.35, radius * 2, radius * 2)
			pulse.CFrame = CFrame.new(startPosition + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90))
			pulse.Parent = workspaceService

			task.delay(0.28, function()
				if pulse.Parent then
					pulse:Destroy()
				end
			end)
			return
		end

		if abilityRules and abilityRules.Type == constants.AbilityTypes.Channeling and abilityRules.RequireTarget == false then
			local pulse = Instance.new("Part")
			pulse.Name = abilityKey .. "ChannelHealFx"
			pulse.Shape = Enum.PartType.Ball
			pulse.Anchored = true
			pulse.CanCollide = false
			pulse.CanTouch = false
			pulse.CanQuery = false
			pulse.Material = Enum.Material.Neon
			pulse.Color = (visualConfig and visualConfig.Color) or Color3.fromRGB(60, 255, 120)
			pulse.Transparency = 0.18
			pulse.Size = (visualConfig and visualConfig.Size) or Vector3.new(4.5, 4.5, 4.5)
			pulse.CFrame = CFrame.new(startPosition)
			pulse.Parent = workspaceService

			task.delay(0.25, function()
				if pulse.Parent then
					pulse:Destroy()
				end
			end)
			return
		end

		if visualConfig.PartName == "AssassinRFx" then
			local slashLength = math.max((visualConfig.StepDistance or 3.4) * (visualConfig.StepCount or 4) * 1.8, 18)
			local slash = Instance.new("Part")
			slash.Name = "AssassinRSlashFx"
			slash.Anchored = true
			slash.CanCollide = false
			slash.CanTouch = false
			slash.CanQuery = false
			slash.Material = Enum.Material.Neon
			slash.Color = Color3.fromRGB(255, 70, 70)
			slash.Transparency = 0.08
			slash.Size = Vector3.new(1.0, 4.8, slashLength)
			slash.CFrame = CFrame.lookAt(startPosition, startPosition + direction) * CFrame.new(0, 0, -slashLength * 0.5)
			slash.Parent = workspaceService

			task.delay(0.18, function()
				if slash.Parent then
					slash:Destroy()
				end
			end)
			return
		end

		local templateArchetype = nil
		if resolvedFxTag == "QSkillFx" or resolvedFxTag == "QSkillHit" or resolvedFxTag == "ESkillFx" or resolvedFxTag == "RSkillIndicator" or resolvedFxTag == "RSkillImpact" then
			templateArchetype = "HumMage"
		elseif resolvedFxTag == "DeadMageQFx" or resolvedFxTag == "DeadMageEFx" or resolvedFxTag == "DeadMageRFx" then
			templateArchetype = "DeadMage"
		elseif resolvedFxTag == "OrcHealerQSkillFx" or resolvedFxTag == "OrcHealerESkillFx" then
			templateArchetype = "OrcHealer"
		end
		local projectileTemplate = templateArchetype and findVfxTemplate(templateArchetype, resolvedFxTag) or nil
		if projectileTemplate then
			if templateArchetype == "DeadMage" then
				warn(("[VFX] DeadMage projectile template hit fxTag=%s template=%s"):format(tostring(resolvedFxTag), projectileTemplate.Name))
			elseif templateArchetype == "OrcHealer" then
				warn(("[VFX] OrcHealer projectile template hit fxTag=%s template=%s"):format(tostring(resolvedFxTag), projectileTemplate.Name))
			end
			local fxInstance = spawnTemplateProjectile(projectileTemplate, resolvedFxTag, startPosition, direction)
			if not fxInstance then
				return
			end
			task.spawn(function()
				local travelDistance = nil
				if typeof(endPosition) == "Vector3" then
					travelDistance = (endPosition - startPosition).Magnitude
				end
				local traveled = 0
				local maxSteps = visualConfig.StepCount or 1
				for _ = 1, maxSteps do
					if not fxInstance.Parent then
						return
					end

					local currentPivot = getFxPivot(fxInstance)
					if not currentPivot then
						return
					end
					local moveDistance = visualConfig.StepDistance
					if travelDistance then
						if traveled >= travelDistance then
							break
						end
						moveDistance = math.min(moveDistance, travelDistance - traveled)
					end
					local nextPosition = currentPivot.Position + direction * moveDistance
					setFxTransform(fxInstance, nextPosition, direction)
					traveled += moveDistance
					task.wait(visualConfig.StepTime)
				end

				if fxInstance.Parent then
					fxInstance:Destroy()
				end
			end)
			return
		end

		if templateArchetype == "DeadMage" then
			warn(("[VFX] DeadMage projectile fallback fxTag=%s"):format(tostring(resolvedFxTag)))
		elseif templateArchetype == "OrcHealer" then
			warn(("[VFX] OrcHealer projectile fallback fxTag=%s"):format(tostring(resolvedFxTag)))
		end

		local fxPart = Instance.new("Part")
		fxPart.Name = visualConfig.PartName
		fxPart.Size = visualConfig.Size
		fxPart.Color = visualConfig.Color
		fxPart.Material = Enum.Material.Neon
		fxPart.Anchored = true
		fxPart.CanCollide = false
		fxPart.CFrame = CFrame.new(startPosition, startPosition + direction)
		fxPart.Parent = workspaceService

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

	function helpers.playGroundImpactFx(abilityKey, targetPosition, fxTag, attachTarget, attachDuration)
		local abilityRules = getCurrentAbilityRules(abilityKey) or getDefaultAbilityRules(abilityKey)
		if not abilityRules then
			if typeof(fxTag) ~= "string" or fxTag == "" then
				return
			end
		end

		local resolvedFxTag = tostring(fxTag or "")
		if resolvedFxTag == "DeadMageQFx" or resolvedFxTag == "DeadMageEFx" or resolvedFxTag == "DeadMageRFx" then
			warn(("[VFX] DeadMage impact client-recv ability=%s fxTag=%s"):format(tostring(abilityKey), resolvedFxTag))
		elseif resolvedFxTag == "OrcHealerQSkillFx" or resolvedFxTag == "OrcHealerRSkillFx" then
			warn(("[VFX] OrcHealer impact client-recv ability=%s fxTag=%s"):format(tostring(abilityKey), resolvedFxTag))
		end
		local templateArchetype = nil
		if resolvedFxTag == "QSkillFx" or resolvedFxTag == "QSkillHit" or resolvedFxTag == "ESkillFx" or resolvedFxTag == "RSkillIndicator" or resolvedFxTag == "RSkillImpact" then
			templateArchetype = "HumMage"
		elseif resolvedFxTag == "DeadMageQFx" or resolvedFxTag == "DeadMageEFx" or resolvedFxTag == "DeadMageRFx" then
			templateArchetype = "DeadMage"
		elseif resolvedFxTag == "OrcHealerQSkillFx" or resolvedFxTag == "OrcHealerRSkillFx" then
			templateArchetype = "OrcHealer"
		end
		local impactTemplate = templateArchetype and findVfxTemplate(templateArchetype, resolvedFxTag) or nil
		if impactTemplate and typeof(targetPosition) == "Vector3" then
			if templateArchetype == "DeadMage" then
				warn(("[VFX] DeadMage impact template hit fxTag=%s template=%s"):format(tostring(resolvedFxTag), impactTemplate.Name))
			elseif templateArchetype == "OrcHealer" then
				warn(("[VFX] OrcHealer impact template hit fxTag=%s template=%s"):format(tostring(resolvedFxTag), impactTemplate.Name))
			end
			local impactInstance = impactTemplate:Clone()
			impactInstance.Name = resolvedFxTag
			if impactInstance:IsA("BasePart") then
				impactInstance.Anchored = true
				impactInstance.CanCollide = false
				impactInstance.CanTouch = false
				impactInstance.CanQuery = false
				impactInstance.CFrame = CFrame.new(targetPosition)
				if resolvedFxTag == "RSkillIndicator" then
					impactInstance.CFrame = impactInstance.CFrame * CFrame.Angles(0, 0, math.rad(90))
				end
			elseif impactInstance:IsA("Model") then
				local currentPivot = impactInstance:GetPivot()
				local pivot = CFrame.new(targetPosition) * currentPivot.Rotation
				if resolvedFxTag == "RSkillIndicator" then
					pivot = pivot * CFrame.Angles(0, 0, math.rad(90))
				end
				impactInstance:PivotTo(pivot)
			end
			impactInstance.Parent = workspaceService
			if resolvedFxTag ~= "RSkillIndicator" and resolvedFxTag ~= "DeadMageQFx" and resolvedFxTag ~= "DeadMageEFx" then
				emitTemplateParticles(impactInstance)
			end
			local lifetime = 0.35
			if resolvedFxTag == "RSkillIndicator" then
				lifetime = abilityRules.DelayTime or 1.0
			elseif resolvedFxTag == "DeadMageQFx" then
				lifetime = math.max(tonumber(attachDuration) or 0, 0.1)
			elseif resolvedFxTag == "DeadMageEFx" then
				lifetime = math.max(tonumber(attachDuration) or 0, 0.1)
			elseif resolvedFxTag == "OrcHealerQSkillFx" then
				lifetime = math.max(tonumber(attachDuration) or 0, 0.1)
			elseif resolvedFxTag == "OrcHealerRSkillFx" then
				lifetime = 0.7
			end
			if (resolvedFxTag == "DeadMageQFx" or resolvedFxTag == "DeadMageEFx" or resolvedFxTag == "OrcHealerQSkillFx") and typeof(attachTarget) == "Instance" then
				local followConnection = nil
				local emergeTweenState = nil
				local function setImpactWorldPosition(instance, worldPosition)
					if instance:IsA("BasePart") then
						instance.CFrame = CFrame.new(worldPosition)
					elseif instance:IsA("Model") then
						local currentPivot = instance:GetPivot()
						instance:PivotTo(CFrame.new(worldPosition) * currentPivot.Rotation)
					end
				end
				local function resolveAttachPositionAndAliveState(targetInstance, effectTag)
					if not targetInstance or not targetInstance.Parent then
						return nil, false
					end

					if targetInstance:IsA("Model") then
						local humanoid = targetInstance:FindFirstChildOfClass("Humanoid")
						if humanoid and humanoid.Health <= 0 then
							return nil, false
						end
						local healthValue = targetInstance:GetAttribute("Health")
						if typeof(healthValue) == "number" and healthValue <= 0 then
							return nil, false
						end

						local head = targetInstance:FindFirstChild("Head")
						local root = targetInstance:FindFirstChild("HumanoidRootPart")
						if effectTag == "DeadMageEFx" then
							if root and root:IsA("BasePart") then
								local feetOffset = math.max(root.Size.Y * 0.5, 1.5) - 1.35
								return root.Position - Vector3.new(0, feetOffset, 0), true
							end
							if head and head:IsA("BasePart") then
								return head.Position - Vector3.new(0, math.max(head.Size.Y * 1.75, 2.8), 0), true
							end
							return targetInstance:GetPivot().Position - Vector3.new(0, 2.2, 0), true
						end
						if effectTag == "OrcHealerQSkillFx" then
							if root and root:IsA("BasePart") then
								return root.Position + Vector3.new(0, 1.2, 0), true
							end
							if head and head:IsA("BasePart") then
								return head.Position + Vector3.new(0, 0.4, 0), true
							end
							return targetInstance:GetPivot().Position + Vector3.new(0, 1.4, 0), true
						end

						if head and head:IsA("BasePart") then
							local headTopOffset = math.max(head.Size.Y * 0.5, 0.5) + 0.9
							return head.Position + Vector3.new(0, headTopOffset, 0), true
						end
						if root and root:IsA("BasePart") then
							return root.Position + Vector3.new(0, 3.2, 0), true
						end
						return targetInstance:GetPivot().Position + Vector3.new(0, 3.0, 0), true
					end

					if targetInstance:IsA("BasePart") then
						local healthValue = targetInstance:GetAttribute("Health")
						if typeof(healthValue) == "number" and healthValue <= 0 then
							return nil, false
						end
						if effectTag == "DeadMageEFx" then
							if targetInstance:GetAttribute("IsEnemyHero") == true then
								return targetInstance.Position + Vector3.new(0, 0.15, 0), true
							end
							local halfHeight = math.max(targetInstance.Size.Y * 0.5, 0.8)
							return targetInstance.Position - Vector3.new(0, halfHeight - 0.15, 0), true
						end
						if effectTag == "OrcHealerQSkillFx" then
							return targetInstance.Position + Vector3.new(0, 1.0, 0), true
						end
						local halfHeight = math.max(targetInstance.Size.Y * 0.5, 0.8)
						local headTopOffset = halfHeight + 2.0
						return targetInstance.Position + Vector3.new(0, headTopOffset, 0), true
					end

					return nil, false
				end

				if resolvedFxTag == "DeadMageEFx" then
					local initialPosition, initialAlive = resolveAttachPositionAndAliveState(attachTarget, resolvedFxTag)
					if initialAlive and initialPosition then
						emergeTweenState = {
							startedAt = tick(),
							startPosition = initialPosition + Vector3.new(0, -5, 0),
							duration = 0.18,
						}
						setImpactWorldPosition(impactInstance, emergeTweenState.startPosition)
					end
				end

				followConnection = game:GetService("RunService").Heartbeat:Connect(function()
					if not impactInstance.Parent then
						if followConnection then
							followConnection:Disconnect()
						end
						return
					end
					local followPosition, isAlive = resolveAttachPositionAndAliveState(attachTarget, resolvedFxTag)
					if not isAlive then
						if followConnection then
							followConnection:Disconnect()
						end
						if impactInstance.Parent then
							impactInstance:Destroy()
						end
						return
					end
					if followPosition then
						if resolvedFxTag == "DeadMageEFx" and emergeTweenState then
							local elapsed = tick() - emergeTweenState.startedAt
							local alpha = math.clamp(elapsed / emergeTweenState.duration, 0, 1)
							local animatedPosition = emergeTweenState.startPosition:Lerp(followPosition, alpha)
							setImpactWorldPosition(impactInstance, animatedPosition)
							if alpha >= 1 then
								emergeTweenState = nil
							end
						else
							setImpactWorldPosition(impactInstance, followPosition)
						end
					end
				end)
				task.delay(lifetime, function()
					if followConnection then
						followConnection:Disconnect()
					end
				end)
			end
			task.delay(lifetime, function()
				if impactInstance.Parent then
					impactInstance:Destroy()
				end
			end)
			return
		end

		if abilityRules.Type == constants.AbilityTypes.AoeStun then
			local impactPart = Instance.new("Part")
			impactPart.Name = abilityKey .. "AoeStunFx"
			impactPart.Shape = Enum.PartType.Cylinder
			impactPart.Size = Vector3.new(
				constants.Targeting.GroundIndicatorThickness * 1.8,
				(abilityRules.Radius or 12) * 2,
				(abilityRules.Radius or 12) * 2
			)
			impactPart.Material = Enum.Material.Neon
			impactPart.Color = abilityRules.ButtonColor or Color3.fromRGB(255, 210, 90)
			impactPart.Transparency = 0.15
			impactPart.Anchored = true
			impactPart.CanCollide = false
			impactPart.CanTouch = false
			impactPart.CanQuery = false
			impactPart.CFrame = CFrame.new(targetPosition + Vector3.new(0, constants.Targeting.GroundIndicatorYOffset, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			impactPart.Parent = workspaceService

			task.delay(0.25, function()
				if impactPart.Parent then
					impactPart:Destroy()
				end
			end)
			return
		end

		local delayTime = abilityRules.DelayTime or 1.0

		local fallingDisk = Instance.new("Part")
		fallingDisk.Name = abilityKey .. "GroundFallFx"
		fallingDisk.Shape = Enum.PartType.Cylinder
		fallingDisk.Size = Vector3.new(
			constants.Targeting.GroundIndicatorThickness * 2.5,
			(abilityRules.Radius or 12) * 1.5,
			(abilityRules.Radius or 12) * 1.5
		)
		fallingDisk.Material = Enum.Material.Neon
		fallingDisk.Color = abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255)
		fallingDisk.Transparency = 0.15
		fallingDisk.Anchored = true
		fallingDisk.CanCollide = false
		fallingDisk.CanTouch = false
		fallingDisk.CanQuery = false
		fallingDisk.CFrame = CFrame.new(targetPosition + Vector3.new(0, 30, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		fallingDisk.Parent = workspaceService

		task.spawn(function()
			local stepCount = math.max(math.floor(delayTime / 0.03), 1)
			for index = 1, stepCount do
				if not fallingDisk.Parent then
					return
				end

				local alpha = index / stepCount
				local currentY = targetPosition.Y + (30 * (1 - alpha)) + constants.Targeting.GroundIndicatorYOffset
				fallingDisk.CFrame = CFrame.new(Vector3.new(targetPosition.X, currentY, targetPosition.Z))
					* CFrame.Angles(0, 0, math.rad(90))
				task.wait(0.03)
			end

			if fallingDisk.Parent then
				fallingDisk:Destroy()
			end
		end)

		task.delay(delayTime, function()
			local impactPart = Instance.new("Part")
			impactPart.Name = abilityKey .. "GroundImpactFx"
			impactPart.Shape = Enum.PartType.Cylinder
			impactPart.Size = Vector3.new(
				constants.Targeting.GroundIndicatorThickness * 1.5,
				(abilityRules.Radius or 12) * 2,
				(abilityRules.Radius or 12) * 2
			)
			impactPart.Material = Enum.Material.Neon
			impactPart.Color = abilityRules.ImpactColor or Color3.fromRGB(255, 220, 140)
			impactPart.Transparency = 0.2
			impactPart.Anchored = true
			impactPart.CanCollide = false
			impactPart.CanTouch = false
			impactPart.CanQuery = false
			impactPart.CFrame = CFrame.new(targetPosition + Vector3.new(0, constants.Targeting.GroundIndicatorYOffset, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			impactPart.Parent = workspaceService

			task.delay(0.3, function()
				if impactPart.Parent then
					impactPart:Destroy()
				end
			end)
		end)
	end

	function helpers.playBasicAttackFx(startPosition, targetPosition, attackStyle, sourceArchetype)
		local combatFxConfig = constants.CombatFx.BasicAttack
		if typeof(startPosition) ~= "Vector3" or typeof(targetPosition) ~= "Vector3" then
			return
		end

		local direction = targetPosition - startPosition
		local distance = direction.Magnitude
		if distance <= 0.05 then
			return
		end

		if attackStyle == constants.AttackStyles.Ranged then
			local isElfArcherAttack = tostring(sourceArchetype or "") == "ElfArcher"
			local projectile = nil
			local sourceArchetypeName = tostring(sourceArchetype or "")
			if sourceArchetypeName == "DeadMage" then
				warn("[VFX] DeadMage basic attack client-recv")
			end
			if sourceArchetypeName == "HumMage" or sourceArchetypeName == "DeadMage" then
				local projectileTemplate = findVfxTemplate(sourceArchetypeName, sourceArchetypeName == "HumMage" and "HumMageBasicAttack" or "DeadMageBasicAttack")
				if projectileTemplate then
					if sourceArchetypeName == "DeadMage" then
						warn(("[VFX] DeadMage basic attack template hit template=%s"):format(projectileTemplate.Name))
					end
					projectile = spawnTemplateProjectile(
						projectileTemplate,
						"BasicAttackProjectileFx",
						startPosition,
						direction
					)
				end
			end

			if not projectile then
				if sourceArchetypeName == "DeadMage" then
					warn("[VFX] DeadMage basic attack fallback")
				end
				projectile = Instance.new("Part")
				projectile.Name = "BasicAttackProjectileFx"
				projectile.Anchored = true
				projectile.CanCollide = false
				projectile.CanTouch = false
				projectile.CanQuery = false
				projectile.Material = Enum.Material.Neon
				projectile.Color = combatFxConfig.BeamColor
				if isElfArcherAttack then
					projectile.Size = Vector3.new(0.4, 0.4, 4.8)
				else
					projectile.Shape = Enum.PartType.Ball
					projectile.Size = combatFxConfig.ProjectileSize
				end
				projectile.Position = startPosition
				projectile.CFrame = CFrame.new(startPosition, targetPosition)
				projectile.Parent = workspaceService
			end

			task.spawn(function()
				local traveled = 0
				local directionUnit = direction.Unit
				local stepTime = 0.02
				local stepDistance = combatFxConfig.ProjectileSpeed * stepTime
				while projectile.Parent and traveled < distance do
					local moveDistance = math.min(stepDistance, distance - traveled)
					local currentPivot = getFxPivot(projectile)
					if not currentPivot then
						return
					end
					local nextPosition = currentPivot.Position + directionUnit * moveDistance
					setFxTransform(projectile, nextPosition, directionUnit)
					traveled += moveDistance
					task.wait(stepTime)
				end

				if projectile.Parent then
					projectile:Destroy()
				end
			end)
		else
			local heightOffset = combatFxConfig.MeleeHeightOffset or 2
			local meleeStart = startPosition + Vector3.new(0, heightOffset, 0)
			local planarDirection = Vector3.new(direction.X, 0, direction.Z)
			if planarDirection.Magnitude <= 0.05 then
				planarDirection = Vector3.zAxis * -1
			else
				planarDirection = planarDirection.Unit
			end

			local slashLength = math.min(distance, combatFxConfig.MeleeSlashLength or 5)
			local slashEnd = meleeStart + planarDirection * slashLength

			local meleeSlash = Instance.new("Part")
			meleeSlash.Name = "BasicAttackMeleeFx"
			meleeSlash.Anchored = true
			meleeSlash.CanCollide = false
			meleeSlash.CanTouch = false
			meleeSlash.CanQuery = false
			meleeSlash.Material = Enum.Material.Neon
			meleeSlash.Color = combatFxConfig.MeleeColor
			meleeSlash.Transparency = 0.08
			meleeSlash.Size = Vector3.new(
				combatFxConfig.MeleeBeamThickness,
				combatFxConfig.MeleeSlashHeight or 4.2,
				slashLength
			)
			meleeSlash.CFrame = CFrame.lookAt(meleeStart, slashEnd) * CFrame.new(0, 0, -slashLength * 0.5)
			meleeSlash.Parent = workspaceService

			task.delay(combatFxConfig.MeleeDuration, function()
				if meleeSlash.Parent then
					meleeSlash:Destroy()
				end
			end)
		end

		local impact = Instance.new("Part")
		impact.Name = "BasicAttackImpactFx"
		impact.Shape = Enum.PartType.Ball
		impact.Anchored = true
		impact.CanCollide = false
		impact.CanTouch = false
		impact.CanQuery = false
		impact.Material = Enum.Material.Neon
		impact.Color = combatFxConfig.ImpactColor
		impact.Size = Vector3.new(combatFxConfig.ImpactSize, combatFxConfig.ImpactSize, combatFxConfig.ImpactSize)
		impact.Position = targetPosition
		impact.Parent = workspaceService

		task.delay(combatFxConfig.ImpactDuration, function()
			if impact.Parent then
				impact:Destroy()
			end
		end)
	end

	return helpers
end

function SkillInputBindings.BindFx(config)
	local playAbilityFx = config.playAbilityFx
	local playCombatFx = config.playCombatFx
	local playProjectileFx = config.playProjectileFx
	local playGroundImpactFx = config.playGroundImpactFx
	local playBasicAttackFx = config.playBasicAttackFx

	playAbilityFx.OnClientEvent:Connect(function(abilityKey, startPosition, direction, fxTag, endPosition, extraTarget, extraDuration)
		if typeof(direction) == "Vector3" then
			playProjectileFx(abilityKey, startPosition, direction, fxTag, endPosition)
		elseif typeof(startPosition) == "Vector3" then
			playGroundImpactFx(abilityKey, startPosition, fxTag, extraTarget, extraDuration)
		end
	end)

	playCombatFx.OnClientEvent:Connect(function(effectType, startPosition, targetPosition, attackStyle, sourceArchetype)
		if effectType == "BasicAttack" then
			playBasicAttackFx(startPosition, targetPosition, attackStyle, sourceArchetype)
		end
	end)
end

function SkillInputBindings.CreateGroundTargetingHelpers(config)
	local constants = config.constants
	local workspaceService = config.workspaceService
	local localPlayer = config.localPlayer
	local userInputService = config.userInputService
	local mouse = config.mouse
	local requestCastAbility = config.requestCastAbility
	local preserveMovementIfRecent = config.preserveMovementIfRecent
	local playAbilityAnimation = config.playAbilityAnimation
	local getCurrentAbilityRules = config.getCurrentAbilityRules
	local isAbilityReadyLocally = config.isAbilityReadyLocally
	local isMatchEnded = config.isMatchEnded
	local getGroundTargetIndicator = config.getGroundTargetIndicator
	local setGroundTargetIndicator = config.setGroundTargetIndicator
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local setActiveGroundTargetAbilityKey = config.setActiveGroundTargetAbilityKey
	local getActiveSkillTouchInput = config.getActiveSkillTouchInput
	local setActiveSkillTouchInput = config.setActiveSkillTouchInput
	local getIsTouchGroundTargeting = config.getIsTouchGroundTargeting
	local setIsTouchGroundTargeting = config.setIsTouchGroundTargeting
	local basicAttackButton = config.basicAttackButton
	local cycleTargetButton = config.cycleTargetButton
	local recallButton = config.recallButton
	local infoToggleButton = config.infoToggleButton
	local visionToggleButton = config.visionToggleButton
	local skillButtons = config.skillButtons
	local getExtraRaycastFilter = config.getExtraRaycastFilter

	local helpers = {}

	function helpers.clearGroundTargetIndicator()
		local indicator = getGroundTargetIndicator()
		if indicator and indicator.Parent then
			indicator:Destroy()
		end
		setGroundTargetIndicator(nil)
	end

	function helpers.getGroundTargetRootPart()
		local character = localPlayer.Character
		return character and character:FindFirstChild("HumanoidRootPart") or nil
	end

	function helpers.getGroundTargetPositionFromScreen(screenPosition)
		local camera = workspaceService.CurrentCamera
		if not camera then
			return nil
		end

		local ray = camera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
		local rootPart = helpers.getGroundTargetRootPart()
		if not rootPart or math.abs(ray.Direction.Y) < 0.001 then
			return nil
		end

		local t = (rootPart.Position.Y - ray.Origin.Y) / ray.Direction.Y
		if t <= 0 then
			return nil
		end

		local planePosition = ray.Origin + ray.Direction * t
		local raycastParams = RaycastParams.new()
		raycastParams.FilterType = Enum.RaycastFilterType.Exclude
		local filterList = {}
		if localPlayer.Character then
			table.insert(filterList, localPlayer.Character)
		end
		local indicator = getGroundTargetIndicator()
		if indicator then
			table.insert(filterList, indicator)
		end
		local minionFolder = workspaceService:FindFirstChild(constants.Minions.MinionFolderName)
		if minionFolder then
			table.insert(filterList, minionFolder)
		end
		local heroesFolder = workspaceService:FindFirstChild(constants.EnemyHero.FolderName)
		if heroesFolder then
			table.insert(filterList, heroesFolder)
		end
		local towersFolder = workspaceService:FindFirstChild(constants.Towers.TowerFolderName)
		if towersFolder then
			table.insert(filterList, towersFolder)
		end
		local brushFolder = workspaceService:FindFirstChild(constants.Vision.BrushFolderName)
		if brushFolder then
			table.insert(filterList, brushFolder)
		end
		if type(getExtraRaycastFilter) == "function" then
			local extra = getExtraRaycastFilter()
			if type(extra) == "table" then
				for _, instance in extra do
					table.insert(filterList, instance)
				end
			end
		end
		raycastParams.FilterDescendantsInstances = filterList

		local downwardOrigin = Vector3.new(planePosition.X, planePosition.Y + 200, planePosition.Z)
		local result = workspaceService:Raycast(downwardOrigin, Vector3.new(0, -500, 0), raycastParams)
		if result then
			return result.Position
		end

		return planePosition
	end

	function helpers.isPointInsideGuiObject(screenPosition, guiObject)
		if not guiObject or not guiObject.Visible then
			return false
		end
		local absolutePosition = guiObject.AbsolutePosition
		local absoluteSize = guiObject.AbsoluteSize
		return screenPosition.X >= absolutePosition.X
			and screenPosition.X <= absolutePosition.X + absoluteSize.X
			and screenPosition.Y >= absolutePosition.Y
			and screenPosition.Y <= absolutePosition.Y + absoluteSize.Y
	end

	function helpers.isScreenPositionInTouchControlZone(screenPosition)
		local camera = workspaceService.CurrentCamera
		if not camera then
			return false
		end

		local viewportSize = camera.ViewportSize
		local inMovementZone = screenPosition.X <= viewportSize.X * 0.4
			and screenPosition.Y >= viewportSize.Y * 0.55
		if inMovementZone then
			return true
		end

		if helpers.isPointInsideGuiObject(screenPosition, basicAttackButton)
			or helpers.isPointInsideGuiObject(screenPosition, cycleTargetButton)
			or helpers.isPointInsideGuiObject(screenPosition, recallButton)
			or helpers.isPointInsideGuiObject(screenPosition, infoToggleButton)
			or helpers.isPointInsideGuiObject(screenPosition, visionToggleButton)
		then
			return true
		end

		for _, button in skillButtons do
			if helpers.isPointInsideGuiObject(screenPosition, button) then
				return true
			end
		end

		return false
	end

	function helpers.getCurrentGroundTargetPosition()
		if userInputService.TouchEnabled and getActiveSkillTouchInput() then
			return helpers.getGroundTargetPositionFromScreen(getActiveSkillTouchInput().Position)
		end
		return helpers.getGroundTargetPositionFromScreen(Vector2.new(mouse.X, mouse.Y))
	end

	function helpers.getFallbackGroundTargetPosition(abilityKey)
		local rootPart = helpers.getGroundTargetRootPart()
		if not rootPart then
			return nil
		end

		local abilityRules = getCurrentAbilityRules(abilityKey)
		local castRange = (abilityRules and abilityRules.CastRange) or 24
		local forward = rootPart.CFrame.LookVector
		local planarForward = Vector3.new(forward.X, 0, forward.Z)
		if planarForward.Magnitude <= 0.01 then
			planarForward = Vector3.new(0, 0, -1)
		else
			planarForward = planarForward.Unit
		end

		local distance = math.clamp(castRange * 0.45, 10, castRange)
		local candidate = rootPart.Position + planarForward * distance
		return Vector3.new(candidate.X, rootPart.Position.Y, candidate.Z)
	end

	function helpers.updateGroundTargetIndicator(position)
		local activeAbilityKey = getActiveGroundTargetAbilityKey()
		if not position or not activeAbilityKey then
			return
		end

		local abilityRules = getCurrentAbilityRules(activeAbilityKey)
		if not abilityRules then
			return
		end

		local indicator = getGroundTargetIndicator()
		if not indicator then
			indicator = Instance.new("Part")
			indicator.Name = "GroundTargetIndicator"
			indicator.Shape = Enum.PartType.Cylinder
			indicator.Anchored = true
			indicator.CanCollide = false
			indicator.CanTouch = false
			indicator.CanQuery = false
			indicator.Material = Enum.Material.Neon
			indicator.Transparency = constants.Targeting.GroundIndicatorTransparency
			indicator.Color = abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255)
			indicator.Parent = workspaceService
			setGroundTargetIndicator(indicator)
		end

		local radius = abilityRules.Radius or 12
		local rootPart = helpers.getGroundTargetRootPart()
		local castRange = abilityRules.CastRange or 999
		local isOutOfRange = false
		if rootPart then
			local planarDistance = (Vector2.new(position.X, position.Z) - Vector2.new(rootPart.Position.X, rootPart.Position.Z)).Magnitude
			isOutOfRange = planarDistance > castRange
		end

		indicator.Size = Vector3.new(constants.Targeting.GroundIndicatorThickness, radius * 2, radius * 2)
		indicator.Color = isOutOfRange
			and Color3.fromRGB(255, 90, 90)
			or (abilityRules.IndicatorColor or Color3.fromRGB(160, 110, 255))
		indicator.CFrame = CFrame.new(
			position + Vector3.new(0, constants.Targeting.GroundIndicatorYOffset, 0)
		) * CFrame.Angles(0, 0, math.rad(90))
	end

	function helpers.cancelGroundTargeting()
		setActiveGroundTargetAbilityKey(nil)
		setActiveSkillTouchInput(nil)
		setIsTouchGroundTargeting(false)
		helpers.clearGroundTargetIndicator()
	end

	function helpers.confirmGroundTargeting()
		local activeAbilityKey = getActiveGroundTargetAbilityKey()
		if not activeAbilityKey then
			return
		end

		local indicator = getGroundTargetIndicator()
		local targetPosition = indicator and indicator.Position
		if not targetPosition then
			targetPosition = helpers.getCurrentGroundTargetPosition()
				or helpers.getFallbackGroundTargetPosition(activeAbilityKey)
			if not targetPosition then
				helpers.cancelGroundTargeting()
				return
			end
		end

		local abilityRules = getCurrentAbilityRules(activeAbilityKey)
		local rootPart = helpers.getGroundTargetRootPart()
		if abilityRules and rootPart then
			local planarDistance = (Vector2.new(targetPosition.X, targetPosition.Z) - Vector2.new(rootPart.Position.X, rootPart.Position.Z)).Magnitude
			if planarDistance > (abilityRules.CastRange or 999) then
				return
			end
		end

		if playAbilityAnimation and playAbilityAnimation(activeAbilityKey) == false then
			return
		end
		requestCastAbility:FireServer(activeAbilityKey, targetPosition)
		helpers.cancelGroundTargeting()
	end

	function helpers.beginGroundTargeting(abilityKey, isTouchMode)
		if isMatchEnded() then
			return
		end
		if not isAbilityReadyLocally(abilityKey) then
			return
		end

		setActiveGroundTargetAbilityKey(abilityKey)
		setIsTouchGroundTargeting(isTouchMode == true)
		if not getIsTouchGroundTargeting() then
			setActiveSkillTouchInput(nil)
		end
		local initialPosition = helpers.getCurrentGroundTargetPosition()
			or helpers.getFallbackGroundTargetPosition(abilityKey)
		helpers.updateGroundTargetIndicator(initialPosition)
	end

	function helpers.shouldUseGroundTargeting(abilityKey)
		local abilityRules = getCurrentAbilityRules(abilityKey)
		return abilityRules and abilityRules.Type == constants.AbilityTypes.GroundTargetDelayedAoeStun
	end

	return helpers
end

function SkillInputBindings.Bind(config)
	local skillButtons = config.skillButtons
	local isMatchEnded = config.isMatchEnded
	local getSuppressSkillButtonClickUntil = config.getSuppressSkillButtonClickUntil
	local shouldUseGroundTargeting = config.shouldUseGroundTargeting
	local isAbilityReadyLocally = config.isAbilityReadyLocally
	local getActiveGroundTargetAbilityKey = config.getActiveGroundTargetAbilityKey
	local cancelGroundTargeting = config.cancelGroundTargeting
	local beginGroundTargeting = config.beginGroundTargeting
	local syncCurrentTargetForAbilityCast = config.syncCurrentTargetForAbilityCast
	local requestCastAbility = config.requestCastAbility
	local preserveMovementIfRecent = config.preserveMovementIfRecent
	local setActiveSkillTouchInput = config.setActiveSkillTouchInput
	local playAbilityAnimation = config.playAbilityAnimation

	for abilityKey, button in skillButtons do
		button.MouseButton1Click:Connect(function()
			if isMatchEnded() then
				return
			end
			if os.clock() < getSuppressSkillButtonClickUntil() then
				return
			end
			if shouldUseGroundTargeting(abilityKey) then
				if not isAbilityReadyLocally(abilityKey) then
					return
				end
				if getActiveGroundTargetAbilityKey() == abilityKey then
					cancelGroundTargeting()
				else
					beginGroundTargeting(abilityKey, false)
				end
				return
			end
			if not isAbilityReadyLocally(abilityKey) then
				return
			end
			syncCurrentTargetForAbilityCast(abilityKey)
			if playAbilityAnimation and playAbilityAnimation(abilityKey) == false then
				return
			end
			requestCastAbility:FireServer(abilityKey)
		end)

		button.InputBegan:Connect(function(inputObject)
			if isMatchEnded() or not shouldUseGroundTargeting(abilityKey) then
				return
			end

			if inputObject.UserInputType == Enum.UserInputType.Touch then
				if not isAbilityReadyLocally(abilityKey) then
					return
				end
				setActiveSkillTouchInput(inputObject)
				beginGroundTargeting(abilityKey, true)
			end
		end)
	end
end

return SkillInputBindings
