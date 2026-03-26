# Mobalox Phase 5 工作指导文档

> 阶段目标: 完善3v3对战体验，扩展英雄池，优化UI与特效

---

## 一、目标概述

### 1.1 核心目标

1. **扩展英雄池** - 从2个扩展到4-6个英雄
2. **完善UI** - 添加小地图、计分板
3. **丰富特效** - 完善音效与视觉特效
4. **3v3房间完善** - 队伍配合逻辑
5. **信号系统** - 快速沟通
6. **结算界面** - MVP展示

### 1.2 验收标准总览

| Slice | 功能 | 验收条件 |
|-------|------|----------|
| Slice 1 | 新英雄原型 | 4-6个可玩英雄，技能各具特色 |
| Slice 2 | 小地图 | 实时显示双方英雄、小兵、塔位置 |
| Slice 3 | 计分板 | 显示双方KDA、塔数 |
| Slice 4 | 音效系统 | 技能释放、命中、击杀等音效 |
| Slice 5 | 视觉特效 | 技能特效、击中反馈、光效优化 |
| Slice 6 | 3v3队伍逻辑 | 阵容搭配、位置分配 |
| Slice 7 | 信号系统 | 攻击/撤退/集合等快捷信号 |
| Slice 8 | 结算界面 | 游戏结束显示MVP、战绩 |

---

## 二、Slice 详细说明

### Slice 1: 英雄原型扩展 + 蓝条系统

**目标**: 将英雄池从2个扩展到4-6个，并实现蓝条(法力)系统

---

#### 1.1 蓝条系统 (Slice 1 子任务)

**目标**: 限制技能无限释放，增加策略性

**验收标准**:
```
1. 每个英雄有 Mana (法力值) 属性
2. 技能释放消耗法力值
3. 法力值不足时无法释放技能
4. 法力值自动恢复 (每秒回复)
5. 玩家回到出生点时，法力值回满
6. Recall (回城) 不消耗法力
7. 客户端显示蓝色法力条
8. 技能图标显示法力消耗数值
9. 法力值不足施法消耗时技能图标变灰警告
10. 升级时法力值上限增长（与血量成长机制一致）
```

**蓝条规则**:
| 参数 | 说明 |
|------|------|
| MaxMana | 最大法力值，每个英雄不同 |
| ManaRegen | 每秒回复法力，每个英雄不同 |
| Q技能消耗 | 技能Q的法力消耗，每个技能不同 |
| E技能消耗 | 技能E的法力消耗，每个技能不同 |
| R技能消耗 | 技能R的法力消耗，每个技能不同 |

**示例 (人类法师)**:
| 参数 | 值 |
|------|-----|
| MaxMana | 300 |
| ManaRegen | 10/秒 |
| Q技能消耗 | 30 |
| E技能消耗 | 40 |
| R技能消耗 | 80 |

**代码位置**:
- 配置: `ReplicatedStorage/Shared/Constants.luau` (HeroArchetypes 添加 Mana 属性)
- 服务器: `HeroService.luau` (法力属性管理)
- 服务器: `CombatService.luau` (技能消耗检查)
- 客户端: `ClientMain.local.luau` (法力条UI)

**实现步骤**:
1. 在 Constants.HeroArchetypes 中添加 Mana/ManaRegen 属性
2. 在 HeroService 中添加 Mana 属性管理
3. 在 CombatService 技能释放前检查法力值
4. 添加法力值自动恢复逻辑
5. 客户端添加蓝色法力条 UI
6. 法力值不足时显示提示

---

#### 1.2 英雄原型扩展

**当前状态**:
- 人类法师 (法师) - 已实现，需补充蓝条
- 兽人战士 (战士) - 已实现，需补充蓝条

**需要新增**:
- ElfArcher (精灵射手) - 已设计
- 人类刺客 (人类刺客) - 已设计
- DeadMage (亡灵法师) - 已设计
- Support (辅助) - 待设计
- Tank (坦克) - 待设计

---

#### 1.2.1 人类法师 详细设计 (补充蓝条)

**属性**:
| 参数 | 值 |
|------|-----|
| MaxHealth | 400 |
| BasicAttackRange | 12 |
| BasicAttackDamage | 20 |
| WalkSpeed | 16 |
| Mana | 200 |
| ManaRegen | 10/秒 |

