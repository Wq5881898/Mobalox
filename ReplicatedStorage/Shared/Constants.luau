local RunService = game:GetService("RunService")

local Constants = {}

Constants.Remotes = {
	FolderName = "Remotes",
	RequestCastAbility = "RequestCastAbility",
	RequestBasicAttack = "RequestBasicAttack",
	RequestSetTarget = "RequestSetTarget",
	RequestUpgradeAbility = "RequestUpgradeAbility",
	RequestRecall = "RequestRecall",
	RequestSetHeroArchetype = "RequestSetHeroArchetype",
	RequestSetTeam = "RequestSetTeam",
	RequestCreateBattle = "RequestCreateBattle",
	RequestListBattles = "RequestListBattles",
	RequestJoinBattle = "RequestJoinBattle",
	RequestLeaveBattle = "RequestLeaveBattle",
	RequestSelectBattleTeam = "RequestSelectBattleTeam",
	RequestSelectBattleHero = "RequestSelectBattleHero",
	RequestSetBattleHeroRule = "RequestSetBattleHeroRule",
	RequestStartBattle = "RequestStartBattle",
	RequestClaimAiSlot = "RequestClaimAiSlot",
	RequestGetBattleState = "RequestGetBattleState",
	RequestPlayAgain = "RequestPlayAgain",
	RequestRestartBattle = "RequestRestartBattle",
	BattleRoomEvent = "BattleRoomEvent",
	PlayAbilityFx = "PlayAbilityFx",
	PlayCombatFx = "PlayCombatFx",
	MatchEvent = "MatchEvent",
	RequestCompleteTutorial = "RequestCompleteTutorial",
}

Constants.Tutorial = {
	DataStoreName = "TutorialGuideState_v1",
	StateVersion = 1,
	AutoStartOnFirstJoin = true,
	PlayerAttributes = {
		Completed = "GuideCompleted",
		DataLoaded = "GuideDataLoaded",
		ShouldAutoStart = "GuideShouldAutoStart",
	},
	RenderStepName = "TutorialGuideArrows",
	WorkspaceFolderName = "TutorialGuide",
	StudioTreatAsFirstJoin = true,
}

Constants.AbilityKeys = {
	Q = "Q",
	E = "E",
	R = "R",
}

Constants.AbilityTypes = {
	TargetedSingle = "targeted_single",
	ProjectilePierceAoe = "projectile_pierce_aoe",
	GroundTargetDelayedAoeStun = "ground_target_delayed_aoe_stun",
	Dash = "dash",
	AoeStun = "aoe_stun",
	SelfBuffUltimate = "self_buff_ultimate",
	FacingConeAoe = "facing_cone_aoe",
	Channeling = "channeling",
	BlinkToTarget = "blink_to_target",
	FacingWaveHeal = "facing_wave_heal",
	Buff = "buff",
	Shield = "shield",
	SelfCenteredAoeHeal = "self_centered_aoe_heal",
	TargetedAllyBuff = "targeted_ally_buff",
}

Constants.StatusTypes = {
	DoT = "dot",
	Root = "root",
	Stun = "stun",
	Slow = "slow",
	HoT = "hot",
	Shield = "shield",
	Buff = "buff",
	Debuff = "debuff",
}

-- Phase 5 A0 compatibility switches.
Constants.FeatureFlags = {
	UseUnifiedAbilityConfig = true,
	StrictAbilityConfigSchema = false,
}

Constants.AbilityConfigSchema = {
	Required = {
		"AbilityType",
	},
	Optional = {
		"Type",
		"Cooldown",
		"CooldownTime",
		"ManaCost",
		"CastRange",
		"Radius",
		"Width",
		"ConeAngle",
		"Damage",
		"Heal",
		"Duration",
		"TickInterval",
		"MaxLevel",
		"DamagePerLevel",
		"TargetTeam",
		"Visual",
		"StatusEffects",
		"ChannelConfig",
		"BlinkConfig",
		"BuffConfig",
		"ShieldConfig",
	},
}

Constants.AttackStyles = {
	Melee = "melee",
	Ranged = "ranged",
}

Constants.DummyTarget = {
	MaxHealth = 100,
	RespawnDelay = 3,
	AliveColor = Color3.fromRGB(255, 255, 255),
	HitColor = Color3.fromRGB(255, 0, 0),
	DeadColor = Color3.fromRGB(60, 60, 60),
}

Constants.Heroes = {
	DefaultArchetype = "HumMage",
	MaxHealth = 1000,
	RespawnDelay = 10,
	SpawnFolderName = "Spawns",
	NeutralSpawnPartName = "NeutralSpawn",
	RedSpawnPartName = "RedSpawn",
	BlueSpawnPartName = "BlueSpawn",
	SpawnPartName = "RedSpawn",
	HealthBarOffset = Vector3.new(0, 4.2, 0),
	HealthBarSize = Vector2.new(90, 10),
	AliveWalkSpeed = 16,
	BasicAttackRange = 12,
	BasicAttackDamage = 20,
	BasicAttackCooldown = 1.0,
	StartingLevel = 1,
	StartingExperience = 0,
	ExperienceToNextLevel = 100,
	MaxHealthPerLevel = 120,
	BasicAttackDamagePerLevel = 4,
	AbilityDamagePerLevel = 6,
	ExperienceShareRange = 60,
	MinionKillExperience = 30,
	EnemyHeroKillExperience = 150,
	SkillPointsPerLevel = 1,
	HealthRegenPerSecond = 6,
	HealthRegenDelay = 4,
	MaxMana = 100,
	ManaRegenPerSecond = 5,
	ManaRegenGlobalMultiplier = 0.5,
	RecallDuration = 5,
	AssistWindow = 10,
	HeroSelectionDuration = 10,
	SpawnHealRadius = 12,
}

