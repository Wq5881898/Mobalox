# Mobalox Phase 5 工作指导文档（增强版）

> 阶段目标: 完善 3v3 对战体验，扩展英雄池，优化 UI、特效、模型与战斗反馈。
>
> 本文档用途: 作为 Phase 5 的执行文档、拆任务文档、联调文档与验收文档。

---

## 一、目标概述

### 1.1 核心目标

1. **扩展英雄池** - 从 2 个扩展到 4-6 个英雄
2. **完善 UI** - 添加小地图、计分板
3. **丰富特效** - 完善音效与视觉特效
4. **3v3 房间完善** - 队伍配合逻辑
5. **信号系统** - 快速沟通
6. **结算界面** - 输赢、战绩展示与后续统计扩展位预留
7. **模型升级** - 英雄模型、武器挂载、技能动画链路跑通
8. **复杂技能验证** - DoT、Root、Channeling、扇形技能等复杂机制在 Phase 5 内完成验证

### 1.2 验收标准总览

| Slice    | 功能       | 验收条件                                         |
| -------- | -------- | -------------------------------------------- |
| Slice 1  | 新英雄原型    | 4-6 个可玩英雄，技能各具特色                             |
| Slice 2  | 小地图      | 实时显示双方英雄、小兵、塔位置，并为信号系统提供点击基础能力             |
| Slice 3  | 计分板      | 显示双方 KDA、塔数，并提供 PC / 移动端入口                  |
| Slice 4  | 音效系统     | 技能释放、命中、击杀等音效                                |
| Slice 5  | 视觉特效     | 技能特效、击中反馈、光效优化                               |
| Slice 6  | 3v3 队伍逻辑 | 阵容搭配、位置分配                                    |
| Slice 7  | 信号系统     | 小地图点击 + 快捷信号按钮沟通                             |
| Slice 8  | 结算界面     | 游戏结束显示输赢、战绩与统计扩展位                          |
| Slice 9  | 模型/武器/动画 | 至少 1 个英雄跑通完整模型-武器-动画-技能协同链路                  |
| Slice 10 | 复杂机制验证   | DoT、Root、Channeling、FacingConeAoe 等机制可运行并可测试 |

---

## 二、Phase 5 范围原则（本阶段执行边界）

### 2.1 本阶段总原则

Phase 5 采用 **“先完整尝试，再基于测试结果决定是否简化”** 的开发原则。

也就是说：

- 模型、武器挂载、动画，不后移到 Phase 6，先在 Phase 5 落地。
- DoT、Root、Channeling、扇形技能等复杂机制，不后移到 Phase 6，先在 Phase 5 验证。
- 如开发过程中发现实现成本、性能、联调复杂度明显过高，可在 **Phase 5 内部评审后简化方案**，但不先默认删减。

### 2.2 范围控制方式

为避免范围膨胀，Phase 5 不是“无限加内容”，而是按以下规则推进：

1. **所有目标都在本阶段尝试完成**。
2. **每个目标必须先有基础可运行版本，再做增强版本**。
3. **复杂功能优先完成最小可验证链路**，不要一开始就做满配资源。 3.1 但复杂技能一旦进入实现，必须先接入统一机制框架，不允许临时单技能写法长期保留。
4. **简化是 Phase 5 的测试结论，不是开发前提**。

### 2.3 本阶段必须完成的完整能力

- 4-6 个英雄原型可玩
- 蓝条与技能消耗体系闭环
- 小地图、计分板、结算 UI 闭环
- 3v3 房间、三路地图、小兵、塔、胜负闭环
- 信号系统可用于队伍沟通
- 音效与视觉特效形成基础战斗反馈
- 至少 1 个英雄跑通模型、武器挂载、技能动画完整链路
- 至少 3 类复杂机制跑通并通过多人实机测试

### 2.4 可接受的阶段内简化方式

以下“简化”只允许在 Phase 5 开发过程中、通过验证后决定采用：

- 某英雄先用通用移动/施法动画占位，但动画接口必须保留
- 某英雄先用占位武器模型，但挂载接口必须保留
- 复杂状态图标先做基础图标+数字倒计时，不强求第一版美术完成度
- 复杂技能先做功能验证版，再升级视觉与交互表现

---

## 三、Slice 详细说明

### Slice 1: 英雄原型扩展 + 蓝条系统

**目标**: 将英雄池从 2 个扩展到 4-6 个，并实现蓝条(法力)系统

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

| 参数        | 说明                |
| --------- | ----------------- |
| MaxMana   | 最大法力值，每个英雄不同      |
| ManaRegen | 每秒回复法力，每个英雄不同     |
| Q技能消耗     | 技能 Q 的法力消耗，每个技能不同 |
| E技能消耗     | 技能 E 的法力消耗，每个技能不同 |
| R技能消耗     | 技能 R 的法力消耗，每个技能不同 |

**示例 (人类法师)**:

| 参数        | 值    |
| --------- | ---- |
| MaxMana   | 300  |
| ManaRegen | 10/秒 |
| Q技能消耗     | 30   |
| E技能消耗     | 40   |
| R技能消耗     | 80   |

**代码位置**:

- 配置: `ReplicatedStorage/Shared/Constants.luau` (HeroArchetypes 添加 Mana 属性)
- 服务器: `HeroService.luau` (法力属性管理)
- 服务器: `CombatService.luau` (技能消耗检查)
- 客户端: `ClientMain.local.luau` (法力条 UI)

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
- Support (辅助) - 已设计

---

#### 1.2.1 人类法师 详细设计 (补充蓝条)

**属性**:

| 参数                | 值    |
| ----------------- | ---- |
| MaxHealth         | 400  |
| BasicAttackRange  | 12   |
| BasicAttackDamage | 20   |
| WalkSpeed         | 16   |
| Mana              | 200  |
| ManaRegen         | 10/秒 |

**Q - 火球术**:

| 参数 | 值              |
| -- | -------------- |
| 类型 | TargetedSingle |
| 伤害 | 35 (+10/级)     |
| 射程 | 28             |
| CD | 1.5秒           |
| 耗蓝 | 10             |

**E - 寒冰冲击**:

| 参数 | 值                   |
| -- | ------------------- |
| 类型 | ProjectilePierceAoe |
| 伤害 | 28 (+8/级)           |
| 射程 | 22                  |
| CD | 4秒                  |
| 耗蓝 | 15                  |

**R - 烈焰风暴**:

| 参数   | 值                          |
| ---- | -------------------------- |
| 类型   | GroundTargetDelayedAoeStun |
| 伤害   | 60 (+10/级)                 |
| 射程   | 40                         |
| 范围   | 16                         |
| 眩晕时间 | 0.5秒                       |
| CD   | 30秒                        |
| 耗蓝   | 30                         |

---

#### 1.2.2 兽人战士 详细设计 (补充蓝条)

**属性**:

| 参数                | 值   |
| ----------------- | --- |
| MaxHealth         | 850 |
| BasicAttackRange  | 14  |
| BasicAttackDamage | 32  |
| WalkSpeed         | 16  |
| Mana              | 100 |
| ManaRegen         | 5/秒 |

**Q - 冲锋**:

| 参数 | 值    |
| -- | ---- |
| 类型 | Dash |
| 距离 | 20   |
| CD | 10秒  |
| 耗蓝 | 15   |

**E - 震击**:

| 参数   | 值          |
| ---- | ---------- |
| 类型   | AoeStun    |
| 伤害   | 40 (+10/级) |
| 范围   | 14         |
| 眩晕时间 | 2.5秒       |
| CD   | 10秒        |
| 耗蓝   | 20         |

**R - 狂暴**:

| 参数   | 值                |
| ---- | ---------------- |
| 类型   | SelfBuffUltimate |
| 持续时间 | 15秒              |
| 效果   | 体型变大、普攻范围溅射      |
| CD   | 60秒              |
| 耗蓝   | 30               |

---

#### 1.2.3 ElfArcher 详细设计

**属性**:

| 参数                | 值   |
| ----------------- | --- |
| MaxHealth         | 350 |
| BasicAttackRange  | 12  |
| BasicAttackDamage | 25  |
| WalkSpeed         | 16  |
| Mana              | 100 |
| ManaRegen         | 2/秒 |

**Q - 寒冰箭**:

| 参数   | 值                   |
| ---- | ------------------- |
| 类型   | TargetedSingle (锁定) |
| 伤害   | 100                 |
| 射程   | 28                  |
| CD   | 3秒                  |
| 耗蓝   | 10                  |
| 减速   | 30%                 |
| 减速时间 | 4秒                  |

**E - 多重箭**:

| 参数   | 值              |
| ---- | -------------- |
| 类型   | 扇形投射物          |
| 伤害   | 80/支           |
| 支数   | 5支             |
| 扇形角度 | 60度 (每 15 度一支) |
| 射程   | 28             |
| CD   | 10秒            |
| 耗蓝   | 20             |

**R - 追踪箭**:

| 参数   | 值                |
| ---- | ---------------- |
| 类型   | 引导锁定             |
| 伤害   | 200              |
| 射程   | 视野范围             |
| CD   | 30秒              |
| 耗蓝   | 20               |
| 引导时间 | 2秒               |
| 效果   | 引导期间获得目标视野，结束后攻击 |
| 打断条件 | 玩家移动或目标死亡        |
| 打断效果 | 不扣蓝              |

---

#### 1.2.4 人类刺客 详细设计

**属性**:

| 参数                | 值   |
| ----------------- | --- |
| MaxHealth         | 500 |
| BasicAttackRange  | 7   |
| BasicAttackDamage | 40  |
| WalkSpeed         | 18  |
| Mana              | 100 |
| ManaRegen         | 3/秒 |

**Q - 闪击**:

| 参数 | 值                   |
| -- | ------------------- |
| 类型 | TargetedSingle (锁定) |
| 伤害 | 50                  |
| 射程 | 20                  |
| CD | 8秒                  |
| 耗蓝 | 10                  |
| 效果 | 闪现到目标身边             |

**E - 刀扇**:

| 参数   | 值                           |
| ---- | --------------------------- |
| 类型   | FacingConeAoe (面向扇形) ⚠️ 新类型 |
| 伤害   | 70                          |
| 射程   | 20                          |
| 扇形角度 | 45度                         |
| CD   | 15秒                         |
| 耗蓝   | 15                          |

**R - 割裂**:

| 参数 | 值                           |
| -- | --------------------------- |
| 类型 | TargetedSingle (锁定)         |
| 伤害 | 200 + 100 (持续10秒，每秒10)      |
| 射程 | 10                          |
| CD | 60秒                         |
| 耗蓝 | 20                          |
| 效果 | 立即造成 200 伤害 + 10 秒内每秒掉 10 血 |
| 视觉 | 敌方头顶显示 wound + 倒计时 ⚠️ 新 UI  |

**⚠️ 需要新增的系统**:

| 序号 | 新增内容               | 说明                    |
| -- | ------------------ | --------------------- |
| 1  | FacingConeAoe 技能类型 | 面向扇形攻击，需新增技能类型处理      |
| 2  | DoT 持续伤害系统         | Damage over Time，间隔扣血 |
| 3  | 头顶状态图标             | wound 状态 + 倒计时显示      |
| 4  | 位移到目标身边逻辑          | Q 技能闪现到锁定目标位置         |

---

#### 1.2.5 DeadMage 详细设计

**属性**:

| 参数                | 值    |
| ----------------- | ---- |
| MaxHealth         | 400  |
| BasicAttackRange  | 12   |
| BasicAttackDamage | 20   |
| WalkSpeed         | 16   |
| Mana              | 100  |
| ManaRegen         | 10/秒 |

**Q - 鲜血虹吸 (Blood Siphon)**:

| 参数   | 值                  |
| ---- | ------------------ |
| 类型   | Channeling (引导) ⚠️ |
| 伤害   | 20/秒               |
| 治疗   | 20/秒 (自身吸血)        |
| 射程   | 25                 |
| 最大距离 | 50 (超出自动取消)        |
| 持续时间 | 最大 10 秒            |
| 打断条件 | 移动或被眩晕             |
| CD   | 20秒                |
| 耗蓝   | 20                 |

**E - 白骨之握 (Bone Grip)**:

| 参数   | 值                     |
| ---- | --------------------- |
| 类型   | TargetedSingle (锁定)   |
| 伤害   | 100                   |
| 射程   | 25                    |
| 定身时间 | 2.5秒                  |
| 效果   | 不能移动，可攻击/施法           |
| 视觉   | 头顶显示 trapped + 倒计时 ⚠️ |
| CD   | 15秒                   |
| 耗蓝   | 15                    |

**R - 死亡之指 (Death Point)**:

| 参数 | 值                   |
| -- | ------------------- |
| 类型 | TargetedSingle (锁定) |
| 伤害 | 240                 |
| 射程 | 25                  |
| 视觉 | 红光指向目标 ⚠️           |
| CD | 60秒                 |
| 耗蓝 | 30                  |

**⚠️ 需要新增的系统**:

