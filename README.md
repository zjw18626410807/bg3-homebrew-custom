# 博德之门 3 — HomeBrew 9.3.1 个人定制模组与配置备份

本仓库用于留存基于 **Baldur's Gate 3 (Patch 8)** 与 **HomeBrew - Comprehensive Reworks 9.3.1** 自制与定制修改的全部 `.pak` 成品、完整源码、模组排序与 MCM 配置文件。

---

## 目录结构

```text
bg3-homebrew-custom/
├── mods/                                     # 可直接放入 BG3 Mods 文件夹的成品 .pak
│   ├── HomeBrew_EnemyRandomDrops.pak         # 自制：敌人随机掉落 + 4阶融合水晶 + 融合匣 + 强化匣
│   └── HomeBrewComprehensiveReworksCHS-Pir.pak # 定制：HomeBrew 9.3.1 中文汉化 + 英雄模式解锁补丁
├── src/
│   ├── HomeBrew_EnemyRandomDrops/            # HomeBrew_EnemyRandomDrops.pak 完整解包源码
│   ├── HomeBrew_Patches/                     # HomeBrew 定制 Lua 补丁与中文 MCM 蓝图源码
│   └── build_fusion_mod.py                   # 使用 Divine.exe 一键重新打包脚本
└── configs/
    ├── modsettings.lsx                       # 已排好序的 70 条目游戏加载清单（Public）
    ├── HomeBrew93_已排序.json                 # BG3 Mod Manager 68 模组一键排序预设
    └── mcm/                                  # Expansion / HomeBrew / GoldAdjuster 的 MCM 配置
```

---

## 一、`HomeBrew_EnemyRandomDrops.pak`（随机掉落 + 融合 + 强化）

### 1. 敌人击杀双随机掉落
- 击杀敌对非召唤单位时，按敌人阶级触发装备与水晶两轮独立掉落判定：
  - **普通小怪**：装备 20% 出 1 件（3% 出 2 件）；水晶 25% 出 1 颗（5% 出 2 颗）
  - **精英怪（Dangerous）**：装备 50% 出 1 件（10% 出 2 件）；水晶 60% 出 1 颗（15% 出 2 颗）
  - **Boss（Fatal）**：**100% 必掉 1 件装备**（30% 掉 2 件）+ **100% 必掉 1–2 颗水晶**
  - **随机装备掉落**：从 HomeBrew + FED 847 件装备池（绿 267 / 蓝 334 / 紫 201 / 橙 45）按**当前章节 + 敌人阶级（普通 / 精英 / Boss）**决定品质上限；优先抽取未出过的装备，该品质抽完后自动重置循环继续出。
  - **通用融合水晶掉落**：同爆率掉落对应品质的 4 阶可堆叠融合水晶：
    - 🟢 `微光融合水晶（精良 / 绿）`
    - 🔵 `星辉融合水晶（稀有 / 蓝）`
    - 🟣 `秘法融合水晶（珍奇 / 紫）`
    - 🟠 `神铸融合水晶（传奇 / 橙）`

### 2. `【装备融合匣】`（三合一升阶 / 重铸）
- 读档自动发放至主角背包（不会重复发放）。
- 放入任意 **3 个**不要的魔法装备或融合水晶（可混搭，**不会自动误吞**），确认无误后点击技能栏 **0 消耗主动按钮 `【执行装备融合】`**，融合生成 1 件随机装备并发送到背包（每次只融合 1 组）：
  - **3 绿 → 1 蓝** | **3 蓝 → 1 紫** | **3 紫 → 1 橙** | **3 橙 → 重铸新橙**
  - 混搭品质按平均品质加权升阶；任务剧情物品与消耗品自动保护不误吞；整叠水晶仅精准扣除 3 颗。

### 3. `【装备强化匣】`（心爱装备永久强化 `+1 → +2 → +3`）
- 读档自动发放至主角背包；放入要强化的主装备与同品质（或更高）水晶/废装（**不会自动误吞**），确认无误后点击技能栏 **0 消耗主动按钮 `【执行装备强化】`** 即可强化并自动退回背包。
- 强化消耗同品质（或更高品质）水晶/废装备：**`+1` 耗 2 个 / `+2` 耗 3 个 / `+3` 耗 4 个**。
- 永久强化词条（写入存档，悬停装备可见，支持全部武器/防具/盾牌/饰品及 Mod 装备）：
  - **武器**：`+1` 攻伤 +1；`+2` 攻伤 +2 + `1d4` 力场伤害；`+3` 攻伤 +3 + `1d6` 力场伤害 + 重击所需骰值 -1
  - **护甲 / 盾牌**：`+1` AC +1；`+2` AC +2；`+3` AC +3 + 全豁免 +1
  - **饰品 / 头手鞋披风**：`+1 / +2 / +3` 分别提供全豁免检定与法术豁免 DC `+1 / +2 / +3`

---

## 二、`HomeBrewComprehensiveReworksCHS-Pir.pak`（汉化与英雄模式定制补丁）

在原 HomeBrew 9.3.1 汉化包基础上集成：
1. **MCM 菜单完整中文化**：翻译 `MCM_blueprint.json` 并补全 207 条 v9.3.1 难度选项汉化。
2. **英雄模式关闭装备同调限制**：覆写 `DisableAttunement.lua` 解除同调槽位限制。
3. **英雄模式解锁原生 20 级上限**：覆写 `ActXPLevelCaps.lua`，将英雄模式默认锁死的 12 级硬上限解锁至 HomeBrew 原生 **20 级**，并取消超区域软上限 50% 经验惩罚（完整保留 HomeBrew 1–20 级原生经验曲线）。

---

## 三、恢复与安装路径

1. **Mod 文件**：将 `mods/` 下两个 `.pak` 复制到：
   `%LOCALAPPDATA%\Larian Studios\Baldur's Gate 3\Mods\`
2. **加载排序**：
   - 将 `configs/modsettings.lsx` 复制到 `%LOCALAPPDATA%\Larian Studios\Baldur's Gate 3\PlayerProfiles\Public\modsettings.lsx`；
   - 或将 `configs/HomeBrew93_已排序.json` 放入 BG3 Mod Manager 的 `Orders\` 目录中选用。
3. **MCM 配置**：将 `configs/mcm/` 中对应 JSON 还原到 `%LOCALAPPDATA%\Larian Studios\Baldur's Gate 3\Script Extender\BG3MCM\Profiles\Default\<Mod名>\settings.json`。