**Q - 火球术**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle |
| 伤害 | 35 (+10/级) |
| 射程 | 28 |
| CD | 1.5秒 |
| 耗蓝 | 10 |

**E - 寒冰冲击**:
| 参数 | 值 |
|------|-----|
| 类型 | ProjectilePierceAoe |
| 伤害 | 28 (+8/级) |
| 射程 | 22 |
| CD | 4秒 |
| 耗蓝 | 15 |

**R - 烈焰风暴**:
| 参数 | 值 |
|------|-----|
| 类型 | GroundTargetDelayedAoeStun |
| 伤害 | 60 (+10/级) |
| 射程 | 40 |
| 范围 | 16 |
| 眩晕时间 | 0.5秒 |
| CD | 30秒 |
| 耗蓝 | 30 |

---

#### 1.2.2 兽人战士 详细设计 (补充蓝条)

**属性**:
| 参数 | 值 |
|------|-----|
| MaxHealth | 850 |
| BasicAttackRange | 14 |
| BasicAttackDamage | 32 |
| WalkSpeed | 16 |
| Mana | 100 |
| ManaRegen | 5/秒 |

**Q - 冲锋**:
| 参数 | 值 |
|------|-----|
| 类型 | Dash |
| 距离 | 20 |
| CD | 10秒 |
| 耗蓝 | 15 |

**E - 震击**:
| 参数 | 值 |
|------|-----|
| 类型 | AoeStun |
| 伤害 | 40 (+10/级) |
| 范围 | 14 |
| 眩晕时间 | 2.5秒 |
| CD | 10秒 |
| 耗蓝 | 20 |

**R - 狂暴**:
| 参数 | 值 |
|------|-----|
| 类型 | SelfBuffUltimate |
| 持续时间 | 15秒 |
| 效果 | 体型变大、普攻范围溅射 |
| CD | 60秒 |
| 耗蓝 | 30 |

---

#### 1.2.3 ElfArcher 详细设计

**属性**:
| 参数 | 值 |
|------|-----|
| MaxHealth | 350 |
| BasicAttackRange | 12 |
| BasicAttackDamage | 25 |
| WalkSpeed | 16 |
| Mana | 100 |
| ManaRegen | 2/秒 |

**Q - 寒冰箭**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle (锁定) |
| 伤害 | 100 |
| 射程 | 28 |
| CD | 3秒 |
| 耗蓝 | 10 |
| 减速 | 30% |
| 减速时间 | 4秒 |

**E - 多重箭**:
| 参数 | 值 |
|------|-----|
| 类型 | 扇形投射物 |
| 伤害 | 80/支 |
| 支数 | 5支 |
| 扇形角度 | 60度 (每15度一支) |
| 射程 | 28 |
| CD | 10秒 |
| 耗蓝 | 20 |

**R - 追踪箭**:
| 参数 | 值 |
|------|-----|
| 类型 | 引导锁定 |
| 伤害 | 200 |
| 射程 | 视野范围 |
| CD | 30秒 |
| 耗蓝 | 20 |
| 引导时间 | 2秒 |
| 效果 | 引导期间获得目标视野，结束后攻击 |
| 打断条件 | 玩家移动或目标死亡 |
| 打断效果 | 不扣蓝 |

---

#### 1.2.7 模型系统设计

**目标**：从占位符升级为真实 R15/R16 角色模型

**当前状态**：
- AI 敌人：圆柱占位
- 小兵：小方块
- 我方英雄：Roblox 默认角色

**目标状态**：
- 所有英雄使用 R15/R16 角色模型
- 每个英雄有专属武器模型挂载
- 每个技能有专属施法动画

---

##### 1.2.7.1 模型配置

**配置结构**：
```lua
Constants.HeroModels = {
    人类法师 = {
        ModelId = "123456789",       -- R15 模型 AssetId
        BodyColors = { ... },        -- 身体颜色配置
        Scale = { ... },             -- 缩放比例
    },
    兽人战士 = { ... },
    ElfArcher = { ... },
}
```

---

##### 1.2.7.2 ElfArcher 全链路示例 (完整开发流程)

**Step 1: 角色模型**

| 参数 | 值 |
|------|-----|
| 模型 | R15 Elf Archer (精灵射手) |
| ModelId | 待选 (AssetId) |
| 身高 | 1.0 - 1.2 倍标准 |
| 体型 | 瘦长型 |

---

**Step 2: 武器配置**

