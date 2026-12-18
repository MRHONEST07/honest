# Abyss Steal — 全仓代码审计、同类型爆款调研与玩法重构档案

> **归档基线：** `main @ d6ce055`（PR-14..PR-16 已合并，Roblox Studio 已保存至 v14）  
> **代码规模：** `src/` 共 **32 个 Luau 脚本、7,695 行代码、16 个后台 Service**  
> **核心目标：** 打造**简单易上手、30 秒建立爽感、极具上瘾感**的 Roblox 偷蛋/收集游戏，同时将代码精简 **~25–35%**、消除上线级漏洞并稳定运行。  
> **已敲定方向：**
> 1. **6 大分区、总长 `3,400` 格直线长廊（方案 B 纯净长廊，不加能量潮与凹槽）** + **240s 白天 / 10s 夜晚补货**；扩图后总计 **18 只纯时间函数守卫 + 3 个 Boss + 3 类静态/动态机关**（PR-19 已先行在当前 4 区落实 12 只守卫 + 2 Boss + 20Hz 重叠判定框架，PR-20..PR-22 逐段扩建至 6 区）；
> 2. 地图保持**直线长廊**，强化六大分区各自独立的地形与玩法性格，并配合 `StreamingEnabled (TargetRadius=1024)` 与 `Z=-3380` 越界钳制；
> 3. **道具已锁定保留 3 个**：`[1] Stun Baton` + `[2] Optical Cloak` + `[3] Quantum Grapple`；
> 4. **陨石事件已锁定升级**：扩图后迁移至 Zone 6 奇点神殿（`Z = -3120`）保留 2 颗顶级蛋 + 全图扫描高概率附带 `Cosmic`/`DarkMatter` 变异；
> 5. **系统裁减已确认**：砍掉黑市拍卖、Scrap 货币/熔炉保底、基地自动炮台、其余 3 个道具与 2 个杂项事件，均已完整归档至 [PARKED_FEATURES.md](PARKED_FEATURES.md) 备查；
> 6. **长廊方案已锁定方案 B**：概念图见 [option_b_clean_patrol_corridor.jpg](concepts/option_b_clean_patrol_corridor.jpg)；设计决策与 6 区扩图路线图已全部敲定，按 PR-20..PR-24 逐个推进。

---

## 一、全仓代码审核：已核实的 P0 / P1 缺陷清单

### P0 — 上线前必须修复的阻断级漏洞（9 项）

