# Codebase Map — 代码导航地图

全仓库 `src/` 共 **29** 个 Luau 文件（无 `Packages/` 外部依赖），按 Server / Client / Shared 分组速查。

## Server (`src/ServerScriptService/`)
- `src/ServerScriptService/GameBootstrap.server.luau` — 服务端主入口，自举 `ReplicatedStorage.Remotes` 并统一路由 `ActionRequest`/`ShopAction`（依赖：全部 13 个 Services、`GameConfig`、`TsunamiConfig`、`Analytics`）
- `src/ServerScriptService/Analytics.luau` — 经济、引导漏斗与自定义事件埋点模块（依赖：无模块依赖，调用 Roblox `AnalyticsService`）
- `src/ServerScriptService/Services/BaseIncomeService.luau` — `--!native` 高频底座产钱（12 基地 × 24 槽位）与绿色收钱板（依赖：`BaseService`、`DataProfileService`、`FormatUtil`）
- `src/ServerScriptService/Services/BaseService.luau` — 12 座 3 层可扩展基地分配、碰撞组、展台解锁与 VIP/重生外观（依赖：`DataProfileService`、`GameConfig`、`MovementAuthorityService`）
- `src/ServerScriptService/Services/BlackMarketService.luau` — `--!native` 15 分钟确定性黑市热销榜与即时卖蛋结算（依赖：`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`）
- `src/ServerScriptService/Services/BountyService.luau` — `NEON BOUNTY` 电子悬赏池单一写入源、黑市分成、安全区洗钱与无人机/激光追踪（依赖：`BountyConfig`、`DataProfileService`、`FormatUtil`、`TsunamiConfig`）
- `src/ServerScriptService/Services/CarryAndHatchService.luau` — 多蛋头顶搬运、3 秒激光去锈扫描、展台放置与图鉴解锁；常规拾蛋（非 `Secret`/`Mythic`）派发 `RelicPickup` VFX 事件（带 `grabPos` 与 `Rarity`）（依赖：`BaseService`、`BountyConfig`、`BountyService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`TsunamiConfig`）
- `src/ServerScriptService/Services/DataProfileService.luau` — RTBF 合规 DataStore 会话锁存档、全局排行榜与玩家状态中心（依赖：`FormatUtil`、`GameConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/MonetizationAndRewardsService.luau` — GamePass/DevProduct 发货、`PolicyService` 概率合规、7 日签到、在线转盘与私服加成（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`RaidAndGadgetService`、`RelicSpawnerService`、`WorldCycleService`）
- `src/ServerScriptService/Services/MovementAuthorityService.luau` — 服务端权威移动速度校验、护盾碰撞完整性与跳台/气流垫（依赖：`DataProfileService`、`GameConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/ProgressionService.luau` — 升级商店、速度跑步机、3 合 1 融合炉、重生飞升与保险库锁定（依赖：`BaseService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`MutationConfig`、`RelicConfig`、`RelicSpawnerService`、`UpgradeConfig`）
- `src/ServerScriptService/Services/PvEGuardService.luau` — `--!native` 分区巡逻守卫/Boss AI 与 3 类场地危险物（Pulse/Sweeper/Rotator）（依赖：`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`GameConfig`、`MovementAuthorityService`、`RelicSpawnerService`、`TsunamiConfig`、`WorldCycleService`）
- `src/ServerScriptService/Services/RaidAndGadgetService.luau` — PvP 基地护盾、偷蛋劫掠与 3 件道具（电击棍/隐身斗篷/抓钩）及防蹲点规则（依赖：`BaseService`、`BountyConfig`、`BountyService`、`CarryAndHatchService`、`DataProfileService`、`FormatUtil`、`MovementAuthorityService`、`RelicConfig`、`TsunamiConfig`、`UpgradeConfig`）
- `src/ServerScriptService/Services/RelicSpawnerService.luau` — 分区权重刷蛋器、新手蛋管理、陨石空投及 3D 蛋/变异外观工厂（依赖：`FormatUtil`、`GameConfig`、`MutationConfig`、`RelicConfig`、`TsunamiConfig`）
- `src/ServerScriptService/Services/WorldCycleService.luau` — 海啸发牌波次导演（Aqua/Void/Gold）与纯光影昼夜循环事件广播（依赖：`DataProfileService`、`GameConfig`、`RelicSpawnerService`、`TsunamiConfig`）

## Client (`src/StarterPlayer/StarterPlayerScripts/`)
- `src/StarterPlayer/StarterPlayerScripts/AudioController.client.luau` — 基于现代 Roblox Audio API 的音效/BGM 播放与冷却限流控制（依赖：`AudioConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau` — 全局 HUD 外壳（顶栏、护盾胶囊、左侧导航、道具热键冷却、弹窗与飘字）（依赖：`GameConfig`、`UpgradeConfig`、`TsunamiConfig`、`BountyConfig`、`FormatUtil`、`UIKit`、`Panels`）
- `src/StarterPlayer/StarterPlayerScripts/InputController.client.luau` — Roblox Input Action System 三上下文输入与 PC/移动端自适应控制（依赖：`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/VFXAndGuideController.client.luau` — 0–30s 3D 引导光束（含 `currentGuideRingY` 高度平滑插值）、按稀有度分色的 `RelicPickup` 拾蛋爆发与 `OnboardingSync` `step==2` 防双弹去重（`0.45s`）、海啸边缘脉冲/震屏、飘钱数字、陨石与道具 VFX，共 `1,633` 行（依赖：`GameConfig`、`TsunamiConfig`、`UIKit`）
- `src/StarterPlayer/StarterPlayerScripts/HUD/UIKit.luau` — HUD 主题色板与通用 UI 控件构建工具（依赖：无）
- `src/StarterPlayer/StarterPlayerScripts/HUD/Panels.luau` — 黑市、融合炉、升级、图鉴、重生、奖励与 Robux 商店模态面板（依赖：`RelicConfig`、`MutationConfig`、`UpgradeConfig`、`GameConfig`、`FormatUtil`、`UIKit`）

## Shared (`src/ReplicatedStorage/`)
- `src/ReplicatedStorage/Config/AudioConfig.luau` — `19` 条音频配置（`11` 个唯一资产 ID，含 PR #23 新增 `RelicPickup`，暂复用 `SwishAction` 同源 ID `rbxassetid://87663626769514`）、音量/冷却配置与 `VFXToCue` 映射（`29` 条，含 `RelicPickup`）（依赖：无）
- `src/ReplicatedStorage/Config/BountyConfig.luau` — `NEON BOUNTY` 悬赏档位、洗钱比例与追踪参数配置（依赖：无）
- `src/ReplicatedStorage/Config/GameConfig.luau` — 稀有度、重生、图鉴里程碑、融合、黑市、奖励及 6 GamePass / 4 DevProduct ID（依赖：无）
- `src/ReplicatedStorage/Config/MutationConfig.luau` — 5 种可叠加变异视觉/收益倍率与合规概率表（依赖：无）
- `src/ReplicatedStorage/Config/RelicConfig.luau` — 50 种蛋/遗物单一数据源（6 稀有度、5 系列、14 模型）（依赖：无）
- `src/ReplicatedStorage/Config/TsunamiConfig.luau` — 1,600-stud 6 区阶梯几何、10 座掩体 AABB 与三档海啸波次参数（依赖：无）
- `src/ReplicatedStorage/Config/UpgradeConfig.luau` — 移动、搬运、基地、道具 4 条升级线数值表（依赖：无）
- `src/ReplicatedStorage/Shared/FormatUtil.luau` — 货币/时间格式化与统一经济产出计算工具（依赖：`GameConfig`、`MutationConfig`、`RelicConfig`）