```lua
Constants.HeroWeapons = {
    ElfArcher = {
        WeaponModelId = "weapon_elf_bow",
        WeaponName = "Elven Bow",
        WeaponAttachPoint = "LeftHand",           -- 左手持弓
        WeaponOffset = Vector3.new(0, 0, 0),
        WeaponRotation = Vector3.new(0, 90, 0),
    }
}
```

**武器挂载脚本逻辑** (HeroService):
```lua
local function equipWeapon(character, weaponConfig)
    -- 从 ReplicatedStorage 加载武器模型
    local weaponTemplate = game.ReplicatedStorage.Weapons:FindFirstChild(weaponConfig.WeaponModelId)
    if not weaponTemplate then return end

    local weapon = weaponTemplate:Clone()
    local attachPart = character:FindFirstChild(weaponConfig.WeaponAttachPoint)
    if not attachPart then return end

    -- 挂载到指定关节
    weapon.Name = "HeroWeapon"
    weapon.Parent = character
    weapon:SetPrimaryPartCFrame(attachPart.CFrame * CFrame.new(weaponConfig.WeaponOffset) * CFrame.Angles(
        math.rad(weaponConfig.WeaponRotation.X),
        math.rad(weaponConfig.WeaponRotation.Y),
        math.rad(weaponConfig.WeaponRotation.Z)
    ))
end
```

---

**Step 3: 动画配置**

```lua
Constants.HeroAnimations = {
    ElfArcher = {
        -- 通用动作
        Idle = { AnimationId = "rbxassetid://123456789", Priority = Enum.AnimationPriority.Idle },
        Walk = { AnimationId = "rbxassetid://123456790", Priority = Enum.AnimationPriority.Movement },
        Attack = { AnimationId = "rbxassetid://123456791", Priority = Enum.AnimationPriority.Action },

        -- 技能动作
        SkillQ = {
            AnimationId = "rbxassetid://123456792",
            BlendTime = 0.1,
            FadeTime = 0.2,
            Priority = Enum.AnimationPriority.Action,
            Duration = 1.0,  -- 动画时长
        },
        SkillE = {
            AnimationId = "rbxassetid://123456793",
            BlendTime = 0.1,
            Priority = Enum.AnimationPriority.Action,
            Duration = 0.8,
        },
        SkillR = {
            AnimationId = "rbxassetid://123456794",  -- 引导动作
            BlendTime = 0.1,
            Priority = Enum.AnimationPriority.Action,
            Duration = 2.0,  -- 2秒引导
            Looping = true,   -- 引导时循环播放
        },
    }
}
```

**播放动画脚本逻辑** (CombatService):
```lua
local function playSkillAnimation(character, animationKey)
    local animConfig = Constants.HeroAnimations[heroArchetype][animationKey]
    if not animConfig then return end

    local humanoid = character:FindFirstChild("Humanoid")
    local animator = humanoid:FindFirstChild("Animator")

    local animation = Instance.new("Animation")
    animation.AnimationId = animConfig.AnimationId
    animation.Name = animationKey

    local track = animator:LoadAnimation(animation)
    track.Priority = animConfig.Priority or Enum.AnimationPriority.Action

    if animConfig.Looping then
        track.Looped = true
    end

    track:Play()

    -- 记录当前动画轨道，用于中断
    currentAnimationTrack = track

    return track
end
```

---

**Step 4: 技能与动画协同**

```lua
-- ElfArcher Q 寒冰箭 - 发射动画
SkillQ = {
    HasAnimation = true,
    AnimationKey = "SkillQ",
    AnimationDuration = 1.0,     -- 动画时长
    ProjectileSpawnTime = 0.3,  -- 投射物在动画何时生成
    SoundKey = "cast_ice",
}

-- ElfArcher R 追踪箭 - 引导动画
SkillR = {
    HasAnimation = true,
    AnimationKey = "SkillR",
    AnimationDuration = 2.0,     -- 2秒引导
    IsChanneling = true,         -- 引导技能
    ChannelingInterrupt = true,  -- 可被打断
    ChannelingMovement = false,  -- 引导时不能移动
}
```

**技能释放时序**:
```
1. 玩家按下 Q
2. 检查法力是否足够
3. 播放 Q 技能动画 (SkillQ)
4. 动画播放 0.3 秒后生成投射物
5. 投射物飞向目标
6. 命中目标造成伤害 + 减速效果
7. 动画结束
8. 开始技能冷却
```