| 序号 | 新增内容            | 说明                 |
| -- | --------------- | ------------------ |
| 1  | Channeling 引导技能 | 引导期间持续生效，移动/眩晕打断   |
| 2  | 吸血/生命偷取         | 从目标获取生命值给自己        |
| 3  | 最大距离检测          | 超出距离自动取消引导         |
| 4  | 定身状态 (Root)     | 不能移动但可攻击/施法，区分于眩晕  |
| 5  | trapped 状态图标    | 头顶显示 trapped + 倒计时 |
| 6  | 指向性红光特效         | R 技能红光指向目标         |

---

#### 1.2.6 Support（辅助）详细设计

**英雄名称**：兽人医师

**英雄定位**： 远程辅助，核心作用是为队友提供攻击增益与群体恢复。 不以单体爆发为主，重点提升团队持续作战能力与推进容错率。

**属性**:

| 参数                | 值   |
| ----------------- | --- |
| MaxHealth         | 520 |
| BasicAttackRange  | 11  |
| BasicAttackDamage | 18  |
| WalkSpeed         | 16  |
| Mana              | 180 |
| ManaRegen         | 8/秒 |

> 血量设计口径：低于兽人战士（850），高于人类法师（400）。

**Q - 激发**:

| 参数    | 值                |
| ----- | ---------------- |
| 类型    | TargetedAllyBuff |
| 效果    | 给选中的友方单位增加攻击力    |
| 攻击力加成 | +18              |
| 持续时间  | 5秒               |
| 射程    | 24               |
| CD    | 8秒               |
| 耗蓝    | 15               |

**设计说明**：

- 可对友方英雄施放。
- 若后续需要，也可扩展为可对友方小兵施放，用于推进验证。
- 初版先采用固定攻击力加成，不先引入百分比加成，便于平衡测试。

**E - 治疗波**:

| 参数  | 值                        |
| --- | ------------------------ |
| 类型  | FacingWaveHeal           |
| 效果  | 朝面向方向释放一道治疗波，回复路径上友方单位生命 |
| 治疗量 | 70                       |
| 射程  | 22                       |
| 波宽  | 8                        |
| CD  | 10秒                      |
| 耗蓝  | 20                       |

**设计说明**：

- 技能表现方式参考人类法师 E，但目标改为友方治疗而非敌方伤害。
- 命中逻辑为“面向方向一定距离内的矩形/波形范围治疗”。
- 初版不附带净化、加速或护盾，先验证面向型治疗技能手感。

**R - 群体治疗**:

| 参数  | 值                     |
| --- | --------------------- |
| 类型  | SelfCenteredAoeHeal   |
| 效果  | 以自身为圆心，对半径内友方单位进行群体治疗 |
| 治疗量 | 150                   |
| 半径  | 20                    |
| CD  | 35秒                   |
| 耗蓝  | 35                    |

**设计说明**：

- 以施法者自身为中心，适合跟团或守塔时使用。
- 初版为瞬发群体治疗，不附带持续治疗效果。
- 后续若测试发现强度不足，可考虑增加短暂治疗特效或小幅持续回复，但 Phase 5 初版先做瞬发版。

**是否包含治疗/护盾/增益**：

- 包含治疗
- 包含攻击增益
- 不包含护盾

**是否包含位移或控制**：

- 不包含位移
- 不包含硬控制

**是否包含资源特殊机制**：

- 不包含
- 使用标准 Mana 体系

**实现提示**：

1. Q 依赖 TargetedAllyBuff 类型或通用 Buff 系统。
2. E 依赖新的 FacingWaveHeal 类型，建议复用 FacingConeAoe / 投射波方向判定思路，但目标筛选改为友军。
3. R 可复用 AOE 检测逻辑，只是目标改为友军、效果改为治疗。
4. 治疗数据应计入 MatchStatsService 中的 `HealingDone`。

---

#### 1.2.7 备注

**说明**：

- Tank（坦克）英雄设计暂不纳入当前文档细化范围。
- 当前 Phase 5 优先完成已确定英雄、复杂机制框架、模型/武器/动画链路与 3v3 闭环。
- 若后续需要补 Tank，再单独开新小节设计。

---

#### 1.2.8 模型系统设计

**目标**：从占位符升级为真实 R15/R16 角色模型

**当前状态**：

- AI 敌人：圆柱占位
- 小兵：小方块
- 我方英雄：Roblox 默认角色

**目标状态**：

- 所有英雄使用 R15/R16 角色模型
- 每个英雄有专属武器模型挂载
- 每个技能有专属施法动画

##### 1.2.8.1 模型配置

**配置结构**：

```lua
Constants.HeroModels = {
    人类法师 = {
        ModelId = "123456789",
        BodyColors = { ... },
        Scale = { ... },
    },
    兽人战士 = { ... },
    ElfArcher = { ... },
}
```

##### 1.2.8.2 ElfArcher 全链路示例 (完整开发流程)

**Step 1: 角色模型**

| 参数      | 值                     |
| ------- | --------------------- |
| 模型      | R15 Elf Archer (精灵射手) |
| ModelId | 待选 (AssetId)          |
| 身高      | 1.0 - 1.2 倍标准         |
| 体型      | 瘦长型                   |

**Step 2: 武器配置**

```lua
Constants.HeroWeapons = {
    ElfArcher = {
        WeaponModelId = "weapon_elf_bow",
        WeaponName = "Elven Bow",
        WeaponAttachPoint = "LeftHand",
        WeaponOffset = Vector3.new(0, 0, 0),
        WeaponRotation = Vector3.new(0, 90, 0),
    }
}
```

**武器挂载脚本逻辑** (HeroService):

```lua
local function equipWeapon(character, weaponConfig)
    local weaponTemplate = game.ReplicatedStorage.Weapons:FindFirstChild(weaponConfig.WeaponModelId)
    if not weaponTemplate then return end

    local weapon = weaponTemplate:Clone()
    local attachPart = character:FindFirstChild(weaponConfig.WeaponAttachPoint)
    if not attachPart then return end

    weapon.Name = "HeroWeapon"
    weapon.Parent = character
    weapon:SetPrimaryPartCFrame(attachPart.CFrame * CFrame.new(weaponConfig.WeaponOffset) * CFrame.Angles(
        math.rad(weaponConfig.WeaponRotation.X),
        math.rad(weaponConfig.WeaponRotation.Y),
        math.rad(weaponConfig.WeaponRotation.Z)
    ))
end
```

**Step 3: 动画配置**

```lua
Constants.HeroAnimations = {
    ElfArcher = {
        Idle = { AnimationId = "rbxassetid://123456789", Priority = Enum.AnimationPriority.Idle },
        Walk = { AnimationId = "rbxassetid://123456790", Priority = Enum.AnimationPriority.Movement },
        Attack = { AnimationId = "rbxassetid://123456791", Priority = Enum.AnimationPriority.Action },

        SkillQ = {
            AnimationId = "rbxassetid://123456792",
            BlendTime = 0.1,
            FadeTime = 0.2,
            Priority = Enum.AnimationPriority.Action,
            Duration = 1.0,
        },
        SkillE = {
            AnimationId = "rbxassetid://123456793",
            BlendTime = 0.1,
            Priority = Enum.AnimationPriority.Action,
            Duration = 0.8,
        },
        SkillR = {
            AnimationId = "rbxassetid://123456794",
            BlendTime = 0.1,
            Priority = Enum.AnimationPriority.Action,
            Duration = 2.0,
            Looping = true,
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

    local track = animator:LoadAnimation(animation)
    track.Priority = animConfig.Priority or Enum.AnimationPriority.Action
    track:Play(animConfig.BlendTime or 0.1)

    return track
end
```

**Step 4: 技能时序协同**

| 技能    | 动画      | 技能判定时机               |
| ----- | ------- | -------------------- |
| Q 寒冰箭 | 拉弓 → 放箭 | 放箭瞬间生成投射物            |
| E 多重箭 | 快速拉弓    | 动画 0.25 秒时一次性生成 5 支箭 |
| R 追踪箭 | 蓄力引导    | 引导完成后发射              |

**Step 5: 验收目标**

- 角色模型替换后可正常移动、受击、死亡、复活
- 武器挂载位置正确，不因动画漂移严重
- 技能动画与伤害判定对齐
- 被打断时动画和技能状态能正常结束

**说明**：本示例作为 Phase 5 模型-武器-动画链路标准样板，其他英雄可按相同结构扩展。

---

### Slice 2: 小地图系统

**目标**: 显示战场全局信息，并为信号系统提供点击基础能力

**验收标准**:

```
1. 屏幕右上角显示小地图
2. 小地图显示双方防御塔位置
3. 小地图显示己方英雄位置
4. 小地图显示敌方英雄位置(若在视野范围内)
5. 小地图显示小兵位置
6. 为 Slice 7 提供小地图点击信号的基础能力
```

**代码位置**:

- 客户端: `ClientMain.local.luau` (UI 绘制)
- 服务器: 新增 `MinimapService.luau`

**实现步骤**:

1. 设计小地图 UI 框架
2. 配置地图坐标映射
3. 同步单位位置到客户端
4. 绘制图标 (英雄/小兵/塔)
5. 添加视野逻辑
6. 提供点击坐标到世界坐标的换算接口

---

### Slice 3: 计分板

**目标**: 显示对局数据，并兼顾 PC 与移动端入口

**验收标准**:

```
1. PC 端按 Tab 键显示/隐藏计分板
2. 移动端提供计分板按钮入口
3. 显示双方玩家名称
4. 显示 K/D/A (击杀/死亡/助攻)
5. 显示英雄等级
6. 显示已摧毁防御塔数
7. 实时更新数据
```

**计分板布局**:

```
┌─────────────────────────────┐
│ 蓝方              红方       │
├─────────────────────────────┤
│ 玩家1  3/1/2  Lv4  塔:1      │
│ 玩家2  1/2/3  Lv3  塔:0      │
│ 玩家3  2/0/1  Lv4  塔:1      │
├─────────────────────────────┤
│ 玩家4  1/3/1  Lv3  塔:0      │
│ 玩家5  0/2/2  Lv3  塔:0      │
│ 玩家6  2/1/1  Lv4  塔:1      │
└─────────────────────────────┘
```

**代码位置**:

- 客户端: `ClientMain.local.luau` (UI)
- 服务器: `MatchService.luau` 或 `MatchStatsService.luau` (统计数据)

**实现步骤**:

1. 收集击杀/死亡/助攻数据
2. 设计计分板 UI
3. 保留 PC 端 Tab 键切换
4. 增加移动端按钮入口
5. 实时同步数据

---

### Slice 4: 音效系统

**目标**: 增强战斗反馈

**验收标准**:

```
1. 普攻命中有音效
2. 技能释放有音效
3. 技能命中有音效
4. 击杀英雄有音效
5. 防御塔攻击有音效
6. 塔被摧毁有音效
```

**音效配置示例**:

```lua
Constants.SoundFx = {
    SkillCast = {
        火球术 = "rbxassetid://123456",
        寒冰箭 = "rbxassetid://123457",
    },
    SkillHit = {
        火球术 = "rbxassetid://123458",
        寒冰箭 = "rbxassetid://123459",
    },
    Kill = "rbxassetid://123460",
    TowerAttack = "rbxassetid://123461",
    TowerDestroy = "rbxassetid://123462",
}
```

**代码位置**:

- 配置: `Constants.luau`
- 客户端: `ClientMain.local.luau` (播放音效)
- 服务器: `CombatService.luau` / `BaseService.luau` (触发事件)

**实现步骤**:

1. 整理音效资源
2. 配置音效映射表
3. 战斗事件触发音效
4. 客户端播放音效
5. 添加音量控制

---

### Slice 5: 视觉特效

**目标**: 增强技能表现

**验收标准**:

```
1. 技能有粒子特效/光效
2. 投射物有轨迹效果
3. 命中有爆炸/闪光反馈
4. 防御塔攻击有光束/抛射效果
5. 击杀有特殊提示效果
```

**特效配置示例**:

```lua
Constants.AbilityVisuals = {
    火球术 = {
        ProjectileColor = Color3.fromRGB(255, 100, 0),
        ProjectileSize = Vector3.new(1, 1, 1),
        HitEffect = "ExplosionSmall",
    },
    寒冰箭 = {
        ProjectileColor = Color3.fromRGB(100, 200, 255),
        Trail = true,
        HitEffect = "IceBurst",
    },
}
```

**代码位置**:

- 配置: `Constants.luau`
- 客户端: `ClientMain.local.luau` (特效渲染)
- 服务器: `CombatService.luau` (触发)

**实现步骤**:

1. 设计技能特效样式
2. 配置特效映射表
3. 技能释放时创建特效
4. 命中时播放命中特效
5. 自动清理特效对象

---

### Slice 6: 3v3 房间完善

**目标**: 支持 3v3 模式，完善房间、三路地图、塔、兵线与补位型 AI 的完整闭环

**当前状态概述**:

- 支持 1–6 人测试开局（已实现）
- 正式 3v3 目标为满 6 人（已实现）
- 不足人数时可由 AI 补位（已实现）
- 中途允许新玩家补进正在进行的对局的 AI 空位（已实现）
- 当前无完整断线重连系统，但已有“玩家离开后 AI 自动补位；玩家回来后按房间号顶替原位置”的临时替代方案（当前可用，后续再做正式化）
- 胜负流程已实现，本 Slice 主要聚焦房间、路线、兵线、塔与 AI 跑线逻辑补全

**验收标准**:

```
1. 支持 6 名玩家同时进入
2. 自动分为蓝方/红方各 3 人
3. 支持 1–6 人测试开局
4. 不足人数时由 AI 补位
5. 中途新玩家可补入 AI 空位
6. 三路地图 (上/中/下路) 正常运行
7. 蓝方/红方共用各自 1 个公共英雄出生点
8. 三路各 2 座塔，塔逻辑正常
9. 三路小兵按固定路径点推进
10. AI 能按路推进并尽量错开玩家路线
11. 一局可完整打完
```

#### 6.1 房间与分队逻辑

**当前口径**:

- 支持 1–6 人测试开局（已实现）
- 正式 3v3 目标为满 6 人（已实现）
- 不足人数时由 AI 补位（已实现）
- 中途允许新玩家补进正在进行对局中的 AI 空位（已实现）

**当前临时重连方案**:

- 暂无完整断线重连系统。
- 当玩家断线或主动离开时，由 AI 自动顶替该位置继续对局。
- 若原玩家返回，可通过输入原房间号重新进入并顶替自己的原位置。
- 该方案当前可作为 Phase 5 的可用机制，但不视为正式的断线重连系统。

**待办事项**:

- 后续补充真正的断线重连与状态恢复机制，包括：
  - 自动识别原玩家身份并恢复到原队伍/原槽位
  - 恢复当前英雄、等级、KDA、位置或安全重生点
  - 与 AI 补位的交接过程无缝化

#### 6.2 三路地图与出生逻辑

**地图结构**:

```
蓝方基地
├── 上路（2塔）
├── 中路（2塔）
└── 下路（2塔）
红方基地
├── 上路（2塔）
├── 中路（2塔）
└── 下路（2塔）
```

**当前规则**:

- 三路地图完全对称。
- 每方使用 **1 个公共英雄出生点**，位于本方基地内。
- 出生点同时承担回血功能；当前不单独设置额外回血区。
- 玩家出生后离开出生点区域，即进入正常对战状态。
- 当前不额外设置“短暂无敌/出生保护”机制；若后续测试发现出生压制问题，再单独补充。

#### 6.3 塔系统

**当前口径**:

- 每方每路 2 座塔。
- 塔的攻击范围沿用原有设计（已实现）。
- 塔的仇恨系统沿用原有设计（已实现）。
- 塔切换目标规则沿用原有设计（已实现）。
- 塔被摧毁后永久消失。

**推进数据（Destroy / 推塔贡献）**:

- 每个英雄对塔/基地造成的累计伤害计入推进数据。
- 推进数据用于结算时的拆家分（Destroy）。
- 统计口径为：**累计打掉塔与基地多少血量，就累计多少拆家分**。
- 该数据将在结算统计面板中显示。
- 当前此逻辑已实现。

#### 6.4 兵线系统

**当前已实现内容**:

- 每隔固定时间出一波兵（已实现）
- 每波 4 个小兵（已实现）
- 兵种构成为 **2 远程 + 2 近战**（已实现）
- 小兵从基地附近出生（已实现）
- 中路小兵基础推进已实现
- 中路小兵仇恨系统与目标优先级已实现
- 中路小兵遇敌停下攻击、清完继续前进已实现

**当前未完成内容**:

- 边路路径点与转弯点逻辑未实现
- 三路统一的 Waypoints 路线配置未实现

##### 6.4.1 三路兵线统一规则

三路兵线最终统一采用以下规则：

- 每路独立生成兵线。
- 每波 4 个小兵：2 近战 + 2 远程。
- 小兵从本方基地附近各自线路出生点生成。
- 兵线沿预设路线向敌方推进。
- 若前方出现可攻击目标，则停止前进进入战斗状态。
- 当前目标死亡、脱离仇恨范围或无有效目标后，小兵重新回到推进状态。

##### 6.4.2 目标优先级（复用中路逻辑）

边路与中路统一复用当前已验证的仇恨与优先级逻辑：

- 优先攻击敌方小兵
- 其次攻击敌方塔
- 满足仇恨与目标条件时可攻击敌方英雄
- 仇恨距离、切目标逻辑、脱战恢复逻辑沿用中路现有实现

##### 6.4.3 边路扩展逻辑（基于中路复用）

边路不重新设计一套小兵 AI，而是在中路现有逻辑基础上，仅扩展“路线配置”与“转弯点处理”。

具体方式：

1. **中路现有小兵战斗逻辑整体复用**，包括：
   - 获取目标
   - 进入攻击范围后停下
   - 按当前优先级切目标
   - 清完目标继续前进
2. **上路与下路只新增各自的 Waypoints 路径序列**。
3. 小兵不做自由寻路，不临时自己规划新路线。
4. 小兵在到达当前路径点后，切换到下一个路径点继续前进。
5. 若在两个路径点之间遭遇敌方单位进入仇恨范围，则立即暂停推进进入战斗。
6. 战斗结束后，从当前所在位置继续向“当前目标路径点”推进，而不是回退到出生点重算整条路线。

##### 6.4.4 边路的特殊点

相较于中路，边路的主要区别不在战斗规则，而在**路径存在拐点**。

因此边路需要额外处理：

- 路径点转弯时的朝向更新
- 小兵在转角区域不走直线穿模
- 转弯后仍保持原有推进顺序
- 若在拐点附近进入战斗，战斗结束后仍能正确回到后续路径点序列

**边路设计原则**:

- 特殊性只体现在“路径形状”，不体现在“战斗规则”。
- 中路能打通的战斗行为，在边路必须尽量零改动复用。
- 边路优先做稳定路径推进，不做复杂绕障碍物逻辑。

#### 6.5 兵线自动寻路方式

Phase 5 的兵线移动采用 **固定路径点（Waypoints）推进**，不采用实时 NavMesh 智能寻路。

**实现规则**:

- 每路单独配置一组 Waypoints 序列。
- 小兵按顺序前往下一路径点。
- 若前方有目标进入攻击范围，则暂停推进并进入战斗。
- 战斗结束后继续从当前路径节点推进。
- 不要求小兵绕复杂障碍物重新规划路线。
- 路径点应尽量覆盖边路拐角、塔前停留区、基地前收束区等关键位置。

**原因**:

- 更符合 MOBA 兵线的固定路线推进特性。
- 更容易复用当前中路小兵逻辑。
- 更容易控制兵线稳定性、调试成本与多人同步表现。

#### 6.6 AI 英雄（补位型 / 测试型 AI）

**定位说明**: AI 英雄在 Phase 5 中的定位是： **补位型 / 测试型 AI**，不是完整 MOBA 智能对手系统。

其主要职责是：

- 在人数不足时补满 3v3 对局
- 支持单人/双人情况下测试完整战局
- 参与基础推进、守塔、推塔与技能联调

**当前已实现能力**:

- 能填充 3v3 对局
- 能跟随兵线移动（已实现）
- 遇敌时优先攻击附近目标（已实现）
- 血量过低时可后撤到塔附近（已实现）
- 能释放基础技能（已实现）
- 能参与推塔与守塔（已实现）

**本 Slice 需要补充的能力**:

- **能按路推进**
- **尽量与玩家错开路线**

**推荐逻辑**:

1. 开局后先检测本方真人玩家当前主要前往的路线。
2. AI 优先选择“当前玩家较少覆盖”的路线补位。
3. 若三路已有覆盖，则 AI 选择距离最近的兵线进行跟随推进。
4. 若后续玩家换路支援，AI 不需要做复杂博弈，只需保持“优先跟线推进”原则。

**AI 路线原则**:

- 跟线推进优先，不是见英雄就先追。
- 在无明确特殊事件时，优先待在线上。
- 可支援，但不做高复杂度团战判断。

**不纳入当前范围的高级 AI 内容**:

- 复杂分路博弈
- 高级拉扯
- 精准补刀
- 高智能团战决策
- 复杂野区路线判断

**代码位置**:

- 服务器: `RoomService.luau`
- 服务器: `MinionService.luau` (扩展三路路径推进)
- 服务器: `BaseService.luau` (塔与推进统计)
- 场景: `Workspace/Map3v3`

**实现步骤**:

1. 固化 3v3 房间与补位规则
2. 配置三路对称地图与公共出生点
3. 配置每路 2 座塔
4. 将中路小兵逻辑抽象为可复用模块
5. 为上路/下路配置独立 Waypoints
6. 扩展 AI 选路逻辑，使其优先补足无人路线
7. 用 1 人、2 人、6 人三种房间规模跑通完整测试

---

### Slice 7: 信号系统

**目标**: 提供简单直接的队伍沟通方式，优先保证小地图联动与移动端可用性

**设计原则**:

- 信号系统采用 **小地图点击 + 快捷信号按钮** 的极简方案。
- 不做数字键发送，不做复杂信号轮盘，不做双模式切换。
- 优先保证 PC 和手机都能稳定使用。

**验收标准**:

```
1. 可通过点击小地图发送位置信号
2. 界面提供 4 个快捷信号按钮
3. 快捷信号类型为：进攻、撤退、集合、危险
4. 信号仅己方可见
5. 信号显示发送者
6. 信号在小地图显示
7. 信号在世界场景中显示基础标记
8. 信号有短冷却与防刷屏限制
```

#### 7.1 交互方式

**统一方案**:

- 直接点击小地图：发送位置信号
- 点击快捷信号按钮：发送对应类型的快捷信号

**快捷信号按钮**:

- 进攻
- 撤退
- 集合
- 危险

**说明**:

- 快捷信号按钮建议固定放在小地图附近，便于 PC 与手机共用同一套 UI 思路。
- 不再单独设计“等等我”按钮。
- 不再使用 1-5 数字键触发。

#### 7.2 信号显示规则

**小地图显示**:

- 点击小地图后，在对应位置显示信号图标。
- 快捷信号若未指定位置，则默认显示在发送者当前位置。

**场景内显示**:

- 在世界场景对应位置显示基础标记（如箭头、感叹号、圆环或闪烁标记）。
- 场景标记以“能提醒队友注意”为目标，先不追求复杂美术表现。

**文本提示**:

- 屏幕侧边或顶部可显示一条短文本提示，例如：
  - `Jie：进攻！`
  - `Jie：危险！`
  - `Jie：集合！`

#### 7.3 信号类型

| 信号 | 说明               | 建议颜色 |
| -- | ---------------- | ---- |
| 进攻 | 提示队友主动推进或压制目标    | 红色   |
| 撤退 | 提示队友后撤，避免继续前压    | 蓝色   |
| 集合 | 提示队友向当前位置或指定位置集中 | 绿色   |
| 危险 | 提示该区域可能有敌人或不宜进入  | 黄色   |

#### 7.4 可见性与冷却规则

**可见性**:

- 信号仅己方可见。
- 敌方不可见。

**冷却建议**:

- 个人信号冷却：3秒
- 同一玩家短时间连续发送时，后一个可覆盖前一个同类信号
- 额外加入基础防刷屏限制，避免连续狂点造成 UI 干扰

**显示持续时间建议**:

- 小地图信号：约 3 秒
- 场景内标记：约 2.5 秒
- 文本提示：约 1.5 秒

#### 7.5 与小地图的关系

信号系统直接依赖小地图系统，因此本 Slice 默认建立在以下前提上：

- 小地图已具备世界坐标到 UI 坐标的映射能力
- 小地图可以识别点击位置并转换为战场坐标
- 客户端可将信号请求发送给服务器，再由服务器广播给己方队友

#### 7.6 与 AI 的关系

Phase 5 中，信号系统 **不强依赖 AI 响应**。

说明：

- AI 当前主要职责仍是补位、跟线推进、推塔与守塔。
- 信号系统先作为真人玩家之间的沟通工具。
- 若后续需要，可再增加“AI 对集合/撤退信号作轻度响应”的增强逻辑。

**代码位置**:

- 客户端: `ClientMain.local.luau` (小地图点击与快捷按钮 UI)
- 新增 RemoteEvent: `RequestPing`

**实现步骤**:

1. 在小地图附近布置 4 个快捷信号按钮
2. 定义 4 类信号的图标、颜色与文本
3. 监听小地图点击并换算为世界坐标
4. 客户端发送信号请求到服务器
5. 服务器只广播给己方队伍
6. 客户端显示小地图图标、场景标记与文本提示
7. 加入短冷却与基础防刷屏限制

---

### Slice 8: 结算界面

**目标**: 在现有结算功能基础上，完成界面美化、结构整理与后续扩展位预留

**当前已实现内容**:

- 已显示双方输赢结果
- 已显示双方队伍成员
- 已显示每位玩家的 K / D / A
- 已显示推塔分（Destroy）
- 已支持 AI 补位时在结算中显示 AI 排名

**本 Slice 当前重点**:

- 不是重做主功能
- 而是在现有可用结算界面上补齐视觉整理、交互按钮与未来统计扩展位