| # | 位置 | 问题与风险 | 修复方案 |
|---|---|---|---|
| **1** | `src/ServerScriptService/Services/DataProfileService.luau:285-368` | **DataStore 失败静默清档 + 伪会话锁**：`UpdateAsync` 限流/异常后直接落回 `createDefaultProfile()` 且无失败标记，后续 90s 自动保存或退服会把空白档覆盖回线上存档；`SessionLock` 只写不验（跨服重连互相覆盖）；加载 yield 期间退服会泄漏 `profiles[userId]`；`BindToClose` 串行保存多玩家易超 30s 强杀。 | 加载失败重试 3–5 次（退避），仍失败则标记 `Unsaved` 并禁止 `SavePlayer` 覆盖（或踢出重连）；校验 `SessionLock`；加载返回后检查 `player.Parent`；`BindToClose` 改为 `task.spawn` 并发保存并跳过已卸载玩家。 |
| **2** | `src/ServerScriptService/GameBootstrap.server.luau:153-179` | **重置角色零风险白嫖带蛋回家（核心作弊）**：`onCharacterAdded` 每次复活调用 `TeleportToOwnBase`，而 `carriedByUser` 在死亡时不清空，且 `hum.Died` 未调用 `CarryAndHatchService.DropCarriedRelics`。玩家在 Zone 4 抱到 Secret 蛋直接 `Esc → Reset` 即可安全传送回基地。 | 在 `hum.Died` 中立即调用 `CarryAndHatchService.DropCarriedRelics(player, "Died", true)`；同时在 `onCharacterAdded` 中同步刷新头顶表现。 |
| **3** | `src/ServerScriptService/Services/ShieldAndRaidService.luau:41-89` | **护盾手动开关可无限刷新满时长**：`ToggleShield` 关掉护盾再开会直接重置为完整 `60s–120s` 且无冷却，导致玩家可永久锁门、PvP 抄家彻底失效。 | 取消“关了重开满血”——要么关掉后重开仅恢复剩余时间并加冷却，要么直接简化为自动定时锁门机制（门锁到期后有公开脆弱窗口）。 |
| **4** | `src/ServerScriptService/Services/MonetizationAndRewardsService.luau:54-70, 236-251` | **`ProcessReceipt` 无幂等台账 & `SaveMyLoot` 空单扣费**：未记录 `receiptInfo.PurchaseId`，崩服或 Roblox 重放收据会重复发奖或吞单；`SaveMyLoot` 在遗物已超时/被捡走（`rec == nil`）时仍返回 `true` 照常扣费。 | 在存档中维护 `Receipts[PurchaseId] = true`，先查重再发放，并在返回 `PurchaseGranted` 前落盘；`SaveMyLoot` 在 `rec == nil` 时返回 `false`（或给明确补偿方案）。 |
| **5** | `src/ServerScriptService/Services/CarryAndHatchService.luau:368-478` | **孵化异常永久锁死 + 中途退服吞蛋**：3s 扫描开始前已从 `list` 移除背负项，3s 内玩家退服会导致遗物蒸发；`hatchingByUser[uid] = true` 缺少 `pcall` 保护，中间若遇到模板缺失或异常会永久锁死该玩家本局扫描能力。 | 用 `pcall` 包裹孵化流程并确保最终释放锁；延迟结束后检查 `if not player.Parent then return end`，或等扫描成功后再从临时背负状态正式入库。 |
| **6** | `src/ServerScriptService/Services/BlackMarketService.luau:274-470` & `GameBootstrap.server.luau:91-126` | **拍卖内存托管掉线丢物吞币 + Remote 缺防刷与 `NaN` 校验**：拍卖物品与托管金币仅存在内存，卖家/出价人掉线或关服（无 `BindToClose`）即丢失；`ShopAction` 无频控，数字参数未拦截 `NaN`/`Inf`。 | 若砍掉拍卖行（见第三节）直接根除托管风险；同时在 `GameBootstrap` 路由入口加 `0.15s` 每玩家防抖与 `typeof(action) == "string"` / `x == x and math.abs(x) < 1e9` 有限数值校验。 |
| **7** | `src/ServerScriptService/Services/DataProfileService.luau:462-472` | **在线转盘全账号一生只能领一次**：`SessionPlaySeconds` 与 `ClaimedWheelMilestones` 持久化后从未在 `LoadPlayer` 重置，玩家首日玩满 30 分钟后，以后再上线再也无法获取在线转盘。 | 在 `LoadPlayer` 进服时重置 `SessionPlaySeconds = 0` 与 `ClaimedWheelMilestones = {}`（同时补全或移除 `GameConfig.luau:115` 注释中提到的 180s 欢迎转盘不一致描述）。 |
| **8** | `src/StarterPlayer/StarterPlayerScripts/HUDController.client.luau:77-246, 440` | **手机端 HUD 重叠、底栏溢出、弹窗重建丢点击**：顶栏 `360px + 336px` 在手机横屏重叠；底栏容器 `680px` 实际塞了 `691px` 桌面端已溢出；每次 `StateSync` 全量销毁重建 `ModalBody`，导致滑动和点击购买经常扑空。 | 引入基于 `ViewportSize` 的响应式 `UIScale` 并精简 HUD；弹窗仅在打开或关键字段变化时局部刷新，避免 `ClearModalBody` 每秒重建。 |
| **9** | `src/ReplicatedStorage/Config/MutationConfig.luau:145-162` | **付费概率披露与实际独立掷骰不符（合规风险）**：`GetDisplayedOdds` 返回编造的互斥百分比，但 `RollMutations` 实际是独立掷骰（如 Zone 3 无变异实际约 `51%`，界面展示 `40.5%`），关联付费 `LuckScanner` 有 Roblox 平台 Paid Random Item 审核风险。 | 基于 `RollMutations` 的真实概率进行精确计算或直接如实展示各变异的独立触发概率。 |

