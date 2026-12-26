# Codebase Map — 代码导航地图

全仓库 `src/` 共 **30** 个 Luau 文件（无 `Packages/` 外部依赖），按 Server / Client / Shared 分组速查。

## Server (`src/ServerScriptService/`)
- `src/ServerScriptService/GameBootstrap.server.luau` — 服务端主入口，自举 `ReplicatedStorage.Remotes`（15 `RemoteEvent` + 2 `RemoteFunction`）并统一路由 `ActionRequest`（含 `RequestEMPShove`、Studio `ProtoTriggerSmuggler`）/`ShopAction`；私服入服提示关闭走私事件（369 行）（依赖：全部 13 个 Services、`TsunamiConfig`、`UpgradeConfig`、`Analytics`）
- `src/ServerScriptService/Analytics.luau` — 经济、引导漏斗（含 `FirstRaidOrBreach`/`FirstRebirth`/`FirstPurchase` 里程碑）与自定义事件埋点模块（130 行）（依赖：无模块依赖，调用 Roblox `AnalyticsService`）
- `src/ServerScriptService/Services/BaseIncomeService.luau` — `--!native` 高频底座产钱（动态基地数 × 24 槽位，接入图鉴永久里程碑、Smuggler Overload 2x 与 `GlobalDoubleCash` 2x 窗口）与绿色收钱板，含 `SweepAllStoredCash`（194 行）（依赖：`BaseService`、`DataProfileService`、`FormatUtil`、`WorldCycleService`）
- `src/ServerScriptService/Services/BaseService.luau` — 8 座半圆港湾（支持动态 N 座、180° 本地空间旋转安全、`SmoothPlastic` 风格）3 层可扩展基地分配、碰撞组、展台解锁、VIP 门头鎏金/描边与头顶标签、`HarborVisualState` 屋顶状态与 `TriggerBaseAlert`（629 行）（依赖：`DataProfileService`、`GameConfig`、`MovementAuthorityService`）
- `src/ServerScriptService/Services/BlackMarketService.luau` — `--!native` 15 分钟确定性黑市热销榜与即时卖蛋结算（接入 Smuggler Overload 1.5x、`GlobalDoubleCash` 2x 与 `DoubleCash`/`VIP` 永久倍率）（209 行）（依赖：`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/BountyService.luau` — `NEON BOUNTY` 电子悬赏池单一写入源、黑市分成、安全区洗钱与无人机/激光追踪；掩体校验使用 `WorldCycleService.IsPositionShielded`（682 行）（依赖：`BountyConfig`、`DataProfileService`、`FormatUtil`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/CarryAndHatchService.luau` — 多蛋头顶搬运（`ExtraCarry` +2 槽）、3s/`InstantDeRust` 0.5s 激光去锈扫描、展台放置、永久图鉴组合解锁、赃物加严减速及拦截精准回槽 `ReturnStolenRelics`、Epic+ 掉落批次 `KeepRelics` 5s 救援窗（1,019 行）（依赖：`BaseService`、`BountyConfig`、`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/DataProfileService.luau` — RTBF 合规 DataStore 会话锁存档（`ActiveJobId` + `SessionHeartbeat`，兼容 Studio `JobId == ""`，45s 心跳自动落盘 + 120s 过期接管 + `BindToClose`）、全局排行榜、永久图鉴字段 `UnlockedRelics`/`CollectionMilestones`、`ClaimedStarterPackCash` 防重领、`FirstFunnelFlags` 与 50 条 `RecentPurchaseIds` 环形幂等缓存（887 行）（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/MonetizationAndRewardsService.luau` — 100% 确定性（非 PRI）7 GamePass / 4 DevProduct 发货（严格 `Id == 0` 拦截降级、StarterPack 一次性现金防重领、SummonSmuggler 私服/进行中拦截、`ProcessReceipt` 50 条幂等 + 落盘后再 `PurchaseGranted`）、`FirstPurchase` 埋点、免费 7 日签到与免费在线转盘（340 行）（依赖：`BaseService`、`BaseIncomeService`、`CarryAndHatchService`、`DataProfileService`、`GameConfig`、`MovementAuthorityService`、`RaidAndGadgetService`、`WorldCycleService`、`Analytics`）
- `src/ServerScriptService/Services/MovementAuthorityService.luau` — 服务端权威移动速度校验（携赃 `0.72x` 无豁免惩罚并禁用 Overdrive / Jetpack / JumpPad）、护盾碰撞完整性与跳台/气流垫（318 行）（依赖：`DataProfileService`、`GameConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/ProgressionService.luau` — 升级商店、速度跑步机、3 合 1 融合炉、重生飞升（永久保留图鉴与里程碑 + `FirstRebirth` 漏斗埋点）与保险库锁定（355 行）（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`UpgradeConfig`）
- `src/ServerScriptService/Services/PvEGuardService.luau` — `--!native` 5 名分区巡逻守卫（Zone 1–5）+ Zone 6 Boss / Biomes 7–16 扩展守卫与 3 类场地危险物，含 `Spherecast` 滑墙、圆形穹顶切线绕行/推出防穿模与 20Hz 穹顶容量过载状态机 `stepShelterDomes`（1,994 行）（依赖：`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RaidAndGadgetService.luau` — PvP 基地护盾（VIP +10s / StarterPack +15s）、远程 `ForceActivateEmergencyShield`（30s 锁盾驱离窃贼+还赃+复原碎窗）、3 分钟新手盾到期提醒、2F 破窗警报（`OwnerBreachAlert`、`RaidUtility` 追踪 4s→2.5s）、`FirstRaidOrBreach` 漏斗埋点、携赃禁用道具/推击，以及双模式 `HandleEMPShove`（`RaidUtility` +2.5m 拦截/CD 缩短）（1,124 行）（依赖：`BaseService`、`BountyConfig`、`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`RelicConfig`、`TsunamiConfig`、`UpgradeConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RelicSpawnerService.luau` — 分区权重刷蛋器、动态半圆港湾新手点、4 列抖动分层网格离散刷点、地面射线/净空校验、Overdrive 空投、私服自动禁用的 Smuggler Overload 保底走私货投放（`SpawnSmugglerCargoDrops`）与 `SmoothPlastic` 3D 遗物工厂（996 行）（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`TsunamiConfig`）
- `src/ServerScriptService/Services/WorldCycleService.luau` — EMP 清场扫描波次导演、纯光影昼夜循环、每 360s 触发的 Smuggler Overload 周期事件导演（`PrivateServerId ~= ""` 自动禁用，暴露 `CanSummonSmuggler`/`SummonSmugglerEventNow`）及全服 `GlobalDoubleCash` 2x 收益窗口导演（554 行）（依赖：`DataProfileService`、`FormatUtil`、`GameConfig`、`RelicSpawnerService`、`TsunamiConfig`）

## Client (`src/StarterPlayer/StarterPlayerScripts/`)
- `src/StarterPlayer/StarterPlayerScripts/AudioController.client.luau` — 基于现代 Roblox Audio API 的音效/BGM 播放与冷却限流控制（170 行）（依赖：`AudioConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HarborRoofStripController.client.luau` — 轻量基地屋顶霓虹状态灯带控制器（0 光源、0 粒子，按 `HarborVisualState` 切换 `AVAILABLE`/`UNLOCKED`/`SHIELDED`/`ALERT` 红蓝闪烁，Galaxy A06 60 FPS 安全）（267 行）（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau` — 90/8/2 科幻暗底霓虹多设备自适应 HUD 外壳（左上角留白仅 3 个高频入口 `SHOP`/`INDEX`/`REWARDS` 避开左手摇杆区、`MENU` 整合 `UPGRADES`/`MARKET`/`FORGE`/`REBIRTH` 顶部 Tab、右上角紧凑 `SFX`、单一紧凑波次主横幅并过滤重复 5s 预告 Toast、零坐标 2.5s 瞬态 `SAFE HARBOR`/区域徽章、协调垂直堆叠 `ZoneBadge`/`SmugglerEventPill`/`HarborAlertBanner`/`ToastStack`、手机触控隐藏 `[1]/[2]/[3]/[L]/[G]/[F]` 并右置拇指 `LOCK`/`SHOVE`、仅 Studio 渲染 `ProtoTunerBar`）（1,789 行）（依赖：`GameConfig`、`UpgradeConfig`、`TsunamiConfig`、`BountyConfig`、`FormatUtil`、`UIKit`、`Panels`）
- `src/StarterPlayer/StarterPlayerScripts/InputController.client.luau` — Roblox Input Action System 三上下文输入与 PC/移动端自适应控制（含 `TouchEnabled` + `PreferredInput` 识别、`EMPShove` 绑定与携赃禁用客户端二段跳/喷射背包）（196 行）（依赖：`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/VFXAndGuideController.client.luau` — 0–30s 3D 引导光束、`RelicPickup` 反馈、按档位加厚暗底霓虹 `ClientEMPSweepWall`、`TsunamiBannerOverlay`、Zone 6/16 Boss 程序化动画、2F 破窗特效、`EMPShove`/过载失效表现与 10Hz 穹顶 `StatusRing`/`ShelterSign`（2,563 行）（依赖：`GameConfig`、`TsunamiConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUD/UIKit.luau` — 90/8/2 科幻黑市暗底半透明玻璃主题色板（`DARK_BG`/`CARD_BG`/`SURFACE_ALT`/`TEXT_DARK`/`TEXT_MUTED`、细霓虹描边）、响应式字号约束与控件构建工具（140 行）（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUD/Panels.luau` — 统一 90/8/2 深色高对比皮肤的黑市、融合炉、升级、Galaxy A06 2 列图鉴面板、重生、奖励与「PASSES (7) / BOOSTS (4)」两栏 100% 非 PRI 商店面板（666 行）（依赖：`RelicConfig`、`UpgradeConfig`、`GameConfig`、`FormatUtil`、`UIKit`）

## Shared (`src/ReplicatedStorage/`)
- `src/ReplicatedStorage/Config/AudioConfig.luau` — 21 条音频条目与 `VFXToCue` 映射（新增 `CollectionUnlock`、`SmugglerWarning`、`SmugglerArrival` 复用已验证音效，227 行）（依赖：无）
- `src/ReplicatedStorage/Config/BountyConfig.luau` — `NEON BOUNTY` 悬赏档位、洗钱比例与追踪参数配置（125 行）（依赖：无）
- `src/ReplicatedStorage/Config/GameConfig.luau` — Zones 1–16、稀有度、重生、`CollectionIndex`、`SmugglerEvent`、融合、黑市、奖励及 **100% 非 PRI** 7 GamePass（`GamePassOrder`）/ 4 DevProduct（`DevProductOrder`）占位 ID `0` 与商业化数值常量（160 行）（依赖：无）
- `src/ReplicatedStorage/Config/MutationConfig.luau` — 5 种可叠加变异视觉/收益倍率与合规概率表（201 行）（依赖：无）
- `src/ReplicatedStorage/Config/RelicConfig.luau` — 遗物单一数据源（6 稀有度、5 系列、Biomes 7–16 专属扩展，157 行）（依赖：无）
- `src/ReplicatedStorage/Config/TsunamiConfig.luau` — 6 区/16 区阶梯几何、6 座圆形能量穹顶、3 档 EMP 扫描波次、`TsunamiConfig.Shove` PvP 单一真相源及圆形几何查询（322 行）（依赖：无）
- `src/ReplicatedStorage/Config/UpgradeConfig.luau` — 移动、搬运、基地、道具 4 条升级线数值表与共享 `GetEffectiveGadgetCooldown`（含 `RaidUtility`/`StarterPack` 冷却缩减，192 行）（依赖：无）
- `src/ReplicatedStorage/Shared/FormatUtil.luau` — 货币/时间格式化、统一经济产出计算（含 `GetPassCashMultiplier`：`DoubleCash` 2x + `VIP` +0.5x）及图鉴组合键工具（204 行）（依赖：`GameConfig`、`MutationConfig`、`RelicConfig`）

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
- **单文件过重**：`VFXAndGuideController.client.luau` 达 **`2,563`** 行，`PvEGuardService.luau` 达 **`1,994`** 行，`HUDController.client.luau` 达 **`1,789`** 行，后续扩展时可按子模块拆分。
- **`ShelterSign` 临时回退监听**：6 座正式穹顶已打上 `ShelterSign` Tag，后续可清理 `VFXAndGuideController.client.luau` 中的按名回退监听。
- **移动端 HUD 细节**：PR #27 中 `TsunamiBannerOverlay`（`DisplayOrder = 16`）与打开中弹窗层级避让可按真机反馈继续微调；`LeftNavRail` 紧凑模式单键高度可按需微调至 `26–28px`。
- **专属音效复用**：`RelicPickup` 暂复用 `SwishAction`、`EMPShove`/`WindowBreach` 暂复用 `ImpactHit`、`CollectionUnlock`/`Smuggler*` 复用现有已验证 cue，待上传专属音效后替换 Asset ID。
- ~~**过时头部注释**：`PvEGuardService.luau` 首行注释仍写 `18 total + 3 Bosses`。~~ ✅ 已在 PR #37（`7b165c0`）更新为 5 Patrol Guards (Zones 1–5) + 1 Zone 6 Boss。
