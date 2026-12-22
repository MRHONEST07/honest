# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #23 / `main` `8eeaa57`）

- **v2.0「海啸发牌」核心重构（PR #21，`666dcec` / Cloud `v66`–`v68`）**
  - 重建 1,600-stud 6 区霓虹阶梯长廊、10 座宽容掩体、顶层旋转神蛋地标与新手安全线（`Z >= -180`）。
  - 落地固定分档浪速海啸发牌机制（Aqua `48` / Void `74` / Gold `102` stud/s）、`Neon Bounty` 电子通缉、纯光影昼夜氛围、移动端自适应 HUD 及电击棍防蹲点平衡。
- **场景视觉与 0–30s 新手体验打磨（PR #22，`2e3c08b` / Cloud `v72`–`v73`）**
  - 完成 6 区地标与 10 座掩体装饰升级、统一高对比霓虹绿掩体标识，移位排行榜以清空出生点望穿全图的视线。
  - 优化 3D 新手引导光束、海啸边缘脉冲与震屏 VFX、悬赏标签防遮挡尺寸，完成 18 条音效混音/冷却与拾蛋音效回归（Playtest 0 Lua 报错，约 `56.5 FPS`）。
- **AI 协作文档体系与忽略规则上线（PR #24，`f014e6b`）**
  - 新增 `AGENTS.md`、`docs/CODEBASE_MAP.md`、`docs/NEXT_GOAL.md`、`docs/VIBE_GUIDE.md`、`docs/ASSET_RESOURCES.md`、`.aiignore` 与 `.cursorignore`，并清理已应用的 `chore-ai-docs-setup.patch`。
- **独立 `RelicPickup` 音画反馈与 `SafeAvenue` 构图打磨（PR #23，`8eeaa57` / Cloud `v75`）**
  - 拆分 `RelicPickup` 独立音效键（`GameAudio=19`，暂复用 `SwishAction` 同源 `rbxassetid://87663626769514`、`1.18x/0.48`）与 4 档稀有度分色爆发 VFX；`OnboardingSync` `step==2` 增加 `0.45s` 防双弹去重；引导环新增 `currentGuideRingY` 高度平滑插值。
  - 拓宽 `SafeAvenue` 中央入口（`FrontierPylon_0` 与 `PylonRing` 移至 `(-42,*,0)` 并补 `(+42,*,0)` 对称无碰撞装饰柱），锚定 `WorldSign`（`Y=18.5`）并调整 `GlobalLeaderboardBoard` 至 `(-11.8, 6.5, 5.0)`（10 射线全通，`PR22_Polish=160`）。
  - 回归验证通过：Playtest `0` Lua 报错 / `0` 警告、`60.0 FPS`（`avgMs=16.66`，`p95Ms=19.59`），Galaxy A06 `800×360` HUD 数学审计无裁剪/重叠，`RelicPickup` 端到端触发及衰减零泄漏（`leaksAfterDecay=0`）。

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

> 每次开启新迭代前，直接在此更新目标即可。

### P0：真机与多人端到端发布前验收 + 补看 `RelicPickup` 实机视觉
- **目标体验**：确保线上发布版在低端安卓真机（如 Galaxy A06 `800×360`）与多人同服并发场景下画面、操作、性能与防作弊链路稳定可靠，并确认 PR #23 新增 `RelicPickup` 爆发特效的实机观感清晰且不糊屏。
- **验收标准（Acceptance Criteria）**：
  - [ ] 在 Galaxy A06（或同级低端安卓机）与 PC 端完成完整核心循环实机验证（出生 → 拾蛋 → 去锈/放展台 → 躲浪 → 黑市/悬赏），HUD 无遮挡/裁剪，帧率与触控手感达标。
  - [ ] 完成多人同服联机验收（偷蛋/护盾/电击棍防蹲点/悬赏结算/存档读写无冲突与复制漏洞）。
  - [ ] 刷新 Studio GPU 视口后补截并核验 `RelicPickup`（`Common`/`Rare`/`Epic`/`Legendary`）实机爆发画面，确认光晕、配色与颗粒衰减无异常（补齐 PR #23 截图瞬态 `#17171C` 黑屏留下的视觉确认项）。
  - [ ] Playtest 无新增 Lua 报错/警告。

### P1：拾蛋音效/节奏微调与低视角掩体标牌可读性打磨
- **目标体验**：让常规拾蛋反馈与 `SwishAction` 动作音效听感区分更鲜明、节奏利落，同时提升玩家贴地/低视角冲刺时对安全掩体标牌（`ShelterSign`）的快速识别率，并按实测微调海啸波次节奏。
- **验收标准（Acceptance Criteria）**：
  - [ ] 评估是否将 `AudioConfig.Cues.RelicPickup` 从暂复用的 `SwishAction` 音源（`rbxassetid://87663626769514`）替换为独立上传的清脆拾蛋采样（保持 `11`→`12` 个唯一 ID 均经实测可加载、峰值音量不超过移动端安全上限 `0.68`），并校核连续拾蛋时的音高抖动与冷却节奏。
  - [ ] 在低视角（如 `y=10`）下实测 `10` 座掩体的 `ShelterSign` 高度与朝向，必要时微调偏移确保不挡视线且在奔跑中一眼可读。
  - [ ] `rojo build default.project.json -o _verify.rbxl` 编译通过（验证后清理临时文件），分支可干净合入 `main`。

---

## 可选备忘（Backlog）
- 视线上玩家留存与实测数据持续微调三档海啸波次节奏与收益曲线。
- 按 `docs/CODEBASE_MAP.md` 逐步将 10 个脚本中的硬编码 `workspace.World` 路径迁移至 `CollectionService` Tag，并按子模块拆分 `VFXAndGuideController.client.luau`（`1,633` 行）。
- 顺手修正 `PvEGuardService.luau` 首行过时注释（`18 total + 3 Bosses` → v2.0 实际 `6` 守卫 + `1` Boss）。