### P1 — 体验、性能与工程隐患（6 项）

- **道具安全漏洞**（`GadgetService.luau:54-103, 278-315`）：隐身与诱饵叠加导致角色永久半透明；电击棒同坐标 `.Unit` 产生 `NaN` 速度；`UseGadget` 缺少白名单校验且可在安全区恶意电人。
- **机关静止穿透 + 60Hz 服务端过载**（`PvEGuardService.luau:406-466, 469-674`）：脉冲激光与喷泉仅靠 `Touched`，玩家静止站立在光束中不会受伤；60Hz 全量 `PivotTo` 30 只怪并做 `FindFirstChild` 浪费服务端算力。
- **跑步机挂机刷速 + 全量同步风暴**（`TreadmillService.luau:98-163`、`BaseIncomeService.luau:55`）：跑步机站立不动即可每 0.4s 涨经验，且每次涨经验或踩底座收钱都触发整包 `SyncClient`（包含完整 `Inventory` 和 `Pedestals`）。
- **客户端每帧/高频空转轮询**（`VFXAndGuideController.client.luau:191-248`、`HUDController.client.luau:512-535`）：每帧扫描 `FindFirstChild`、每帧写 6 张道具卡片文本、每 0.25s 遍历 12 个基地。应改为 `AttributeChanged` 与状态驱动；`InputController.client.luau:100` 对可能缺失的按钮用了无限阻塞的 `WaitForChild`。
- **夜间补货误删地面掉落物**（`RelicSpawnerService.luau:386`）：`RestockAllZonesForNewDay` 调用 `ClearAllChildren()` 会把还在 45s `SaveMyLoot` 救援窗口内的掉落遗物一并清除。
- **仓库可复现性与文档腐化**：`default.project.json` 未包含 `Workspace.World`、`RS.Remotes`、`RS.InputContexts`、`RS.AssetModels`，脱离当前 Studio 场景无法启动；`DEVELOPMENT_SUMMARY.md` 严重过时（仍声称 0 音频、未绑定 5/6 键、已配好 6 Pass/5 Product）；多处存在 UTF-8 乱码（`â€”`、`â€¢`）。

---

## 二、Roblox 同类型爆款联网调研：值得收纳的功能

> **对标爆款：** *Steal a Brainrot*（BRAZILIAN SPYDER）、*Escape Tsunami for Brainrots!*（Wave of Brainrots）、*Steal an Egg / Steal a Pet*、*Grow a Garden*。

