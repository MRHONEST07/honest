# Codebase Map — 代码导航地图

全仓库 `src/` 共 **29** 个 Luau 文件（无 `Packages/` 外部依赖），按 Server / Client / Shared 分组速查。

## Server (`src/ServerScriptService/`)
- `src/ServerScriptService/GameBootstrap.server.luau` — 服务端主入口，自举 `ReplicatedStorage.Remotes` 并统一路由 `ActionRequest`/`ShopAction`（依赖：全部 13 个 Services、`GameConfig`、`TsunamiConfig`、`Analytics`）
- `src/ServerScriptService/Analytics.luau` — 经济、引导漏斗与自定义事件埋点模块（依赖：无模块依赖，调用 Roblox `AnalyticsService`）
- `src/ServerScriptService/Services/BaseIncomeService.luau` — `--!native` 高频底座产钱（12 基地 × 24 槽位）与绿色收钱板（依赖：`BaseService`、`DataProfileService`、`FormatUtil`）
- `src/ServerScriptService/Services/BaseService.luau` — 12 座 3 层可扩展基地分配、碰撞组、展台解锁与 VIP/重生外观（依赖：`DataProfileService`、`GameConfig`、`MovementAuthorityService`）
- `src/ServerScriptService/Services/BlackMarketService.luau` — `--!native` 15 分钟确定性黑市热销榜与即时卖蛋结算（依赖：`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`）
- `src/ServerScriptService/Services/BountyService.luau` — `NEON BOUNTY` 电子悬赏池单一写入源、黑市分成、安全区洗钱与无人机/激光追踪（依赖：`BountyConfig`、`DataProfileService`、`FormatUtil`、`TsunamiConfig`）
- `src/ServerScriptService/Services/CarryAndHatchService.luau` — 多蛋头顶搬运、3 秒激光去锈扫描、展台放置、图鉴解锁与 `RelicPickup` 事件触发（依赖：`BaseService`、`BountyConfig`、`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`TsunamiConfig`）
- `src/ServerScriptService/Services/DataProfileService.luau` — RTBF 合规 DataStore 会话锁存档、全局排行榜与玩家状态中心（依赖：`FormatUtil`、`GameConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/MonetizationAndRewardsService.luau` — GamePass/DevProduct 发货、`PolicyService` 概率合规、7 日签到、在线转盘与私服加成（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`RaidAndGadgetService`、`RelicSpawnerService`、`WorldCycleService`）
- `src/ServerScriptService/Services/MovementAuthorityService.luau` — 服务端权威移动速度校验、护盾碰撞完整性与跳台/气流垫（依赖：`DataProfileService`、`GameConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/ProgressionService.luau` — 升级商店、速度跑步机、3 合 1 融合炉、重生飞升与保险库锁定（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`UpgradeConfig`）
- `src/ServerScriptService/Services/PvEGuardService.luau` — `--!native` 分区巡逻守卫/Boss AI 与 3 类场地危险物（Pulse/Sweeper/Rotator），含 `Spherecast` 滑墙、掩体 AABB 绕行、悬停/Boss 轨道防穿模与 EMP 扫描按档位命中判定（1,133 行）（依赖：`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RaidAndGadgetService.luau` — PvP 基地护盾、偷蛋劫掠与 3 件道具（电击棍/隐身斗篷/抓钩）及防蹲点规则（依赖：`BaseService`、`BountyConfig`、`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`MovementAuthorityService`、`RelicConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/RelicSpawnerService.luau` — 分区权重刷蛋器、新手点随机化、4 列抖动分层网格三段式有机离散刷点、地面射线/净空校验、随机 Y 朝向、Overdrive 空投及 3D 遗物/变异外观工厂（774 行）（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`TsunamiConfig`）
- `src/ServerScriptService/Services/WorldCycleService.luau` — EMP 清场扫描波次导演（EMP Sweep / Blackout Purge / Overdrive Scan）与纯光影昼夜循环广播，按档位下发前后沿半厚参数（253 行）（依赖：`DataProfileService`、`GameConfig`、`RelicSpawnerService`、`TsunamiConfig`）

