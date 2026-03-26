# Mobalox Phase 4 原型验证详细报告

> 生成日期: 2026-03-25
> 项目阶段: Phase 4 完成

---

## 一、整体架构

### 1.1 服务模块清单

| 服务名称 | 文件位置 | 主要职责 |
|----------|----------|----------|
| Main.luau | ServerScriptService/Game/Main.luau | 启动器，依赖注入，双模式启动 |
| Constants.luau | ReplicatedStorage/Shared/Constants.luau | 全局配置，所有数值和行为参数 |
| MatchService | ServerScriptService/Game/MatchService.luau | 英雄选择、队伍分配、AI roster管理 |
| HeroService | ServerScriptService/Game/HeroService.luau | 玩家英雄初始化、属性、生死、重生 |
| EnemyHeroService | ServerScriptService/Game/EnemyHeroService.luau | AI敌人英雄行为控制、状态机 |
| CombatService | ServerScriptService/Game/CombatService.luau | 技能释放、普攻、目标锁定、伤害计算 |
| MinionService | ServerScriptService/Game/MinionService.luau | 小兵生成、移动、攻击、仇恨系统 |
| TowerService | ServerScriptService/Game/TowerService.luau | 防御塔攻击、仇恨表、目标选择 |
| BaseService | ServerScriptService/Game/BaseService.luau | 基地攻击、胜负判定 |
| RoomService | ServerScriptService/Game/RoomService.luau | 房间系统、大厅功能 |
| ClientMain.local.luau | StarterPlayerScripts/Client/ | 客户端输入、目标锁定、HUD更新 |

### 1.2 数据流

```
玩家输入 (Q/E/R/B/普攻/点击)
    ↓
ClientMain.local.luau
    ↓ RemoteEvent
CombatService (服务器)
    ↓
技能/普攻处理 → 目标验证 → 伤害计算
    ↓
目标服务 (HeroService/EnemyHeroService/MinionService/TowerService/BaseService)
    ↓
属性更新 (Health/Mana/Level/Experience)
    ↓
状态同步 (血条/HUD/特效)
```

---

## 二、Slice 实现详情

### Slice 0: Base Combat Link

**目标**: 验证客户端输入到服务器战斗链

**游戏场景**:
- 玩家进入游戏后，按下 Q 键
- 客户端发送技能请求到服务器
- 服务器创建一个投射物飞向目标
- 投射物击中场景中的假人(DummyTarget)后，假人变红一下作为命中反馈
- 整个过程验证了"客户端按键→服务器处理→视觉反馈"的战斗链是通的

**实现细节**:
- 客户端监听键盘按键 (Q/E/R)
- 客户端通过 `RequestCastAbility` RemoteEvent 发送技能请求
- 服务器 CombatService 接收请求并验证：
  - 玩家是否存在
  - 角色是否有效
  - 技能键是否合法
- 服务器创建临时技能投射物向前飞行
- 服务器检测与 DummyTarget 的碰撞
- 命中后修改目标颜色作为视觉反馈

**代码位置**:
- 客户端: `StarterPlayerScripts/Client/ClientMain.local.luau`
- 服务器: `ServerScriptService/Game/CombatService.luau` L1033-1078

---

### Slice 1: Skill Request Standardization

**目标**: 技能请求标准化

**游戏场景**:
- 所有技能相关的通信使用统一的事件名称
- 客户端不再需要记住每个远程事件的名称，统一从配置文件读取
- 这样添加新技能时只需要在配置表里加一行，不用改代码

**实现细节**:
- Constants.Remotes 定义所有远程事件名称
- Constants.AbilityKeys 定义技能键 (Q/E/R)
- 服务器创建标准化的 RemoteEvent:
  ```lua
  RequestCastAbility
  RequestBasicAttack
  RequestSetTarget
  RequestUpgradeAbility
  RequestRecall
  RequestSetHeroArchetype
  RequestSetTeam
  ```
- 客户端不再硬编码远程名称，统一引用 Constants

**配置位置**: `ReplicatedStorage/Shared/Constants.luau`

---

### Slice 2: Cooldown and Cast Rules

**目标**: 冷却时间和施法规则