| # | 爆款机制（来源） | 为什么让玩家停不下来 | 本项目低成本落地方案（预计代码量） |
|---|---|---|---|
| **1** | **离线收益 + 回归领奖弹窗**<br>（*Grow a Garden* / *Steal a Brainrot*） | 玩家每次下线都在“继续赚钱”，下次上线第一秒立刻跳出大额现金领奖弹窗，形成强烈“不上线就亏了”的回流惯性，大幅拉高次日留存。 | 存档新增 `LastLogoutTime` 与 `LastIncomePerSec`，进服按 `min(离线时长, 4h) * 30%` 结算离线收益弹窗（~40 行）。 |
| **2** | **公平偷家三件套：抱偷蛋禁道具 + 房主红光警报 + 一击遣返原底座**<br>（*Steal a Brainrot* 核心 PvP 规则） | 偷家必须有极高的心跳博弈：小偷无法用隐身/飞爪无脑逃跑，房主被偷时不会绝望——只要追上打中一棒，遗物瞬间飞回自家底座，双方都能体验极致的追逐与翻盘爽感。 | 抱起敌方底座遗物时设属性禁止使用道具并附加减速；立刻向房主发提示与方向标；房主（或任何拦截者）击中偷盗者一击直接将遗物送回原底座（~35 行）。 |
| **3** | **长廊周期性「深渊能量潮」+ 沿途凹陷掩体**<br>（*Escape Tsunami for Brainrots!* 核心机制） | 与“直线长廊 + 12 只怪”完美契合！每间隔固定时间从 Zone 4 涌向 Zone 1 一道可见的“深渊能量潮”（分慢潮/快潮/狂暴潮），长廊沿途设有凹陷掩体/安全驿站，制造“贪多再拿一个还是马上钻掩体”的极致刺激。 | 只需 1 个沿 Z 轴扫过的移动判定面与预警横幅，代码比 30 只巡逻怪更少，却把直线长廊的节奏张力拉满（~90 行）。 |
| **4** | **天气/天象驱动专属变异 & 高光事件**<br>（*Steal a Brainrot* / *Grow a Garden* 天气与 Admin 事件） | 打破枯燥刷图：定期出现清晰可见的天气事件（如“陨石雨”“霓虹暴走”“故障风暴”），事件期间生成或扫描的遗物高概率带专属词条，制造“别下线，马上有事件”的期待感，也能直接联动 `SummonMeteor` 付费点。 | 复用现有 `GlobalEventService` 框架，精简为可见天气/天象播报 + 对应变异加权（~60 行，总行数反而比现行 3 套杂糅事件更少）。 |
| **5** | **多级渐进式背负容量阶梯**<br>（*Escape Tsunami for Brainrots!*） | 初期 `DualCarry` 门槛高达 `$4,500` 导致前期每次只能抱 1 个跑来跑去偏磨叽；将容量拆成低门槛多级升级（`$500` 买 2 格 → `$3,500` 买 3 格 → `$18,000` 买 4 格，Rebirth 时重置），每一级都在加快节奏、增加贪心风险。 | 把 `DualCarry`（`MaxLevel=1`）改为 `CarryCapacity`（`MaxLevel=3`），复用现有 `CarryAndHatchService` 背负上限公式（~15 行）。 |
| **6** | **可见的炫耀资产：转生起步现金 + 基地皮肤 + 好友门禁开关**<br>（*Steal a Brainrot*） | 转生不再从 `$0` 痛苦坐牢，而是带一笔起步现金秒买基础速度并解锁炫酷基地皮肤（霓虹/黄金/星空）；门边加一个 `Allow Friends` 开关，让好友直接进门参观与防偷，天然撬动拉好友进服（配合现有的 `+10%` 好友光环）。 | `RebirthTiers` 加 `StartCash`；`BaseService` 复用现有 VIP 换色逻辑支持皮肤；`ShieldAndRaidService` 加 1 个布尔属性允许好友穿过护盾（~35 行）。 |
| **7** | **永远可见的「下一目标进度条」+ 底座连收 Combo 音调 + 盲盒开箱演出**<br>（全品类高留存标配 Juice） | 玩家永远知道“还差 15% 就能买下一级/转生”，就会忍不住再跑一趟；踩底座收钱音调 `1.0 -> 1.05 -> 1.10` 递增带来上瘾解压感；开出 Epic+ 弹出带弹性缩放、光边、专属音效与轻微震屏的卡片，极适合拍短视频炫耀。 | 客户端微调：顶栏常驻目标进度条、音频加连击音调计时、开蛋卡片加 Tween 弹性放大与 `EpicFanfare`（~70 行）。 |

---

## 三、现有功能逐项评审：保留强化 / 修改重构 / 建议砍掉