-- 英雄外观模型配置（模板名方式，无需 AssetId）
Constants.HeroModels = {
	HumMage = {
		TemplateName = "HumMage_Model",
		ScaleMultiplier = 1.0,
	},
	OrcWarrior = {
		TemplateName = "OrcWarrior_Model",
		ScaleMultiplier = 1.0,
	},
	OrcHealer = {
		TemplateName = "OrcHealer_Model",
		ScaleMultiplier = 1.0,
	},
	ElfArcher = {
		TemplateName = "ElfArcher_Model",
		ScaleMultiplier = 1.0,
	},
	HumAssassin = {
		TemplateName = "HumAssassin_Model",
		ScaleMultiplier = 1.0,
	},
	DeadMage = {
		TemplateName = "DeadMage_Model",
		ScaleMultiplier = 1.0,
	},
	TestHero = {
		TemplateName = "HumMage_Model",
		ScaleMultiplier = 1.15,
	},
}

-- 武器挂载配置
Constants.HeroWeapons = {
	EmbeddedWeaponName = "Weapon",
	DefaultAttachPoint = "WeaponSocket",
}

-- 动画配置（先用占位符，动画资源好了再填）
Constants.HeroAnimations = {
	HumMage = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	OrcWarrior = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	OrcHealer = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	ElfArcher = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	HumAssassin = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	DeadMage = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
	TestHero = {
		Idle        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
		Walk        = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		Run         = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
		BasicAttack = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_Q      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_E      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Cast_R      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Death       = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
		Recall      = { AnimationId = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	},
}

Constants.ActionTimingDefaults = {
	BasicAttack = {
		Ranged = {
			Windup = 0.2,
			UseMarker = true,
			MarkerName = "Fire",
			HardRecovery = 0,
			CanMoveAfterFire = true,
		},
		Melee = {
			Windup = 0.1,
			UseMarker = true,
			MarkerName = "Fire",
			HardRecovery = 0,
			CanMoveAfterFire = true,
		},
	},
	Abilities = {
		Default = {
			CastLeadTime = 0.15,
			UseMarker = true,
			MarkerName = "Fire",
			HardRecovery = 0,
			CanMoveAfterFire = true,
			InterruptOnMoveBeforeCommit = true,
			CooldownStartsAt = "Commit",
		},
		Channeling = {
			CastLeadTime = 0.2,
			UseMarker = true,
			MarkerName = "Fire",
			HardRecovery = 0,
			CanMoveAfterFire = false,
			InterruptOnMoveBeforeCommit = true,
			CooldownStartsAt = "Commit",
		},
	},
}

Constants.Teams = {
	Red = "Red",
	Blue = "Blue",
	Default = "Red",
}

Constants.Rooms = {
	Enabled = true,
	DefaultModeKey = "1v1",
	LobbyPlaceId = 138711255543061,
	BattlePlaceId = 120123526610139,
	UseBattlePlaceTeleport = true,
	AllowStudioTeleportFallback = true,
	BattleTeleportDataVersion = 1,
	UseGlobalBattleDirectory = true,
	GlobalBattleDirectoryMapName = "GlobalBattleRoomsV1",
	LobbySpawnPartName = "NeutralSpawn",
	StartPointModelName = "StartPoint",
	RoomNamePrefix = "mobalox",
	AutoStartCountdown = 5,
	EmptyRoomDestroyDelay = 60,
	PostMatchReturnDelay = 30,
	AllowSpectateWhenNoAi = true,
	DefaultAiHeroArchetype = "HumMage",
	HeroSelectionRules = {
		None = "none",
		TeamUnique = "team_unique",
		GlobalUnique = "global_unique",
	},
	Modes = {
		["1v1"] = {
			ModeLabel = "1v1",
			TeamSize = 1,
		},
		["3v3"] = {
			ModeLabel = "3v3",
			TeamSize = 3,
		},
		["5v5"] = {
			ModeLabel = "5v5",
			TeamSize = 5,
		},
	},
}

Constants.LegacyHeroArchetypeAliases = {
	Mage = "HumMage",
}

function Constants.ResolveHeroArchetypeName(archetypeName)
	if type(archetypeName) ~= "string" or archetypeName == "" then
		return nil
	end

	return Constants.LegacyHeroArchetypeAliases[archetypeName] or archetypeName
end

function Constants.ResolveRoomModeConfig(modeKey)
	local resolvedModeKey = modeKey
	if type(resolvedModeKey) ~= "string" or resolvedModeKey == "" then
		resolvedModeKey = Constants.Rooms and Constants.Rooms.DefaultModeKey or "1v1"
	end

	local roomModes = Constants.Rooms and Constants.Rooms.Modes
	if type(roomModes) ~= "table" then
		return nil
	end

	return roomModes[resolvedModeKey]
end

function Constants.ResolveModeLabel(modeKey)
	local roomMode = Constants.ResolveRoomModeConfig(modeKey)
	if roomMode and type(roomMode.ModeLabel) == "string" and roomMode.ModeLabel ~= "" then
		return roomMode.ModeLabel
	end

	return Constants.Rooms and Constants.Rooms.DefaultModeKey or "1v1"
end

function Constants.ResolveTeamSize(modeKey)
	local roomMode = Constants.ResolveRoomModeConfig(modeKey)
	if roomMode and tonumber(roomMode.TeamSize) then
		return tonumber(roomMode.TeamSize)
	end

	local defaultModeKey = Constants.Rooms and Constants.Rooms.DefaultModeKey or "1v1"
	local defaultMode = Constants.ResolveRoomModeConfig(defaultModeKey)
	if defaultMode and tonumber(defaultMode.TeamSize) then
		return tonumber(defaultMode.TeamSize)
	end

	return 1
end

local function shallowCopyTable(source)
	if type(source) ~= "table" then
		return {}
	end

	local result = {}
	for key, value in source do
		result[key] = value
	end
	return result
end

local function mergeTableInto(target, source)
	if type(target) ~= "table" or type(source) ~= "table" then
		return target
	end

	for key, value in source do
		target[key] = value
	end

	return target
end

local function resolveHeroConfigFromInput(heroConfigOrName)
	if type(heroConfigOrName) == "table" then
		return heroConfigOrName
	end

	local archetypeName = Constants.ResolveHeroArchetypeName(heroConfigOrName)
	if not archetypeName then
		return nil
	end

	return Constants.HeroArchetypes and Constants.HeroArchetypes[archetypeName] or nil
end

Constants.HeroArchetypeOrder = { "HumMage", "OrcWarrior", "OrcHealer", "ElfArcher", "HumAssassin", "DeadMage", "TestHero" }
Constants.StudioOnlyHeroArchetypes = {
	TestHero = true,
}

Constants.HeroArchetypes = {
	HumMage = {
		DisplayName = "Hum Mage",
		AttackStyle = Constants.AttackStyles.Ranged,
		MaxHealth = 400,
		BasicAttackRange = 28,
		BasicAttackDamage = 20,
		WalkSpeed = 16,
		MaxMana = 200,
		ManaRegen = 10,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 1.5,
				ManaCost = 10,
				Damage = 35,
				CastRange = 28,
				DamagePerLevel = 10,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 170, 0),
				Visual = {
					PartName = "QSkillFx",
					Size = Vector3.new(4, 4, 4),
					Color = Color3.fromRGB(255, 170, 0),
					StartOffset = 6,
					StepDistance = 2,
					StepCount = 30,
					StepTime = 0.03,
				},
			},
			E = {
				Type = Constants.AbilityTypes.ProjectilePierceAoe,
				CooldownTime = 4.0,
				ManaCost = 15,
				Damage = 28,
				HitRadius = 6,
				DamagePerLevel = 8,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(80, 220, 255),
				Visual = {
					PartName = "ESkillFx",
					Size = Vector3.new(5, 5, 5),
					Color = Color3.fromRGB(80, 220, 255),
					StartOffset = 6,
					StepDistance = 2.5,
					StepCount = 16,
					StepTime = 0.03,
				},
			},
			R = {
				Type = Constants.AbilityTypes.GroundTargetDelayedAoeStun,
				CooldownTime = 30,
				ManaCost = 30,
				Damage = 60,
				DamagePerLevel = 10,
				Radius = 16,
				CastRange = 40,
				StunDuration = 0.5,
				DelayTime = 1.0,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(160, 110, 255),
				IndicatorColor = Color3.fromRGB(160, 110, 255),
				ImpactColor = Color3.fromRGB(255, 220, 140),
				Visual = {
					IndicatorPartName = "RSkillIndicator",
					ImpactPartName = "RSkillImpact",
				},
			},
		},
	},
	OrcWarrior = {
		DisplayName = "Orc Warrior",
		AttackStyle = Constants.AttackStyles.Melee,
		MaxHealth = 850,
		BasicAttackRange = 14,
		BasicAttackDamage = 32,
		WalkSpeed = 16,
		MaxMana = 100,
		ManaRegen = 5,
		UltimateScaleMultiplier = 1.5,
		UltimateAttackSplashRadius = 10,
		UltimateBonusHealth = 100,
		UltimateBonusAttackDamage = 12,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.Dash,
				CooldownTime = 10,
				ManaCost = 15,
				DashDistance = 20,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 150, 90),
			},
			E = {
				Type = Constants.AbilityTypes.AoeStun,
				CooldownTime = 10,
				ManaCost = 20,
				Damage = 40,
				DamagePerLevel = 10,
				Radius = 14,
				StunDuration = 2.5,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 210, 90),
			},
			R = {
				Type = Constants.AbilityTypes.SelfBuffUltimate,
				CooldownTime = 60,
				ManaCost = 30,
				Duration = 15,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(255, 90, 90),
			},
		},
	},
	OrcHealer = {
		DisplayName = "Orc Healer",
		AttackStyle = Constants.AttackStyles.Ranged,
		MaxHealth = 480,
		BasicAttackRange = 24,
		BasicAttackDamage = 18,
		WalkSpeed = 16,
		MaxMana = 240,
		ManaRegen = 14,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.TargetedAllyBuff,
				CooldownTime = 8,
				ManaCost = 23,
				CastRange = 24,
				BuffAmount = 18,
				Duration = 20,
				StatusEffects = {
					{
						Key = "AttackBuff",
						StatusType = Constants.StatusTypes.Buff,
						Duration = 20,
						NumericValue = 18,
						MaxStacks = 1,
						DisplayPriority = 40,
					},
				},
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(40, 145, 75),
				Visual = {
					PartName = "OrcHealerQSkillFx",
					Size = Vector3.new(2.4, 2.4, 2.4),
					Color = Color3.fromRGB(35, 145, 70),
					StartOffset = 2.5,
					StepDistance = 2.2,
					StepCount = 12,
					StepTime = 0.04,
				},
			},
			E = {
				Type = Constants.AbilityTypes.FacingWaveHeal,
				CooldownTime = 10,
				ManaCost = 30,
				Heal = 165,
				CastRange = 22,
				ConeAngle = 70,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(80, 220, 120),
				Visual = {
					PartName = "OrcHealerESkillFx",
					Size = Vector3.new(2.8, 2.8, 2.8),
					Color = Color3.fromRGB(80, 255, 120),
					StartOffset = 4,
					StepDistance = 2,
					StepCount = 11,
					StepTime = 0.05,
				},
			},
			R = {
				Type = Constants.AbilityTypes.SelfCenteredAoeHeal,
				CooldownTime = 18,
				ManaCost = 53,
				Heal = 330,
				Radius = 18,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(110, 255, 170),
				IndicatorColor = Color3.fromRGB(110, 255, 170),
				ImpactColor = Color3.fromRGB(150, 255, 190),
				Visual = {
					PartName = "OrcHealerRSkillFx",
					Size = Vector3.new(3.6, 3.6, 3.6),
					Color = Color3.fromRGB(110, 255, 170),
					StartOffset = 0,
					StepDistance = 0,
					StepCount = 1,
					StepTime = 0.02,
				},
			},
		},
	},
	ElfArcher = {
		DisplayName = "Elf Archer",
		AttackStyle = Constants.AttackStyles.Ranged,
		MaxHealth = 350,
		BasicAttackRange = 28,
		BasicAttackDamage = 25,
		WalkSpeed = 16,
		MaxMana = 100,
		ManaRegen = 2,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 3,
				ManaCost = 10,
				Damage = 100,
				CastRange = 28,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(120, 220, 255),
				StatusEffects = {
					{
						Key = "Elf_Q_Slow",
						StatusType = Constants.StatusTypes.Slow,
						Duration = 4,
						NumericValue = 0.3,
						MaxStacks = 1,
					},
				},
				Visual = {
					PartName = "ElfArcherQFx",
					Size = Vector3.new(2.4, 2.4, 2.4),
					Color = Color3.fromRGB(120, 220, 255),
					StartOffset = 4,
					StepDistance = 3.4,
					StepCount = 5,
					StepTime = 0.02,
				},
			},
			E = {
				Type = Constants.AbilityTypes.FacingConeAoe,
				CooldownTime = 10,
				ManaCost = 20,
				Damage = 80,
				CastRange = 28,
				ConeAngle = 60,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(120, 255, 170),
				Visual = {
					PartName = "ElfArcherEFx",
					Size = Vector3.new(2.2, 2.2, 2.2),
					Color = Color3.fromRGB(120, 255, 170),
					StartOffset = 4,
					StepDistance = 3.5,
					StepCount = 6,
					StepTime = 0.02,
				},
			},
			R = {
				Type = Constants.AbilityTypes.Channeling,
				CooldownTime = 30,
				ManaCost = 20,
				CastRange = 60,
				Duration = 2,
				TickInterval = 0.2,
				DamagePerTick = 0,
				BurstDamageOnComplete = 200,
				LinkBreakDistance = 90,
				MaxMoveDistance = 1.5,
				RefundOnInterrupt = true,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(90, 140, 255),
			},
		},
	},
	HumAssassin = {
		DisplayName = "Hum Assassin",
		AttackStyle = Constants.AttackStyles.Melee,
		MaxHealth = 500,
		BasicAttackRange = 14,
		BasicAttackDamage = 40,
		BasicAttackCooldown = 0.7,
		WalkSpeed = 18,
		MaxMana = 100,
		ManaRegen = 3,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.BlinkToTarget,
				CooldownTime = 8,
				ManaCost = 10,
				Damage = 50,
				CastRange = 20,
				BlinkDistance = 20,
				StopDistance = 1.5,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 130, 90),
				Visual = {
					PartName = "AssassinQFx",
					Size = Vector3.new(2.0, 2.0, 2.0),
					Color = Color3.fromRGB(255, 130, 90),
					StartOffset = 2,
					StepDistance = 3.8,
					StepCount = 4,
					StepTime = 0.02,
				},
			},
			E = {
				Type = Constants.AbilityTypes.FacingConeAoe,
				CooldownTime = 15,
				ManaCost = 15,
				Damage = 70,
				CastRange = 20,
				ConeAngle = 45,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 210, 90),
				Visual = {
					PartName = "AssassinEFx",
					Size = Vector3.new(2.4, 2.4, 2.4),
					Color = Color3.fromRGB(255, 210, 90),
					StartOffset = 2,
					StepDistance = 3.6,
					StepCount = 4,
					StepTime = 0.02,
				},
			},
			R = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 60,
				ManaCost = 20,
				Damage = 200,
				CastRange = 10,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(210, 80, 80),
				StatusEffects = {
					{
						Key = "Assassin_R_Wound",
						StatusType = Constants.StatusTypes.DoT,
						Duration = 5,
						TickInterval = 1,
						NumericValue = 20,
						MaxStacks = 1,
					},
				},
				Visual = {
					PartName = "AssassinRFx",
					Size = Vector3.new(2.2, 2.2, 2.2),
					Color = Color3.fromRGB(210, 80, 80),
					StartOffset = 2,
					StepDistance = 3.4,
					StepCount = 4,
					StepTime = 0.02,
				},
			},
		},
	},
	DeadMage = {
		DisplayName = "Dead Mage",
		AttackStyle = Constants.AttackStyles.Ranged,
		MaxHealth = 520,
		BasicAttackRange = 28,
		BasicAttackDamage = 18,
		WalkSpeed = 16,
		MaxMana = 240,
		ManaRegen = 12,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 6,
				ManaCost = 20,
				Damage = 0,
				CastRange = 30,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(175, 120, 255),
				Visual = {
					PartName = "DeadMageQFx",
					AttachPartName = "DeadMageQFx",
					Size = Vector3.new(2.6, 2.6, 2.6),
					Color = Color3.fromRGB(255, 145, 145),
					StartOffset = 4,
					StepDistance = 3.5,
					StepCount = 2,
					StepTime = 0.035,
				},
				StatusEffects = {
					{
						Key = "DeadMage_Q_DoT",
						StatusType = Constants.StatusTypes.DoT,
						Duration = 5,
						TickInterval = 1,
						NumericValue = 18,
						MaxStacks = 1,
					},
				},
			},
			E = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 10,
				ManaCost = 30,
				Damage = 0,
				CastRange = 28,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 180, 90),
				Visual = {
					HitPartName = "DeadMageEFx",
					Size = Vector3.new(2.8, 2.8, 2.8),
					Color = Color3.fromRGB(255, 175, 95),
					StartOffset = 4,
					StepDistance = 3.5,
					StepCount = 2,
					StepTime = 0.035,
				},
				StatusEffects = {
					{
						Key = "DeadMage_E_Root",
						StatusType = Constants.StatusTypes.Root,
						Duration = 2.0,
						MaxStacks = 1,
						ClearStunOnApply = true,
					},
				},
			},
			R = {
				Type = Constants.AbilityTypes.Channeling,
				CooldownTime = 20,
				ManaCost = 45,
				CastRange = 30,
				Duration = 15,
				TickInterval = 0.25,
				DamagePerTick = 12,
				HealPerTick = 8,
				HealRadius = 26,
				LinkBreakDistance = 32,
				MaxMoveDistance = 1.5,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(90, 205, 255),
				Visual = {
					PartName = "DeadMageRFx",
				},
			},
		},
	},
	TestHero = {
		DisplayName = "Test Hero",
		AttackStyle = Constants.AttackStyles.Ranged,
		MaxHealth = 10000,
		BasicAttackRange = 240,
		BasicAttackDamage = 10000,
		BasicAttackCooldown = 0.35,
		WalkSpeed = 18,
		MaxMana = 500,
		ManaRegen = 50,
		Abilities = {
			Q = {
				Type = Constants.AbilityTypes.TargetedSingle,
				CooldownTime = 1.5,
				ManaCost = 0,
				Damage = 400,
				CastRange = 100,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(255, 200, 80),
			},
			E = {
				Type = Constants.AbilityTypes.ProjectilePierceAoe,
				CooldownTime = 4.0,
				ManaCost = 0,
				Damage = 300,
				HitRadius = 8,
				MaxLevel = 5,
				ButtonColor = Color3.fromRGB(120, 240, 255),
			},
			R = {
				Type = Constants.AbilityTypes.GroundTargetDelayedAoeStun,
				CooldownTime = 12,
				ManaCost = 0,
				Damage = 800,
				Radius = 18,
				CastRange = 110,
				StunDuration = 1.0,
				DelayTime = 0.5,
				MaxLevel = 3,
				ButtonColor = Color3.fromRGB(255, 120, 120),
			},
		},
	},
}