**验收标准**:

```
1. 游戏结束后显示结算面板
2. 显示双方输赢结果
3. 显示双方玩家列表
4. 显示每位玩家的 K / D / A / Destroy
5. AI 补位玩家可正常显示在结算中
6. 按队内入房/槽位顺序固定显示
7. 当前玩家所在行有高亮表现
8. 提供 “Play Again” 按钮
9. 预留伤害统计扩展位
10. 界面完成基础美化与胜负视觉区分
```

#### 8.1 当前显示字段

**当前正式显示字段**:

- Result（Win / Lose）
- Player Name
- Kills
- Deaths
- Assists
- Destroy

**说明**:

- 结算界面保持英文显示。
- `Destroy` 继续作为当前推进/拆塔相关统计字段名称，不额外改成中文展示名。

#### 8.2 排序与显示规则

**队内显示顺序**:

- 每队玩家按 **入房顺序 / 槽位顺序固定显示**。
- 不因 KDA、Destroy 或其他统计结果而动态调整排序。

**AI 显示规则**:

- AI 补位玩家继续显示在正常队伍列表中。
- AI 在结算中应带有明确 AI 身份标识。
- 若中途玩家顶替 AI，则以对局结束时的实际占位者为准显示。

#### 8.3 当前玩家高亮

为提高可读性与体验，结算界面应对当前玩家所在行做基础高亮。

**建议表现方式**:

- 行背景色稍亮
- 描边或边框高亮
- 名字颜色与普通玩家区分

> 说明：不需要过度复杂的特效，核心是让玩家能快速找到自己。

#### 8.4 按钮与流程

**当前建议按钮**:

- `Play Again`

**说明**:

- 结算界面当前可以加入 `Play Again` 按钮。
- 具体逻辑可按当前房间机制实现，例如：本房重开、重新进入准备状态，或调用现有重新开局流程。
- 本文档当前先要求按钮与基础交互存在，具体底层流程可结合现有房间系统接入。

#### 8.5 美化方向

本 Slice 的美化重点包括：

- 胜方 / 败方标题区分更明显
- 两队区域布局更清晰
- 字段对齐与间距统一
- 当前玩家高亮
- AI 行样式清晰可辨

**建议视觉方向**:

- Win / Lose 标题有更明显颜色区分
- 胜方区域可更亮，败方区域可更暗
- 数据列保持简洁，不做过度装饰

#### 8.6 扩展字段预留

虽然当前暂不显示评分、治疗量或护盾吸收量，但结算界面应预留后续扩展空间。

**当前预留字段**:

- Damage

**后续可扩展字段（先不强制实现）**:

- Healing
- Shield Absorb
- Score / MVP Score
- Damage Taken

> 说明：当前 Phase 5 先预留结构，不要求全部显示与接线完成。

**代码位置**:

- 服务器: `BaseService.luau` (游戏结束触发)
- 服务器: `MatchService.luau` 或 `MatchStatsService.luau` (结算数据整理)
- 客户端: `ClientMain.local.luau` (结算 UI 显示与美化)

**实现步骤**:

1. 保留现有胜负、KDA、Destroy 结算主功能
2. 固定队内显示顺序为入房/槽位顺序
3. 加入当前玩家高亮表现
4. 保持 AI 在结算中的正常显示与标识
5. 加入 `Play Again` 按钮
6. 预留 Damage 字段位置
7. 对结算界面做基础视觉整理

---

### Slice 9: 模型 / 武器 / 动画链路验证

**目标**：在 Phase 5 内提前跑通“真实英雄模型 → 武器挂载 → 动画播放 → 技能判定 → 打断/死亡/重生恢复”的完整链路，避免后续阶段因资源接入方式不正确而产生大面积返工。

**本 Slice 的定位**：

- 不是单纯做美术优化
- 不是要求所有英雄一次性全部美术完成
- 而是要建立一套后续所有英雄都能复用的资源接入标准

**核心原则**:

1. 先跑通 **1 个完整样板英雄**，再复制到其他英雄。
2. 先保证链路稳定，再提升美术表现质量。
3. 资源表现可以暂时占位，但接口、命名、时序、清理规则必须先定下来。

**推荐样板英雄**：

- `ElfArcher`

**原因**：

- 有远程普攻
- 有投射物技能
- 有武器挂载需求（弓）
- 有引导技能（R）
- 能覆盖动画播放、投射物发射时机、引导中断、武器挂载、死亡与重生恢复等关键场景

**验收标准**:

```
1. 至少 1 个英雄使用真实模型进入战局
2. 至少 1 个英雄完成武器挂载
3. 至少 1 套普攻动画正常播放
4. 至少 1 个技能动画与技能判定时序对齐
5. 引导技能可正常开始、循环、打断、结束
6. 模型替换后，移动、受击、死亡、复活仍正常
7. 武器在移动、普攻、施法中位置稳定
8. 动画中断后不会导致角色卡死或技能状态异常
9. 死亡、复活、换英雄时资源清理与重建正常
10. 本 Slice 产出可复用到其他英雄的配置模板与接入规范
```

#### 9.1 样板英雄策略

本 Slice 不要求所有英雄都完整跑通，而是采用：

- **先选 1 个英雄做完整样板**
- 样板通过后，再按统一接口向其他英雄扩展

**当前建议顺序**:

1. `ElfArcher` 作为第一样板
2. 样板跑通后，再复制到法师 / 战士 / 其他英雄

**样板英雄必须覆盖的内容**:

- 真实模型替换
- 武器挂载
- Idle / Walk / Attack 动画
- 至少 1 个技能动画
- 至少 1 个引导或可打断技能
- 死亡/重生后的恢复

#### 9.2 模型接入规范

**目标**：保证模型替换后不破坏现有战斗主流程。

**模型最低要求**:

- 使用 R15/R16 角色模型
- 具有可用的 `Humanoid`
- 具有可用的 `Animator`
- 能正常进入当前英雄生成流程

**模型接入后必须检查**:

1. 是否能正常生成
2. 是否能正常移动
3. 摄像机跟随是否正常
4. 血条挂点是否正常
5. 头顶状态图标挂点是否正常
6. 选中、锁定、受击位置是否明显偏移
7. 死亡和重生是否正常

**重要规则**:

- 技能判定尽量基于统一角色根节点或关键逻辑点，不依赖外观体型尺寸。
- 不同体型模型不得直接改变技能判定规则。
- 若模型尺寸明显不同，应通过配置修正展示挂点，不应直接改核心战斗逻辑。

#### 9.3 武器挂载规范

**目标**：建立稳定的武器挂载规则，避免后续不同英雄接入时反复手调。

**统一要求**:

- 每个英雄的武器配置写入统一配置表
- 默认挂载到指定手部或明确的 AttachPoint
- 支持每英雄单独配置 `WeaponOffset` 和 `WeaponRotation`
- 英雄生成时自动挂载武器
- 死亡、复活、换英雄时必须重新检查武器状态

**建议配置字段**:

```lua
HeroWeapons = {
    ElfArcher = {
        WeaponModelId = "weapon_elf_bow",
        WeaponAttachPoint = "LeftHand",
        WeaponOffset = Vector3.new(0, 0, 0),
        WeaponRotation = Vector3.new(0, 90, 0),
    }
}
```

**挂载规范**:

1. 默认武器挂点名称应统一。
2. 若不同模型骨骼方向不一致，允许单英雄单独调 offset / rotation。
3. 不假设所有英雄骨骼方向完全一致。
4. 武器挂载逻辑必须支持清理旧武器，避免重生或换英雄后残留。

**必须验证的场景**:

- 站立
- 行走
- 普攻
- 施法
- 死亡
- 重生

#### 9.4 动画最低必备集

本 Slice 不要求所有动画一次做满，但至少要明确最低必备动画分类。

**最低必备动画**:

- `Idle`
- `Walk`
- `Attack`
- `SkillQ`
- `SkillE`
- `SkillR`

**可选增强动画**:

- `ChannelLoop`
- `Hit`
- `Interrupted`
- `Death`
- `Respawn`

**说明**:

- 若某英雄暂时没有完整专属动画，可先用通用施法动画占位。
- 但动画配置结构必须保留，不能以后再推倒重来。

#### 9.5 动画播放与优先级规则

**目标**：避免移动、普攻、施法、引导、受击之间互相抢状态导致混乱。

**推荐优先级**:

- Idle / Walk：基础层
- Attack：高于移动
- SkillQ / SkillE / SkillR：高于普攻
- ChannelLoop：持续占用技能层，直到结束或被打断
- Interrupted / Hit（若后续启用）：高优先级短覆盖

**最低规则**:

1. 移动动画不能把正在进行的技能动画直接顶掉。
2. 普攻动画不能错误打断技能动画。
3. 技能结束后应正确返回 Idle 或 Walk。
4. 引导结束或被打断后，应正确退出循环动画。

#### 9.6 技能时序字段（必须配置化）

本 Slice 的重点不是“动画能播”，而是“动画与技能生效时机对齐”。

建议每个技能动画至少支持以下时序字段：

```lua
SkillAnimationConfig = {
    AnimationId = "rbxassetid://123",
    Priority = Enum.AnimationPriority.Action,
    BlendTime = 0.1,
    FadeTime = 0.15,
    Duration = 1.0,
    FireFrameTime = 0.35,
    CastEndTime = 0.8,
    Looping = false,
    Interruptible = true,
    CancelOnMove = false,
    CancelOnStun = true,
}
```

**字段说明**:

- `FireFrameTime`：投射物生成 / 伤害判定 / 治疗生效时机
- `CastEndTime`：施法动作结束时机
- `Looping`：是否进入循环动画（用于引导）
- `Interruptible`：是否允许被打断
- `CancelOnMove`：移动是否会取消技能
- `CancelOnStun`：眩晕是否会取消技能

**规则**:

- 技能判定必须尽量对齐 `FireFrameTime`
- 不允许“动画刚开始就已结算全部效果”的明显割裂表现
- 可打断技能必须支持在中断时停止动画与停止后续结算

#### 9.7 打断 / 死亡 / 重生清理规则

这是 Slice 9 必须明确的工程规则。

**技能打断时**:

- 停止当前技能动画或循环动画
- 清理当前技能占用状态
- 停止未完成的引导结算
- 根据技能配置决定是否扣蓝、是否进 CD

**死亡时**:

- 停止当前动画轨道（至少停止技能/引导类轨道）
- 清理临时武器状态或特效引用
- 清理当前技能占用状态
- 防止角色死亡后仍残留施法动作或循环动画

**重生时**:

- 恢复角色基础动画能力
- 重新检查模型完整性
- 重新检查武器是否正确挂载
- 确保 HUD、血条、状态图标挂点恢复正常

**换英雄时**:

- 清理旧模型相关引用
- 清理旧武器
- 清理旧动画轨道
- 重新按新英雄配置加载模型、武器、动画

#### 9.8 ElfArcher 样板英雄验收项

以 `ElfArcher` 作为第一样板时，至少验证以下内容：

1. 角色模型替换后可正常进入战局
2. 弓武器挂载到正确手部
3. 普攻动画播放时，发箭时机合理
4. `Q` 寒冰箭的发射时机与动画对齐
5. `E` 多重箭在指定时机一次性发出 5 支箭
6. `R` 追踪箭可正常进入引导状态
7. `R` 在移动或目标死亡时可正确中断
8. `R` 中断后动画与技能状态能正确结束
9. 死亡后不会残留施法/引导动画
10. 重生后模型、武器、动画重新恢复正常

#### 9.9 通过标准 vs 增强项

**本 Slice 通过标准**:

- 跑通至少 1 个完整样板英雄
- 建立统一的模型 / 武器 / 动画配置结构
- 建立技能时序字段
- 建立打断 / 死亡 / 重生清理规则
- 证明真实模型接入后不破坏现有主流程

**增强项（可后续继续做）**:

- 所有英雄都拥有专属高质量动画
- 更细的受击动画与转场
- 更多武器细节绑定
- 更复杂的动画状态机
- 更精细的动作混合与过渡表现

**代码位置**:

- 配置: `Constants.luau`（HeroModels / HeroWeapons / HeroAnimations / 技能时序字段）
- 服务器: `HeroService.luau`（模型生成、武器挂载、换英雄/重生重建）
- 服务器: `CombatService.luau`（技能动画播放、时序控制、打断清理）
- 客户端: `ClientMain.local.luau`（必要的表现验证、挂点显示检查）

**实现步骤**:

1. 固化 `HeroModels`、`HeroWeapons`、`HeroAnimations` 配置结构
2. 选定 `ElfArcher` 作为第一样板英雄
3. 跑通模型替换
4. 跑通武器挂载
5. 跑通 Idle / Walk / Attack 基础动画
6. 跑通至少 1 个技能动画与 `FireFrameTime` 对齐
7. 跑通引导技能开始 / 循环 / 中断 / 结束
8. 验证死亡、重生、换英雄时的清理与重建
9. 将样板经验复制为其他英雄接入模板

---

### Slice 10: 复杂战斗机制验证