| 现有模块 | 现况与问题 | 对标结论 | 具体修改方案 | 预估代码变化 |
|---|---|---|---|---|
| **1. 巡逻怪** (`PvEGuardService`) | 30 只追踪怪 + 2 Boss，满图乱追、Z 轴堵路、60Hz 开销大、玩家难读威胁。 | **大幅精简** | 减为 **12 只纯时间函数 `Lerp + pingpong` 守卫 + 2 Boss**；20Hz 更新；静态激光/喷泉改重叠判定；合并 8 种机关为 3 类（脉冲激光/扫杆/旋转臂）。 | **-340 行** |
| **2. 四区直线地图** (`Workspace.World`) | 1200 格直线长廊但四区结构同质化，缺少选择空间。 | **改造重构** | 保留直线长廊，做出强烈区隔：Zone1 三色引导公园、Zone2 宽直道 Boss 冲击波 vs 两侧石柱掩体、Zone3 桥上快慢道 + 桥下水道逃生、Zone4 三层同心环；区口设安全驿站。 | Studio 场景重塑（+少量引导标识） |
| **3. 黑市 & 匿名拍卖行** (`BlackMarketService` + UI) | 513 行含 MemoryStore、AI 假竞价、10 分钟防刷、5–12% 税率；玩家一键卖 100%+ 反而比拍卖扣税后更划算，且托管丢物。 | **砍拍卖，留热卖+一键卖** | **砍掉**匿名拍卖、AI 竞价与防刷冷却；热卖清单用确定性种子 `Random.new(os.time() // 900)` 零网络调用跨服同步；只留**热卖倍率 + 一键秒卖**。 | **-420 行** |
| **4. 6 个主动道具** (`GadgetService` + UI + VFX) | 6 个格子挤爆手机屏幕；`RecallBeacon` 让玩家 2.5s 无脑传回家破坏逃生刺激；`HoloDecoy` 与 `OpticalCloak` 重叠致半透明 Bug。 | **砍掉 4 个，只留 2 个** | **保留 `[1] Stun Baton`（防偷家/打落蛋）+ `[2] Quantum Grapple`（或 `Optical Cloak`）**；**砍掉** TripwireTrap、HoloDecoy、RecallBeacon 及其余冗余道具；同步接入"偷盗敌方时禁道具"规则。 | **-350 行** |
| **5. 基地激光护盾** (`ShieldAndRaidService`) | 手动开关可无限重置满时长；每 0.5s 轮询 12 个基地。 | **修改重构** | 去掉无限续时漏洞（关掉重开只恢复剩余秒数，或改为自动倒计时+付费延盾）；改为事件驱动；加入 `Allow Friends` 好友通行开关。 | **-90 行** |
| **6. 速度跑步机** (`TreadmillService`) | 无上限后极易挂机刷满（站着不动就涨 XP），且每 0.4s 推整包 `SyncClient`。 | **保留并修漏洞** | 保留“跑跑步机免费提速”这一高记忆点核心爽点；要求 `Velocity.Magnitude > 4` 才给经验防止纯挂机；改为轻量增量提示而非全量 `SyncClient`。 | **-20 行** |
| **7. 融合熔炉 & Scrap 货币** (`ProgressionService`) | Cash + Scrap + LuckBoost 三套体系太重，熔炉还有 10 次保底条；新手分不清 Scrap 干嘛用。 | **简化砍 Scrap** | **砍掉 `Abyss Scrap` 第二货币、碎片合成与保底条**，25% 被抢/死亡保险**直接赔现金**；保留直观的“**3 合 1 升阶熔炉**”。 | **-120 行** |
| **8. 转生系统** (`ProgressionService` / `GameConfig`) | 转生后直接清零现金从头坐牢，缺少瞬时视觉荣耀。 | **保留强化** | 保留倍率、2F/3F 扩展与保险库锁 4 个；增加 **转生起步现金** 与 **专属基地外观皮肤**。 | **+25 行** |
| **9. 全局事件** (`GlobalEventService`) | 3 种事件 + 每秒全服广播；其中黑屏减盾与市场狂热存在感弱。 | **精简为天气/天象** | **砍掉**每秒全服广播（改为状态切换通知 + 客户端倒计时）；事件聚焦高感知的 **陨石雨/深渊天气**（联动专属变异），与付费召唤陨石无缝统一。 | **-70 行** |
| **10. 昼夜封锁刷新** (`DayNightService`) | 已刚缩短夜晚为 10s，整体节奏已明显变好。 | **微调保留** | 保留白天偷抢 + 10s 快速补货；修复 `RelicSpawnerService:386` 全清误删地上刚掉落遗物的 Bug（跳过带 `Dropped=true` 的遗物）。 | **+5 行** |
| **11. 基地底座与自动炮台** (`BaseService` / `BaseIncomeService`) | 24 底座踩垫全量同步；自动炮台与 3 个功能重叠且占篇幅，ReleaseBase 未还原 VIP 配色。 | **精简并修 Bug** | 修复 `ReleaseBase` 配色未重置与 `padCooldown` 泄漏；删去低存在感的 `AutoTurret` 升级项集中精力做护盾+电击棒反制；优化同步频率；新增**离线收益结算**。 | **-60 行 + 40 行** |
| **12. 新手引导与补货** (`CarryAndHatchService` / `RelicSpawner`) | 多人房新手垫 130s 才补货容易空场；首次扫出 Neon Rare 很棒，但第 7 步后目标断档。 | **强化补货与衔接** | 新手垫被拿走后 **10s 自动单点补货**；降低前期 `CarryCapacity` 门槛到 `$500`；第 7 步后由顶栏"下一目标进度条"无缝接管。 | **+30 行** |
| **13. 客户端 HUD 与表现** (`HUDController` 等) | 7 左侧按钮 + 8 底栏 + 6 顶栏 + 满屏弹窗 + 乱码 + 每帧轮询。 | **极简重做** | 顶左 `Cash + $/s`、顶中 `事件 + 下一目标进度条`、左侧 `3 个核心入口`（黑市/熔炉/图鉴实体交互或解锁后出现，每日/转盘缩为跳动礼盒图标）、底栏只显已解锁道具+情境按钮；加响应缩放与 Combo/开蛋演出。 | **-350 行** |
| **14. Analytics 与工程文档** (`Analytics/*`, `DEVELOPMENT_SUMMARY.md`) | 3 个几乎重复的分析文件；`DEVELOPMENT_SUMMARY.md` 严重失真；缺 `Remotes` 自建引导。 | **合并清理** | 合并 Analytics 为单文件或精简；删除过时 `DEVELOPMENT_SUMMARY.md`；补充 `Remotes` 自动引导脚本确保从 git 可一键跑起。 | **-150 行** |

