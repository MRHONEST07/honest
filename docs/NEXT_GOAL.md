# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #34 / `main` `9b88578`）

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
- **PR #33（`34478e7`）：PR #30–#32 文档同步**
  - 同步 `docs/CODEBASE_MAP.md`、`docs/NEXT_GOAL.md` 与 `docs/handoff.md`。
- **PR #34（`9b88578`）：6 座圆形能量穹顶、动态容量过载与 EMP 推击 PvP**
  - 涉及 10 个核心脚本（+701 / -153），将 10 座方形棚子重构为 6 座圆形能量穹顶（每区 1 座，`Radius=8.0` / 直径 16 / `Height=12.8`，取消 +3.5 隐藏缓冲；`Shelter_Z1_A (0, 0.90, -250)`、`Shelter_Z2_B (0, 8.90, -595)`、`Shelter_Z3_A (-54, 22.90, -720)` 保留冷钢高台斜坡、`Shelter_Z4_A (0, 24.90, -990)`、`Shelter_Z5_A (-68, 32.90, -1150)`、`Shelter_Z6_A (-56, 42.90, -1460)`）。
  - 按波次动态容量与过载宽限：`Aqua = 3 人（2.5s）`、`Void = 2 人（2.2s）`、`Gold = 1 人（2.0s）`；`StatusRing` 三态（`≤1` 人 `SAFE` 青、`2..maxSafe` `CONTESTED` 琥珀不断盾、`>maxSafe` `OVERLOAD` 红闪倒计时且回落按比例回退）+ 归零 `DISABLED` 失效 `2.0s`。
  - 服务端权威 EMP 推击 PvP（`Telegraph`/`Active` 且距穹顶 `≤9.5` 可用）：单体最近目标（`≤9 studs`），沿圆心向外击退 18–22 studs（`KnockbackSpeed=62`、`KnockbackY=4.0`、`MovementAuthorityService` `1.0s` 位移放行，不掉落违禁品）；冷却为施法者 `0.8s`（未命中 `0.35s`）、同目标独立 `4.0s`、被推者免连击 `0.8s`；PC 为 `F` 键（`InputController`），手机端为右下角独立 `EMPShoveButton`。
- **Studio Edit 侧收口（已完成 Playtest 冒烟验证，待手动 Save / Publish 到 Roblox 云端）**
  - 10 个核心脚本已精准同步至本地 Studio Edit 并通过 `29/29 loadstring` 编译校验；
  - 已用拉高版 `ShieldDomePreview`（`Transparency = 0.30`）替换全图 6 座正式穹顶，旧 10 座棚子与临时预览已全部删除，6/6 `ShelterSign` & `StatusRing` 动态接管；
  - Playtest 冒烟验证 0 报错 / 0 警告（68 件遗物零入圈、6 守卫 + 1 Boss 正常）；
  - **本地 Edit 已完成 6 座正式穹顶替换与冒烟验证，待手动 Save / Publish 到 Roblox 云端**（不写死版本号）。

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

### P0：Studio 肉眼确认 6 座穹顶并手动 Save / Publish 至 Roblox 云端
- **要达成什么效果 / 玩家体验**
  - 在 Studio 肉眼确认 6 座正式圆形能量穹顶与 Z3 高台斜坡视觉后，手动保存/发布至 Roblox 云端，并持续打磨剩余黑市/地标全息材质。
- **验收标准（Acceptance Criteria）**
  - [ ] 在 Studio 肉眼确认 6 座正式穹顶（含 `Transparency = 0.30` 与 Z3 冷钢高台斜坡）后，**手动 Save / Publish 到 Roblox 云端**。
  - [ ] 推进剩余黑市/核心地标全息与材质替换，保持移动端 60 FPS 与 `CanTouch`/`CanQuery` 预算。
  - [ ] 视需要清理 `VFXAndGuideController.client.luau` 中已不再必要的 `ShelterSign` 按名回退监听。

### P1：双人联机 / 手机真机实测与上线前配置核对
- **要达成什么效果 / 玩家体验**
  - 在双人联机与真实中低端安卓机（如 Galaxy A06）下实测圆形穹顶过载与 EMP 推击 PvP 闭环，收掉小屏 HUD 体验细节，并核齐上线前商业化与留存配置。
- **验收标准（Acceptance Criteria）**
  - [ ] 双人/手机真机实测：EMP 推击手感（18–22 studs 击退）、同目标 `4.0s` 独立 CD、`Gold` 波次 1 人上限过载与 `2.0s` 失效、以及 Galaxy A06 小屏 `EMPShoveButton` 按钮体验，帧率稳定、0 Lua 报错。
  - [ ] 视实测效果调整：`ShelterSign` 参数（`AlwaysOnTop`、`MaxDistance`、`Size`）、`LeftNavRail` 紧凑模式单键高度（`21.7px → 26–28px`）、`TsunamiBannerOverlay` 与打开中弹窗的层级避让。
  - [ ] 核对 **商业化与留存上线清单**（`README.md`：API Services、RTBF key、6 GamePass 与 4 DevProduct 正式 ID、波次节奏与新手/奖励留存调优）。

---

## 可选备忘（Backlog）
- 上传专属拾蛋音效与 EMP 推击音效，分别替换 `AudioConfig.luau` 中 `RelicPickup`（暂复用 `SwishAction`）与 `EMPShove`（暂复用 `ImpactHit`）的 Asset ID。
- 逐步拆分 `VFXAndGuideController.client.luau`（2,011 行），修正 `PvEGuardService.luau` 过时头部注释（仍写 `18 total + 3 Bosses`）。
