# Next Goal — 目标看板

> 轻量、目标导向的协作看板。写清**要达成什么玩家体验**与**验收标准**即可，不限制具体改哪些文件或实现方式。

---

## 已完成里程碑（截至 PR #41 / `main` `91855d5` + PR #42 分支开发中）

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
- **PR #40（`eb1e011`，含 Biomes 7–16 `d647ff2`）：永久图鉴 + 6 分钟走私船周期事件 + 偷窃追逐补强**
  - **永久遗物图鉴（Collection Index）**：新增 `UnlockedRelics` 与 `CollectionMilestones` 永久存档（向后兼容旧 `Index` 存档，被偷/重生永不清空）；按 `(种类 + 变异词条)` 组合解锁并弹出轻量 `CollectionUnlockToast`；按 `25% / 50% / 75% / 100%` 发放永久收益加成（累计最高 `+0.50x`）与幸运加成；`Panels.luau` 升级为 Galaxy A06 适配的 2 列图鉴面板。
  - **每 6 分钟「Smuggler Overload / 走私船降临」周期事件**：`WorldCycleService` 每 `360s` 触发（前 `15s` 全服轻量预告，持续 `90s`），`RelicSpawnerService` 刷新 3 件明牌保底高稀有遗物，并发放 `2.0x` 收益 / `1.5x` 黑市卖出 / `2.0x` 幸运窗口；HUD 顶部展示 `SmugglerEventPill` 倒计时条。
  - **偷窃搬运追逐机制补强**：抱起赃物瞬间触发 `OwnerRaidAlert` 与 `ALERT` 红蓝闪烁；携赃施加 `0.72x` 无豁免移速惩罚 + `+0.15/件` 负重减速并禁用道具/喷射背包/跳台/Overdrive/主动推击；`[1]`/`[F]` 命中无视免疫精准返还原槽。
- **PR #41（`91855d5`，已合入 `main` 并同步 Studio Edit 17/17 校验通过）：100% 非 PRI 商业化矩阵 + SessionLock 加固 + 私服平衡 + 商店/警报 UI**
  - **SessionLock 防复制加固**：`DataProfileService` 补充 `UpdateAsync` 原子 `ActiveJobId` + `SessionHeartbeat`（兼容 Studio `game.JobId == ""`），45s 心跳续租 + 120s 异常断线接管 + `BindToClose` 安全落盘；新增 `ClaimedStarterPackCash` 防重领标记、`FirstFunnelFlags` 与 50 条 `RecentPurchaseIds` 环形幂等缓存（兼容迁移旧 `Receipts`/`ReceiptOrder`）。
  - **100% 确定性（非 PRI）商业化矩阵**：移除 `LuckScanner` / `SaveMyLoot` / `ShieldExtend` / `ServerLuck2x` / `ShieldBreaker`；重塑为 **7 GamePass**（`StarterPack` / `AutoCollect` / `DoubleCash` / `ExtraCarry` / `InstantDeRust` / `VIP` / `RaidUtility`）+ **4 DevProduct**（`GlobalDoubleCash` / `SummonSmuggler` / `EmergencyShield` / `KeepRelics`），全部 `IsRandomItem = false`、占位 `Id = 0` 严格拦截（绝不调用 `UserOwnsGamePassAsync(uid, 0)`）。
  - **私服防空城平衡**：检测 `game.PrivateServerId ~= ""` 自动关闭 Smuggler Overload 周期刷新与倍率，并在 `SummonSmuggler` 购买前拦截提示防止玩家白花钱。
  - **商店 UI、防挫败快捷入口与漏斗埋点**：`Panels.luau` 重构为「PASSES (7) / BOOSTS (4)」两栏确定性商店（Galaxy A06 友好、0 新增光源/粒子）；`HarborAlertBanner` 为房主偷家/破窗警报增加 `LOCK SHIELD 39 R$` 快捷按钮；淘汰保货弹窗改为 5s 倒计时 `KEEP RELICS (49 R$)`；补齐 `FirstRaidOrBreach`、`FirstRebirth`、`FirstPurchase` 漏斗埋点。