**游戏场景**:
- 玩家按 Q 技能，系统判断这个技能是否冷却好了
- 如果冷却好了，技能释放并开始新的冷却倒计时
- 如果还在冷却中，技能不能释放，客户端显示冷却倒计时
- 防止玩家无限按技能刷伤害

**实现细节**:
- 玩家能力 cooldown 追踪表: `playerAbilityCooldowns[player.UserId]`
- 服务器端存储: `playerCooldowns[abilityKey] = lastCastTime`
- 客户端同步: `player:SetAttribute("CooldownEnd_" .. abilityKey, ...)`
- 冷却检查逻辑:
  ```lua
  local remaining = getRemainingCooldown(Constants, player, abilityKey)
  if remaining > 0 then
      -- 拒绝技能请求
  end
  ```
- 冷却时间由 Constants 配置驱动

**代码位置**: `CombatService.luau` L228-264

---

### Slice 3: Target Unit and Damage Feedback

**目标**: 目标单位与伤害反馈

**游戏场景**:
- 玩家用技能击中假人后，假人血量减少
- 假人血量显示在血条上，看得见减少了
- 假人血量变0时，假人变灰色倒下
- 过了几秒钟后，假人重新站起来，血量回满
- 这个Slice验证了"受伤→血量减少→死亡→重生"的完整流程

**实现细节**:
- 目标拥有 Health 和 MaxHealth 属性
- 伤害应用: `newHealth = math.max(currentHealth - damage, 0)`
- 存活判断: `targetHealth > 0`
- 死亡行为:
  - 设置颜色为 DeadColor
  - 设置透明度
  - 延迟后重生
- 命中反馈:
  - 目标颜色变为 HitColor
  - 延迟恢复为 AliveColor

**代码位置**:
- CombatService: `applyDamageToDummyTarget` L322-346
- MinionService: `applyDamageToMinion` L736-787

---

### Slice 4: Combat Module Extraction

**目标**: 战斗模块提取

**游戏场景**:
- 游戏中的各种技能释放方式都归 CombatService 管
- 技能分为几类: 单体投射物、穿透投射物、范围眩晕、位移变大等
- 有了统一的模块，添加新技能类型只需要写一种处理方式

**实现细节**:
- 所有战斗逻辑移至 CombatService 模块
- Main 仅负责:
  - 常量加载
  - 服务 require
  - 依赖绑定 (BindDependencies)
  - 服务启动 (Start)
- 能力类型分类处理:
  - TargetedSingle: 单目标
  - ProjectilePierceAoe: 穿透投射物
  - AoeStun: 范围眩晕
  - Dash: 位移
  - SelfBuffUltimate: 自我增益终极
  - GroundTargetDelayedAoeStun: 地面目标延迟AOE

**代码位置**: `ServerScriptService/Game/CombatService.luau` 全模块

---

### Slice 5: Minion Prototype

**目标**: 兵线原型

**游戏场景**:
- 游戏开始后，每隔几秒钟从基地刷新出一波小兵
- 每波有2个小兵: 一个近战和一个远程
- 小兵自动向敌方基地走，路上遇到敌人就停下来打
- 小兵会判断谁优先级高: 敌方英雄 > 敌方小兵 > 防御塔 > 基地
- 玩家攻击某个小兵后，这个小兵会优先打玩家(建立仇恨)
- 小兵死了过几秒会在基地重生

#### 5.1 小兵生成

**生成逻辑**:
- 定时生成小兵波次: `spawnFrontlineWave()` + `spawnBacklineWave()`
- 每波生成: 2 蓝方 + 2 红方小兵
- 生成间隔: `Constants.Minions.SpawnInterval` (默认约5秒)
- 生成位置: 从对应阵营的 SpawnPart 生成

**小兵类型**:
- Melee (近战): 默认类型
- Ranged (远程): 通过 WaveComposition 配置

**代码位置**: `MinionService.luau` L450-550

#### 5.2 小兵移动

**游戏场景**:
- 小兵根据目标选择算法，找到得分最高的目标(可能是敌方小兵、英雄、塔、基地)
- 小兵向目标走过去，路上会躲避障碍物
- 如果路上遇到其他小兵，会稍微分开一点走