---

##### 1.2.7.3 资源清单

**需要准备的资源**：

| 资源类型 | 来源 | 备注 |
|----------|------|------|
| R15 角色模型 | Roblox 官方/社区 | ElfArcher 需要精灵风格 |
| 武器模型 (弓) | Blender 制作/社区 | 需要能挂载到左手 |
| Idle 动画 | Blender 制作/社区 | 站立动作 |
| Walk 动画 | Blender 制作/社区 | 行走动作 |
| Attack 动画 | Blender 制作/社区 | 普攻动作 |
| SkillQ 动画 | Blender 制作/社区 | 射箭动作 |
| SkillE 动画 | Blender 制作/社区 | 多重箭动作 |
| SkillR 动画 | Blender 制作/社区 | 引导蓄力动作 |
| 技能音效 | 音效库 | 弓弦声、箭矢声 |

---

##### 1.2.7.4 开发优先级

| 优先级 | 内容 |
|--------|------|
| P0 | 角色模型加载 + 显示 |
| P1 | 武器挂载 |
| P2 | 通用动画 (Idle/Walk/Attack) |
| P3 | 技能动画 |
| P4 | 动画与技能协同 |

---

##### 1.2.7.5 其他英雄预留配置

```lua
-- 后续英雄复用此结构
Constants.HeroModels = {
    人类法师 = {
        ModelId = "...",
        Weapon = { WeaponModelId = "...", AttachPoint = "RightHand" },
        Animations = { ... }
    },
    兽人战士 = {
        ModelId = "...",
        Weapon = { WeaponModelId = "...", AttachPoint = "RightHand" },
        Animations = { ... }
    },
    ElfArcher = {
        ModelId = "...",
        Weapon = { WeaponModelId = "weapon_elf_bow", AttachPoint = "LeftHand" },
        Animations = { ... }
    },
}
```

---

#### 1.2.4 人类刺客 详细设计

**属性**:
| 参数 | 值 |
|------|-----|
| MaxHealth | 500 |
| BasicAttackRange | 7 |
| BasicAttackDamage | 40 |
| WalkSpeed | 18 |
| Mana | 100 |
| ManaRegen | 3/秒 |

**Q - 闪击**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle (锁定) |
| 伤害 | 50 |
| 射程 | 20 |
| CD | 8秒 |
| 耗蓝 | 10 |
| 效果 | 闪现到目标身边 |

**E - 刀扇**:
| 参数 | 值 |
|------|-----|
| 类型 | FacingConeAoe (面向扇形) ⚠️ 新类型 |
| 伤害 | 70 |
| 射程 | 20 |
| 扇形角度 | 45度 |
| CD | 15秒 |
| 耗蓝 | 15 |

**R - 割裂**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle (锁定) |
| 伤害 | 200 + 100 (持续10秒，每秒10) |
| 射程 | 10 |
| CD | 60秒 |
| 耗蓝 | 20 |
| 效果 | 立即造成200伤害 + 10秒内每秒掉10血 |
| 视觉 | 敌方头顶显示 wound + 倒计时 ⚠️ 新UI |

---

**⚠️ 需要新增的系统**:

| 序号 | 新增内容 | 说明 |
|------|----------|------|
| 1 | FacingConeAoe 技能类型 | 面向扇形攻击，需新增技能类型处理 |
| 2 | DoT 持续伤害系统 | Damage over Time，间隔扣血 |
| 3 | 头顶状态图标 | wound 状态 + 倒计时显示 |
| 4 | 位移到目标身边逻辑 | Q技能闪现到锁定目标位置 |

---

#### 1.2.5 DeadMage 详细设计

**属性**:
| 参数 | 值 |
|------|-----|
| MaxHealth | 400 |
| BasicAttackRange | 12 |
| BasicAttackDamage | 20 |
| WalkSpeed | 16 |
| Mana | 100 |
| ManaRegen | 10/秒 |

**Q - 鲜血虹吸 (Blood Siphon)**:
| 参数 | 值 |
|------|-----|
| 类型 | Channeling (引导) ⚠️ |
| 伤害 | 20/秒 |
| 治疗 | 20/秒 (自身吸血) |
| 射程 | 25 |
| 最大距离 | 50 (超出自动取消) |
| 持续时间 | 最大10秒 |
| 打断条件 | 移动或被眩晕 |
| CD | 20秒 |
| 耗蓝 | 20 |