**目标**：在 Phase 5 内把复杂技能背后的公共机制真正建立起来，并形成后续所有复杂技能都必须遵守的统一框架，避免 Phase 6 因每个技能各写一套而重构。

**本 Slice 的定位**：

- 不是单纯“把几个复杂技能做出来”
- 而是建立 **范围判定、持续状态、引导打断、位移落点、状态图标显示、统计挂接** 的统一规则层
- 后续所有新增复杂技能，都必须在本 Slice 定下的框架内设计与实现

**覆盖机制**:

- FacingConeAoe
- FacingWaveHeal
- DoT
- Root
- Channeling
- 吸血 / 治疗转换
- TargetedAllyBuff
- SelfCenteredAoeHeal
- BlinkToTarget / Dash 落点规则
- 状态图标与倒计时显示
- 技能打断与状态清理

**验收标准**:

```
1. 每类复杂机制至少有 1 个实际技能在战局内运行
2. 所有复杂机制走统一框架，不允许每个技能单独写一套生命周期
3. DoT、Root、Channeling、FacingWaveHeal、BlinkToTarget 有明确规则与边界
4. 机制可被多人联机测试
5. 机制对死亡、打断、超距、重生有明确处理结果
6. 状态图标能正确显示与清理
7. 复杂机制不会破坏现有普攻、移动、升级、复活主流程
8. DoT 伤害计入伤害统计，Heal 计入治疗统计
9. Root / Channeling 当前不强制进入结算分，但保留后续扩展能力
```

#### 10.1 机制与技能映射表

| 机制                  | 挂载技能                          | 说明                                   |
| ------------------- | ----------------------------- | ------------------------------------ |
| FacingConeAoe       | 人类刺客 E                        | 面向扇形伤害                               |
| FacingWaveHeal      | 兽人医师 E                        | 面向矩形波治疗，只治疗友军                        |
| DoT                 | 人类刺客 R                        | wound 持续掉血                           |
| Root                | DeadMage E                    | trapped 定身                           |
| Channeling          | DeadMage Q、ElfArcher R        | 引导、移动/眩晕/超距/目标死亡打断                   |
| Lifesteal / Drain   | DeadMage Q                    | 持续吸血                                 |
| SelfCenteredAoeHeal | 兽人医师 R                        | 自身圆心群体治疗                             |
| TargetedAllyBuff    | 兽人医师 Q                        | 友方攻击增益                               |
| BlinkToTarget       | 人类刺客 Q                        | 贴近目标位移                               |
| Dash                | 兽人战士 Q                        | 方向位移                                 |
| StatusIcon UI       | 人类刺客 R、DeadMage E、后续 Buff 类技能 | wound / trapped / HoT / Shield 等头顶显示 |

#### 10.2 统一状态管理原则

所有持续效果必须统一纳入 `StatusService.luau` 管理，不允许在单个技能脚本里用分散的 while loop 或 ad-hoc 计时逻辑长期维护。

**统一状态字段建议**:

```lua
StatusData = {
    Key = "Wound",
    SourceUnitId = 0,
    Duration = 10,
    TimeLeft = 10,
    TickInterval = 1,
    CanRefresh = true,
    CanStack = false,
    RemoveOnDeath = true,
    DisplayPriority = 50,
}
```

**统一规则**:

1. 状态开始、刷新、结束都由服务器决定。
2. 客户端只接收状态同步并负责显示。
3. 持续伤害、持续回血、护盾、攻击增益、控制状态都走统一状态框架。
4. 死亡时默认移除所有临时状态，除非未来明确配置例外。

#### 10.3 范围判定类机制

##### 10.3.1 FacingConeAoe

**适用技能**：人类刺客 E

**规则**:

- 以施法者当前位置为起点。
- 以施法者当前面向方向为中心线。
- 按配置的角度与距离形成扇形命中区域。
- 命中范围内的敌方单位全部结算一次。
- 同一目标在同一次施法中只结算一次。

##### 10.3.2 FacingWaveHeal

**适用技能**：兽人医师 E

**规则**:

- 采用 **矩形波** 向前推进，不是扇形。
- 以施法者当前位置为起点。
- 沿施法者当前面向方向生成一个矩形治疗区域。
- 只治疗友军，不影响敌方单位。
- 同一目标在同一次施法中只结算一次。

**建议配置字段**:

- `Range`
- `Width`
- `AffectsTeam = AllyOnly`

##### 10.3.3 SelfCenteredAoeHeal

**适用技能**：兽人医师 R

**规则**:

- 以施法者自身为圆心。
- 按半径检测友方单位。
- 命中的所有友军立即结算治疗。
- 不附带持续治疗，除非后续技能单独声明。

#### 10.4 持续状态类机制

##### 10.4.1 DoT

**适用技能**：人类刺客 R

**规则**:

- DoT 由服务器定时结算。
- **不叠层，只刷新时间**。
- 相同来源或相同 Key 再次命中时，重新计算剩余时间，不增加层数。
- 目标死亡时立即移除 DoT。
- DoT 伤害计入 `DamageToHeroes`。

##### 10.4.2 Root

**适用技能**：DeadMage E

**规则**:

- Root 状态下：**不能移动，但可以普攻、可以施法**。
- Root 与 Stun 必须严格区分。
- Root 当前不强制进入结算评分，但状态与时长应保留后续扩展能力。

##### 10.4.3 Buff / Heal over Time / Shield

**说明**:

- 本框架不仅支持 Debuff，也支持 Buff。
- 例如：持续回血、护盾、攻击力提升，都应以统一状态形式存在。
- 后续新增 Buff 类技能时，必须使用本框架，而不是单独另写 UI 和计时逻辑。

#### 10.5 引导与打断类机制

**适用技能**：DeadMage Q、ElfArcher R

**统一引导生命周期**:

1. 进入引导状态
2. 进入持续/循环阶段
3. 因条件满足而持续，或因打断条件结束
4. 结束后统一清理动画、状态、特效、引用

**当前统一打断条件**:

- 移动：打断
- 眩晕（Stun / Dizzy）：打断
- 超距：打断
- 目标死亡：打断

**说明**:

- 你说“都是打断，不知道有什么区别”，在表现层结果上是一样的：都结束引导。
- 但在代码层仍要保留打断原因，便于后续扩展：
  - 日后可能需要不同提示文案
  - 日后可能需要不同返蓝/CD规则
  - 日后也方便调试日志定位问题

**建议字段**:

```lua
ChannelState = {
    Duration = 2.0,
    MaxRange = 50,
    CancelOnMove = true,
    CancelOnStun = true,
    CancelOnOutOfRange = true,
    CancelOnTargetDeath = true,
}
```

**当前统一规则**:

- 引导被打断后，必须停止动画与后续结算。
- Root 不打断引导，除非该引导技能配置要求可移动。
- Channeling 当前不强制进入结算分，但要保留后续扩展字段。

#### 10.6 位移与落点类机制

##### 10.6.1 BlinkToTarget

**适用技能**：人类刺客 Q

**落点规则**:

- 以施法者与目标之间连线为基准。
- 闪现落点位于这条直线上。
- 位置选择为：**尽量靠近目标，但不能与目标模型重叠**。
- 也就是落在“距离目标最近的合法位置”。

**实现建议**:

1. 计算施法者到目标的方向向量。
2. 以目标为基准，沿反方向回退一个最小安全距离。
3. 若该点不可落地或与障碍冲突，则继续向后寻找最近合法点。
4. 最终落点由服务器确认。

##### 10.6.2 Dash

**适用技能**：兽人战士 Q

**规则**:

- 沿施法方向位移。
- 默认不可穿越明确阻挡地形。
- 若终点非法，则回退到最近合法落点。

#### 10.7 状态图标与 UI 表现

**目标**：把状态显示从“某个技能专属 UI”升级为统一公共能力。

**统一规则**:

- 头顶状态图标由服务器状态真值驱动，客户端只负责显示。
- **有几个状态就显示几个，最少支持 4 个同时显示**。
- 除 Debuff 外，也要支持 Buff 显示，例如：
  - 持续回血
  - 护盾
  - 攻击增益
- 若状态较多，按优先级排序显示。

**建议优先级**:

1. 硬控制（Stun / Root）
2. 持续伤害 / 危险性 Debuff（Wound）
3. 护盾 / 持续回血
4. 普通增益 Buff

**显示建议**:

- 图标 + 倒计时
- 倒计时可以显示整数或一位小数
- 死亡时立即清空显示
- 状态刷新时重置剩余时间显示

#### 10.8 统计与结算挂接规则

**当前明确规则**:

- DoT 伤害计入伤害统计
- Heal 计入治疗统计
- Root / Channeling 当前不强制进入结算分，但保留后续可扩展性

**当前口径**:

- `DamageToHeroes`：记录 DoT 与其他持续伤害造成的英雄伤害
- `HealingDone`：记录治疗波、群体治疗、持续回血等治疗量
- 控制时长、护盾吸收量、Buff 带来的间接收益，当前可先不进入评分，但字段结构应保留扩展空间

#### 10.9 数据结构与配置字段（切实执行版）

本节用于把复杂机制真正落到 `Constants.luau`、`StatusService.luau`、`CombatService.luau`、`MatchStatsService.luau` 可直接使用的数据结构层。

##### 10.9.1 技能配置总结构建议

```lua
AbilityConfig = {
    AbilityId = "Assassin_R_Wound",
    DisplayName = "Wound",
    AbilityType = "TargetedSingle",
    TargetTeam = "Enemy",
    Range = 10,
    Cooldown = 60,
    ManaCost = 20,

    ImmediateEffect = {
        Damage = 200,
    },

    ApplyStatuses = {
        {
            Key = "Wound",
            Duration = 10,
            TickInterval = 1,
            TickDamage = 10,
            CanRefresh = true,
            CanStack = false,
            RemoveOnDeath = true,
            ShowIcon = true,
            IconKey = "Wound",
            Category = "Debuff",
            StatHooks = {
                CountDamageToHeroes = true,
            },
        }
    },
}
```

**说明**:

- 所有复杂机制技能，最终都应能落到统一技能配置结构中。
- `AbilityType` 决定命中方式。
- `ApplyStatuses` 决定持续效果。
- `ImmediateEffect` 负责瞬时伤害、治疗、护盾等一次性结算。

##### 10.9.2 AbilityType 建议枚举

```lua
Constants.AbilityTypes = {
    TargetedSingle = "TargetedSingle",
    TargetedAllyBuff = "TargetedAllyBuff",
    FacingConeAoe = "FacingConeAoe",
    FacingWaveHeal = "FacingWaveHeal",
    SelfCenteredAoeHeal = "SelfCenteredAoeHeal",
    GroundTargetDelayedAoeStun = "GroundTargetDelayedAoeStun",
    ProjectilePierceAoe = "ProjectilePierceAoe",
    BlinkToTarget = "BlinkToTarget",
    Dash = "Dash",
    Channeling = "Channeling",
}
```

**当前要求**:

- Slice 10 内新增的复杂技能类型，必须先加入统一枚举。
- 不允许在 CombatService 内直接写字符串分支而不登记类型。

##### 10.9.3 StatusData 建议结构

```lua
StatusData = {
    StatusId = "Blue_1024_Wound_01",
    Key = "Wound",
    Category = "Debuff", -- Debuff / Buff / Control / Shield / HealOverTime
    SourceUnitId = 1024,
    TargetUnitId = 2048,
    Duration = 10,
    TimeLeft = 10,
    TickInterval = 1,
    NextTickAt = 0,
    CanRefresh = true,
    CanStack = false,
    MaxStacks = 1,
    RemoveOnDeath = true,
    RemoveOnRespawn = true,
    DisplayPriority = 50,
    ShowIcon = true,
    IconKey = "Wound",
    NumericValue = 10,
    StatHooks = {
        CountDamageToHeroes = true,
        CountHealingDone = false,
        CountShieldAbsorb = false,
        CountControlTime = false,
    },
}
```

**字段解释**:

- `Category`：区分 Debuff / Buff / Control / Shield / HoT。
- `CanRefresh`：再次命中是否刷新持续时间。
- `CanStack`：是否允许叠层。
- `NumericValue`：当前状态可用于保存 DoT Tick 数值、Buff 数值、护盾值等。
- `StatHooks`：控制该状态产生的数据是否计入统计。

##### 10.9.4 ChannelConfig 建议结构

```lua
ChannelConfig = {
    Duration = 10,
    TickInterval = 1,
    MaxRange = 50,
    CancelOnMove = true,
    CancelOnStun = true,
    CancelOnOutOfRange = true,
    CancelOnTargetDeath = true,
    Interruptible = true,
    RefundManaOnInterrupt = false,
    StartCooldownOnCast = true,
    StartCooldownOnComplete = false,
    LoopAnimation = true,
    ChannelStatusKey = "Channeling",
    OnTick = {
        Damage = 20,
        HealSelf = 20,
    },
}
```

**当前统一口径**:

- DeadMage Q、ElfArcher R 都应通过类似配置接入。
- 即使两个技能表现不同，也要共用一套引导生命周期字段。