**移动逻辑**:
- 目标选择: 选择得分最高的候选目标
- 移动步进: `step = config.MoveSpeed * 0.1`
- 分离转向: 避免与其他小兵重叠
- 障碍物躲避: 射线检测前方障碍

**代码位置**: `MinionService.luau` L837-945

#### 5.3 小兵攻击

**游戏场景**:
- 小兵走进目标后，开始自动攻击
- 每隔一段时间攻击一次(普攻)
- 攻击时放出一道光束打到目标身上
- 目标血量减少，可以看到血条变化

**攻击逻辑**:
- 攻击范围检测
- 攻击间隔冷却
- 普攻伤害计算
- 视觉特效 (光束)
- 目标类型区分:
  - 敌方小兵
  - 敌方英雄
  - 防御塔
  - 基地

**代码位置**: `MinionService.luau` L520-600 (tryAttackTarget)

#### 5.4 小兵仇恨系统 (核心)

**游戏场景**:
- 小兵脑子里有个小本本，记录对每个目标的"仇恨值"
- 仇恨值越高，小兵越想打这个目标
- 玩家攻击某个小兵，这个小兵对玩家的仇恨值就飙升
- 如果玩家跑了，仇恨值会慢慢下降，过几秒就忘了
- 小兵打的时候会优先打仇恨值最高的

**仇恨模型**:
```lua
state.recentAggro[targetPart] = {
    bonus = number,
    expiresAt = timestamp
}
```

**仇恨得分计算** (`scoreTargetCandidate`):
```
总分 = 基础分 + 距离分 + 锁定分 + 仇恨分

基础分:
  - hero: 120
  - minion: 75
  - objective: 20

距离分:
  - score -= distance * 1.5

锁定分:
  - 当前目标: +30

仇恨分:
  - 最近仇恨: +100
  - 攻击者加成: +140 (玩家攻击触发)
```

**仇恨刷新机制**:
- 玩家攻击小兵时触发: `addAggroToMinion()`
- 仇恨有效期: `Constants.Minions.RecentAggroDuration` (3.5秒)
- 目标锁定保护: 1.25秒内不轻易切换目标

**代码位置**: `MinionService.luau` L176-335

---

### Slice 6: Tower Prototype

**目标**: 防御塔原型

**游戏场景**:
- 防御塔站在路上，会自动攻击进入范围的敌人
- 塔会优先打小兵，如果玩家打塔或者打塔旁边的敌人，塔就会打玩家
- 塔攻击时会放光束，攻击间隔是1秒
- 塔有血量，被打多了会爆炸消失

#### 6.1 防御塔初始化

**属性设置**:
- `IsTower = true`
- `MaxHealth` / `Health` 属性
- 血条 BillboardGui
- 原始颜色保存

**代码位置**: `TowerService.luau` L200-280

#### 6.2 防御塔攻击逻辑

**游戏场景**:
- 塔每秒检查一次，看看谁在攻击范围内
- 塔有个仇恨表，记录每个进入范围的敌人的仇恨值
- 仇恨最高的敌人会被塔攻击
- 如果仇恨最高的敌人跑了或者死了，塔就换下一个打

**攻击循环**:
```lua
while true do
    1. clearInvalidAggroEntries()  -- 清理失效目标
    2. seedAggro()                  -- 填充仇恨表
    3. target = getHighestAggroTarget()  -- 获取最高仇恨目标
    4. tryAttackTarget()           -- 攻击目标
    wait(0.1)
end
```

**仇恨填充 (seedRedTowerAggro / seedBlueTowerAggro)**:
- 敌方小兵: 基础仇恨 `BaseMinionAggro`
- 玩家英雄: 基础仇恨 `BaseHeroAggro`
- AI 敌人: 基础仇恨 `BaseHeroAggro`

**仇恨选择**:
- 优先级: 仇恨值 > 距离 (近者优先)

#### 6.3 防御塔攻击能力

**攻击参数**:
- 攻击范围: `Constants.Towers.AttackRange`
- 攻击间隔: `Constants.Towers.AttackInterval`
- 攻击伤害: `Constants.Towers.AttackDamage`

**攻击行为**:
- 颜色闪烁 (AttackFlashColor)
- 发射光束 (Beam)
- 延迟恢复颜色

**攻击目标类型**:
- 敌方小兵
- 玩家英雄
- AI 敌人英雄

