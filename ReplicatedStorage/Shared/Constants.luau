local Constants = {}
print("Constants module loaded")

Constants.Remotes = {
	FolderName = "Remotes",
	RequestCastAbility = "RequestCastAbility",
	PlayAbilityFx = "PlayAbilityFx",
}

Constants.AbilityKeys = {
	Q = "Q",
}

Constants.AbilityRules = {
	Q = {
		CooldownTime = 1.5,
		Damage = 35,
	},
}

Constants.AbilityVisuals = {
	Q = {
		PartName = "QSkillFx",
		Size = Vector3.new(4, 4, 4),
		Color = Color3.fromRGB(255, 170, 0),
		StartOffset = 6,
		StepDistance = 2,
		StepCount = 30,
		StepTime = 0.03,
	},
}

Constants.DummyTarget = {
	MaxHealth = 100,
	RespawnDelay = 3,
	AliveColor = Color3.fromRGB(255, 255, 255),
	HitColor = Color3.fromRGB(255, 0, 0),
	DeadColor = Color3.fromRGB(60, 60, 60),
}

Constants.Minions = {
	SpawnFolderName = "Spawns",
	SpawnPartName = "BlueSpawn",
	MinionFolderName = "Minions",
	TargetTowerNames = { "RedTower", "RedTower2" },
	MaxActive = 4,
	SpawnInterval = 2,
	SpawnCount = 4,
	SpawnSpacing = 4,
	SeparationRadius = 4,
	SeparationStrength = 1.2,
	Name = "BlueMinion",
	Size = Vector3.new(3, 3, 3),
	Color = Color3.fromRGB(80, 170, 255),
	MaxHealth = 120,
	MoveSpeed = 8,
	AttackRange = 6,
	AttackDamage = 10,
	AttackInterval = 1,
	AliveColor = Color3.fromRGB(80, 170, 255),
	HitColor = Color3.fromRGB(255, 220, 120),
	DeadColor = Color3.fromRGB(40, 40, 40),
}

Constants.Towers = {
	TowerFolderName = "Towers",
	RedTowerNames = { "RedTower", "RedTower2" },
	TargetMinionName = "BlueMinion",
	AttackRange = 30,
	AttackDamage = 35,
	AttackInterval = 1.0,
	AttackFlashColor = Color3.fromRGB(255, 120, 120),
	BeamColor = Color3.fromRGB(255, 80, 80),
	BeamThickness = 0.8,
	BeamDuration = 0.12,
	MaxHealth = 300,
	AliveColor = Color3.fromRGB(170, 60, 60),
	HitColor = Color3.fromRGB(255, 180, 120),
	DeadColor = Color3.fromRGB(50, 50, 50),
}

return Constants