##### 10.9.5 范围类配置结构

**FacingConeAoe**:

```lua
FacingConeConfig = {
    Range = 20,
    Angle = 45,
    TargetTeam = "Enemy",
    MaxTargets = nil,
    HitOncePerCast = true,
}
```

**FacingWaveHeal**:

```lua
FacingWaveHealConfig = {
    Range = 22,
    Width = 8,
    TargetTeam = "Ally",
    HitOncePerCast = true,
}
```

**SelfCenteredAoeHeal**:

```lua
SelfCenteredAoeHealConfig = {
    Radius = 20,
    TargetTeam = "Ally",
    Heal = 150,
}
```

##### 10.9.6 BlinkToTarget 配置结构

```lua
BlinkToTargetConfig = {
    Range = 20,
    TargetTeam = "Enemy",
    MinOffsetFromTarget = 3.5,
    MaxBackwardSearch = 8,
    SearchStep = 0.5,
    RequireGrounded = true,
    BlockedBySolidObstacle = true,
}
```

**说明**:

- `MinOffsetFromTarget`：与目标最小安全距离。
- `MaxBackwardSearch`：若最近点无效，最多向后退多远寻找合法落点。
- `SearchStep`：逐步回退的步长。

##### 10.9.7 Shield / HoT / Buff 配置结构预留

```lua
BuffStatusConfig = {
    Key = "AttackBuff",
    Category = "Buff",
    Duration = 5,
    CanRefresh = true,
    CanStack = false,
    NumericValue = 18,
    ShowIcon = true,
    IconKey = "AttackBuff",
}

HealOverTimeConfig = {
    Key = "Regeneration",
    Category = "HealOverTime",
    Duration = 6,
    TickInterval = 1,
    NumericValue = 15,
    ShowIcon = true,
    IconKey = "Regeneration",
    StatHooks = {
        CountHealingDone = true,
    },
}

ShieldConfig = {
    Key = "Shield",
    Category = "Shield",
    Duration = 4,
    NumericValue = 120,
    ShowIcon = true,
    IconKey = "Shield",
    StatHooks = {
        CountShieldAbsorb = false,
    },
}
```

**说明**:

- 即使当前护盾技能还未正式接入，也要先把配置结构预留好。
- 后续新增持续回血、护盾、强化类技能时，直接复用本结构。

##### 10.9.8 状态图标显示数据结构

```lua
StatusDisplayData = {
    UnitId = 2048,
    Statuses = {
        {
            Key = "Root",
            IconKey = "Root",
            TimeLeft = 2.5,
            Category = "Control",
            DisplayPriority = 100,
            StackCount = 1,
        },
        {
            Key = "Wound",
            IconKey = "Wound",
            TimeLeft = 6.0,
            Category = "Debuff",
            DisplayPriority = 80,
            StackCount = 1,
        },
    }
}
```

**客户端要求**:

- 头顶 UI 至少支持 4 个图标布局。
- 按 `DisplayPriority` 排序显示。
- 若超过当前可显示数量，优先显示高优先级状态。

##### 10.9.9 统计挂接字段建议

```lua
MatchStats = {
    [playerUserId] = {
        Kills = 0,
        Deaths = 0,
        Assists = 0,
        DamageToHeroes = 0,
        DamageToTowers = 0,
        HealingDone = 0,
        DamageTaken = 0,
        Destroy = 0,
        ControlTime = 0,
        ShieldAbsorb = 0,
        Team = "Blue",
    }
}
```

**当前口径**:

- `DamageToHeroes`：包含 DoT 伤害。
- `HealingDone`：包含 Heal / HoT。
- `ShieldAbsorb`、`ControlTime` 字段先可预留，不强制接入结算。

##### 10.9.10 服务层建议接口

**StatusService**:

```lua
StatusService:ApplyStatus(targetUnit, statusConfig, sourceUnit)
StatusService:RefreshStatus(targetUnit, statusKey, sourceUnit)
StatusService:RemoveStatus(targetUnit, statusKey, reason)
StatusService:HasStatus(targetUnit, statusKey)
StatusService:GetStatuses(targetUnit)
```

**CombatService**:

```lua
CombatService:CastAbility(caster, abilityId, castContext)
CombatService:ResolveImmediateEffect(caster, targets, abilityConfig)
CombatService:ResolveBlinkToTarget(caster, target, blinkConfig)
CombatService:StartChannel(caster, target, abilityConfig)
CombatService:InterruptChannel(caster, reason)
```

**MatchStatsService**:

```lua
MatchStatsService:AddDamage(playerUserId, amount, damageType)
MatchStatsService:AddHealing(playerUserId, amount)
MatchStatsService:AddDestroy(playerUserId, amount)
MatchStatsService:AddDamageTaken(playerUserId, amount)
```

##### 10.9.11 复杂机制落地约束

后续所有复杂技能设计都必须遵守以下约束：

1. 先定义 `AbilityType`。
2. 再定义 `ImmediateEffect` / `ApplyStatuses` / `ChannelConfig` / `BlinkConfig` 等配置字段。
3. 若涉及持续效果，必须走 `StatusService`。
4. 若涉及伤害/治疗，必须接入 `MatchStatsService`。
5. 若涉及头顶状态图标，必须提供 `ShowIcon`、`IconKey`、`DisplayPriority`。
6. 不允许“技能先写死逻辑，后面再补配置化”成为长期状态。

##### 10.9.12 具体技能完整配置样板

本节给出可直接落地到 `Constants.AbilityConfigs` 的完整样板，后续新增复杂技能时，优先参考这些模板扩展，而不是重新发明结构。

###### 样板 A：人类刺客 R - Wound（瞬时伤害 + DoT）

```lua
Constants.AbilityConfigs.Assassin_R_Wound = {
    AbilityId = "Assassin_R_Wound",
    DisplayName = "Wound",
    AbilityType = "TargetedSingle",
    TargetTeam = "Enemy",
    Range = 10,
    Cooldown = 60,
    ManaCost = 20,

    CastRules = {
        RequireAlive = true,
        RequireTarget = true,
        RequireTargetInRange = true,
    },

    ImmediateEffect = {
        Damage = 200,
    },

    ApplyStatuses = {
        {
            Key = "Wound",
            Category = "Debuff",
            Duration = 10,
            TickInterval = 1,
            NumericValue = 10,
            CanRefresh = true,
            CanStack = false,
            RemoveOnDeath = true,
            RemoveOnRespawn = true,
            ShowIcon = true,
            IconKey = "Wound",
            DisplayPriority = 80,
            StatHooks = {
                CountDamageToHeroes = true,
            },
        }
    },

    AnimationKey = "SkillR",
    VisualKey = "Assassin_Wound",
    SoundKeys = {
        Cast = "AssassinWoundCast",
        Hit = "AssassinWoundHit",
    },
}
```

**落地说明**:

- 先结算 200 点瞬时伤害。
- 再挂 `Wound` 状态。
- 状态每秒结算 10 点伤害，共 10 秒。
- 重复施放时不叠层，只刷新持续时间。
- DoT 伤害计入 `DamageToHeroes`。

###### 样板 B：DeadMage Q - Blood Siphon（Channeling + Drain）

```lua
Constants.AbilityConfigs.DeadMage_Q_BloodSiphon = {
    AbilityId = "DeadMage_Q_BloodSiphon",
    DisplayName = "Blood Siphon",
    AbilityType = "Channeling",
    TargetTeam = "Enemy",
    Range = 25,
    Cooldown = 20,
    ManaCost = 20,

    CastRules = {
        RequireAlive = true,
        RequireTarget = true,
        RequireTargetInRange = true,
    },

    ChannelConfig = {
        Duration = 10,
        TickInterval = 1,
        MaxRange = 50,
        CancelOnMove = true,
        CancelOnStun = true,
        CancelOnOutOfRange = true,
        CancelOnTargetDeath = true,
        Interruptible = true,
        RefundManaOnInterrupt = false,
        StartCooldownOnCast = true,
        StartCooldownOnComplete = false,
        LoopAnimation = true,
        ChannelStatusKey = "Channeling",
        OnTick = {
            Damage = 20,
            HealSelf = 20,
        },
    },

    AnimationKey = "SkillQ",
    ChannelLoopAnimationKey = "ChannelLoop",
    VisualKey = "DeadMage_BloodSiphon",
    SoundKeys = {
        Cast = "BloodSiphonStart",
        Loop = "BloodSiphonLoop",
        Interrupt = "BloodSiphonBreak",
    },
}
```

**落地说明**:

- 施法成功后进入引导状态。
- 每 1 秒对目标造成 20 伤害，并为自己恢复 20 生命。
- 移动 / 眩晕 / 超距 / 目标死亡都打断。
- 打断时停止动画、循环音效、特效与后续 Tick。
- 每次 Tick 的伤害计入 `DamageToHeroes`，治疗计入 `HealingDone`。

###### 样板 C：DeadMage E - Bone Grip（Root + 单体伤害）

```lua
Constants.AbilityConfigs.DeadMage_E_BoneGrip = {
    AbilityId = "DeadMage_E_BoneGrip",
    DisplayName = "Bone Grip",
    AbilityType = "TargetedSingle",
    TargetTeam = "Enemy",
    Range = 25,
    Cooldown = 15,
    ManaCost = 15,

    ImmediateEffect = {
        Damage = 100,
    },

    ApplyStatuses = {
        {
            Key = "Root",
            Category = "Control",
            Duration = 2.5,
            CanRefresh = true,
            CanStack = false,
            RemoveOnDeath = true,
            RemoveOnRespawn = true,
            ShowIcon = true,
            IconKey = "Root",
            DisplayPriority = 100,
            StatHooks = {
                CountControlTime = false,
            },
        }
    },

    AnimationKey = "SkillE",
    VisualKey = "DeadMage_BoneGrip",
    SoundKeys = {
        Cast = "BoneGripCast",
        Hit = "BoneGripHit",
    },
}
```

**落地说明**:

- 先结算 100 伤害。
- 再施加 `Root` 状态 2.5 秒。
- Root 期间不能移动，但可以普攻和施法。
- 当前不强制把 Root 控制时长计入结算评分。

###### 样板 D：兽人医师 E - Healing Wave（FacingWaveHeal）

```lua
Constants.AbilityConfigs.Support_E_HealingWave = {
    AbilityId = "Support_E_HealingWave",
    DisplayName = "Healing Wave",
    AbilityType = "FacingWaveHeal",
    TargetTeam = "Ally",
    Range = 22,
    Width = 8,
    Cooldown = 10,
    ManaCost = 20,

    CastRules = {
        RequireAlive = true,
        RequireFacing = true,
    },

    ImmediateEffect = {
        Heal = 70,
    },

    ShapeConfig = {
        Shape = "Rectangle",
        Range = 22,
        Width = 8,
        HitOncePerCast = true,
    },

    AnimationKey = "SkillE",
    VisualKey = "Support_HealingWave",
    SoundKeys = {
        Cast = "HealingWaveCast",
        Hit = "HealingWaveHit",
    },
}
```

**落地说明**:

- 技能范围为沿面向方向推出的矩形波。
- 只命中友军。
- 同一目标同次施法只结算一次。
- 治疗量计入 `HealingDone`。

###### 样板 E：兽人医师 Q - 激发（TargetedAllyBuff）

```lua
Constants.AbilityConfigs.Support_Q_Stimulate = {
    AbilityId = "Support_Q_Stimulate",
    DisplayName = "Stimulate",
    AbilityType = "TargetedAllyBuff",
    TargetTeam = "Ally",
    Range = 24,
    Cooldown = 8,
    ManaCost = 15,

    ApplyStatuses = {
        {
            Key = "AttackBuff",
            Category = "Buff",
            Duration = 5,
            NumericValue = 18,
            CanRefresh = true,
            CanStack = false,
            RemoveOnDeath = true,
            RemoveOnRespawn = true,
            ShowIcon = true,
            IconKey = "AttackBuff",
            DisplayPriority = 40,
        }
    },

    AnimationKey = "SkillQ",
    VisualKey = "Support_Stimulate",
    SoundKeys = {
        Cast = "StimulateCast",
    },
}
```

**落地说明**:

- 对目标友军施加攻击增益状态。
- 固定 +18 攻击力，持续 5 秒。
- 再次施放时只刷新时间，不叠层。
- 该 Buff 需要在头顶状态图标中显示。

###### 样板 F：人类刺客 Q - Blink Strike（BlinkToTarget）

```lua
Constants.AbilityConfigs.Assassin_Q_BlinkStrike = {
    AbilityId = "Assassin_Q_BlinkStrike",
    DisplayName = "Blink Strike",
    AbilityType = "BlinkToTarget",
    TargetTeam = "Enemy",
    Range = 20,
    Cooldown = 8,
    ManaCost = 10,

    BlinkConfig = {
        MinOffsetFromTarget = 3.5,
        MaxBackwardSearch = 8,
        SearchStep = 0.5,
        RequireGrounded = true,
        BlockedBySolidObstacle = true,
    },

    ImmediateEffect = {
        Damage = 50,
    },

    AnimationKey = "SkillQ",
    VisualKey = "Assassin_BlinkStrike",
    SoundKeys = {
        Cast = "BlinkStrikeCast",
        Hit = "BlinkStrikeHit",
    },
}
```