**代码位置**: `ServerScriptService/Game/TowerService.luau` L401-538

---

### Slice 7: Lane Push Loop

**目标**: 推线循环

**游戏场景**:
- 游戏开始后，蓝方小兵从蓝方基地出发，向红方基地推进
- 红方小兵从红方基地出发，向蓝方基地推进
- 两路小兵在中路相遇，互相攻击
- 小兵击败敌方小兵后，继续向敌方防御塔推进
- 玩家可以攻击敌方小兵来帮助己方小兵推进
- 当小兵到达防御塔范围时，防御塔会攻击小兵
- 第一座防御塔被摧毁后，小兵继续找下一座防御塔
- 最终目标是小兵和玩家一起摧毁敌方基地

**实现细节**:
- 小兵可以攻击 DummyTarget
- 小兵推进至红方防御塔
- 第一座防御塔被摧毁后，小兵重新选择第二座防御塔
- 玩家 Q 技能可以命中小兵和目标
- 玩家普通攻击可以攻击小兵和防御塔
- 防御塔拥有血量和可见的血条

**代码位置**:
- 小兵移动逻辑: `MinionService.luau` L837-945
- 小兵目标选择: `MinionService.luau` L266-335 (scoreTargetCandidate)
- 小兵攻击塔: `MinionService.luau` L520-600 (tryAttackTarget)
- 防御塔攻击: `TowerService.luau` L401-538
- 防御塔仇恨表: `TowerService.luau` L280-400 (seedRedTowerAggro/seedBlueTowerAggro)
- 基地攻击: `BaseService.luau` L300-450
- 玩家普攻: `CombatService.luau` L1080-1150 (requestBasicAttack)

---

### Slice 8: Hero Expansion and Early Match Structure

**目标**: 英雄扩展和早期比赛结构

**游戏场景**:
- 玩家进入游戏后选择一个英雄(Mage法师或OrcWarrior战士)
- 每个英雄有不同的技能和属性
- 玩家可以通过杀小兵和敌人获得经验升级
- 升级后可以加技能点，学新技能或强化技能
- 英雄死了会显示复活倒计时，倒计时结束后在基地重生
- 按B键可以回城，回城时不能动，否则会中断

#### 8.1 HeroService 玩家英雄系统

**初始化** (`setupCharacter`):
```lua
humanoid.MaxHealth = scaledMaxHealth  -- 等级缩放
humanoid.Health = scaledMaxHealth
humanoid.WalkSpeed = heroConfig.WalkSpeed or 16
disableJump()  -- 禁用跳跃
```

**属性系统**:
- HeroLevel: 等级
- HeroExperience: 当前经验
- HeroExperienceToNextLevel: 升级所需经验
- HeroSkillPoints: 技能点
- AbilityLevel_Q/E/R: 技能等级

**等级成长**:
```lua
maxHealth = baseMaxHealth + (level-1) * 50
basicAttackDamage = baseDamage + (level-1) * 3
abilityDamage = baseDamage + (level-1) * 10
```

**重生逻辑**:
- 死亡后设置 `RespawnCountdown`
- 倒计时显示
- 倒计时结束后 `player:LoadCharacter()`
- 传送到队伍重生点

**代码位置**: `HeroService.luau` L643-694, L599-641

#### 8.2 双英雄支持

**Mage (法师) 技能**:
- Q: 单目标投射物技能
  - 类型: TargetedSingle
  - 伤害: 基于等级缩放
  - 视觉效果: 投射物飞行
- E: 穿透 AoE 投射物
  - 类型: ProjectilePierceAoe
  - 效果: 穿透路径上所有敌人
- R: 地面目标延迟 AoE 眩晕
  - 类型: GroundTargetDelayedAoeStun
  - 延迟: 1秒后生效
  - 效果: 范围伤害 + 眩晕

**OrcWarrior (兽人战士) 技能**:
- Q: 冲刺位移
  - 类型: Dash
  - 效果: 向面朝方向位移
- E: 范围伤害 + 眩晕
  - 类型: AoeStun
  - 效果: 周围敌人伤害 + 眩晕1.5秒
- R: 变大 + 范围溅射终极
  - 类型: SelfBuffUltimate
  - 持续: 20秒
  - 效果: 体型变大、普攻范围溅射、额外伤害

