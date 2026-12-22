# 霓虹风 + 偷蛋玩法素材与开源模块库

供程序与美术/策划随时查阅的免费/开源资源清单，按资产类型分类，可直接用于 **Abyss Steal: Neon Black Market** 的视觉升级与系统迭代。

---

## 1. 3D 模型

| 资源库 | 许可 / 费用 | 重点推荐与用法建议 |
| :--- | :--- | :--- |
| **[Kenney.nl](https://kenney.nl/assets)** | CC0 免费商用 | 重点关注 **Conveyor Kit**（传送带）、**Space / Sci-Fi Kit**（基地建筑与展台）、**Blaster / Weapon Pack**（防盗武器）。统一改为**深色哑光底座 + Neon 发光边条**即可快速融入霓虹黑市风。 |
| **[Poly Pizza](https://poly.pizza/)** | 免费低模（留意单品 CC0/CC-BY 标注） | 搜索 `egg`、`crystal`、`crown`、`wings`、`bat` 等低模挂件，用于叠加在基础蛋体上区分稀有度与变异。 |
| **Roblox Creator Store** | 官方免费资产 | 优先搜索 **`@Roblox`** 官方发布的免费资产包，网格规范且无恶意脚本风险。 |

---

## 2. 特效与动画

| 资源库 | 重点推荐与用法建议 |
| :--- | :--- |
| **[Kenney Particle Pack](https://kenney.nl/assets/particle-pack)** | 提供光晕、电弧、光束、星星等高质量粒子贴图，直接搭配 Roblox `ParticleEmitter`、`Beam`、`Trail` 制作霓虹拖尾、海啸水雾与拾蛋闪光。 |
| **Roblox DevForum `#resources:community-resources`** | 社区免费分享的开源 VFX / Aura 特效包，适合直接参考或微调为高稀有度神蛋光环。 |
| **[Mixamo](https://www.mixamo.com/)** | 免费 R15 角色动作库（冲刺、搬运、挥棒、受击/眩晕等），导入 Studio 后按需微调过渡时长。 |

---

## 3. 霓虹 UI 与图标

| 资源库 | 许可 / 费用 | 重点推荐与用法建议 |
| :--- | :--- | :--- |
| **[Game-Icons.net](https://game-icons.net/)** | **CC BY 3.0（需署名）** | 海量游戏向剪影图标（武器、护盾、闪电、蛋、皇冠、商店等），使用后记得在游戏鸣谢或文档中注明来源。 |
| **[Lucide Icons](https://lucide.dev/)** | 免费开源（ISC） | 极简线性矢量图标，适合设置、音效、图鉴、关闭等轻量功能按钮。 |
| **Kenney UI Pack: Sci-Fi & itch.io Neon/Sci-Fi UI** | 免费 / 按页标注 | **霓虹风通用配法**：统一导入**纯白剪影图标**，底板用深黑半透明容器，叠加高亮 `UIStroke` 与 `UIGradient` 即可零成本统一配色与状态高亮。 |

---

## 4. 音效与配乐

| 资源库 | 重点推荐与用法建议 |
| :--- | :--- |
| **Roblox Creator Store 官方免费音频库** | 直接在 Studio Audio 面板检索 `Synthwave` / `Cyberpunk` BGM，以及 `Alarm` / `Siren`、`Laser`、`Cash` 等高频反馈音效。 |
| **Kenney Sci-Fi / Interface / Impact Sounds**（CC0） | 适合按钮点击、弹窗、护盾碰撞、电击棍命中等短促清脆的交互音效（上传后集中登记在 `AudioConfig.luau`）。 |

---

## 5. 推荐开源 Luau 模块

| 模块 | 适用场景 |
| :--- | :--- |
| **ProfileStore** | 带**会话锁（Session Locking）**的权威存档方案，防止跨服切号或异常掉线导致的刷蛋、物品复制。 |
| **ZonePlus** | 基地激光门、掩体安全区、收蛋/扫描区的精准进入与离开检测，比手写 `Touched` 更稳定。 |
| **TopbarPlus** | 快速构建与 Roblox 原生顶部栏一致的菜单/音效/图鉴入口按钮。 |
| **Trove** | 统一托管事件连接、临时特效与生成实例，玩家离开或状态结束时一键清理，防止内存泄漏。 |

---

## 6. 美术与性能避坑提示

1. **基础蛋体复用**：全游戏统一用 **1–2 个基础蛋模型**，通过材质、表面挂件（皇冠/翅膀/水晶）和光效区分稀有度，不要为每种蛋单独建高模。
2. **Toolbox 安全审查**：任何来自 Toolbox / Creator Store 的第三方模型，入库前必须展开检查并删除隐藏的 `Script` / `LocalScript` / `ModuleScript`。
3. **霓虹防过曝**：适当压暗 `Lighting` 环境亮度，配合 `BloomEffect` 并将 **`Threshold` 控制在 `0.95–1.2`**，既出霓虹光晕又不糊屏。
4. **照顾手机端性能**：单个道具严格控制三角面数；纯装饰部件统一关闭 `CanCollide`、`CanQuery`、`CanTouch`、`CastShadow`，确保中低端手机稳定帧率。