## Remotes 汇总 (`ReplicatedStorage.Remotes`)
- **RemoteEvent (14)**：`ActionRequest`、`ShopAction`、`UseGadget`、`StateSync`、`Notify`、`VFXEvent`（含 PR #23 新增 `RelicPickup(grabPos, rarity)`；`GrappleZip` 仅保留给 `RaidAndGadgetService`）、`FloatingCash`、`OnboardingSync`、`MarketSync`、`GlobalEventSync`、`SaveLootPrompt`、`DayNightSync`、`TsunamiSync`、`BountySync`
- **RemoteFunction (2)**：`GetInitialState`、`GetMarketSnapshot`

## CollectionService Tag 与 Attribute 汇总
- **CollectionService Tags**：当前 `src/` 尚未引入任何 Tag（`0` 个）。
- **Attributes (32)**：
  - 基地/展台：`BaseIndex`、`BaseX`、`BaseY`、`BaseZ`、`OwnerUserId`、`SlotIndex`、`Unlocked`、`ShieldProtected`、`StarterPadIndex`
  - 蛋与搬运：`RelicId`、`RelicUid`、`IsRustShell`、`IsStarter`、`MutationsCsv`、`Dropped`、`CarriedCount`、`CarryingStolen`、`InsurancePaid`、`BountyAwarded`
  - 移动/危险物/海啸：`Zone`、`SegmentIndex`、`HazardType`、`CenterPos`、`CycleOffset`、`Phase`、`PhaseOffset`、`SpinSpeed`、`LaunchVelocity`、`JetpackFuel`、`JetpackMaxFuel`、`TsunamiDrownKO`、`TintRole`

## 待清理技术债（暂不修改）
- **硬编码场景路径（10 个脚本）**：大量依赖 `workspace.World` 下固定子路径（`Bases`、`SafeAvenue/BlackMarketTerminals`、`SafeAvenue/CentralAbyssPlaza`、`SafeAvenue/SpeedTreadmillGym`、`Zone6_SingularityVault`、`RuntimeHazards`、`RuntimeRelics`），后续新功能建议逐步改为 `CollectionService` Tag 解耦。
- **单文件过重**：`VFXAndGuideController.client.luau` 达 `1,633` 行，承担了引导、海啸、天象、飘字、拾蛋与道具全部特效，后续扩展时可按子模块拆分。
- ~~**音效键复用**：`CarryAndHatchService.luau` 拾蛋反馈暂借零参数 `GrappleZip` VFX 事件，后续可独立为 `RelicPickup` 键。~~ → **PR #23（`8eeaa57`）已解决**：已拆分为独立的 `RelicPickup` 键与按稀有度分色 VFX，`GrappleZip` 现仅由 `RaidAndGadgetService.luau` 使用（备注：`AudioConfig.Cues.RelicPickup` 暂复用 `SwishAction` 的已验证音源 `rbxassetid://87663626769514`，后续可替换为专属采样）。
- **过时头部注释**：`PvEGuardService.luau` 首行注释仍写 `18 total + 3 Bosses`，与 v2.0 实际配置（6 守卫 + 1 Boss）不一致。