**E - 白骨之握 (Bone Grip)**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle (锁定) |
| 伤害 | 100 |
| 射程 | 25 |
| 定身时间 | 2.5秒 |
| 效果 | 不能移动，可攻击/施法 |
| 视觉 | 头顶显示 trapped + 倒计时 ⚠️ |
| CD | 15秒 |
| 耗蓝 | 15 |

**R - 死亡之指 (Death Point)**:
| 参数 | 值 |
|------|-----|
| 类型 | TargetedSingle (锁定) |
| 伤害 | 240 |
| 射程 | 25 |
| 视觉 | 红光指向目标 ⚠️ |
| CD | 60秒 |
| 耗蓝 | 30 |

---

**⚠️ 需要新增的系统**:

| 序号 | 新增内容 | 说明 |
|------|----------|------|
| 1 | Channeling 引导技能 | 引导期间持续生效，移动/眩晕打断 |
| 2 | 吸血/生命偷取 | 从目标获取生命值给自己 |
| 3 | 最大距离检测 | 超出距离自动取消引导 |
| 4 | 定身状态 (Root) | 不能移动但可攻击/施法，区分于眩晕 |
| 5 | trapped 状态图标 | 头顶显示 trapped + 倒计时 |
| 6 | 指向性红光特效 | R技能红光指向目标 |

---

#### 1.2.8 待设计英雄

** Support (辅助)**:
- 待设计

** Tank (坦克)**:
- 待设计

**配置位置**: `ReplicatedStorage/Shared/Constants.luau` - HeroArchetypes

**实现步骤**:
1. 在 Constants 中定义新英雄原型属性
2. 在 CombatService 中添加新技能类型处理
3. 在客户端 ClientMain 添加新英雄选择
4. 测试各英雄技能正常释放

---

### Slice 2: 小地图系统

**目标**: 实时显示战场态势

**验收标准**:
```
1. 左上角显示小地图窗口
2. 显示双方基地位置(红/蓝点)
3. 显示防御塔位置(小塔图标)
4. 显示己方英雄位置(绿色点)
5. 显示敌方英雄位置(红色点，仅在视野内)
6. 显示小兵位置(仅己方小兵可见)
7. 玩家点击小地图可发送信号/指令
```

**代码位置**:
- 客户端: `StarterPlayerScripts/Client/ClientMain.local.luau`
- 需要新增小地图 UI 构建逻辑

**实现步骤**:
1. 创建小地图 Frame (150x150 像素)
2. 将世界坐标映射到小地图坐标
3. 每 0.1 秒刷新一次单位位置
4. 实现视野检测(敌方英雄仅在特定范围显示)
5. 添加点击交互功能

---

### Slice 3: 计分板系统

**目标**: 显示比赛数据统计

**验收标准**:
```
1. 按 Tab 键显示计分板
2. 显示双方队伍成员
3. 显示每位玩家: 击杀/死亡/助攻
4. 显示队伍总塔数
5. 显示比赛时间
6. 显示己方等级优势
```

**显示内容**:
```
┌─────────────────────────────────┐
│         Mobalox 3v3             │
├─────────────────────────────────┤
│  Red Team          Blue Team   │
│  ─────────────────────────────  │
│  Player1  5/2/3      Player4   │
│  Player2  3/4/2      Player5   │
│  Player3  2/1/4      Player6   │
│  ─────────────────────────────  │
│  Towers: 2          Towers: 3  │
│  Time: 12:30                    │
└─────────────────────────────────┘
```

**代码位置**:
- 客户端: 新建 ScoreboardUI 模块
- 服务器: 需要发送 KDA 更新事件

**实现步骤**:
1. 创建 ScoreboardGui (ScreenGui)
2. 定义数据结构存储 KDA
3. 在击杀/死亡时更新数据
4. 添加 Tab 键 toggle 逻辑
5. 实时刷新显示

---

### Slice 4: 音效系统

**目标**: 完善游戏音效反馈

**验收标准**:
```
1. 技能释放音效
2. 技能命中音效(区分命中小兵/英雄/塔)
3. 普攻命中音效
4. 英雄升级音效
5. 被攻击音效(低血量警告)
6. 塔被摧毁音效
7. 基地被摧毁音效(游戏结束)
8. 背景音乐(可选)
```

