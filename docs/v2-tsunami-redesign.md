# Abyss Steal: Neon Black Market — v2.0「海啸发牌」重构定稿

> **版本说明**：本文件是经多轮审视与减法后的 **v2.0 最新执行定稿**（已取代早期 v1.0 复杂跑酷草案），专供新会话直接从 **Step 0（600 stud 白盒原型）** 启动实施。
>
> - **目标分支**：`feat/pr-21-zone3-4-rebuild`
> - **Studio PlaceId**：`117241834947833`（当前基准：Studio Cloud `v68`，v2.0 Steps 0/1/2 已全部完成并验收）
> - **历史参考（v1.0 讨论归档）**：[Google Doc v1.0 讨论稿](https://docs.google.com/document/d/1f9qugTxAXWEd0IuNHlf5CvrdwGfp_Vi8INxP_lhqoCU/edit)

---

## 1. 核心定位与减法原则

放弃传统单机多关跑酷思路，回归 **Roblox 高在线爆款基因**：3 秒看懂、一眼望穿、大开大合、全服热闹且适合短视频切片。

### 保留的极简 3 件套
1. **紧凑鲜艳的霓虹阶梯长廊（`~1600` stud）**：站安全区门口一眼望穿 1–6 区全貌、巨型地标与顶层旋转神蛋，12 名玩家高密度同屏争夺。
2. **「海啸 = 威胁 + 发牌员」全服大事件**：用 **1 个统一波次节奏**同时驱动危险压迫与刷蛋发牌，和同类单纯躲浪游戏拉开差异。
3. **高光通缉与 Zone 6 单向返程滑道**：抱起稀有/陨石蛋触发全服通缉光柱，顶层滑道极速逃亡并与电击棍截胡、基地护盾互偷闭环。

### 明确砍掉的杂项
- 砍掉 6 区各自琐碎小机关（水刀、活板桥、滚球、相位板、探照灯、涨退潮、三符文解谜等）。
- 砍掉高/中/低三轨复杂分流。
- 砍掉 `FLOW` 三阶动量连击槽与脆晶墙。
- 砍掉黑市中转邮筒、每日赛道词条、路边新整蛊道具（香蕉皮/拳套/大炮）。
- 砍掉独立 `75s` 限时神蛋计时器与 `10s` 夜晚锁门强踢（昼夜降级为纯光影氛围）。

### 100% 复用并盘活的现有系统
- `Cyber Boots`（速度/跑步机）：两波海啸之间推进更深。
- `Exoskeleton` & `CarryCapacity`：满包抱蛋时抢在海啸拍脸前溜进掩体。
- `Stun Baton`（`[1]` 电击棍）：海啸来袭前在掩体门口把对手拍进大浪截胡捡蛋。
- `Optical Cloak`（`[2]` 隐身斗篷）：触发全服通缉后隐身绕开围追堵截。
- `Quantum Grapple`（`[3]` 抓钩）& `Neon Jetpack`：贪蛋晚 1 秒极限飞进高台掩体。
- **基地与经济底盘**：12 座玩家基地、3s 激光扫描去锈、融合炉、黑市热销、图鉴、重生、6 个 GamePass + 4 个 DevProduct（`SaveMyLoot`、`ShieldExtend`、`ServerLuck2x`、`ShieldBreaker`）。

---

## 2. 核心机制：「海啸 = 威胁 + 发牌员」

全服只需要盯 **1 个核心倒计时胶囊**。每 **`60–75` 秒**（开局首波 `18s`）从 Zone 6 向南席卷一道 `120` stud 高的发光透明能量海啸（提前 `5` 秒巨响与颜色预告）：

**海啸冲过时卷走地上无人拾取的旧蛋，并在浪退后的地面逐区留下一批新蛋。**

### 固定分档浪速（禁止跟随老玩家动态提速）
> **硬约束**：严禁把浪速绑定到最深区老玩家速度，避免 1 名满速老玩家导致全服新手被淹死。采用固定分档浪速，靠颜色提前预告：

| 波次类型 | 浪速 | 刷蛋权重与效果 | 对照现有速度公式（`UpgradeConfig.luau`） |
| :--- | :--- | :--- | :--- |
| **青浪（Aqua Wave）** | `48` stud/s | 清旧蛋并补发常规蛋 | Lv.0 新手冲刺 `23.1` stud/s 可稳进掩体 |
| **紫浪（Void Wave）** | `74` stud/s | 提升 `Epic / Legendary` 权重 | Lv.10 冲刺 `44.9` stud/s 需注意掩体间距 |
| **金浪（Gold Meteor Wave）** | `102` stud/s | 每 `5–6` 波触发 1 次；`5s` 全服警报 + 刷出 `Mythic / Secret / Meteor` 神蛋 + `60s` 全服扫描变异加成（**吸收原常驻 `3.5m` 陨石蛋活动**） | 高速老玩家也要尊重极速金浪与抢蛋时机 |

### 浪退逐区发蛋（零卡顿）
- **禁止一帧全图重建 160 个模型**：紧凑 `1600` stud 地图全图维持 **`55–75` 个活蛋**。
- 随着 `waveZ` 扫过每个区域边界，**逐区清理旧蛋并刷出 `8–12` 个新蛋**，将实例化开销平滑分散到整段海啸行进期内。
- **新手安全线**：海啸在 Zone 1 前段（`Z > -180`）自动消散，12 个新手点位永远安全，新手不会一出门就被浪拍懵。

### 命中惩戒、延迟容错与防霸凌保护
- **宽容掩体判定盒**：服务端掩体 AABB 比肉眼看到的发光掩体模型**外扩 `3.5` stud**（Y 上外扩 `4.0` stud），且以“玩家在掩体内”优先，解决手机 `150–250ms` 网络延迟导致的“明明躲进去了却被拍”差评。
- **分档混合受击与持续水下反馈（均掉 `1` 枚蛋 + `25%` 现金保险 + `SaveMyLoot`）**：
  - **滞留海啸体内**：持续水下滤镜 + 轻度模糊 + 震屏 + 顺浪水流拖拽，玩家无法逆流硬穿浪墙。
  - **青浪（`48` stud/s）**：强力顺浪冲回 + 翻滚（`LinearVelocity` + `PlatformStand` `1.15s`）+ 青色浪涌滤镜/FOV 拉远。
  - **紫浪（`74` stud/s）**：重击冲回 + 更长翻滚（`1.55s` + `2.2s` 减速）+ 紫色浪涌滤镜。
  - **金浪（`102` stud/s）**：**直接淹死 KO**（深金黑屏模糊 + `Health = 0`，白盒内自动重生回白盒安全甲板），同样只掉 `1` 枚遗物并保留 `25%` 保险。
- **电击棍防无限连晕**：保留野外 PvP 拍人进海啸截胡，但命中后赋予目标 **`4` 秒击晕免疫**，防止老玩家守在掩体门口无限电新人。

### 原创「黑市电子悬赏令 · NEON BOUNTY」（无星级、无 1–5 格、无幸运/变异加成）
彻底摒弃 GTA 星级/5 格换皮与“恶名加幸运”的反直觉数值，改用滚动现金悬赏价签与纯现金黑市激励：
- **滚动悬赏池（`$0 → $100K`）**：抱起高稀有/陨石蛋（`Legendary +$600 / Mythic +$2.5K / Secret·Meteor +$8K`，带 `BountyAwarded` 防刷）、偷基地（`+$1.8K`）、电击非通缉玩家（`+$500`）、顶着悬赏在掩体躲过海啸（**`+25%` 滚雪球**，单波上限 `+$2.5K`）。
- **双轨纯现金回报（融合选项 1+2）**：
  - **黑市销赃分成（Street Cut）**：按当前赏金档位提升黑市即时售卖现金（`+5% / +12% / +22% / +35%`），且带货回基地完成扫描可领 **`15%` 悬赏分红**。
  - **安全区洗白套现（`LAUNDER 40%`）**：回到安全区后可随时在右上电子价签一键洗白，套现当前悬赏池的 **`40%`** 并清空通缉与追击无人机。
- **AI 黑市追击无人机 + 天基锁定激光（单人服也有压迫感）**：
  - `$1,500+`（`HOT BOUNTY`）：部署 `1` 架 `26` stud/s 无人机；
  - `$5,000+`（`HIGH TARGET`）：部署 `2` 架 `34` stud/s 无人机 + `170` stud 光柱 + 全服播报 + 每 `8.0s` 天基锁定预警激光；
  - `$15,000+`（`APEX BOUNTY`）：`2` 架 `42` stud/s 极速无人机 + `280` stud 警报光柱 + 每 `5.5s` 天基激光。
  - **公平约束**：无人机止步于安全区边界（`Z <= -12`），进安全区 `8s` 后自动撤离；掩体内不穿墙攻击；`[2] Optical Cloak` 可屏蔽定位让无人机丢失目标；命中不秒杀（掉 1 蛋 + `25%` 保险 + 扣 `20%` 赏金罚款）。
- **PvP 截胡与 KO 清零**：用电击棍击倒通缉目标直接领走 **`100%` 悬赏金**（保留 `4s` 击晕免疫）；被金浪淹死或死亡则未洗白赏金归零。

---

## 3. 地图格局与高光时刻

- **总尺寸**：总长 `~1600` stud、宽 `~220` stud（相较旧版 `3400 × 650` 大幅收束），全图采用**平缓上升的鲜艳轻卡通阶梯视野**，取消深坑断崖与暗黑背景（深渊/虚空区改用高饱和荧光紫、电光青与糖果金）。
- **一眼望穿的吸量视觉**：
  - 站在安全区门口即可看见 1–6 区全貌与 Zone 6 顶上狂转的巨型全息神蛋。
  - 每区设置 `1` 座 `100+` stud 高的夸张巨物地标，并悬挂巨大收益招牌（例如 `$500/s -> $500K/s`）。
- **掩体节奏**：沿主道每 `120–160` stud 布置极显眼的发光**安全掩体（高台 / 防护凹槽）**，越深区掩体越稀疏、蛋越值钱。
- **全服高光通缉**：任何人抱起 `Mythic / Secret / 金浪陨石蛋`，顶部弹出全服警报横幅并在头顶亮起通天彩虹光柱，引导围追堵截与 `Optical Cloak` 反制。
- **单向高速返程滑道（仅限 Zone 6 出发）**：从 Zone 6 抱货可扎入侧边霓虹俯冲滑道高速直冲安全区（超快但出口显眼易被蹲电击棍）；不在中前区铺设滑道，确保中间区回程紧张感。

---

## 4. Roblox 引擎架构设计（`StreamingEnabled = true` 兼容）

当前项目开启了 `workspace.StreamingEnabled = true`，**严禁在服务端推动巨大 3D 海啸模型**。统一采用 **「服务端纯数学 + 客户端本地 60FPS 渲染」**：

### 服务端职责
- **`TsunamiConfig.luau`（单一数据源）**：集中定义 600-stud 白盒轨道参数、波次档位（`Aqua 48 / Void 74 / Gold 102`、`FirstWaveDelay = 18s`、`Cadence = 60–75s`、`Telegraph = 5.0s`）、宽容掩体 AABB 外扩量（`+3.5` XZ / `+4.0` Y-up）与 5 分段配置。
- **`WorldCycleService.luau`**：整合为唯一波次导演，负责 `60–75s` 节拍调度（`FirstWaveDelay = 18s`，`5s` 预告），仅在发波/切换时向全服广播 `(waveType, startTime, startZ, endZ, speed)`。昼夜保留纯光影平滑切换，白盒内跳过 `NightLockdownWall`（Step 2 正式图同步取消 `10s` 锁门踢人）。
- **`PvEGuardService.luau`（保留 `--!native` 与 `GetSummary()`）**：在现有 20Hz 循环中以数学公式 `waveZ = startZ + (workspace:GetServerTimeNow() - startTime) * speed` 计算海啸位置，对照宽容掩体 AABB（视觉盒外扩 `+3.5` XZ / `+4.0` Y-up）判定命中并触发分层海啸惩罚（`Aqua 48` 冲飞翻滚 / `Void 74` 重拍减速 / `Gold 102` 淹死 KO，统一掉落 `1` 件遗物 + `25%` 现金保险 + `SaveMyLoot`），幸存玩家触发 `+25%` 海啸生存悬赏复利。精简冗余小激光。
- **`BountyConfig.luau` / `BountyService.luau`**：原创「黑市电子悬赏令 · NEON BOUNTY」（`$0–$100K` 滚动现金池，无星级/5 格、无幸运/变异加成），通过 `BlackMarketService` 发放 `+5%/+12%/+22%/+35%` 黑市溢价、通过 `CarryAndHatchService` 发放 `15%` 交付分红、安全区 `LAUNDER 40%` 洗钱落袋、`100%` PvP 击杀赏金、10Hz AI `EnforcerDrone` 追击（尊重安全区与宽容掩体）、预告式 `Sky-Lock Laser` 打击与 `Optical Cloak` 雷达干扰。
- **`RelicSpawnerService.luau`**：监听 `waveZ` 经过各区边界，分批清旧蛋并补发 `8–12` 个对应波次权重的新蛋（正式图全图总活蛋 `55–75`），并维护白盒 `BountyAwarded` 防刷标记。
- **`RaidAndGadgetService.luau`**：在 `useStunBaton` 中为被击中玩家增加 **`4` 秒击晕免疫**（防掩体门口连晕霸凌），并接入 `BountyService`（袭击/偷窃增加悬赏、击杀通缉目标领取赏金、隐身斗篷干扰雷达），保持偷基地与单击返还赃物逻辑不变。
- **`CarryAndHatchService.luau`**：野外拾取遗物时授予悬赏（带 `BountyAwarded` 防刷标记），De-Rust 交付后发放 `15%` Delivery Dividend 分红，抱起 `Mythic / Secret / Meteor` 时广播全服通缉横幅并挂载彩虹光柱。

### 客户端职责
- **`VFXAndGuideController.client.luau`**：在 `RenderStepped` 按同一服务器时间戳本地移动 `120` stud 高的半透明发光海啸墙、水花粒子、镜头震动与水声（完全不受 `StreamingEnabled` 限制，低端手机稳 60 帧）；驱动客户端属主 `LinearVelocity` + `PlatformStand` 冲飞/翻滚物理、连续水下色调/模糊/水阻拖拽，以及 `BountyLaserTelegraph`/`BountyLaserStrike`/`BountyDroneHit`/`BountyLaunder`/`BountyClaimed` 特效。
- **`HUDController.client.luau`**：白盒态展示核心波次倒计时胶囊 `TsunamiWavePill` + `ShelterStatusPill` + Studio 调参栏 `ProtoTunerBar`；右上角常驻高对比度电子悬赏价签 `BountyTagCard`（滚动 `$`、排名、无人机/隐身/安全区状态、`+X% BM CUT` 与安全区语境按钮 `LAUNDER 40%`）。

### 不可破坏的工程红线
- 保留 `BaseIncomeService.luau`、`PvEGuardService.luau`、`BlackMarketService.luau` 的 `--!native` 头。
- 保留 `PvEGuardService.GetSummary()`。
- 保留 `GameConfig.GamePasses`（6 个）与 `GameConfig.DevProducts`（4 个：`SaveMyLoot`、`ShieldExtend`、`ServerLuck2x`、`ShieldBreaker`），保持 `SummonMeteor` 移除状态。

---

## 5. 三阶段落地路线图

| 阶段 | 目标 | 交付内容 | 验收标准 |
| :--- | :--- | :--- | :--- |
| **Step 0 · 白盒原型 + 黑市电子悬赏令（✅ 已完成并验收）** | 低成本验证「海啸发牌」核心手感与悬赏闭环 | 独立 `600` stud 白盒跑道（`X=1200`，5 个宽容掩体外扩 `+3.5` XZ / `+4.0` Y-up）+ 固定浪速与节奏（`48 / 74 / 102` stud/s、`60–75s` 间隔、`FirstWaveDelay=18s`、`5s` 预告）+ 分层命中反馈（Aqua 冲飞翻滚 / Void 重拍减速 / Gold 淹死 KO、水下拖曳）+ 掉 `1` 件遗物与 `25%` 现金保险 + 原创 `NEON BOUNTY`（`$0–$100K` 滚动池、Enforcer Drones、Sky-Lock Laser、`LAUNDER 40%`）+ `4s` 击晕免疫 | `rojo build` 退出码 `0`、5 车道射线 `0` 断层、正式 6 区零件数零改动、Playtest `0` 报错/`0` 警告（已全部验收通过） |
| **Step 1 · 1600 stud 六区实景铺装（✅ 已完成并验收，Cloud `v67`）** | 替换白盒，全面落地高饱和轻卡通阶梯 + 防堵门平衡 | `~1600 × 220` 阶梯长廊（东侧 `FunnelWall_East` 与 `Z6_CurbE/RailE` 对称封齐）、6 区主题与 `100+` stud 地标（`ZonePartsTotal=403`）、`ZoneThresholds` 拱门（`floorY+30`）、`Zone6GiantHoloEgg`（`Y=205` 空心发光双环 + 金光柱）、`10` 座宽容掩体、`68` 活蛋（`12` 新手 + `56` 波次蛋）、`7` NPC；**已移除 Zone 6 单向返程滑道**避免出口单点堵门，并落地**电击棍防堵门平衡（方案 2：`Z >= -180` 安全线与 1 区拱门统一、掩体内免电、野外最多掉 1 蛋）**；移除 `SLIM` 警告；新增 `HudRoot` `UIScale` 响应式缩放；退役白盒与传送门 | `ROJO_EXIT=0`、`DISK_CHUTE_HITS=0`、`StudioChuteHits=0`、`FORWARD_REFS=0`、5 车道 `995` 射线 `worst=0.0000`、掩体 `0/10` + 实测 `+3.0/+3.5` 缓冲 `delta=0.0` + 暴露冲回 `+333.7` stud、低端 `Galaxy A06`（`705×338`）`avgMs=16.76 / medianMs=16.56 / p95Ms=22.54 / 59.7 FPS`、`0` 报错/`0` 警告 |
| **Step 2 · 正式图收尾、昼夜纯光影化与全量验收（✅ 已完成并验收，Cloud `v68`）** | 闭环核心波次、纯光影昼夜与移动端 HUD | 移除 `NightLockdownWall` 与旧 `GameConfig.GlobalEvents` 计时器（昼夜改为 `180s/90s` 纯光影氛围，保留 `GlobalEventSync` 服务 `ServerLuck2x` + `GoldBoostEndsAt`）；清理旧隐藏顶栏；修复小屏 `UIScale` 按钮文字截断（`UIKit` `MinTextSize=6` / pad `5px`、`audioMuteBtn 58`、`leftRail 138`、`BOUNTY +$ / DRONES`）；在 `TsunamiWavePill` 展示 `2x LUCK` / `GOLD BOOST!` | `ROJO_EXIT=0`、`worldNightHits=0`、`StudioLockOrConfigHits=0`、昼夜无踢人（`Z=-1465`、`Clock 14.00→19.18→15.07`）、Void 浪 `HeavySlam +226.4` stud、Gold 浪 `DrownKO` + `GOLD BOOST!` + 基地重生（`70` 活蛋）、`LockShield` / `NEON BOUNTY (0→6000→LAUNDER 40%→0)` 通过、`Galaxy A06` 所有按钮清晰无裁切、`0` 报错/`0` 警告 |
