# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #39 / `main` `908948e` + PR #40 分支开发中）

- **v2.0 核心重构与场景打磨（PR #21–#23，Cloud `v66`–`v75`）**
  - 完成 1,600-stud 6 区霓虹阶梯长廊、固定分档波次与 `Neon Bounty` 电子通缉。
  - 拆分独立 `RelicPickup` 音效键、拓宽 `SafeAvenue` 中央入口并完成 Galaxy A06 HUD 数学审计（PR #23，`8eeaa57`）。
- **AI 协作文档与多设备自适应 HUD / EMP 扫描墙（PR #24–#33，`f014e6b`–`34478e7`）**
  - 建立协作文档、`CoreUISafeInsets` + 逆缩放 HUD、暗底霓虹 `ClientEMPSweepWall`（`72 / 96 / 126 studs` 前前沿 1:1 对齐）、`PvEGuardService` 防穿模与 Cloud `v79` 离散刷点回流。
- **PR #34–#35（`9b88578`–`2596420`）：6 座圆形能量穹顶、动态容量过载与 EMP 推击 PvP**
  - 将 10 座方形棚子重构为 6 座圆形能量穹顶（`Radius=8.0` / `Height=12.8`），按波次动态容量（`Aqua=3/2.5s`、`Void=2/2.2s`、`Gold=1/2.0s`），接入 `ShelterStateSync` 与服务端权威 EMP 推击 PvP。
- **PR #36–#37（`9788a51`–`7b165c0`）：Zone 6 Boss 活跃状态机与专属领地**
  - 重构 Zone 6 `SingularityOverlordBoss` 活跃状态机、可靠 AoE 重击与零 `AnimationId` 程序化动画；移除 Zone 6 巡逻守卫，使 5 名巡逻守卫覆盖 Zone 1–5、Boss 独占 Zone 6。
- **PR #38（`4d79246`）：180° 半圆港湾本地空间重构与 2F 破窗机制**
  - 将 `BaseService` / `BaseIncomeService` / `CarryAndHatchService` / `MovementAuthorityService` / `ProgressionService` / `RaidAndGadgetService` / `RelicSpawnerService` 全量重构为动态 N 座基地与本地空间旋转安全（对齐 **8 座半圆港湾 + `SmoothPlastic`** 场景布局）。
  - 新增 2F 压力破窗 `BreachWindow_2F`（业主快速通行 / 盗贼破窗触发 `4s` 红黄高亮追踪 + 15s 自动复原）。
- **PR #39（`908948e`）：屋顶状态灯带、3 分钟新手盾与抢劫/破窗警报**
  - 新增轻量客户端 `HarborRoofStripController.client.luau`（0 光源、0 粒子），按 `HarborVisualState` 切换 `AVAILABLE`/`UNLOCKED`/`SHIELDED`/`ALERT` 红蓝闪烁。
  - 将新手保护盾提升至 **3 分钟（`180s`）** 并加入 30s 倒计时预警；新增高价值偷窃与 2F 破窗全局 `HarborAlertBanner`。
- **PR #40（分支 `feat/codex-cycle-raid-chase`，待审核未合并）：永久图鉴 + 6 分钟走私船周期事件 + 偷窃追逐补强**
  - **永久遗物图鉴（Collection Index）**：新增 `UnlockedRelics` 与 `CollectionMilestones` 永久存档（向后兼容旧 `Index` 存档，被偷/重生永不清空）；按 `(种类 + 变异词条)` 组合解锁并弹出轻量 `CollectionUnlockToast`；按 `25% / 50% / 75% / 100%` 发放永久收益加成（累计最高 `+0.50x`）与幸运加成；`Panels.luau` 升级为 Galaxy A06 适配的 2 列图鉴面板（进度条、里程碑徽标、稀有度筛选、未解锁剪影）。
  - **每 6 分钟「Smuggler Overload / 走私船降临」周期事件**：`WorldCycleService` 每 `360s` 触发（前 `15s` 全服轻量预告，持续 `90s`），`RelicSpawnerService` 刷新 3 件明牌保底高稀有遗物（`Zone1` Legendary / `Zone2` Mythic / `Zone3` 70% Mythic · 30% Secret，0 光源、0 额外粒子），并发放 `2.0x` 收益 / `1.5x` 黑市卖出 / `2.0x` 幸运窗口；HUD 顶部展示 `SmugglerEventPill` 倒计时条。
  - **偷窃搬运追逐机制补强**：抱起赃物瞬间立即向房主弹窗报警（`OwnerRaidAlert`）并触发目标基地 `ALERT` 红蓝闪烁；携赃施加 `0.72x` 无豁免移速惩罚 + `+0.15/件` 负重减速，并全面禁用攻击/位移道具、喷射背包、跳台、Overdrive 加速与主动推击；房主或路人近战/推击命中（`[1]` 电击棍或 `[F]`/`INTERCEPT` 双模式推击）立即无视免疫把赃物安全传回原金库对应槽位并给予拦截者清晰反馈。

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

### P0：审核并合并 PR #40，随后在 Studio 同步实测并手动 Save / Publish
- **要达成什么效果 / 玩家体验**
  - 完成 PR #40 代码审阅与合并，在本地 Studio（8 座半圆港湾 + `SmoothPlastic` 场景）中同步最新脚本并做完整冒烟与双人联机验证。
- **验收标准（Acceptance Criteria）**
  - [ ] 审阅并合并 PR #40（`feat/codex-cycle-raid-chase` → `main`）。
  - [ ] Studio 同步实测：**永久图鉴**（去锈解锁弹窗、被偷/重生保留、25/50/75/100% 加成）、**6 分钟周期事件**（Studio `SMUGGLER 5s` 调试触发、预告/明牌高稀有掉落/2x 收益/1.5x 卖出）、**偷窃追逐闭环**（红蓝 `ALERT`、携赃减速禁用道具/喷射背包、路人/房主 `[1]`/`[F]` 拦截瞬返原槽）。
  - [ ] 肉眼确认 8 座半圆港湾（`SmoothPlastic`）+ 屋顶霓虹灯带 + 6 座圆形穹顶视觉后，由人工 **手动 Save / Publish 到 Roblox 云端**。

### P1：双人联机 / 手机真机实测与上线前配置核对
- **要达成什么效果 / 玩家体验**
  - 在双人联机与真实中低端安卓机（如 Galaxy A06）下实测帧率与小屏 HUD 布局，并核齐上线前商业化与留存配置。
- **验收标准（Acceptance Criteria）**
  - [ ] Galaxy A06 真机实测：60 FPS 帧率红线、2 列图鉴面板滑动与剪影可读性、`SmugglerEventPill` 与 `HarborAlertBanner`/`ToastStack` 避让、以及追窃 `INTERCEPT` 按钮手感。
  - [ ] 核对 **商业化与留存上线清单**（`README.md`：API Services、RTBF key、6 GamePass 与 4 DevProduct 正式 ID、6 分钟事件与波次节奏留存数据）。

---

## 可选备忘（Backlog）
- 上传专属拾蛋、EMP 推击、破窗、图鉴解锁与走私船到达音效，替换 `AudioConfig.luau` 中的复用 Asset ID。
- 逐步拆分 `VFXAndGuideController.client.luau`（2,537 行）、`PvEGuardService.luau`（1,583 行）与 `HUDController.client.luau`（1,394 行）。