**音效列表**:
| 事件 | 音效类型 |
|------|----------|
| Q/E/R 释放 | ability_cast |
| 技能命中 | ability_hit |
| 普攻 | auto_attack |
| 击杀 | champion_kill |
| 升级 | level_up |
| 塔毁 | tower_destroyed |
| 游戏结束 | game_end |

**实现步骤**:
1. 整理音效资源文件
2. 在 Constants 中定义音效键
3. 在 CombatService 播放技能音效
4. 在各服务中植入对应音效
5. 添加音量控制(可选)

---

### Slice 5: 视觉特效优化

**目标**: 增强技能和战斗的视觉反馈

**验收标准**:
```
1. 每个英雄技能有独特的投射物外观
2. 命中时有粒子/光效反馈
3. 防御塔攻击有光束特效
4. 英雄死亡有倒地特效
5. 团灭/胜利有结算特效
6. UI 技能图标有冷却遮罩动画
```

**特效类型**:
- 投射物: 火焰球、冰箭、箭矢
- 命中: 爆炸粒子、光圈、闪烁
- 环境: 塔光束、基地光环

**实现步骤**:
1. 整理视觉特效资源
2. 在 Constants.AbilityVisuals 中定义每个技能的视觉
3. 在 CombatService 的技能释放时生成特效
4. 添加特效回收机制(性能优化)

---

### Slice 6: 3v3 队伍逻辑

**目标**: 完善3v3对战模式

**验收标准**:
```
1. 房间可创建 3v3 模式
2. 每队最多3名玩家
3. 3路地图支持(上中下三路)
4. 队伍语音/信号系统(简单)
5. 阵容合理分配提示
```

**地图设计**:
```
        红方基地
           │
    上路  │  下路
           │
    ─────┼─────
         │
       中路
         │
    ─────┼─────
           │
    上路  │  下路
           │
        蓝方基地
```

**当前 1v1 vs 3v3 差异**:
| 1v1 | 3v3 |
|-----|-----|
| 单路 | 三路 |
| 1小兵/波 | 2小兵/波/路 |
| 1-2塔 | 每路2塔+高地塔 |

**实现步骤**:
1. 更新 Constants.Rooms 支持 TeamSize = 3
2. 修改地图生成逻辑(3路)
3. 调整小兵生成(每路波次)
4. 验证3v3房间流程

---

### Slice 7: 信号系统

**目标**: 快速队伍沟通

**验收标准**:
```
1. 快捷键发送信号 (1-5数字键)
2. 信号类型: 进攻、撤退、集合、危险、等我
3. 信号在地图和小地图显示位置
4. 信号有冷却时间 (30秒)
5. 显示发送者
```

**信号列表**:
| 按键 | 信号 | 图标颜色 |
|------|------|----------|
| 1 | 进攻! | 红色 |
| 2 | 撤退! | 蓝色 |
| 3 | 集合 | 绿色 |
| 4 | 危险! | 黄色 |
| 5 | 等等我 | 白色 |

**代码位置**:
- 客户端: `ClientMain.local.luau` (按键监听)
- 新增 RemoteEvent: `RequestPing`

**实现步骤**:
1. 定义信号类型和图标
2. 监听数字键输入
3. 发送信号到服务器
4. 服务器广播给己方
5. 在地图显示信号图标

---

### Slice 8: 结算界面

**目标**: 游戏结束展示战绩

**验收标准**:
```
1. 游戏结束后显示结算面板
2. 显示双方队伍成员
3. 显示每位玩家: 击杀/死亡/助攻/等级
4. 显示队伍总塔数/基地状态
5. 评选MVP (KDA + 贡献计算)
6. 胜方/败方不同颜色显示
7. "再来一局"按钮
```

**结算面板示例**:
```
┌─────────────────────────────────┐
│           胜利!                 │
├─────────────────────────────────┤
│  蓝方 (胜)         红方 (败)    │
│  ─────────────────────────────  │
│  Player1  8/2/5    Player4  2/5 │
│  Player2  5/3/4    Player5  3/4 │
│  Player3  6/2/3    Player6  4/3 │
│  ─────────────────────────────  │
│  MVP: Player1                   │
│  伤害: 15000   治疗: 5000       │
└─────────────────────────────────┘
```