function Constants.IsStudioOnlyHeroArchetype(archetypeName)
	return type(archetypeName) == "string"
		and Constants.StudioOnlyHeroArchetypes ~= nil
		and Constants.StudioOnlyHeroArchetypes[archetypeName] == true
end

function Constants.CanUseHeroArchetype(archetypeName)
	if not archetypeName or not Constants.HeroArchetypes[archetypeName] then
		return false
	end

	if Constants.IsStudioOnlyHeroArchetype(archetypeName) then
		return RunService:IsStudio()
	end

	return true
end

function Constants.GetSelectableHeroArchetypes()
	local ordered = {}
	local seen = {}
	if type(Constants.HeroArchetypeOrder) == "table" then
		for _, archetypeName in Constants.HeroArchetypeOrder do
			if Constants.CanUseHeroArchetype(archetypeName) then
				table.insert(ordered, archetypeName)
				seen[archetypeName] = true
			end
		end
	end

	local extras = {}
	for archetypeName in Constants.HeroArchetypes do
		if not seen[archetypeName] and Constants.CanUseHeroArchetype(archetypeName) then
			table.insert(extras, archetypeName)
		end
	end
	table.sort(extras)
	for _, archetypeName in extras do
		table.insert(ordered, archetypeName)
	end
	return ordered
