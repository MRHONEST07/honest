# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #28 / `main` `cfd777c`）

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

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

### P0：Studio 侧场景对齐与 v79 脚本回流 Git
- **要达成什么效果 / 玩家体验**
  - 让 Studio 场景静态美术、标牌文案与 `main` 最新 EMP 扫描/黑市基调完全一致，并将 Cloud `v79` 侧改动干净回流到 Git，确保代码与场景零漂移。
- **验收标准（Acceptance Criteria）**
  - [ ] 完成 **Studio 侧屏蔽舱（Signal Shield）白模改造**，并给 10 座掩体的 `ShelterSign` 统一打上 `CollectionService` Tag（后续可移除代码中的按名回退）。
  - [ ] 对齐 **Studio 静态标牌文案**（清除旧的 "egg / wave / safe shelter" 静态文字，与 EMP Sweep / Signal Shield / Contraband 保持一致）。
  - [ ] 完成 **`v79` 脚本回流 Git** 并同步更新 `docs/handoff.md`，确保 `rojo build default.project.json -o _verify.rbxl` 编译通过且无多余临时文件。

### P1：真机与多人联机验收（兼修 HUD/标牌细节）
- **要达成什么效果 / 玩家体验**
  - 在真实中低端安卓机（如 Galaxy A06）与多人联机下跑通完整闭环，同时顺手收掉 PR #26–#28 体检中标记的轻量体验优化项。
- **验收标准（Acceptance Criteria）**
  - [ ] 真机实测 `ClientEMPSweepWall`、`RelicPickup` 震屏/爆环与去蛋化长文案（如 `! EXPOSED TO SCAN — SEEK SHIELD !`）清晰不遮挡，帧率稳定、0 Lua 报错。
  - [ ] 视实测效果调整：`ShelterSign` 穿墙/重叠参数（`AlwaysOnTop`、`MaxDistance`、`Size`）、`LeftNavRail` 紧凑模式单键高度（`21.7px → 26–28px`）、`TsunamiBannerOverlay` 与打开中弹窗的层级避让。
  - [ ] 核对上线前配置清单（`README.md`：API Services、RTBF key、6 GamePass 与 4 DevProduct 正式 ID）。

---

## 可选备忘（Backlog）
- 上传专属拾蛋音效并替换 `AudioConfig.luau` 中 `RelicPickup` 暂复用的 `SwishAction` Asset ID。
- 逐步拆分 `VFXAndGuideController.client.luau`（1,763 行），修正 `PvEGuardService.luau` 过时头部注释。
