# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #32 / `main` `1c2ddbf`）

- **v2.0 核心重构与场景打磨（PR #21–#23，Cloud `v66`–`v75`）**
  - 完成 1,600-stud 6 区霓虹阶梯长廊、10 座宽容掩体、顶层神蛋地标、固定分档波次与 `Neon Bounty` 电子通缉。
  - 拆分独立 `RelicPickup` 音效键、拓宽 `SafeAvenue` 中央入口并完成 Galaxy A06 HUD 数学审计（PR #23，`8eeaa57`）。
- **AI 协作文档与忽略规则（PR #24–#25，`f014e6b`、`2e7c42d`）**
  - 建立 `AGENTS.md`、`.aiignore` / `.cursorignore`、`docs/CODEBASE_MAP.md`、`docs/VIBE_GUIDE.md`、`docs/ASSET_RESOURCES.md` 与本看板。
- **拾取反馈与低视角标牌打磨（PR #26，`c1a3c68`）**
  - 收紧 `RelicPickup` 音画节奏（`1.28x` / `0.18–0.25s` `Exponential` Out）并加入轻度微震屏（`Trauma 0.08–0.15`）。
  - 为 `ShelterSign` 引入 `CollectionService` Tag 优先样式化（含按名回退与暗底霓虹描边）。
- **多设备自适应 HUD（PR #27，`76cd789`）**
  - `AbyssStealHUD` 接入 `CoreUISafeInsets` + `hudRoot` 逆缩放，全量改用 `Scale/AnchorPoint` 布局；紧凑屏（`safeH < 460`）切换 2 列左栏。
  - 拆出独立 `TsunamiBannerOverlay`（`DisplayOrder = 16`），补全 `Panels.luau` 换行与 `UIKit.luau` 字号约束。
- **黑市 EMP 清场扫描墙换皮与去蛋化文案（PR #28，`cfd777c`）**
  - 将客户端扫描墙改造为 90/8/2 暗底霓虹 **`ClientEMPSweepWall`**（哑光 `SmoothPlastic` 暗芯 + `ForceField` 网格 + 3 条扫动激光 + `EMPStatic` 粒子）。
  - 统一 3 档扫描命名/配色（`EMP SWEEP` / `BLACKOUT PURGE` / `OVERDRIVE SCAN`）与 Signal Shield / Contraband 去蛋化玩家侧文案。

- **文档同步与脚本防穿模 / EMP 墙厚度 / v79 回流（PR #29–#32，`e5a43b2`–`1c2ddbf`）**
  - **PR #29（`e5a43b2`）**：同步 PR #26–#28 后的 `CODEBASE_MAP` 与 `NEXT_GOAL`。
  - **PR #30（`aaa5d37`）**：`PvEGuardService` 防穿模修复——接入 `Spherecast` 水平滑墙碰撞、掩体 AABB 绕行/推出校验，并校准守卫悬停净空与 Boss 轨道高度（`BOSS_HOME_POS=(0,42,-1502)`、`BOSS_ORBIT_RADIUS=28`）。
  - **PR #31（`145439e`）**：EMP 清场扫描墙按档位加厚至 **`72 / 96 / 126 studs`**（`HitHalfFront=12`，`HitHalfBack=60/84/114`），新增 `TsunamiConfig.GetWaveHalfExtents`，实现 `ClientEMPSweepWall` 视觉与服务端命中区前后沿 1:1 对齐。
  - **PR #32（`1c2ddbf`）**：完整回流 Cloud `v79` `RelicSpawnerService` 10 项刷点改动（模块级单例 RNG/查询参数、Billboard 视距 `200/115/85`、随机 Y 朝向、射线+`4.8×3.0×4.8` 净空校验、4 列抖动分层网格三段式离散刷点、新手点随机化与掉落物避让），同时保留 PR #28 去蛋化文案。
- **Studio Edit 侧收口（已完成 Playtest 冒烟验证，待手动 Save/Publish 至云端）**
  - **29/29 脚本完全对齐 `main`（`1c2ddbf`）**：补齐 `RelicSpawnerService`、`BountyService`、`RaidAndGadgetService`，全部 29 个脚本通过 `loadstring` 语法检查，消除 v79 分叉与运行时逻辑漂移。
  - **10 座掩体 `ShelterSign` Tag 与 11 块静态标牌对齐**：`Shelter_Z1_A`–`Shelter_Z6_A` 全部打上 `CollectionService` `"ShelterSign"` Tag（Playtest 验证 10/10 动态接管）；S1/S4/S7 主标题改为 `SIGNAL SHIELD`，10 座副标题改为 `EMP-SHIELDED (+3.5m BUFFER)`；`SafeAvenue` 入口 `WorldSign` 改为 `CONTRABAND & RELIC ZONE`（`AbyssFusionForge` 与 `RebirthPortal` 标牌保持不变）。
  - **Playtest 冒烟结果**：0 报错 / 0 警告；刷出 68 件遗物（12 新手 `MaxDistance=115` + 56 常规 `MaxDistance=85`，68/68 随机 Y 朝向），无旧 `WAVE-SAFE` / `SAFE SHELTER` / `EGG & RELIC` / `METEOR EGG` 残留。

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

### P0：剩余场景白模升级 / 全息替换（及云端发布）
- **要达成什么效果 / 玩家体验**
  - 将本地已验证通过的 Studio Edit 收口结果保存/发布至 Roblox 云端，并继续推进 Signal Shield 屏蔽舱白模美化及关键场景装置的全息/材质升级，消除临时白模感。
- **验收标准（Acceptance Criteria）**
  - [ ] 将当前 Studio Edit 收口结果（29 脚本对齐 + 10 个 `ShelterSign` Tag + 11 块静态标牌）**保存并发布至 Roblox 云端**。
  - [ ] 完成 **Signal Shield 屏蔽舱白模升级** 及剩余核心地标/终端全息与材质替换，保持移动端 60 FPS 与 `CanTouch`/`CanQuery` 预算。
  - [ ] 视需要清理 `VFXAndGuideController.client.luau` 中已不再必要的 `ShelterSign` 按名回退监听。

### P1：真机与多人联机验收 + 商业化与留存配置核对
- **要达成什么效果 / 玩家体验**
  - 在真实中低端安卓机（如 Galaxy A06）与多人联机下跑通完整闭环，收掉 HUD/标牌轻量体验问题，并核齐上线前商业化与留存配置。
- **验收标准（Acceptance Criteria）**
  - [ ] 真机与多人联机实测 `ClientEMPSweepWall`（72/96/126 studs 厚度与前后沿对齐）、v79 有机离散刷点、`RelicPickup` 震屏/爆环与去蛋化长文案清晰不遮挡，帧率稳定、0 Lua 报错。
  - [ ] 视实测效果调整：`ShelterSign` 参数（`AlwaysOnTop`、`MaxDistance`、`Size`）、`LeftNavRail` 紧凑模式单键高度（`21.7px → 26–28px`）、`TsunamiBannerOverlay` 与打开中弹窗的层级避让。
  - [ ] 核对 **商业化与留存上线清单**（`README.md`：API Services、RTBF key、6 GamePass 与 4 DevProduct 正式 ID、波次节奏与新手/奖励留存调优）。

---

## 可选备忘（Backlog）
- 上传专属拾蛋音效并替换 `AudioConfig.luau` 中 `RelicPickup` 暂复用的 `SwishAction` Asset ID。
- 逐步拆分 `VFXAndGuideController.client.luau`（1,828 行），修正 `PvEGuardService.luau` 过时头部注释（仍写 `18 total + 3 Bosses`）。