end

local function normalizeAbilityConfig(abilityConfig)
	if type(abilityConfig) ~= "table" then
		return abilityConfig
	end

	abilityConfig.AbilityType = abilityConfig.AbilityType or abilityConfig.Type
	abilityConfig.Type = abilityConfig.Type or abilityConfig.AbilityType

	abilityConfig.Cooldown = abilityConfig.Cooldown or abilityConfig.CooldownTime
	abilityConfig.CooldownTime = abilityConfig.CooldownTime or abilityConfig.Cooldown

	return abilityConfig
end

local function validateAbilityConfigSchema(ConstantsRef, heroName, abilityKey, abilityConfig)
	if type(abilityConfig) ~= "table" then
		return false, "config_not_table"
	end

	local schema = ConstantsRef.AbilityConfigSchema or {}
	local required = schema.Required or {}

	for _, fieldName in required do
		if abilityConfig[fieldName] == nil then
			warn(("[AbilityConfig] Missing required field '%s' for %s.%s"):format(fieldName, tostring(heroName), tostring(abilityKey)))
			return false, "missing_required"
		end
	end

	return true, "ok"
end

for heroName, heroConfig in Constants.HeroArchetypes do
	if type(heroConfig) == "table" then
		local abilityConfigs = heroConfig.AbilityConfigs or heroConfig.Abilities or {}
		heroConfig.AbilityConfigs = abilityConfigs
		heroConfig.Abilities = heroConfig.Abilities or abilityConfigs

		for abilityKey, abilityConfig in abilityConfigs do
			local normalized = normalizeAbilityConfig(abilityConfig)
			abilityConfigs[abilityKey] = normalized
			if Constants.FeatureFlags.StrictAbilityConfigSchema == true then
				validateAbilityConfigSchema(Constants, heroName, abilityKey, normalized)
			end
		end
	end