**技能升级**:
- Q/E 可升级至 5 级
- R 需要 5 级解锁

**代码位置**: `Constants.luau` (HeroArchetypes 配置)

#### 8.3 Recall 回城系统

**触发**: B 键

**流程**:
1. 检查状态 (不能是死亡/比赛中)
2. 设置 `IsRecalling = true`
3. 显示召回倒计时
4. 玩家移动或受击则中断
5. 成功完成后:
   - 传送到队伍重生点
   - 生命值回满

**代码位置**: `HeroService.luau` L943-1028

#### 8.4 眩晕系统

**应用眩晕** (`HeroService.ApplyStun`):
```lua
player:SetAttribute("StunnedUntil", stunEndTime)
humanoid.WalkSpeed = 0
-- 显示眩晕标签
```

**效果**:
- 移动速度设为 0
- 阻止普攻和技能
- 阻止召回
- UI 显示眩晕倒计时

**代码位置**: `HeroService.luau` L879-941

---

## 三、EnemyHeroService AI 敌人英雄系统

### 3.1 AI 状态机

**游戏场景**:
- AI敌人有自己的大脑，会根据情况做决定
- AI有四种状态: 推进(Push)、战斗(Fight)、防守(Defend)、撤退(Retreat)
- 血少时就逃跑，有敌人来就打，队友需要帮助就去帮忙

**状态列表**:
| 状态 | 条件 |
|------|------|
| Push | 推进兵线，攻击敌方小兵和建筑 |
| Fight | 发现敌方英雄，进入战斗 |
| Defend | 己方建筑受威胁，回防 |
| Retreat | 生命值低，需要撤退 |

### 3.2 状态判断逻辑 (`determineState`)

```lua
local function determineState(Constants, heroPart)
    -- 检查生命值
    if healthRatio <= Constants.EnemyHero.AI.RetreatHealthRatio then
        return "Retreat", defendHumanoid, defendRootPart
    end

    -- 检查恢复
    if currentState == "Retreat" and healthRatio < Constants.EnemyHero.AI.RetreatRecoverHealthRatio then
        return "Retreat", defendHumanoid, defendRootPart
    end

    -- 检查威胁 (己方建筑)
    if defendRootPart then
        return "Defend", defendHumanoid, defendRootPart
    end

    -- 检查敌方英雄
    if fightRootPart then
        return "Fight", fightHumanoid, fightRootPart
    end

    return "Push", nil, nil
end
```

### 3.3 Push 行为 (推进)

**游戏场景**:
- AI去追最近的小兵
- 跟着己方小兵一起推进
- 如果有队友帮忙打塔，AI也会跟着打塔

**逻辑**:
1. 评估车道风险 (`evaluateLaneRisk`)
2. 如需撤退则执行撤退
3. 寻找最近的敌方小兵
4. 如有可用技能则使用
5. 跟随己方小兵
6. 如有友军支持则进攻防御塔

**关键函数**: `executePushBehavior`

**代码位置**: `EnemyHeroService.luau` L1700-1800

### 3.4 Fight 行为 (战斗)

**游戏场景**:
- 发现玩家英雄后，AI冲上去打
- 会判断能不能越塔: 如果自己小兵在塔下，就敢打
- 血少时会逃跑

**逻辑**:
1. 评估车道风险
2. 如需撤退则执行撤退
3. 寻找最近的敌方英雄
4. 进入攻击范围
5. 使用可用技能
6. 使用普通攻击
7. 保持与目标距离

**越塔能力**:
- AI 会评估敌方防御塔威胁
- 越塔条件:
  - 己方有小兵在塔下
  - 近期有友军对塔造成伤害
- 越塔撤退条件:
  - 生命值低于 55%
  - 受到防御塔攻击
  - 己方没有小兵支持

**关键函数**: `executeFightBehavior`

### 3.5 Defend 行为 (防守)

**逻辑**:
1. 检测己方防御塔是否受威胁
2. 如有敌方单位进入己方塔范围，回防
3. 优先攻击进入范围的敌方单位

### 3.6 Retreat 行为 (撤退)

**逻辑**:
1. 移动向己方重生点
2. 如果敌方英雄靠近，执行召回
3. 召回完成后恢复状态