**落地说明**:

- 先计算目标最近合法落点，再执行位移。
- 位移完成后结算伤害。
- 落点规则遵循“施法者与目标连线方向上，距离目标最近的合法位置”。

##### 10.9.13 推荐配置命名规范

**AbilityId 命名**:

- `Hero_AbilitySlot_InternalName`
- 示例：`DeadMage_Q_BloodSiphon`

**Status Key 命名**:

- `Wound`
- `Root`
- `AttackBuff`
- `Shield`
- `Regeneration`

**VisualKey / SoundKey 命名**:

- 与 AbilityId 对齐，便于查表
- 示例：`Support_HealingWave`

##### 10.9.14 开发时的最小落地顺序

建议按以下顺序实现 Slice 10 的配置化落地：

1. 先做 `StatusService` 基础骨架
2. 先跑通 `Assassin_R_Wound`
3. 再跑通 `DeadMage_E_BoneGrip`
4. 再跑通 `Support_E_HealingWave`
5. 再跑通 `Assassin_Q_BlinkStrike`
6. 最后跑通 `DeadMage_Q_BloodSiphon`

**原因**:

- 从“瞬时 + 持续状态”逐步过渡到“位移”和“引导”
- 难度递增，便于调试

#### 10.10 通过标准 vs 增强项

**本 Slice 通过标准**:

- FacingConeAoe 跑通并可命中正确范围
- FacingWaveHeal 跑通并只治疗友军
- DoT 跑通且不叠层、只刷新时间
- Root 跑通且只禁移动
- Channeling 跑通且可被移动/眩晕/超距/目标死亡打断
- BlinkToTarget 能落到目标最近合法位置
- 状态图标系统至少支持 4 个同时显示
- DoT 与 Heal 正确挂接到统计系统

**增强项**:

- 更复杂的状态图标排版与动画
- 不同打断原因的专属提示
- 更细的护盾吸收统计
- 控制时长纳入正式评分系统

**代码位置**:

- 服务器: `CombatService.luau`（复杂技能判定、伤害/治疗/引导/位移处理）
- 服务器: `StatusService.luau`（持续状态生命周期）
- 服务器: `MatchStatsService.luau`（Damage / Heal 统计挂接）
- 客户端: `ClientMain.local.luau`（状态图标显示、倒计时 UI）
- 配置: `Constants.luau`（复杂技能类型与状态配置）

**实现步骤**:

1. 建立 `StatusService` 统一状态结构
2. 建立复杂技能类型配置字段
3. 先挂载 DoT / Root / Channeling 三类机制
4. 再挂载 FacingConeAoe / FacingWaveHeal / BlinkToTarget
5. 建立头顶状态图标统一显示框架（至少支持 4 个）
6. 接入 Damage / Healing 统计
7. 用真实英雄技能做多人联机测试

---

## 四、开发前置依赖表

> 本表用于决定开发顺序，避免“功能已写但没有数据源或基础接口”。

| 功能模块          | 前置依赖                                     | 备注                             |
| ------------- | ---------------------------------------- | ------------------------------ |
| 蓝条系统          | Hero 属性系统、技能释放校验、客户端 HUD                 | 先做                             |
| 新英雄扩展         | HeroArchetypes、英雄选择入口、CombatService 技能调度 | 先做基础版                          |
| FacingConeAoe | 角色朝向获取、区域命中检测                            | 人类刺客 E 依赖                      |
| DoT 系统        | 状态管理器、定时伤害调度、死亡清理逻辑、统计挂接                 | 人类刺客 R 依赖                      |
| Root 系统       | 状态管理器、移动禁用逻辑                             | DeadMage E 依赖                  |
| Channeling 系统 | 技能生命周期、打断机制、最大距离检测、动画轨道控制、打断原因记录         | DeadMage Q / ElfArcher R 依赖    |
| 状态图标 UI       | 状态数据同步、头顶 UI 挂载、图标布局与优先级规则               | Buff / Debuff / Control 统一显示依赖 |
| 模型替换          | 英雄生成流程、Humanoid/Animator、命中点与血条挂载        | 动画系统依赖                         |
| 武器挂载          | 模型骨骼或 AttachPoint 规范、武器资源                | 动画协同依赖                         |
| 技能动画          | Animator、动画配置表、技能施法时序                    | 模型替换后推进                        |
| 小地图           | 地图边界、世界坐标映射、单位注册、视野规则                    | 信号系统部分依赖                       |
| 计分板           | MatchStats 数据源、击杀助攻结算、塔状态统计              | 结算界面也依赖                        |
| 结算界面          | 胜负判定、MatchStats、MVP 公式、客户端结果面板           | 接近尾段完成                         |
| 信号系统          | 小地图点击坐标、队伍广播、Ping 数据结构                   | UI 与网络都依赖                      |
| 3v3 房间        | RoomService、地图生成、阵营分配、波次系统、胜负判定          | 主流程依赖                          |
| 音效系统          | 事件派发、资源键值表、客户端播放接口                       | 可跟技能同步推进                       |
| 视觉特效          | 技能触发点、目标命中回调、资源回收机制                      | 与技能系统并行                        |

---

## 五、服务职责定义

> 本节用于明确“谁管理什么”，减少后续代码职责混乱。

### 5.1 Constants.luau

- 英雄原型配置
- 技能参数配置
- 音效/特效配置
- 模型/武器/动画配置
- Remote 名称与通用枚举

### 5.2 HeroService.luau

- 英雄创建与初始化
- MaxHealth / Health / Mana / ManaRegen 管理
- 等级成长后的属性刷新
- 模型替换入口
- 武器挂载入口

### 5.3 CombatService.luau

- 技能释放请求校验
- 蓝耗检查与扣除
- 技能 CD 校验与启动
- 技能命中判定
- 伤害、治疗、吸血处理
- DoT / Root / Channeling 等复杂机制处理
- 动画播放与技能时序协同

### 5.4 StatusService.luau（建议新增）

- 统一管理 Buff / Debuff / 控制状态
- 管理持续时间、叠加、刷新、移除
- 管理 DoT / Root / Stun / Slow / ChannelingTag / HoT / Shield / AttackBuff
- 管理状态结束时的清理行为
- 统一输出给头顶状态图标系统使用

> 说明：如果暂时不单独新建，也至少需要一个统一的状态管理模块，不建议把状态逻辑散落在各技能实现里。

### 5.5 MatchStatsService.luau（建议新增）

- 记录击杀/死亡/助攻
- 记录伤害、治疗、承伤、推塔贡献
- 记录塔数、基地状态
- 向计分板和结算界面提供统一数据源

### 5.6 RoomService.luau

- 创建 1v1 / 3v3 房间
- 队伍人数与阵营控制
- 开局流程、出生点分配
- 地图与模式切换

### 5.7 BaseService.luau

- 塔与基地受击逻辑
- 基地摧毁与游戏结束触发
- 与 MatchService / 结算界面对接

### 5.8 ClientMain.local.luau

- HUD（血条/蓝条/技能图标）
- 小地图 UI
- 计分板 UI
- 结算界面 UI
- 信号输入与客户端表现
- 音效播放与基础特效挂接

### 5.9 UIReplication / Remote 层

- 从服务器同步英雄状态、比赛数据、状态图标、小地图点位、结算数据
- 只下发客户端需要的最小数据，避免 UI 自己扫全场对象

---

## 六、统一战斗规则（Phase 5 内统一口径）

> 本节用于避免不同英雄和不同系统各写一套规则。

### 6.1 技能释放与扣蓝规则

1. 技能释放请求先校验：存活、未硬控、未 CD、中蓝量足够。
2. 默认规则：**技能开始成功施放时扣蓝**。
3. 若技能属于“引导前置、可打断且未正式生效”的特殊类型，可单独声明为“完成引导后扣蓝”或“被打断不扣蓝”。
4. 未成功进入施法状态时，不扣蓝，不进 CD。

### 6.2 技能冷却规则

1. 默认规则：**技能成功进入施法后开始冷却**。
2. 特殊技能可在配置中声明为“效果落地后开始冷却”，但需明确写入技能配置。
3. 被打断的技能是否进入 CD，必须写在技能配置中；默认不进入完整 CD，可预留短惩罚 CD 的配置字段。

### 6.3 控制状态基础规则

1. **Stun（眩晕）**：不能移动、不能普攻、不能施法。
2. **Root（定身）**：不能移动，但可普攻、可施法。
3. **Slow（减速）**：仍可移动，但速度降低。
4. **Channeling（引导）**：按技能配置决定能否移动、能否转向、是否可被眩晕或强制位移打断。

### 6.4 状态冲突与优先级

建议统一优先级如下：

`死亡 > 眩晕 > 引导打断 > 定身 > 减速 > 普通 Buff/Debuff`

规则：

1. 死亡时清除一切临时状态与引导。
2. 眩晕可打断引导。
3. 定身不能打断非“禁止移动”的引导技能，除非技能配置要求移动。
4. 减速不打断技能。

### 6.5 DoT 与治疗规则

1. DoT 由服务器定时结算。
2. DoT 默认可被死亡、净化（若未来有）、技能结束、状态清除移除。
3. DoT 是否可叠加，当前建议默认 **同来源刷新时长，不无限叠层**。
4. 吸血/治疗不得超过 MaxHealth。

### 6.6 位移规则

1. Dash / 闪现 / 贴近目标位移都由服务器最终决定目标落点。
2. 默认不可穿越明确阻挡地形；如需穿墙，必须单独配置。
3. 位移结束点若无效，则回退到最近可落点。

### 6.7 视野与锁定规则

1. 锁定类技能必须在有效目标范围内。
2. 丢失视野后的处理由技能单独配置：
   - 已锁定可继续
   - 丢失即打断
3. ElfArcher R 属于特例：引导时可获得目标视野。

### 6.8 助攻与击杀归属规则

1. 最后一击者获得击杀。
2. 在助攻窗口内对目标造成过伤害、控制、治疗队友追击贡献者，可计为助攻。
3. 助攻窗口建议初版为 **5 秒**。

### 6.9 死亡与重生规则

1. 死亡时清除引导、DoT、Root、Slow 等临时状态。
2. 死亡后进入重生计时，重生点为本方基地。
3. 重生后血量与法力恢复为满值。

### 6.10 英雄技能特例登记要求

凡不遵守默认规则的技能，必须在技能配置中显式写出，例如：

- 被打断不扣蓝
- 被打断仍进 CD
- 可移动引导
- 可穿墙
- DoT 可叠层
- 死亡后持续效果仍保留（如未来需要）

---

## 七、数据结构与同步建议

### 7.1 英雄状态数据（建议）

```lua
HeroState = {
    PlayerId = 0,
    HeroId = "ElfArcher",
    Team = "Blue",
    Level = 1,
    Health = 350,
    MaxHealth = 350,
    Mana = 100,
    MaxMana = 100,
    Statuses = {
        { Key = "Slow", TimeLeft = 2.4 },
        { Key = "Wound", TimeLeft = 6.0 },
    },
}
```

### 7.2 比赛统计数据（建议）

```lua
MatchStats = {
    [playerUserId] = {
        Kills = 0,
        Deaths = 0,
        Assists = 0,
        DamageToHeroes = 0,
        DamageToTowers = 0,
        HealingDone = 0,
        DamageTaken = 0,
        Destroy = 0,
        ControlTime = 0,
        ShieldAbsorb = 0,
        Level = 1,
        Team = "Blue",
    }
}
```

### 7.3 小地图点位数据（建议）

```lua
MinimapEntity = {
    Id = "Tower_Blue_Top_1",
    Kind = "Tower",
    Team = "Blue",
    WorldX = 0,
    WorldZ = 0,
    Visible = true,
}
```

### 7.4 复杂技能配置数据（建议）

```lua
AbilityConfig = {
    AbilityId = "Support_E_FacingWaveHeal",
    AbilityType = "FacingWaveHeal",
    TargetTeam = "Ally",
    Range = 22,
    Width = 8,
    Cooldown = 10,
    ManaCost = 20,
    ImmediateEffect = {
        Heal = 70,
    },
    ApplyStatuses = nil,
}
```

### 7.5 状态同步数据（建议）

```lua
StatusDisplayData = {
    UnitId = 2048,
    Statuses = {
        {
            Key = "Root",
            IconKey = "Root",
            TimeLeft = 2.5,
            Category = "Control",
            DisplayPriority = 100,
            StackCount = 1,
        },
        {
            Key = "AttackBuff",
            IconKey = "AttackBuff",
            TimeLeft = 4.0,
            Category = "Buff",
            DisplayPriority = 40,
            StackCount = 1,
        },
    }
}
```

---

## 八、技术架构

### 8.1 服务依赖