end

function Constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
	if type(heroConfig) ~= "table" or abilityKey == nil then
		return nil
	end

	local abilityConfigs = heroConfig.AbilityConfigs or heroConfig.Abilities
	if type(abilityConfigs) ~= "table" then
		return nil
	end

	return normalizeAbilityConfig(abilityConfigs[abilityKey])
end

function Constants.ResolveHeroBasicAttackActionConfig(heroConfigOrName)
	local heroConfig = resolveHeroConfigFromInput(heroConfigOrName)
	local attackStyle = heroConfig and heroConfig.AttackStyle or Constants.AttackStyles.Melee
	local styleDefaults = attackStyle == Constants.AttackStyles.Ranged
		and Constants.ActionTimingDefaults.BasicAttack.Ranged
		or Constants.ActionTimingDefaults.BasicAttack.Melee

	local resolved = shallowCopyTable(styleDefaults)
	resolved.AttackInterval = tonumber(
		heroConfig and heroConfig.BasicAttackCooldown
			or Constants.Heroes.BasicAttackCooldown
			or 1.0
	) or 1.0

	mergeTableInto(resolved, heroConfig and heroConfig.BasicAttackAction)
	resolved.Windup = math.max(tonumber(resolved.Windup) or 0, 0)
	resolved.CastPoint = math.max(tonumber(resolved.CastPoint) or resolved.Windup, 0)
	resolved.AttackInterval = math.max(tonumber(resolved.AttackInterval) or 0, 0)
	resolved.HardRecovery = math.max(tonumber(resolved.HardRecovery) or 0, 0)
	resolved.CanMoveAfterFire = resolved.CanMoveAfterFire ~= false
	resolved.UseMarker = resolved.UseMarker ~= false
	resolved.MarkerName = tostring(resolved.MarkerName or "Fire")
	return resolved