### 3.7 攻击能力

**普攻**:
- 攻击范围: 基于英雄类型 (近战/远程)
- 攻击冷却: `AttackCooldown`
- 攻击伤害: 等级缩放

**技能**:
- 使用条件:
  - 技能冷却完毕
  - 目标在技能范围内
- 优先级: 技能 > 普攻

### 3.8 AI 等级系统

**经验获取**:
- 击杀玩家英雄: `HeroKillExperience`
- 击杀小兵: `MinionKillExperience`
- 助攻: 参与击杀获得奖励

**升级效果**:
- 生命值增加
- 普攻伤害增加
- 技能伤害增加

**代码位置**: `EnemyHeroService.luau` L1606-2027

---

## 四、TowerService 防御塔系统

### 4.1 红方防御塔 (攻击小兵)

**目标优先级**:
1. 进入范围的敌方小兵 (仇恨值: BaseMinionAggro)
2. 进入范围的玩家英雄 (仇恨值: BaseHeroAggro)
3. 进入范围的 AI 英雄 (仇恨值: BaseHeroAggro)

**特殊逻辑**:
- 蓝方小兵进入范围即攻击
- 玩家英雄进入范围后需要手动攻击触发仇恨

### 4.2 蓝方防御塔 (攻击玩家)

**目标优先级**:
1. 进入范围的敌方小兵
2. 进入范围的玩家英雄

**特殊逻辑**:
- 玩家攻击敌方英雄时，附近防御塔会优先攻击该玩家

### 4.3 攻击行为

**代码流程**:
1. `clearInvalidAggroEntries()` - 清理超出范围或死亡的目标
2. `seedAggro()` - 填充仇恨表
3. `getHighestAggroTarget()` - 选择最高仇恨目标
4. 攻击选中的目标

**代码位置**: `TowerService.luau` L401-598

---

## 五、BaseService 基地系统

### 5.1 基地初始化

**属性设置**:
- `IsBase = true`
- `MaxHealth` / `Health` 属性
- 血条 BillboardGui
- 颜色恢复

### 5.2 基地攻击逻辑

**攻击循环**:
```lua
while true do
    1. 清理失效仇恨 (clearInvalidAggroEntries)
    2. 填充仇恨 (seedRedBaseAggro / seedBlueBaseAggro)
    3. 选择目标 (getHighestAggroTarget)
    4. 攻击目标 (tryAttackTarget)
    wait(0.1)
end
```

### 5.3 胜负判定

**判定条件**:
- 基地生命值 <= 0

**胜负流程**:
```lua
matchEnded = true
winner = basePart.Name == "RedBase" ? "Blue" : "Red"
matchEvent:FireAllClients("match_end", winner)
```

**代码位置**: `BaseService.luau` L564-602

---

## 六、MatchService 比赛管理系统

### 6.1 英雄选择窗口

**初始化**:
```lua
selectionEndsAt = Workspace:GetServerTimeNow() + Constants.Heroes.HeroSelectionDuration
```

**锁定条件**:
- 时间结束
- 玩家选择英雄并锁定

### 6.2 队伍分配

**自动平衡**:
- 红蓝队人数相同时，新玩家加入红队
- 人数不同时，加入人数少的队伍

### 6.3 AI 槽位管理

**AI 激活逻辑**:
- 玩家选择时间结束后
- 根据队伍空位激活 AI
- AI 继承 `Constants.EnemyHero.ArchetypeName`

**代码位置**: `MatchService.luau` L100-137

---

## 七、RoomService 房间系统

### 7.1 房间创建

**流程**:
1. 玩家发送 `RequestCreateBattle(modeKey)`
2. 服务器创建房间对象
3. 返回房间详情

**房间配置**:
```lua
room = {
    RoomId = "1",
    RoomName = "Battle1",
    Status = "waiting",
    ModeKey = "3v3",
    TeamSize = 3,
    Slots = [6个槽位],
    Spectators = {}
}
```

### 7.2 加入房间

**流程**:
1. 玩家发送 `RequestJoinBattle(roomId)`
2. 服务器验证房间存在
3. 玩家加入观察者列表

### 7.3 队伍选择

