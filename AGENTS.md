# AGENTS.md — Abyss Steal: Neon Black Market

## 项目速览
- **游戏类型**：Roblox 霓虹风 Steal an Egg / 黑市大亨（PlaceId: `117241834947833`）。
- **团队配置**：2 人团队（1 开发 + 1 美术/策划）。
- **技术栈**：Luau + Rojo（`default.project.json` 同步 `src/`）。

### 目录结构（Rojo 映射）
```text
src/
├── ReplicatedStorage/
│   ├── Config/   # 7 份核心配置（Game/Relic/Mutation/Upgrade/Audio/Tsunami/Bounty）
│   └── Shared/   # 通用工具（FormatUtil）
├── ServerScriptService/
│   ├── GameBootstrap.server.luau  # 统一入口、Remotes 与 ActionRequest/ShopAction 路由
│   ├── Analytics.luau
│   └── Services/                  # 13 个服务端权威模块（存档、海啸、刷蛋、基地、通缉等）
└── StarterPlayer/StarterPlayerScripts/
    ├── HUD/                       # UIKit 与 Panels
    └── *Controller.client.luau    # Audio / HUD / Input / VFXAndGuide 客户端控制器
```

## 开发自由度与底层原则
以**达成目标**为导向：只需围绕任务目标自主设计方案并完成实现，不需要文件修改白名单或繁琐分步审批。动手时守住以下底层常识即可：

1. **服务端权威与防作弊**：刷蛋、拾取、偷蛋、海啸命中、通缉结算、经济与存档必须由 `ServerScriptService/Services/` 权威校验，严防刷蛋/复制/重复入账。
2. **客户端专注表现**：霓虹特效、粒子/光束、镜头震动、音效与 HUD 动画放在 `StarterPlayerScripts/`，客户端不决定核心数值与归属权。
3. **场景与代码解耦**：尽量通过 `CollectionService` Tag、`Attribute` 或 `Config` 表对接 Studio 场景，减少硬编码层级路径。
4. **守住性能与编译底线**：保留热路径脚本（`BaseIncomeService`、`PvEGuardService`、`BlackMarketService`）首行的 `--!native`；改动后可用 `rojo build default.project.json -o _verify.rbxl` 验证编译无报错（验证完删除临时 `.rbxl`）。

## Git 协作习惯
- 动手前先检查 `origin/main` 最新状态（`git fetch origin`、`git status`），避免基于过期分支开发。
- 保持提交聚焦、无临时构建产物残留，确保改动可干净合并回 `main`。

## 按需文档路由表
**用到哪块再读哪份，不必一次全读**（避免浪费上下文）：

| 文档路径 | 用途 | 何时阅读 |
| :--- | :--- | :--- |
| `docs/NEXT_GOAL.md` | 当前目标、验收标准与截至 PR #22 进度速览 | **每次开始新任务必先看** |
| `docs/CODEBASE_MAP.md` | 全仓脚本 1 行导航、Remotes/Attributes 汇总与技术债 | 需要定位脚本、通信接口或依赖时 |
| `docs/VIBE_GUIDE.md` | 90/8/2 暗底霓虹视觉、动效节奏与冷酷黑市文案基调 | 做 UI、VFX、场景或文案表现时 |
| `docs/ASSET_RESOURCES.md` | 霓虹风 3D/VFX/UI/音效素材库、开源模块与避坑指南 | 替换美术/音效资产或引入开源模块时 |
| `docs/handoff.md` | PR #22 / Cloud v73 详细验收数据与历史交接备忘 | 查历史改动细节或排查回归时 |
| `docs/v2-tsunami-redesign.md` | v2.0「海啸发牌」核心玩法与数值设计定稿 | 改动海啸、刷蛋、通缉或经济机制时 |
| `README.md` | 项目玩法总览、Rojo 启动命令与上线前配置清单 | 首次了解全貌或准备发布时 |
