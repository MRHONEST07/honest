# Codebase Map — 代码导航地图

全仓库 `src/` 共 **30** 个 Luau 文件（无 `Packages/` 外部依赖），按 Server / Client / Shared 分组速查。

## Server (`src/ServerScriptService/`)
- `src/ServerScriptService/GameBootstrap.server.luau` — 服务端主入口，自举 `ReplicatedStorage.Remotes`（15 `RemoteEvent` + 2 `RemoteFunction`）并统一路由 `ActionRequest`（含 `RequestEMPShove`、Studio `ProtoTriggerSmuggler`）/`ShopAction`（360 行）（依赖：全部 13 个 Services、`TsunamiConfig`、`UpgradeConfig`、`Analytics`）
- `src/ServerScriptService/Analytics.luau` — 经济、引导漏斗与自定义事件埋点模块（113 行）（依赖：无模块依赖，调用 Roblox `AnalyticsService`）
- `src/ServerScriptService/Services/BaseIncomeService.luau` — `--!native` 高频底座产钱（动态基地数 × 24 槽位，接入图鉴永久里程碑与 Smuggler Overload 2x 收益窗口）与绿色收钱板（162 行）（依赖：`BaseService`、`DataProfileService`、`FormatUtil`、`WorldCycleService`）
- `src/ServerScriptService/Services/BaseService.luau` — 8 座半圆港湾（支持动态 N 座、180° 本地空间旋转安全、`SmoothPlastic` 风格）3 层可扩展基地分配、碰撞组、展台解锁、`HarborVisualState` 屋顶状态与 `TriggerBaseAlert`（605 行）（依赖：`DataProfileService`、`GameConfig`、`MovementAuthorityService`）
- `src/ServerScriptService/Services/BlackMarketService.luau` — `--!native` 15 分钟确定性黑市热销榜与即时卖蛋结算（接入 Smuggler Overload 1.5x 卖出倍率）（199 行）（依赖：`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/BountyService.luau` — `NEON BOUNTY` 电子悬赏池单一写入源、黑市分成、安全区洗钱与无人机/激光追踪；掩体校验使用 `WorldCycleService.IsPositionShielded`（682 行）（依赖：`BountyConfig`、`DataProfileService`、`FormatUtil`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/CarryAndHatchService.luau` — 多蛋头顶搬运、3 秒激光去锈扫描、展台放置、永久图鉴组合解锁（`UnlockedRelics` + `CollectionMilestones` + `CollectionUnlock` VFX）、赃物加严减速（+0.15/件）及拦截精准回槽 `ReturnStolenRelics`（963 行）（依赖：`BaseService`、`BountyConfig`、`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/DataProfileService.luau` — RTBF 合规 DataStore 会话锁存档、全局排行榜、永久图鉴字段 `UnlockedRelics`/`CollectionMilestones`（旧存档 `Index` 双向向后兼容迁移）与玩家状态中心（790 行）（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/MonetizationAndRewardsService.luau` — GamePass/DevProduct 发货、`PolicyService` 概率合规、7 日签到、在线转盘与私服加成；StarterPack 遗物同步解锁图鉴（299 行）（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`RaidAndGadgetService`、`RelicSpawnerService`、`WorldCycleService`）
- `src/ServerScriptService/Services/MovementAuthorityService.luau` — 服务端权威移动速度校验（携赃 `0.72x` 无豁免惩罚并禁用 Overdrive / Jetpack / JumpPad）、护盾碰撞完整性与跳台/气流垫（318 行）（依赖：`DataProfileService`、`GameConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/ProgressionService.luau` — 升级商店、速度跑步机、3 合 1 融合炉、重生飞升（永久保留图鉴与里程碑）与保险库锁定（354 行）（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`UpgradeConfig`）
- `src/ServerScriptService/Services/PvEGuardService.luau` — `--!native` 5 名分区巡逻守卫（Zone 1–5）+ 1 名 Zone 6 Boss（活跃状态机、可靠 AoE 重击）与 3 类场地危险物，含 `Spherecast` 滑墙、圆形穹顶切线绕行/推出防穿模与 20Hz 穹顶容量过载状态机 `stepShelterDomes`（1,583 行）（依赖：`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RaidAndGadgetService.luau` — PvP 基地护盾、3 分钟新手盾到期提醒、2F 破窗警报、`HarborAlertBanner` 播报、偷窃即刻触发 `ALERT` 红蓝闪烁与房主报警、携赃禁用道具/推击，以及双模式 `HandleEMPShove`（波次穹顶 PvP + 港湾/野外 11m 拦截窃贼瞬返原槽）（1,090 行）（依赖：`BaseService`、`BountyConfig`、`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`MovementAuthorityService`、`RelicConfig`、`TsunamiConfig`、`UpgradeConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RelicSpawnerService.luau` — 分区权重刷蛋器、动态半圆港湾新手点、4 列抖动分层网格离散刷点、地面射线/净空校验、Overdrive 空投、轻量无灯无粒子 Smuggler Overload 保底明牌走私货投放（`SpawnSmugglerCargoDrops`）与 `SmoothPlastic` 3D 遗物工厂（964 行）（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`TsunamiConfig`）
- `src/ServerScriptService/Services/WorldCycleService.luau` — EMP 清场扫描波次导演、纯光影昼夜循环及每 360s 触发（15s 预告 + 90s 持续）的 Smuggler Overload 周期事件导演（暴露 `IsSmugglerOverloadActive`/`GetSmuggler*Multiplier`/`ForceTriggerSmugglerEvent`）（430 行）（依赖：`DataProfileService`、`FormatUtil`、`GameConfig`、`RelicSpawnerService`、`TsunamiConfig`）

## Client (`src/StarterPlayer/StarterPlayerScripts/`)
- `src/StarterPlayer/StarterPlayerScripts/AudioController.client.luau` — 基于现代 Roblox Audio API 的音效/BGM 播放与冷却限流控制（170 行）（依赖：`AudioConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HarborRoofStripController.client.luau` — 轻量基地屋顶霓虹状态灯带控制器（0 光源、0 粒子，按 `HarborVisualState` 切换 `AVAILABLE`/`UNLOCKED`/`SHIELDED`/`ALERT` 红蓝闪烁，Galaxy A06 60 FPS 安全）（267 行）（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau` — 多设备自适应 HUD 外壳（`CoreUISafeInsets` + 逆缩放、顶部 `SmugglerEventPill` 倒计时条、右侧可点击 `CollectionUnlockToast` 解锁提示、左栏 `INDEX · X%` 进度徽标、`HarborAlertBanner` 含 `OwnerRaidAlert`、双模式 `EMPShoveButton` `[F]`/`TAP` 支持 `INTERCEPT` 追窃拦截、Studio `SMUGGLER 5s` 调试键）（1,394 行）（依赖：`GameConfig`、`UpgradeConfig`、`TsunamiConfig`、`BountyConfig`、`FormatUtil`、`UIKit`、`Panels`）
- `src/StarterPlayer/StarterPlayerScripts/InputController.client.luau` — Roblox Input Action System 三上下文输入与 PC/移动端自适应控制，含 `EMPShove` 绑定与携赃禁用客户端二段跳/喷射背包（187 行）（依赖：`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/VFXAndGuideController.client.luau` — 0–30s 3D 引导光束、`RelicPickup` 反馈、按档位加厚暗底霓虹 `ClientEMPSweepWall`、`TsunamiBannerOverlay`、Zone 6 Boss 程序化动画、2F 破窗特效、`EMPShove`/过载失效表现与 10Hz 穹顶 `StatusRing`/`ShelterSign`（2,537 行）（依赖：`GameConfig`、`TsunamiConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUD/UIKit.luau` — HUD 主题色板、响应式字号约束（`UITextSizeConstraint`）与比例内边距控件构建工具（132 行）（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUD/Panels.luau` — 黑市（含 Smuggler Overload 卖出倍率展示）、融合炉、升级、Galaxy A06 2 列图鉴面板（进度条 + 25%/50%/75%/100% 里程碑 + 稀有度筛选 + 已解锁词条卡片与未解锁剪影）、重生、奖励与 Robux 商店模态面板（558 行）（依赖：`RelicConfig`、`MutationConfig`、`UpgradeConfig`、`GameConfig`、`FormatUtil`、`UIKit`）

## Shared (`src/ReplicatedStorage/`)
- `src/ReplicatedStorage/Config/AudioConfig.luau` — 21 条音频条目与 `VFXToCue` 映射（新增 `CollectionUnlock`、`SmugglerWarning`、`SmugglerArrival` 复用已验证音效，227 行）（依赖：无）
- `src/ReplicatedStorage/Config/BountyConfig.luau` — `NEON BOUNTY` 悬赏档位、洗钱比例与追踪参数配置（125 行）（依赖：无）
- `src/ReplicatedStorage/Config/GameConfig.luau` — 稀有度、重生、`CollectionIndex`（25%/50%/75%/100% 累计最高 +0.50x 收益）、`SmugglerEvent`（360s/15s/90s，2x 收益/1.5x 卖出/2x 幸运）、融合、黑市、奖励及 6 GamePass / 4 DevProduct ID（134 行）（依赖：无）
- `src/ReplicatedStorage/Config/MutationConfig.luau` — 5 种可叠加变异视觉/收益倍率与合规概率表（191 行）（依赖：无）
- `src/ReplicatedStorage/Config/RelicConfig.luau` — 50 种遗物单一数据源（6 稀有度、5 系列、14 模型，111 行）（依赖：无）
- `src/ReplicatedStorage/Config/TsunamiConfig.luau` — 1,600-stud 6 区阶梯几何、6 座圆形能量穹顶、3 档 EMP 扫描波次、`TsunamiConfig.Shove` PvP 单一真相源及圆形几何查询（262 行）（依赖：无）
- `src/ReplicatedStorage/Config/UpgradeConfig.luau` — 移动、搬运、基地、道具 4 条升级线数值表（179 行）（依赖：无）
- `src/ReplicatedStorage/Shared/FormatUtil.luau` — 货币/时间格式化、统一经济产出计算及图鉴组合键工具（`NormalizeMutations`、`MakeRelicComboKey`、`ParseRelicComboKey`、`FormatVariantLabel`、`GetCollectionProgress`）（200 行）（依赖：`GameConfig`、`MutationConfig`、`RelicConfig`）

## Remotes 汇总 (`ReplicatedStorage.Remotes`)
- **RemoteEvent (15)**：`ActionRequest`、`ShopAction`、`UseGadget`、`StateSync`（含 `UnlockedRelics`/`CollectionMilestones`/`CollectionPercent`）、`Notify`、`VFXEvent`（含 `RelicPickup`、`EMPShove`、`EMPShoveVictim`、`EMPShoveCooldown`、`ShelterOverloadBreak`、`BreachWindow*`、`HarborAlertBanner`、`CollectionUnlock`、`SmugglerWarning`、`SmugglerArrival`）、`FloatingCash`、`OnboardingSync`、`MarketSync`（含 `SmugglerSellMult`）、`GlobalEventSync`（含 `Smuggler` 周期事件状态）、`SaveLootPrompt`、`DayNightSync`、`TsunamiSync`、`BountySync`、`ShelterStateSync`
- **RemoteFunction (2)**：`GetInitialState`、`GetMarketSnapshot`

## CollectionService Tag 与 Attribute 汇总
- **CollectionService Tags (2)**：`ShelterSign`（6 座圆形能量穹顶动态标牌）、`StarterRelicAnchor`（支持显式标注半圆港湾新手刷点，缺省按 `StarterEggPad_<N>` / 基地 `LookVector` 自动推导）
- **Attributes (52)**（PR #38–#40 新增 `HarborVisualState`、`BreachState`、`BreachTrackedUntil`、`IsSmugglerDrop`）：
  - 基地/展台/玩家状态 (16)：`BaseIndex`、`BaseX`、`BaseY`、`BaseZ`、`OwnerUserId`、`OwnerName`、`SlotIndex`、`Unlocked`、`ShieldProtected`、`ShieldEndTime`、`NewbieEndTime`、`RebirthLevel`、`StarterPadIndex`、`HarborVisualState`、`BreachState`、`BreachTrackedUntil`
  - 遗物与搬运/悬赏 (15)：`RelicId`、`RelicUid`、`Rarity`、`IsRustShell`、`IsStarter`、`IsMeteorDrop`、`IsSmugglerDrop`、`MutationsCsv`、`Dropped`、`CarriedCount`、`CarryingStolen`、`InsurancePaid`、`BountyAwarded`、`BountyAmount`、`BountyCloakJammed`
  - 移动/危险物/波次/穹顶 (21)：`Zone`、`SegmentIndex`、`WaveType`、`HazardType`、`Active`、`CenterPos`、`CycleOffset`、`Phase`、`PhaseOffset`、`SpinSpeed`、`Chasing`、`TurnWarning`、`GadgetsBanned`、`AuthorizedWalkSpeed`、`LaunchVelocity`、`JetpackFuel`、`JetpackMaxFuel`、`TsunamiDrownKO`、`TintRole`、`ShelterId`、`State`

## 待清理技术债（暂不修改）
- **硬编码场景路径（10 个脚本）**：部分依赖 `workspace.World` 下固定子路径（`Bases`、`SafeAvenue/BlackMarketTerminals`、`SafeAvenue/CentralAbyssPlaza`、`SafeAvenue/SpeedTreadmillGym`、`Zone6_SingularityVault`、`RuntimeHazards`、`RuntimeRelics`），后续新功能建议逐步改为 `CollectionService` Tag 解耦。
- **单文件过重**：`VFXAndGuideController.client.luau` 达 **`2,537`** 行，`PvEGuardService.luau` 达 **`1,583`** 行，`HUDController.client.luau` 达 **`1,394`** 行，后续扩展时可按子模块拆分。
- **`ShelterSign` 临时回退监听**：6 座正式穹顶已打上 `ShelterSign` Tag，后续可清理 `VFXAndGuideController.client.luau` 中的按名回退监听。
- **移动端 HUD 细节**：PR #27 中 `TsunamiBannerOverlay`（`DisplayOrder = 16`）与打开中弹窗层级避让可按真机反馈继续微调；`LeftNavRail` 紧凑模式单键高度可按需微调至 `26–28px`。
- **专属音效复用**：`RelicPickup` 暂复用 `SwishAction`、`EMPShove`/`WindowBreach` 暂复用 `ImpactHit`、`CollectionUnlock`/`Smuggler*` 复用现有已验证 cue，待上传专属音效后替换 Asset ID。
- ~~**过时头部注释**：`PvEGuardService.luau` 首行注释仍写 `18 total + 3 Bosses`。~~ ✅ 已在 PR #37（`7b165c0`）更新为 5 Patrol Guards (Zones 1–5) + 1 Zone 6 Boss。