end

function Constants.ResolveHeroAbilityActionConfig(heroConfigOrName, abilityKey)
	local heroConfig = resolveHeroConfigFromInput(heroConfigOrName)
	local abilityConfig = Constants.ResolveHeroAbilityConfig(heroConfig, abilityKey)
	if type(abilityConfig) ~= "table" then
		return shallowCopyTable(Constants.ActionTimingDefaults.Abilities.Default)
	end

	local abilityType = abilityConfig.AbilityType or abilityConfig.Type
	local baseDefaults = Constants.ActionTimingDefaults.Abilities.Default
	if abilityType == Constants.AbilityTypes.Channeling then
		baseDefaults = Constants.ActionTimingDefaults.Abilities.Channeling
	end

	local resolved = shallowCopyTable(baseDefaults)
	mergeTableInto(resolved, abilityConfig.Action)
	resolved.CastLeadTime = math.max(tonumber(resolved.CastLeadTime) or 0, 0)
	resolved.CastPoint = math.max(tonumber(resolved.CastPoint) or resolved.CastLeadTime, 0)
	resolved.HardRecovery = math.max(tonumber(resolved.HardRecovery) or 0, 0)
	resolved.CanMoveAfterFire = resolved.CanMoveAfterFire ~= false
	resolved.InterruptOnMoveBeforeCommit = resolved.InterruptOnMoveBeforeCommit ~= false
	resolved.CooldownStartsAt = resolved.CooldownStartsAt or "Commit"
	resolved.UseMarker = resolved.UseMarker ~= false
	resolved.MarkerName = tostring(resolved.MarkerName or "Fire")
	return resolved
end

function Constants.GetHeroAbilityConfig(archetypeName, abilityKey)
	archetypeName = Constants.ResolveHeroArchetypeName(archetypeName)
	if not archetypeName or not Constants.HeroArchetypes then
		return nil
	end

	return Constants.ResolveHeroAbilityConfig(Constants.HeroArchetypes[archetypeName], abilityKey)
end

function Constants.GetDefaultAbilityConfig(abilityKey)
	local defaultArchetypeName = Constants.Heroes and Constants.Heroes.DefaultArchetype
	local abilityConfig = defaultArchetypeName and Constants.GetHeroAbilityConfig(defaultArchetypeName, abilityKey)
	if abilityConfig then
		return abilityConfig
	end

	return Constants.GetHeroAbilityConfig("HumMage", abilityKey)
end

function Constants.ValidateAbilityConfig(heroName, abilityKey, abilityConfig)
	return validateAbilityConfigSchema(Constants, heroName, abilityKey, abilityConfig)
end

local defaultArchetypeName = Constants.Heroes.DefaultArchetype
local defaultArchetype = Constants.HeroArchetypes[defaultArchetypeName] or Constants.HeroArchetypes.HumMage
local defaultAbilities = (defaultArchetype and (defaultArchetype.AbilityConfigs or defaultArchetype.Abilities)) or {}

-- Legacy compatibility alias: points to configured default archetype, not hard-coded Mage.
Constants.AbilityRules = defaultAbilities

Constants.AbilityVisuals = {}
for abilityKey, abilityRules in defaultAbilities do
	if abilityRules and abilityRules.Visual then
		Constants.AbilityVisuals[abilityKey] = abilityRules.Visual
	end
end