> **瘦身净收益估算：** 删除冗余与过重系统 **~1,800–2,000 行**，加入爆款留存与爽感钩子 **~300–400 行**，全仓净减重约 **1,500+ 行（整体缩小 ~20–25%，且核心逻辑极度干净）**。

---

## 四、已定案的 6 区 3,400 格纯净长廊蓝图（18 守卫 + 3 Boss + 240s 白天）

### 1. 巡逻怪与机制规范（PR-19 落地 12+2 框架，PR-20..22 扩至 18+3）
- **运动与判定机制（PR-19 落地 + PR-20 追击升级）：** 空手玩家面对纯时间函数 `pos = PointA:Lerp(PointB, pingpong(now / LegTime + Phase))` 的可预测巡逻；玩家一旦抱起遗物（未隐身）进入守卫警戒半径，守卫将触发 `! CHASING THIEF !` 跨区边界栓绳追击（`ChaseSpeed` 紧追，丢蛋/隐身/出区即平滑回位），`20Hz` 节流更新，支持折返前 `0.5s` 与追击中红/琥珀色闪烁预警（`TurnWarning`）；8 类机关合并为 **Pulse / Sweeper / Rotator** 3 类本地空间重叠判定（静止站立亦可触发）。
- **昼夜与 Streaming 基建：** 白天延长至 **240s**（4 分钟），保留 **10s** 夜晚封锁补货（跳过 `Dropped=true` 地上掉落物）；依赖已开启的 `StreamingEnabled (TargetRadius = 1024)`，代码中越界/掉蛋 Z 钳制同步扩至 `-3380`。