## Client (`src/StarterPlayer/StarterPlayerScripts/`)
- `src/StarterPlayer/StarterPlayerScripts/AudioController.client.luau` — 基于现代 Roblox Audio API 的音效/BGM 播放与冷却限流控制（依赖：`AudioConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau` — 多设备自适应 HUD 外壳（`CoreUISafeInsets` + 逆缩放、紧凑模式 2 列左栏、去蛋化 EMP 扫描文案、顶栏/热键/弹窗/飘字，912 行）（依赖：`GameConfig`、`UpgradeConfig`、`TsunamiConfig`、`BountyConfig`、`FormatUtil`、`UIKit`、`Panels`）
- `src/StarterPlayer/StarterPlayerScripts/InputController.client.luau` — Roblox Input Action System 三上下文输入与 PC/移动端自适应控制（依赖：`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/VFXAndGuideController.client.luau` — 0–30s 3D 引导光束、`RelicPickup` 爆环/微震屏、按档位加厚（72/96/126 studs，前后沿 1:1 对齐）的暗底霓虹 `ClientEMPSweepWall`（含 3 条扫动激光与 `EMPStatic`）、`TsunamiBannerOverlay` 与 `ShelterSign` 标牌样式（1,828 行）（依赖：`GameConfig`、`TsunamiConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUD/UIKit.luau` — HUD 主题色板、响应式字号约束（`UITextSizeConstraint`）与比例内边距控件构建工具（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUD/Panels.luau` — 黑市、融合炉、升级、图鉴、重生、奖励与 Robux 商店模态面板（已补全换行与比例间距）（依赖：`RelicConfig`、`MutationConfig`、`UpgradeConfig`、`GameConfig`、`FormatUtil`、`UIKit`）

## Shared (`src/ReplicatedStorage/`)
- `src/ReplicatedStorage/Config/AudioConfig.luau` — 19 条音频条目（11 个唯一资产 ID，含紧致化 `RelicPickup` `1.28x/0.09s`）、音量/冷却配置与 `VFXToCue` 映射（依赖：无）
- `src/ReplicatedStorage/Config/BountyConfig.luau` — `NEON BOUNTY` 悬赏档位、洗钱比例与追踪参数配置（依赖：无）
- `src/ReplicatedStorage/Config/GameConfig.luau` — 稀有度、重生、图鉴里程碑、融合、黑市、奖励及 6 GamePass / 4 DevProduct ID（依赖：无）
- `src/ReplicatedStorage/Config/MutationConfig.luau` — 5 种可叠加变异视觉/收益倍率与合规概率表（依赖：无）
- `src/ReplicatedStorage/Config/RelicConfig.luau` — 50 种遗物/ contraband 单一数据源（6 稀有度、5 系列、14 模型）（依赖：无）
- `src/ReplicatedStorage/Config/TsunamiConfig.luau` — 1,600-stud 6 区阶梯几何、10 座 Signal Shield 掩体 AABB 与 3 档 EMP 扫描波次配色/速度/前后沿厚度参数（`HitHalfFront`/`HitHalfBack`：72/96/126 studs，`GetWaveHalfExtents`）（223 行）（依赖：无）
- `src/ReplicatedStorage/Config/UpgradeConfig.luau` — 移动、搬运、基地、道具 4 条升级线数值表（依赖：无）
- `src/ReplicatedStorage/Shared/FormatUtil.luau` — 货币/时间格式化与统一经济产出计算工具（依赖：`GameConfig`、`MutationConfig`、`RelicConfig`）

## Remotes 汇总 (`ReplicatedStorage.Remotes`)
- **RemoteEvent (14)**：`ActionRequest`、`ShopAction`、`UseGadget`、`StateSync`、`Notify`、`VFXEvent`（含 `RelicPickup`）、`FloatingCash`、`OnboardingSync`、`MarketSync`、`GlobalEventSync`、`SaveLootPrompt`、`DayNightSync`、`TsunamiSync`、`BountySync`
- **RemoteFunction (2)**：`GetInitialState`、`GetMarketSnapshot`

## CollectionService Tag 与 Attribute 汇总
- **CollectionService Tags (1)**：`ShelterSign`（Studio Edit 已给 10 座掩体 `Canopy.ShelterSign` 全部打标并经 Playtest 验证 10/10 动态接管；代码内暂保留按名回退监听，后续可按需移除）
- **Attributes (32)**：
  - 基地/展台：`BaseIndex`、`BaseX`、`BaseY`、`BaseZ`、`OwnerUserId`、`SlotIndex`、`Unlocked`、`ShieldProtected`、`StarterPadIndex`
  - 蛋与搬运：`RelicId`、`RelicUid`、`IsRustShell`、`IsStarter`、`MutationsCsv`、`Dropped`、`CarriedCount`、`CarryingStolen`、`InsurancePaid`、`BountyAwarded`
  - 移动/危险物/扫描：`Zone`、`SegmentIndex`、`HazardType`、`CenterPos`、`CycleOffset`、`Phase`、`PhaseOffset`、`SpinSpeed`、`LaunchVelocity`、`JetpackFuel`、`JetpackMaxFuel`、`TsunamiDrownKO`、`TintRole`

## 待清理技术债（暂不修改）
- **硬编码场景路径（10 个脚本）**：大量依赖 `workspace.World` 下固定子路径（`Bases`、`SafeAvenue/BlackMarketTerminals`、`SafeAvenue/CentralAbyssPlaza`、`SafeAvenue/SpeedTreadmillGym`、`Zone6_SingularityVault`、`RuntimeHazards`、`RuntimeRelics`），后续新功能建议逐步改为 `CollectionService` Tag 解耦。
- **单文件过重**：`VFXAndGuideController.client.luau` 达 **`1,828`** 行，承担了引导、EMP 扫描墙、天象、飘字、道具与标牌全部表现，后续扩展时可按子模块拆分。
- **`ShelterSign` 临时回退监听**：10 座掩体已在 Studio Edit 全部打上 `ShelterSign` Tag 并验证 10/10 生效，后续可将 `VFXAndGuideController.client.luau` 中的 `workspace.DescendantAdded` 按名回退监听清理掉。
- **移动端 HUD 细节**：PR #27 中 `TsunamiBannerOverlay`（`DisplayOrder = 16`）可能覆盖打开中的 `ModalFrame`/`RevealCard`；紧凑模式下 `LeftNavRail` 按钮实高约 `21.7–23.7px`，可按需微调至 `26–28px`。
- ~~**音效键复用**：`CarryAndHatchService.luau` 拾蛋反馈暂借零参数 `GrappleZip` VFX 事件，后续可独立为 `RelicPickup` 键。~~ ✅ 已在 PR #23（`8eeaa57`）解决，PR #26（`c1a3c68`）进一步收紧节奏至 `1.28x/0.09s`（仍暂复用 `SwishAction` 音源，待上传专属音效后替换）。
- **过时头部注释**：`PvEGuardService.luau` 首行注释仍写 `18 total + 3 Bosses`，与 v2.0 实际配置（6 守卫 + 1 Boss）不一致。