**流程**:
1. 玩家发送 `RequestSelectBattleTeam(teamName, heroArchetype)`
2. 服务器验证:
   - 房间状态为 waiting
   - 队伍人数未满
   - 英雄原型有效
3. 玩家占据槽位

### 7.4 自动开始

**触发条件**:
- 所有槽位被玩家填满

**流程**:
1. 开始倒计时 (5秒)
2. 倒计时结束
3. 空槽位填充为 AI
4. 房间状态变为 "playing"
5. 广播 "room_started"

### 7.5 AI 槽位认领

**流程**:
1. 玩家看到 AI 占据的槽位显示为 "Joinable"
2. 发送 `RequestClaimAiSlot(roomId, slotId)`
3. AI 被移除，玩家占据该槽位

**代码位置**: `RoomService.luau` L360-574

---

## 八、ClientMain.local.luau 客户端系统

### 8.1 输入处理

**按键监听**:
- Q/E/R: 技能
- B: 召回
- 普攻: 自动检测锁定目标或最近目标
- 鼠标点击: 目标锁定

### 8.2 目标锁定

**锁定逻辑**:
1. 玩家点击场景中的单位
2. 验证目标是否可锁定 (敌方单位)
3. 设置 `playerLockedTargets[player.UserId] = target`
4. 显示锁定视觉标记

### 8.3 技能释放

**流程**:
1. 检测按键
2. 获取目标 (锁定目标或目标位置)
3. 发送 `RequestCastAbility` 到服务器
4. 显示技能冷却

### 8.4 HUD 更新

**显示内容**:
- 等级: "Lv.X"
- 经验条
- 技能点
- 技能等级 (Q/E/R)
- 复活倒计时
- 召回倒计时

### 8.5 移动端支持

**技能按钮**:
- 屏幕右下角 Q/E/R 按钮
- 可点击触发技能
- 显示冷却覆盖层

---

## 九、服务依赖架构

```
Main.luau (启动器)
├── Constants (配置)
├── RoomService (房间系统) - 可选
├── MatchService (比赛管理)
├── HeroService (玩家英雄)
├── EnemyHeroService (AI敌人)
├── CombatService (战斗系统)
├── MinionService (兵线)
├── TowerService (防御塔)
└── BaseService (基地)
```

**依赖注入模式**:
- Main.luau 中使用 `BindDependencies` 方法延迟注入服务依赖
- HeroService.BindDependencies(MatchService)
- EnemyHeroService.BindDependencies(HeroService, TowerService, MinionService, MatchService)
- BaseService.Start(Constants, MinionService, HeroService, EnemyHeroService)
- TowerService.Start(Constants, MinionService, HeroService, EnemyHeroService)

---

## 十、Constants 配置覆盖

| 配置项 | 位置 | 状态 |
|--------|------|------|
| 远程事件名称 | Constants.Remotes | ✅ |
| 技能键 (Q/E/R) | Constants.AbilityKeys | ✅ |
| 技能类型 | Constants.AbilityTypes | ✅ |
| 英雄原型 | Constants.HeroArchetypes | ✅ |
| 队伍配置 | Constants.Teams | ✅ |
| 小兵配置 | Constants.Minions | ✅ |
| 防御塔配置 | Constants.Towers | ✅ |
| 基地配置 | Constants.Bases | ✅ |
| 敌方英雄配置 | Constants.EnemyHero | ✅ |
| 房间配置 | Constants.Rooms | ✅ |
| 战斗特效 | Constants.CombatFx | ✅ |
| 技能视觉 | Constants.AbilityVisuals | ✅ |

---

## 十一、结论

### Phase 4 目标达成度: 100%

所有 8 个 Slice 全部完成，并且在开发过程中扩展了以下功能:

1. **RoomService** - 完整的房间/大厅系统
2. **双英雄** - Mage 和 OrcWarrior 完整技能
3. **Recall** - 回城系统
4. **眩晕** - 硬直系统
5. **视野过滤** - 草丛系统
6. **KDA 统计** - 击杀/死亡/助攻
7. **移动端** - 技能按钮和触控支持
8. **AI 状态机** - Push/Fight/Defend/Retreat 完整实现

---

**Phase 4 原型验证完成，系统已具备 MOBA 核心玩法并超出原始目标。**