### 2. 六大分区坐标、稀有度梯度与玩法性格（总长 3,400 格）
- **Zone 1 起跑公园 `Zone1_OuterRuins`（`Z = 0 .. -380`，380 格）：** 掉落权重 **Common 72 / Rare 24 / Epic 4**（+ 入口 12 个新手垫 10s 单点补货 Neon Rare）；3 条彩色地面引导线直通 Zone 2；**2 只新手守卫 + 3 门警戒激光**（5 分钟保护期内仅轻击退）。
- **Zone 2 石柱峡谷 `Zone2_MidWreck`（`Z = -380 .. -960`，580 格）：** 掉落权重 **Common 46 / Rare 34 / Epic 16 / Legendary 4**；**“双路线博弈”**——正中为受冲击波覆盖的高速直道，两侧为带岩柱掩体与 2 个跳台捷径的迂回小径；**4 只峡谷守卫 + Boss 1 `Valkyrie Sentinel`（`-670`）+ 4 扫射激光 + 4 旋转杆**。
- **Zone 3 天空双桥 `Zone3_AbyssBridges`（`Z = -960 .. -1560`，600 格）：** 掉落权重 **Rare 50 / Epic 34 / Legendary 13 / Mythic 3**；**“上下分层逃生”**——西/东三段式高架双桥 + 2 座中继浮岛 + 桥下完整水道逃生层（随时跳水走下层撤离）；**3 只桥面哨兵 + 6 脉冲激光**（已去除冗余扫杆）。
- **Zone 4 同心环陨石坑 `Zone4_MeteorCrater`（`Z = -1560 .. -2160`，600 格）：** 掉落权重 **Epic 48 / Legendary 34 / Mythic 15 / Secret 3**；**“越往中心越贪婪”**——三层同心台阶逐层收窄；**4 只陨石坑守卫 + Boss 2 `Abyss Colossus`（`-1860`）+ 2 旋转臂 + 6 预警喷泉**。
- **Zone 5 虚空裂谷 `Zone5_VoidRift`（`Z = -2160 .. -2780`，620 格，新增）：** 掉落权重 **Epic 38 / Legendary 34 / Mythic 22 / Secret 6**；霓虹悬崖浮台 + 裂谷跃迁跳板，发挥高移速 / 飞爪 / 喷气背包立体冲刺；**3 只高速虚空守卫 + 4 脉冲激光门 + 4 扫射光束**。
- **Zone 6 奇点神殿 `Zone6_SingularityVault`（`Z = -2780 .. -3400`，620 格，新增）：** 掉落权重 **Legendary 54 / Mythic 34 / Secret 12**（+ **全服陨石雨落点** `Z = -3120`，Mythic 75 / Secret 25）；阶梯圣道 + 终极奇点高台圣坛；**2 只神殿禁卫 + Boss 3 `Singularity Overlord`（`-3120`）+ 2 旋转臂 + 4 预警喷泉**。

---

## 五、分阶段小 PR 落地路线图（PR-17 ~ PR-24）

严格遵循 `vibe-coding-workflow` 小 PR 隔离原则（每次 1–4 个强相关文件，独立验证后再开下一个）：

