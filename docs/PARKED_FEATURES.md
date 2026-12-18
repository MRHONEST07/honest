# 废案与暂存功能归档（Parked Features Archive）

> **归档日期：** 2026-12-18（基线 `main @ d6ce055`，Studio v14）  
> **说明：** 以下功能在本轮“简单易上手 + 高上瘾 + 代码精简”重构中被确认先行裁减，统一归档于此。未来若游戏进入长线运营或扩展期需要重启，可直接按下方标注的源码位置与已知坑点恢复。

---

## 1. 黑市匿名拍卖行 + AI 假竞价系统
- **原位置：** `src/ServerScriptService/Services/BlackMarketService.luau`（拍卖相关逻辑，约 330 行）、`src/StarterPlayer/StarterPlayerScripts/HUD/MarketForgePanels.luau:29-44`
- **原设计：** 全服单槽位 60 秒匿名拍卖，允许 80%–200% 定价、5%–12% 阶梯抽税、AI 托底出价（85%–115%）、10 分钟同对/同物防倒卖冷却，以及 `MemoryStoreService` 跨服热卖同步。
- **裁减原因：**
  1. 一键秒卖通常给 100%+，而 AI 出价扣税后常常不如直接一键卖划算，玩家体验反而迷惑；
  2. 单服只能拍 1 件，活跃度不足时体验近似伪拍卖；
  3. 拍卖托管在服务器内存，存在严重 P0 风险。
- **当前替代方案：** 保留 **15 分钟刷新热卖倍率清单 + 一键秒卖**；热卖清单用 `Random.new(os.time() // 900)` 确定性生成，无需 `MemoryStore` 即可全服一致。
- **若未来重启必须补齐的修复：**
  - `PlayerRemoving` 与 `BindToClose` 时自动流拍并退还卖家遗物 / 退还出价人托管金币；
  - `HandleListAuction` / `HandlePlaceBid` 补充 `typeof == "number"`、`NaN`/`Inf` 拦截以及 `now < EndsAt` 截止校验；
  - 定期清理 `pairCooldowns` 与 `itemCooldowns` 避免内存无限增长；
  - 调整拍卖收益使其在玩家间竞价时明显优于一键秒卖。

---

## 2. 第二货币 `Abyss Scrap` + 熔炉 10 次保底条 + 碎片合成
- **原位置：** `src/ReplicatedStorage/Config/GameConfig.luau:9, 43-49`（`ScrapCompensationRate = 0.25`、`PityThreshold = 10`、`ScrapCraftCost = 250`）、`src/ServerScriptService/Services/ProgressionService.luau:104-172`
- **原设计：** 死亡/被抢按遗物价值 25% 赔付 `Abyss Scrap`；攒够 250 Scrap 可合成 1 个带变异的 Rare/Epic/Legendary 遗物；每融合 10 次触发保底必出高阶变异。
- **裁减原因：** 存在 `Coins`、`Abyss Scrap`、`LuckBoost` 三套数值体系，新手不易理解 Scrap 用途且 UI 挤占顶部空间。
- **当前替代方案：** 25% 死亡/被抢保险**直接赔付现金（Coins）**；熔炉保留最直观的 **3 合 1 升阶融合**。
- **若未来重启注意点：** 若日后新增通行证或活动商店需要副货币回收，可再恢复 Scrap，但需精简顶部 HUD 展示并明确引导消费入口。

---

## 3. 基地自动脉冲炮台（`AutoTurret`）
- **原位置：** `src/ReplicatedStorage/Config/UpgradeConfig.luau:75-84`（Lv.1–3，起步 `$2,200`）、`src/ServerScriptService/Services/BaseService.luau:339-377`
- **原设计：** 基地门口屋顶安装自动炮台，对闯入未开盾基地的偷盗者进行减速与高光标记。
- **裁减原因：** 与“激光护盾 + 电击棒防卫 + 一击遣返”机制职责重叠，存在感偏弱且每帧/定时轮询占代码篇幅。
- **当前替代方案：** 防偷家统一收口为 **基地激光护盾 + 偷盗警报 + 电击棒一击遣返原底座**。
- **若未来重启注意点：** 需在 `PlayerRemoving` 清理 `turretLastAlert` 表泄漏，并把防御节奏和电击棒区分开（例如仅作报警指示而非自动减速控死偷盗者）。

---

## 4. 裁减的 3 个主动道具
- **原位置：** `src/ReplicatedStorage/Config/UpgradeConfig.luau:107-136`、`src/ServerScriptService/Services/GadgetService.luau:113-250`
- **裁减清单：**
  1. **`Laser Tripwire Trap`（`$400` 激光绊线）**：脚下放置绊线把踩中者弹飞掉蛋——偏被动且容易在安全区门口恶意摆陷阱堵门。
  2. **`Holo Decoy`（`$850` 全息诱饵分身）**：放出奔跑假分身 + 2.5s 隐身——与 `Optical Cloak` 功能高度重叠。
  3. **`Emergency Recall Beacon`（`$1,400` 紧急回城信标）**：读条 2.5s 连人带蛋传回基地——直接消解了“抱蛋狂奔逃回基地”的核心心跳感。
- **当前保留方案：** 保留 **3 个高辨识度道具**：`[1] Neon Stun Baton`（电击棒）、`[2] Optical Stealth Cloak`（光学隐身斗篷）、`[3] Quantum Grapple`（量子钩爪）。
- **若未来重启注意点：** `Holo Decoy` 与隐身共用 `setCharacterStealth`，重启时必须修复叠加触发导致角色永久半透明的 Bug；`TripwireTrap` 必须禁止在安全区 `Z > -2` 放置；`RecallBeacon` 需同步调整 `MovementAuthorityService.AllowTeleport`。

---

## 5. 裁减的 2 个全局事件
- **原位置：** `src/ReplicatedStorage/Config/GameConfig.luau:86-100`、`src/ServerScriptService/Services/GlobalEventService.luau:74-83`
- **裁减清单：**
  1. **`MarketFrenzy`（黑市 2x 狂热，120s）**：强绑定瞬时卖价，缺少地图内探索兴奋感。
  2. **`NeonBlackout`（红屏减盾 60s + 移动加速光环，90s）**：突然扣减非新手护盾容易引发玩家挫败感，且画面氛围感知弱。
- **当前替代方案：** 全局事件聚焦于升级版 **深渊陨石天象（`MeteorSecret`）**——既保留 Zone 4 掉落 2 颗顶级 Mythic/Secret 蛋的视觉演出，又让全服玩家在持续期内扫描蛋都能享受高概率 `Cosmic`/`DarkMatter` 专属变异红利；同步移除每秒全服广播，改为状态切换时通知、客户端自行倒计时。