```
Phase 5 新增/修改服务:
├── Constants.luau (扩展)
│   ├── HeroArchetypes (新增英雄)
│   ├── AbilityTypes (复杂技能类型枚举)
│   ├── AbilityConfigs (复杂技能配置)
│   ├── AbilityVisuals (新增视觉配置)
│   ├── SoundFx (新增音效配置)
│   ├── HeroModels (模型配置)
│   ├── HeroWeapons (武器配置)
│   ├── HeroAnimations (动画配置)
│   └── StatusIconConfigs (状态图标配置)
├── HeroService.luau (扩展)
│   ├── 法力属性管理
│   ├── 模型替换
│   └── 武器挂载
├── CombatService.luau (扩展)
│   ├── 新技能类型处理
│   ├── 状态效果处理
│   ├── 音效/特效触发
│   ├── Channeling 生命周期
│   ├── Blink / Dash 落点计算
│   └── 动画时序协同
├── StatusService.luau (建议新增)
│   ├── 控制/持续状态统一管理
│   └── 头顶状态图标同步数据源
├── MatchStatsService.luau (建议新增)
│   └── KDA/伤害/治疗/推塔/承伤等数据
├── RoomService.luau (修改)
│   └── 3v3 房间逻辑
└── ClientMain.local.luau (扩展)
    ├── 小地图系统
    ├── 计分板系统
    ├── 结算界面
    ├── 音效播放
    └── 状态图标/UI表现
```

### 8.2 新增 RemoteEvent

```lua
Constants.Remotes = {
    PlaySound = "PlaySound",
    UpdateMinimap = "UpdateMinimap",
    UpdateScoreboard = "UpdateScoreboard",
    UpdateStatuses = "UpdateStatuses",
    ShowEndGameResult = "ShowEndGameResult",
    RequestPing = "RequestPing",
    RequestCastAbility = "RequestCastAbility",
}
```

---

## 九、Milestone 里程碑

### Milestone 1: 英雄扩展 + 蓝条 (第1-2周)

- [ ] 蓝条系统（Mana / 消耗 / 自动回复）
- [ ] 客户端法力条 UI
- [ ] 人类法师 / 兽人战士补充蓝条参数
- [ ] 新增至少 2 个英雄原型可选
- [ ] 技能蓝耗与释放校验正常

### Milestone 2: 复杂机制 + 模型链路基础 (第2-3周)

- [ ] 选定 1 个样板英雄（建议 ElfArcher）
- [ ] FacingConeAoe / DoT / Root / Channeling 基础实现
- [ ] 至少 1 个英雄模型替换
- [ ] 至少 1 个英雄武器挂载
- [ ] 至少 1 套 Idle / Walk / Attack 动画可播放
- [ ] 至少 1 个技能动画与时序对齐

### Milestone 3: UI 系统 (第3-4周)

- [ ] 小地图基础显示
- [ ] 小地图点击坐标换算
- [ ] 计分板 PC 端 Tab 入口
- [ ] 计分板移动端按钮入口
- [ ] 头顶状态图标基础版

### Milestone 4: 特效与音效 (第4-5周)

- [ ] 技能释放与命中音效
- [ ] 普攻与塔攻击音效
- [ ] 技能基础特效
- [ ] 投射物轨迹与命中特效
- [ ] 特效清理与音效并发检查

### Milestone 5: 3v3 完善 (第5-6周)

- [ ] 三路对称地图与公共出生点检查
- [ ] 三路双塔配置检查
- [ ] 中路逻辑抽象复用到边路
- [ ] 上 / 下路 Waypoints 路径点配置
- [ ] AI 按路补位逻辑
- [ ] 1 人 / 2 人 / 6 人房间完整测试

### Milestone 6: 信号与结算 (第6-7周)

- [ ] 小地图点击信号
- [ ] 4 个快捷信号按钮
- [ ] 己方信号同步与显示
- [ ] 结算界面基础美化
- [ ] AI 标识与当前玩家高亮
- [ ] `Play Again` 按钮
- [ ] Damage 字段预留

---

## 十、验收检查表

### Slice 1: 英雄原型

- [ ] 新增至少 2 个可玩英雄
- [ ] 每个英雄有 3 个技能（Q / E / R）
- [ ] 英雄选择界面显示新英雄
- [ ] 蓝耗与成长正常
- [ ] 复杂技能类型接入统一 AbilityConfigs

### Slice 2: 小地图

- [ ] 小地图窗口显示
- [ ] 己方单位可见
- [ ] 敌方单位（视野内）可见
- [ ] 防御塔 / 基地位置正确
- [ ] 为 Slice 7 提供小地图点击基础能力

### Slice 3: 计分板

- [ ] PC 端 Tab 可开关
- [ ] 移动端按钮入口可开关
- [ ] K / D / A / Level / Tower 数据正确
- [ ] 实时刷新
- [ ] 数据源来自 MatchStatsService

### Slice 4: 音效

- [ ] 技能释放有音效
- [ ] 技能命中有音效
- [ ] 普攻命中有音效
- [ ] 击杀 / 塔毁有音效
- [ ] 基础音量控制

### Slice 5: 视觉特效

- [ ] 技能有基础特效
- [ ] 投射物有轨迹
- [ ] 命中有反馈
- [ ] 塔攻击有表现
- [ ] 特效对象可自动清理

### Slice 6: 3v3

- [ ] 可创建 3v3 房间
- [ ] 支持 1–6 人测试开局
- [ ] AI 可补足空位
- [ ] 中途新玩家可补入 AI 空位
- [ ] 三路地图正常
- [ ] 每路 2 座塔配置正确
- [ ] 上 / 下路 Waypoints 推进正常
- [ ] AI 能按路补位并尽量错开玩家路线
- [ ] 一局可完整打完

### Slice 7: 信号系统

- [ ] 点击小地图可发送位置信号
- [ ] 小地图附近有 4 个快捷信号按钮
- [ ] 支持 进攻 / 撤退 / 集合 / 危险 四类信号
- [ ] 信号在小地图显示
- [ ] 信号在世界场景显示基础标记
- [ ] 信号仅己方可见
- [ ] 信号有短冷却与防刷屏限制

### Slice 8: 结算界面

- [ ] 游戏结束显示结算
- [ ] 显示双方输赢结果
- [ ] 显示双方玩家 K / D / A / Destroy
- [ ] AI 补位玩家可正常显示
- [ ] 队内按入房 / 槽位顺序固定显示
- [ ] 当前玩家所在行高亮
- [ ] 胜方 / 败方有基础视觉区分
- [ ] `Play Again` 按钮
- [ ] 预留 Damage 扩展字段

### Slice 9: 模型 / 武器 / 动画

- [ ] 至少 1 个英雄完成真实模型替换
- [ ] 至少 1 个英雄完成武器挂载
- [ ] 至少 1 套 Idle / Walk / Attack 基础动画可用
- [ ] 至少 1 个技能动画与 `FireFrameTime` 时序对齐
- [ ] 至少 1 个引导技能可开始 / 循环 / 打断 / 结束
- [ ] 死亡 / 重生 / 换英雄时资源清理与重建正常
- [ ] 形成可复用的模型 / 武器 / 动画接入规范

### Slice 10: 复杂机制

- [ ] FacingConeAoe 可命中正确扇形范围
- [ ] FacingWaveHeal 采用矩形波并只治疗友军
- [ ] DoT 可持续生效并正常结束
- [ ] DoT 不叠层，只刷新时间
- [ ] Root 只禁移动不禁施法 / 普攻
- [ ] Channeling 可被移动 / 眩晕 / 超距 / 目标死亡正确打断
- [ ] BlinkToTarget 能落到目标最近合法位置
- [ ] 状态图标与倒计时显示正常
- [ ] 头顶状态图标至少支持 4 个同时显示
- [ ] DoT 与 Heal 正确计入统计系统

---

## 十一、测试矩阵

> 本节用于保证 Phase 5 不是“功能存在”，而是“能在真实使用场景下通过”。

### 11.1 基础回归测试

| 测试项 | 目标 |
| --- | --- |
| 1v1 旧模式回归 | 新增内容不能破坏已有原型 |
| 普攻/移动/升级回归 | 英雄基础操作稳定 |
| 死亡/复活回归 | 重生流程正常 |

### 11.2 多人联机测试

| 测试项 | 目标 |
| --- | --- |
| 双客户端联机 | 技能命中、KDA、同步正确 |
| 3v3 多人测试 | 房间、分队、地图、胜负完整闭环 |
| 同英雄/异英雄对打 | 复杂技能之间不互相冲坏 |

### 11.3 手机端测试

| 测试项 | 目标 |
| --- | --- |
| 手机端移动 + 普攻 | 基础战斗手感可用 |
| 手机端技能释放 | Q / E / R 可稳定释放 |
| 手机端目标切换 | 锁定与切换流程可用 |
| 手机端小地图点击/信号 | UI 触摸交互可用 |
| 手机端计分板按钮 | 可正常打开与关闭计分板 |

### 11.4 复杂机制专项测试

| 测试项 | 目标 |
| --- | --- |
| DoT 死亡清理 | 目标死亡后效果清空 |
| Root 与 Stun 区分 | 行为差异符合规则 |
| Channeling 超距中断 | 超距后自动取消 |
| 动画打断一致性 | 打断后状态、CD、蓝耗正确 |
| 位移落点合法性 | 不穿模、不掉地图 |

### 11.5 表现与性能测试

| 测试项 | 目标 |
| --- | --- |
| 小地图刷新压力 | 刷新频率稳定，无明显卡顿 |
| 特效回收 | 战斗连续释放后不明显堆积 |
| 音效并发 | 技能密集时不明显串音或爆音 |
| 多状态头顶 UI | 不因状态显示过多而错乱 |

### 11.6 结算流程测试

| 测试项 | 目标 |
| --- | --- |
| 基地摧毁后结算弹出 | 结算触发正常 |
| 结算数据扩展位检查 | Damage 等扩展字段结构正确 |
| `Play Again` 流程 | 流程完整，不残留旧局状态 |

## 十二、注意事项

1. **向后兼容** - 新增内容不能破坏现有 1v1 模式
2. **性能优化** - 小地图刷新频率控制在 0.1-0.2 秒
3. **资源配置** - 音效/特效/模型/武器/动画文件需要统一整理
4. **复杂机制集中管理** - 不要把状态逻辑散落到多个技能脚本里
5. **先跑通链路，再提美术质量** - 资源表现可以逐步提升，但接口与链路要先稳定
6. **所有特例必须写入配置** - 避免技能规则只存在于代码里
7. **优先复用，避免重复定义** - 英雄技能表中的数值说明用于设计阅读，真正落地时以统一 `AbilityConfigs` 为准
8. **文档中的“已实现”与“待实现”必须定期回收检查** - 避免 Phase 5 后半段出现状态失真

## 十三、整体检查结论（当前版本）

### 13.1 当前已收口的部分

- Slice 6、7、8、9、10 的结构已经基本成型
- 复杂机制已有统一框架、配置字段和具体技能样板
- 3v3、信号、结算、模型链路都已有较明确的执行口径
- 里程碑与验收检查表已恢复为可执行清单，不再是空白占位

### 13.2 当前仍存在的轻微重复（可接受）

- 英雄技能小节中已有一套“读得懂的设计数值”
- Slice 10 / 第七章中又有一套“配置化结构”

**当前处理原则**:

- 设计阅读层保留在英雄章节，方便看整体英雄设计
- 真正编码落地时，以 `Constants.AbilityConfigs` 为唯一配置真值

### 13.3 当前已统一的冲突项

1. **结算界面**
   - 目标概述与 Slice 8 已统一
   - Phase 5 的结算界面以输赢、KDA、Destroy、Damage 预留为主
   - MVP 作为后续增强项，不再视为 Phase 5 必须完成项

2. **小地图**
   - Slice 2 已统一为“为 Slice 7 提供小地图点击基础能力”
   - 与 Slice 7 当前口径一致

3. **计分板**
   - 已补充“移动端按钮入口”要求
   - 当前仍需后续确定移动端按钮的具体交互样式

### 13.4 当前主要空洞

1. **正式断线重连机制** 仍未设计，只保留临时替代方案
2. **阵容合理分配提示** 尚未细化
3. **正式评分 / MVP 逻辑** 尚未定
4. **动画资源来源与制作方式** 尚未定
5. **移动端计分板入口的具体交互样式** 还未定（但已明确需要补）

### 13.5 当前文档可执行性结论

- 当前版本已经可以作为 Phase 5 的执行主文档继续推进开发
- 尤其 Slice 6~10 已经具备“可以拆成实际编码任务”的颗粒度
- 后续优先补的是“剩余空洞”，而不是再重写已有主体

## 十四、待后续讨论补充项

以下内容暂保留标题，后续逐项讨论再补：

1. 正式断线重连与状态恢复机制
2. 阵容合理分配提示的具体规则
3. 是否需要补充正式评分 / MVP 计算逻辑
4. MVP 公式是否纳入承伤/推塔/控制时长
5. 小地图敌方视野判定细则
6. 动画资源来源与制作方案（Roblox 社区资源 / Blender 自制 / 混合）

---

**Phase 5 目标: 完善 3v3 对战体验，完成复杂机制与资源链路验证，达到可持续推进的 MVP 状态。**