**代码位置**:
- 服务器: `BaseService.luau` (游戏结束触发)
- 服务器: `MatchService.luau` (计算MVP)
- 客户端: `ClientMain.local.luau` (显示结算)

**MVP计算公式**:
```
MVP分数 = 击杀*3 + 助攻*2 - 死亡 + 伤害贡献 + 治疗贡献
```

**实现步骤**:
1. 游戏结束时广播结果
2. 收集所有玩家数据
3. 计算MVP分数
4. 显示结算UI
5. 处理"再来一局"按钮

---

## 三、技术架构

### 3.1 服务依赖

```
Phase 5 新增/修改服务:
├── Constants.luau (扩展)
│   ├── HeroArchetypes (新增英雄)
│   ├── AbilityVisuals (新增视觉配置)
│   └── SoundFx (新增音效配置)
├── CombatService.luau (扩展)
│   ├── 新技能类型处理
│   └── 音效/特效触发
├── RoomService.luau (修改)
│   └── 3v3 房间逻辑
└── ClientMain.local.luau (扩展)
    ├── 小地图系统
    ├── 计分板系统
    └── 音效播放
```

### 3.2 新增 RemoteEvent

```lua
Constants.Remotes = {
    -- 新增
    PlaySound = "PlaySound",
    UpdateMinimap = "UpdateMinimap",
    UpdateScoreboard = "UpdateScoreboard",
    -- 现有 (保留)
    RequestCastAbility = "RequestCastAbility",
    ...
}
```

---

## 四、Milestone 里程碑

### Milestone 1: 英雄扩展 + 蓝条 (第1-2周)
- [ ] 蓝条系统 (法力值/消耗/恢复)
- [ ] 客户端法力条 UI
- [ ] 新增2个英雄原型
- [ ] 配置技能数据
- [ ] 客户端可选择
- [ ] 技能可正常释放

### Milestone 2: UI系统 (第2-3周)
- [ ] 小地图显示
- [ ] 计分板显示
- [ ] Tab 键交互

### Milestone 3: 特效与音效 (第3-4周)
- [ ] 音效资源整理
- [ ] 技能特效
- [ ] 战斗反馈优化

### Milestone 4: 3v3完善 (第4-5周)
- [ ] 3v3房间支持
- [ ] 3路地图调整
- [ ] 完整测试

### Milestone 5: 信号与结算 (第5-6周)
- [ ] 信号系统
- [ ] 结算界面
- [ ] MVP评选

---

## 五、验收检查表

### Slice 1: 英雄原型
- [ ] 新增至少2个可玩英雄
- [ ] 每个英雄有3个技能(Q/E/R)
- [ ] 英雄选择界面显示新英雄
- [ ] 服务器正确处理新英雄技能

### Slice 2: 小地图
- [ ] 小地图窗口显示
- [ ] 己方单位可见
- [ ] 敌方单位(视野内)可见
- [ ] 防御塔/基地位置正确

### Slice 3: 计分板
- [ ] Tab 键可开关
- [ ] KDA 显示正确
- [ ] 塔数显示正确
- [ ] 实时刷新

### Slice 4: 音效
- [ ] 技能释放有音效
- [ ] 击杀有音效
- [ ] 塔毁有音效
- [ ] 可控制音量

### Slice 5: 视觉特效
- [ ] 技能有投射物特效
- [ ] 命中有反馈特效
- [ ] 塔攻击有光束

### Slice 6: 3v3
- [ ] 可创建3v3房间
- [ ] 3路地图正常
- [ ] 小兵按路生成
- [ ] 胜负判定正常

### Slice 7: 信号系统
- [ ] 数字键1-5发送信号
- [ ] 信号在小地图显示
- [ ] 信号有冷却时间
- [ ] 己方可见信号

### Slice 8: 结算界面
- [ ] 游戏结束显示结算
- [ ] 显示双方KDA
- [ ] 评选MVP
- [ ] 胜方/败方不同样式
- [ ] "再来一局"按钮

---

## 六、注意事项

1. **向后兼容** - 新增内容不能破坏现有的1v1模式
2. **性能优化** - 小地图刷新频率控制在 0.1-0.2 秒
3. **资源配置** - 音效/特效文件需要整理到 Resources 文件夹
4. **测试覆盖** - 每个 Milestone 完成后需要进行功能测试

---

**Phase 5 目标: 完善3v3对战体验，达到可玩状态**