Constants.EnemyHero = {
	Name = "EnemyHero",
	FolderName = "Heroes",
	SpawnFolderName = "Spawns",
	SpawnPartName = "BlueSpawn",
	ArchetypeName = "HumMage",
	PrimaryAbilityKey = "Q",
	MaxHealth = 500,
	RespawnDelay = 10,
	Size = Vector3.new(4, 6, 4),
	Color = Color3.fromRGB(90, 170, 255),
	BlueColor = Color3.fromRGB(90, 170, 255),
	RedColor = Color3.fromRGB(255, 110, 110),
	HitColor = Color3.fromRGB(255, 210, 120),
	DeadColor = Color3.fromRGB(60, 60, 60),
	MoveSpeed = 10,
	AttackRange = 10,
	AttackDamage = 25,
	AttackCooldown = 1.0,
	AbilityRange = 22,
	AbilityDamage = 45,
	AbilityCooldown = 3.5,
	AbilityFlashColor = Color3.fromRGB(255, 120, 120),
	AbilityBeamColor = Color3.fromRGB(120, 200, 255),
	AbilityBeamThickness = 0.9,
	AbilityBeamDuration = 0.12,
	HealthBarOffset = Vector3.new(0, 5.2, 0),
	HealthBarSize = Vector2.new(90, 10),
	StartingLevel = 1,
	StartingExperience = 0,
	ExperienceToNextLevel = 100,
	MaxHealthPerLevel = 90,
	AttackDamagePerLevel = 3,
	AbilityDamagePerLevel = 5,
	ExperienceShareRange = 60,
	MinionKillExperience = 30,
	HeroKillExperience = 150,
	SpawnHealRadius = 12,
	AI = {
		StepTime = 0.1,
		EngageRange = 28,
		DisengageRange = 42,
		RetreatHealthRatio = 0.3,
		RetreatRecoverHealthRatio = 0.65,
		DefendObjectiveRange = 40,
		FollowWaveRange = 26,
		ObjectiveArriveRange = 10,
		RecallDuration = 5,
		RecallSafeDistance = 80,
		RecallMaxMoveDistance = 28,
		TowerRespectHealthRatio = 0.55,
		MinionPressureRetreatDamage = 35,
		MinionPressureWindow = 2.0,
		TowerDamageRetreatWindow = 3.0,
		SoftRetreatDistance = 10,
		HardRetreatDistance = 18,
		AlliedMinionTowerTankRadius = 10,
		SiegeSupportGraceTime = 1.0,
	},
}

Constants.Bases = {
	FolderName = "Towers",
	RedBaseName = "RedBase",
	BlueBaseName = "BlueBase",
	MaxHealth = 1000,
	AttackRange = 38,
	AttackDamage = 120,
	AttackInterval = 1.1,
	BeamColor = Color3.fromRGB(255, 245, 180),
	BeamThickness = 1.6,
	BeamDuration = 0.14,
	AttackFlashColor = Color3.fromRGB(255, 235, 160),
	AliveColor = Color3.fromRGB(180, 180, 180),
	HitColor = Color3.fromRGB(255, 210, 120),
	DeadColor = Color3.fromRGB(50, 50, 50),
	HealthBarOffset = Vector3.new(0, 9, 0),
	HealthBarSize = Vector2.new(120, 16),
	PlaceholderSize = Vector3.new(12, 12, 12),
}

Constants.Minions = {
	SpawnFolderName = "Spawns",
	BlueSpawnPartName = "BlueSpawn",
	RedSpawnPartName = "RedSpawn",
	MinionFolderName = "Minions",
	TargetTowerNames = { "RedTower1", "RedTower2", "RedTower3" },
	MaxActive = 4,
	SpawnInterval = 20,
	SpawnCount = 4,
	WaveComposition = { "Melee", "Melee", "Ranged", "Ranged" },
	SpawnColumns = 2,
	ForwardSpawnOffset = 12,
	SpawnColumnSpacing = 3.5,
	SpawnRowSpacing = 7,
	SpawnSpacing = 4,
	SeparationRadius = 4,
	SeparationStrength = 1.2,
	ObstacleCheckDistance = 5,
	AvoidanceStrength = 1.5,
	Name = "BlueMinion",
	Size = Vector3.new(3, 3, 3),
	Color = Color3.fromRGB(80, 170, 255),
	MaxHealth = 240,
	MoveSpeed = 8,
	AggroRange = 16,
	TargetScanInterval = 0.5,
	TargetLockDuration = 1.25,
	TargetSwitchScoreDelta = 35,
	AggroAssistRange = 24,
	RecentAggroDuration = 3.5,
	HeroBaseAggro = 120,
	MinionBaseAggro = 75,
	ObjectiveBaseAggro = 20,
	CurrentTargetBonus = 30,
	InRangeTargetBonus = 20,
	RecentAggroBonus = 100,
	HeroAttackAggroBonus = 140,
	DistanceScoreWeight = 1.5,
	AttackRange = 6,
	AttackDamage = 50,
	AttackInterval = 1,
	Classes = {
		Melee = {
			AttackRange = 6,
			AttackDamage = 50,
			AttackInterval = 1,
			CanCollide = true,
			MaxHealth = 240,
		},
		Ranged = {
			AttackRange = 18,
			AttackDamage = 32,
			AttackInterval = 1.15,
			CanCollide = false,
			MaxHealth = 170,
			BlueColor = Color3.fromRGB(150, 210, 255),
			RedColor = Color3.fromRGB(255, 170, 170),
			BeamThickness = 0.35,
			BeamDuration = 0.08,
			BlueBeamColor = Color3.fromRGB(120, 220, 255),
			RedBeamColor = Color3.fromRGB(255, 150, 150),
		},
	},
	Templates = {
		Normal = {
			SizeMultiplier = 0.7,
			VisualScaleMultiplier = 0.7,
			MaxHealthMultiplier = 1.1,
			AttackDamageMultiplier = 0.9,
		},
		Super = {
			SizeMultiplier = 0.9,
			VisualScaleMultiplier = 0.9,
			MaxHealthMultiplier = 1.2,
			AttackDamageMultiplier = 1.2,
		},
	},
	DefaultTemplateName = "Normal",
	SuperTemplateName = "Super",
	HealthBarOffset = Vector3.new(0, 2.8, 0),
	HealthBarSize = Vector2.new(28, 4),
	AliveColor = Color3.fromRGB(80, 170, 255),
	HitColor = Color3.fromRGB(255, 220, 120),
	DeadColor = Color3.fromRGB(40, 40, 40),
	RedName = "RedMinion",
	RedColor = Color3.fromRGB(255, 110, 110),
	RedAliveColor = Color3.fromRGB(255, 110, 110),
	RedHitColor = Color3.fromRGB(255, 210, 120),
	RedDeadColor = Color3.fromRGB(50, 50, 50),
	RedTargetTowerNames = { "BlueTower1", "BlueTower2", "BlueTower3" },
	RouteReachDistance = 4,
	Lanes = {
		Mid = {
			BlueSpawnPartName = "BlueSpawn",
			RedSpawnPartName = "RedSpawn",
			BlueWaypointPartNames = {},
			RedWaypointPartNames = {},
			TargetTowerNames = { "RedTower1", "RedTower2", "RedTower3" },
			RedTargetTowerNames = { "BlueTower1", "BlueTower2", "BlueTower3" },
		},
		Top = {
			BlueSpawnPartName = "BlueTopSpawn",
			RedSpawnPartName = "RedTopSpawn",
			BlueWaypointPartNames = { "BlueTopTurn" },
			RedWaypointPartNames = { "RedTopTurn" },
			TargetTowerNames = { "RedTopTower1", "RedTopTower2", "RedTopTower3" },
			RedTargetTowerNames = { "BlueTopTower1", "BlueTopTower2", "BlueTopTower3" },
		},
		Bottom = {
			BlueSpawnPartName = "BlueBottomSpawn",
			RedSpawnPartName = "RedBottomSpawn",
			BlueWaypointPartNames = { "BlueBottomTurn" },
			RedWaypointPartNames = { "RedBottomTurn" },
			TargetTowerNames = { "RedBottomTower1", "RedBottomTower2", "RedBottomTower3" },
			RedTargetTowerNames = { "BlueBottomTower1", "BlueBottomTower2", "BlueBottomTower3" },
		},
	},
}