1. **PR-17（已完成）— 核心稳定性与线上 P0 急救**：DataStore 重试/防清档/真会话锁/并发 `BindToClose`、死亡 Reset 掉蛋、`ProcessReceipt` 幂等台账与 `SaveMyLoot` 校验、孵化 `pcall` 防死锁与退服防吞蛋、在线转盘进服重置、护盾防无限刷、`ShopAction` 防抖与 `NaN` 校验、远程引导自建 `Remotes`。
2. **PR-18（已完成）— 玩法与代码大瘦身**：砍掉黑市拍卖（留确定性热卖+一键卖）、砍掉 Scrap 货币与保底条（改 25% 现金保险）、道具精简为 **3 个（`Stun Baton` + `Optical Cloak` + `Quantum Grapple`）**并加入“偷盗敌方时禁道具 + 一击遣返原底座”、陨石事件升级为全图吃变异红利并去每秒广播、移除 `AutoTurret` 冗余、合并 Analytics、清理过期文档与乱码（裁减项已归档至 `docs/PARKED_FEATURES.md`）。
3. **PR-19（已完成）— 巡逻怪瘦身与机关合并（`PvEGuardService`）**：落实 12 只纯时间函数守卫 + 2 Boss、20Hz 节流、静止触发的 3 类本地空间重叠判定、折返 0.5s 闪红预警、移除冗余 `BridgeSweepers`、夜间补货跳过 `Dropped=true` 地上掉落物。
4. **PR-20 — 6 区全局基建 + Zone 1 & Zone 2 重建（`0 .. -960`）**：昼夜改 `240s/10s`、6 区掉落/变异/`Z=-3380` 钳制配置、新手垫 10s 单点补货、多级 `CarryCapacity` 升级阶梯（`$500 -> $3,500 -> $18,000`），Studio 重建 Zone 1 & Zone 2 + 射线验证 + 截图。
5. **PR-21 — Zone 3 天空双桥 & Zone 4 同心环陨石坑重建（`-960 .. -2160`）**：Studio 重建 Zone 3（三段双桥+2 浮岛+桥下水道）与 Zone 4（三层同心环），更新 `PvEGuardService` Zone 1–4 路线与机关 + 射线与 Playtest 验收。
6. **PR-22 — 新增 Zone 5 虚空裂谷 & Zone 6 奇点神殿（`-2160 .. -3400`）**：Studio 建造 Zone 5 & Zone 6 + Boss 3 `Singularity Overlord` + 陨石落点迁至 `-3120` + 18 守卫 / 3 Boss 全程 3,400 格贯通 Playtest 验收。
7. **PR-23 — 极简响应式 HUD 与上瘾感 Juice**：离线收益回归弹窗、手机自适应 HUD + 局部刷新、6 区所在区域与下一区域收益提示、顶栏下一目标进度条、底座连收 Combo 音调、Epic+ 开蛋演出、移除客户端每帧轮询。
8. **PR-24 — 商业化 ID 回填、概率合规披露与发布**：修正 `MutationConfig` 概率披露、创建/回填 6 GamePass + 5 DevProduct（含 Regional Pricing）、双端联机回归验收、Publish 上线。

---

## 六、全部决策已锁定（就绪开工清单）

- **已确认锁定：**
  1. 地图扩建为 **6 大分区、总长 `3,400` 格直线长廊（方案 B，不加能量潮与凹槽）** + **240s 白天 / 10s 夜晚补货** + **18 只纯时间函数守卫 + 3 个 Boss + 3 类机关**，参考概念图：`docs/concepts/option_b_clean_patrol_corridor.jpg`。
  2. 主动道具保留 **3 个**：`[1] Stun Baton` + `[2] Optical Cloak` + `[3] Quantum Grapple`。
  3. 陨石掉落升级为“Zone 6 奇点神殿（`-3120`）掉 2 颗顶级蛋 + 全图扫描期间高概率附带 `Cosmic`/`DarkMatter` 专属变异”。
  4. 黑市拍卖、Scrap 货币/熔炉保底、基地自动炮台、绊线陷阱/全息分身/回城信标、其余 2 个杂项事件已确认暂砍并记录于 `docs/PARKED_FEATURES.md`。
  5. 唯一留待最后 **PR-24 发布阶段** 确认的事项：6 个 GamePass + 5 个 DevProduct 的 Creator Hub ID 创建与回填（不阻塞 PR-20..PR-23 开发）。