- **PR #42（分支 `feat/ui-mobile-polish-hud`，待审核未合并）：移动端 HUD 精简 + 90/8/2 科幻暗底霓虹换肤 + 单一横幅与触控自适应**
  - **清空左下摇杆区**：取消 7 连竖排左栏，左上偏高处仅保留 3 个高频紧凑入口（`SHOP` / `INDEX` / `REWARDS`）；`UPGRADES` / `MARKET` / `FORGE` / `REBIRTH` 收拢至 `MENU` 整合弹窗（顶部 4 Tab 切换，保留全部快捷键）；`SFX` 移至右上角紧凑按钮位。
  - **顶部单一横幅与零程序员坐标**：合并重复波次倒计时预告并过滤服务端 5s 重复 Toast；移除 `"SAFE SECTOR (Z >= -180)"`，改为 `SAFE HARBOR` / 区域名称 2.5s 瞬态徽章（波次期间才常驻告警）；协调 `ZoneBadge` / `SmugglerEventPill` / `HarborAlertBanner` / `ToastStack` 垂直堆叠零重叠。
  - **手机触控与 PC 键位自适应**：检测 `TouchEnabled` / `PreferredInput`，手机端隐藏 `[1]/[2]/[3]/[L]/[G]/[F]` 前缀并放大触控热区，`LOCK` 与 `SHOVE` 排布至右下拇指舒适区；`ProtoTunerBar` 严格仅在 `RunService:IsStudio()` 下渲染。
  - **统一 90/8/2 科幻黑市 UI 皮肤**：`UIKit`/`Panels`/`HUDController` 全量升级为深蓝黑半透明底 + 细霓虹功能色描边 + 高对比字体（0 新增光源/粒子/Glass）。

*(历史验收明细与技术红线见 `docs/handoff.md`，v2.0 玩法定稿见 `docs/v2-tsunami-redesign.md`。)*

---

## 当前目标（Current Goal）

### P0：审核并合并 PR #42，随后同步 Studio（含手机模拟器）验收并执行上线配置
- **要达成什么效果 / 玩家体验**
  - 完成 PR #42 移动端 HUD 精简、90/8/2 科幻暗底霓虹换肤与触控自适应代码审阅并合入 `main`，同步到 Studio 验证手机端与 PC 端双形态布局无重叠。
- **验收标准（Acceptance Criteria）**
  - [ ] 审阅并合并 PR #42（`feat/ui-mobile-polish-hud` → `main`）。
  - [ ] 在 Studio PC + 手机模拟器实测：左下角摇杆区 100% 留白、`SHOP/INDEX/REWARDS` 与 `MENU` 4-Tab 整合窗、顶部单一波次横幅无重复 Toast、`SAFE HARBOR`/区域名 2.5s 自动收起、手机端无 `[1]/[2]/[3]/[L]` 且右下 `LOCK`/`SHOVE` 不挡跳跃键、统一 90/8/2 暗底霓虹质感。
  - [ ] 在 Creator Hub 创建并回填 7 Pass / 4 Product 真实 ID，设置 `Maximum Visitor Count = 8` 与 Avatar 锁死 `R15`，最后手动 **Alt+P Save / Publish 到 Roblox 云端**。

### P1：双人联机 / 手机真机实测与上线前配置核对
- **要达成什么效果 / 玩家体验**
  - 在双人联机与真实中低端安卓机（如 Galaxy A06）下实测帧率与小屏 HUD 布局，并核齐上线前商业化与留存配置。
- **验收标准（Acceptance Criteria）**
  - [ ] Galaxy A06 真机实测：60 FPS 帧率红线、2 列图鉴面板滑动与剪影可读性、`SmugglerEventPill` 与 `HarborAlertBanner`/`ToastStack` 避让、以及追窃 `INTERCEPT` 按钮手感。
  - [ ] 核对 **商业化与留存上线清单**（`README.md`：API Services、RTBF key、7 GamePass 与 4 DevProduct 正式 ID、6 分钟事件与波次节奏留存数据）。

---

## 可选备忘（Backlog）
- 上传专属拾蛋、EMP 推击、破窗、图鉴解锁与走私船到达音效，替换 `AudioConfig.luau` 中的复用 Asset ID。
- 逐步拆分 `VFXAndGuideController.client.luau`（2,563 行）、`PvEGuardService.luau`（1,994 行）与 `HUDController.client.luau`（1,789 行）。