Constants.Towers = {
	TowerFolderName = "Towers",
	RedTowerNames = {
		"RedTower1", "RedTower2", "RedTower3",
		"RedTopTower1", "RedTopTower2", "RedTopTower3",
		"RedBottomTower1", "RedBottomTower2", "RedBottomTower3",
	},
	BlueTowerNames = {
		"BlueTower1", "BlueTower2", "BlueTower3",
		"BlueTopTower1", "BlueTopTower2", "BlueTopTower3",
		"BlueBottomTower1", "BlueBottomTower2", "BlueBottomTower3",
	},
	TargetMinionName = "BlueMinion",
	BlueTargetMinionName = "RedMinion",
	AttackRange = 30,
	AttackDamage = 100,
	AttackInterval = 1.0,
	AttackFlashColor = Color3.fromRGB(255, 120, 120),
	BeamColor = Color3.fromRGB(255, 80, 80),
	BeamThickness = 0.8,
	BeamDuration = 0.12,
	MaxHealth = 600,
	AliveColor = Color3.fromRGB(170, 60, 60),
	HitColor = Color3.fromRGB(255, 180, 120),
	DeadColor = Color3.fromRGB(50, 50, 50),
	BaseMinionAggro = 100,
	BaseHeroAggro = 0,
	HeroAttackTowerAggro = 20,
	HeroAttackHeroUnderTowerAggro = 120,
}

Constants.Targeting = {
	HighlightOutlineColor = Color3.fromRGB(255, 230, 120),
	HighlightFillColor = Color3.fromRGB(255, 230, 120),
	HighlightFillTransparency = 0.85,
	HighlightOutlineTransparency = 0,
	GroundIndicatorThickness = 0.25,
	GroundIndicatorTransparency = 0.45,
	GroundIndicatorYOffset = 0.15,
}

Constants.CombatFx = {
	BasicAttack = {
		BeamColor = Color3.fromRGB(255, 245, 180),
		BeamThickness = 0.35,
		BeamDuration = 0.1,
		ImpactColor = Color3.fromRGB(255, 225, 140),
		ImpactSize = 1.8,
		ImpactDuration = 0.12,
		StartOffset = 2.5,
		ProjectileSize = Vector3.new(1.2, 1.2, 1.2),
		ProjectileSpeed = 80,
		MeleeColor = Color3.fromRGB(255, 255, 255),
		MeleeBeamThickness = 0.25,
		MeleeDuration = 0.22,
		MeleeHeightOffset = 2,
		MeleeSlashLength = 5,
		MeleeSlashSpreadDegrees = 18,
		MeleeSlashHeight = 4.2,
	},
}

Constants.Vision = {
	EnabledByDefault = true,
	UpdateInterval = 0.2,
	Radius = 50,
	BrushFolderName = "Brush",
}

Constants.Minimap = {
	FrameSize = Vector2.new(184, 202),
	CanvasSize = Vector2.new(164, 164),
	WorldSquare = {
		Enabled = true,
		CornerA = Vector2.new(361.838, 212.5),
		CornerB = Vector2.new(19.346, -128.836),
		OrientationTop = Vector2.new(62.521, 174.373),
		OrientationBottom = Vector2.new(62.521, 174.373),
	},
}

return Constants
