import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

DIVINE = Path(r"C:\Users\shakou\AppData\Roaming\Vortex\baldursgate3\mods\ExportTool-v1.20.4\tools\Divine.exe")
MODS_DIR = Path(r"C:\Users\shakou\AppData\Local\Larian Studios\Baldur's Gate 3\Mods")
SCRATCH = Path(r"C:\Users\shakou\.gemini\antigravity\brain\d1f8ac97-d719-45cc-b6f6-6e119b9a9ad7\scratch")
OLD_PAK = MODS_DIR / "HomeBrew_EnemyRandomDrops.pak"
BAK_PAK = SCRATCH / "HomeBrew_EnemyRandomDrops.pak.bak_v1"
BUILD_DIR = Path(r"C:\Users\shakou\AppData\Local\Temp\hb_drops_v4_build")
OUT_PAK = Path(r"C:\Users\shakou\AppData\Local\Temp\HomeBrew_EnemyRandomDrops_v4.pak")
MERGED_LP = Path(r"E:\SteamLibrary\bg3-homebrew-custom\src\HomeBrew_EnemyRandomDrops\Mods\HomeBrew_EnemyRandomDrops\ScriptExtender\Lua\LootPools.lua")

# Deterministic localization handles (valid BG3 h<32hex with g> format)
HANDLES = {
    "CRY_U_NAME": ("h11a10001g3c6bg4e05gb841g9052d0010001", "微光融合水晶（精良）"),
    "CRY_U_DESC": ("h11a10001g3c6bg4e05gb841g9052d0010002", "蕴含精良魔力的通用融合水晶。按 F9 打开【装备融合与强化工坊】即可直接用于 3 合 1 融合升阶或装备强化，无需手动拖动。"),
    "CRY_R_NAME": ("h11a10002g3c6bg4e05gb841g9052d0010001", "星辉融合水晶（稀有）"),
    "CRY_R_DESC": ("h11a10002g3c6bg4e05gb841g9052d0010002", "蕴含稀有魔力的通用融合水晶。按 F9 打开【装备融合与强化工坊】即可直接用于 3 合 1 融合升阶或装备强化，无需手动拖动。"),
    "CRY_E_NAME": ("h11a10003g3c6bg4e05gb841g9052d0010001", "秘法融合水晶（珍奇）"),
    "CRY_E_DESC": ("h11a10003g3c6bg4e05gb841g9052d0010002", "蕴含珍奇魔力的通用融合水晶。按 F9 打开【装备融合与强化工坊】即可直接用于 3 合 1 融合升阶或装备强化，无需手动拖动。"),
    "CRY_L_NAME": ("h11a10004g3c6bg4e05gb841g9052d0010001", "神铸融合水晶（传奇）"),
    "CRY_L_DESC": ("h11a10004g3c6bg4e05gb841g9052d0010002", "蕴含传奇神力的通用融合水晶。按 F9 打开【装备融合与强化工坊】即可直接用于重铸随机橙装或强化任意品质装备，无需手动拖动。"),
    "FBOX_NAME":  ("h11b20001g3c6bg4e05gb841g9052d0010001", "【装备融合匣】"),
    "FBOX_DESC":  ("h11b20001g3c6bg4e05gb841g9052d0010002", "传统融合箱（现推荐直接按 F9 或点击【打开融合强化工坊】使用免拖动专属界面）。放入废装备或堆叠融合水晶后点击【执行装备融合】可一次性批量融合。"),
    "UBOX_NAME":  ("h11b20002g3c6bg4e05gb841g9052d0010001", "【装备强化匣】"),
    "UBOX_DESC":  ("h11b20002g3c6bg4e05gb841g9052d0010002", "传统强化箱（现推荐直接按 F9 或点击【打开融合强化工坊】原地直接强化身上穿戴的装备）。"),

    # Active hotbar button spells
    "SP_FUS_NAME":  ("h11d40001g3c6bg4e05gb841g9052d0010001", "【执行装备融合】"),
    "SP_FUS_DESC":  ("h11d40001g3c6bg4e05gb841g9052d0010002", "批量融合【装备融合匣】内的全部装备与堆叠水晶（优先同品质 3 合 1）。推荐直接按 F9 使用专属融合界面！"),
    "SP_UPG_NAME":  ("h11d40002g3c6bg4e05gb841g9052d0010001", "【执行装备强化】"),
    "SP_UPG_DESC":  ("h11d40002g3c6bg4e05gb841g9052d0010002", "强化【装备强化匣】内的装备至 +1/+2/+3。推荐直接按 F9 使用专属界面原地强化身上装备！"),
    "SP_WFUS_NAME": ("h11d40003g3c6bg4e05gb841g9052d0010001", "【一键融合杂物】"),
    "SP_WFUS_DESC": ("h11d40003g3c6bg4e05gb841g9052d0010002", "扫描全队背包中标记为「杂物」的未穿戴魔法装备，严格按同品质 3 合 1 批量融合。"),
    "SP_UI_NAME":   ("h11d40004g3c6bg4e05gb841g9052d0010001", "【打开融合强化工坊】"),
    "SP_UI_DESC":   ("h11d40004g3c6bg4e05gb841g9052d0010002", "打开专属【装备融合与强化工坊】界面（也可随时按键盘 F9 开关）。免拖动勾选融合、堆叠水晶一键 3 合 1、身上装备原地强化 +1/+2/+3！"),

    # Overhead feedback messages
    "MSG_FUS_OK":   ("h11e50001g3c6bg4e05gb841g9052d0010001", "装备批量融合成功！"),
    "MSG_FUS_LOW":  ("h11e50002g3c6bg4e05gb841g9052d0010001", "融合材料不足（需放入3个）"),
    "MSG_FUS_NO":   ("h11e50003g3c6bg4e05gb841g9052d0010001", "背包中未找到【装备融合匣】"),
    "MSG_UPG_OK":   ("h11e50004g3c6bg4e05gb841g9052d0010001", "装备强化成功！"),
    "MSG_UPG_NOG":  ("h11e50005g3c6bg4e05gb841g9052d0010001", "请先在强化匣放入要强化的装备"),
    "MSG_UPG_LOW":  ("h11e50006g3c6bg4e05gb841g9052d0010001", "强化材料不足（+1/+2/+3 需 2/3/4 个同阶或高阶水晶/废装）"),
    "MSG_UPG_MAX":  ("h11e50007g3c6bg4e05gb841g9052d0010001", "该装备已达最高强化等级 (+3)"),
    "MSG_UPG_NO":   ("h11e50008g3c6bg4e05gb841g9052d0010001", "背包中未找到【装备强化匣】"),
    "MSG_WFUS_OK":  ("h11e50009g3c6bg4e05gb841g9052d0010001", "杂物批量融合成功！"),
    "MSG_WFUS_LOW": ("h11e50010g3c6bg4e05gb841g9052d0010001", "没有满3件的同品质魔法杂物"),

    # Upgrade Statuses
    "WPN1_NAME": ("h11c30001g3c6bg4e05gb841g9052d0010001", "【锻造强化 +1】"),
    "WPN1_DESC": ("h11c30001g3c6bg4e05gb841g9052d0010002", "经融合强化工坊淬炼：此武器获得 +1 攻击掷骰与伤害加值。"),
    "WPN2_NAME": ("h11c30002g3c6bg4e05gb841g9052d0010001", "【锻造强化 +2】"),
    "WPN2_DESC": ("h11c30002g3c6bg4e05gb841g9052d0010002", "经融合强化工坊深度淬炼：此武器获得 +2 攻击掷骰与伤害加值，攻击额外附加 1d4 力场伤害。"),
    "WPN3_NAME": ("h11c30003g3c6bg4e05gb841g9052d0010001", "【锻造强化 +3】"),
    "WPN3_DESC": ("h11c30003g3c6bg4e05gb841g9052d0010002", "经融合强化工坊神铸淬炼：此武器获得 +3 攻击掷骰与伤害加值，攻击额外附加 1d6 力场伤害，装备时重击所需骰值 -1。"),

    "ARM1_NAME": ("h11c30011g3c6bg4e05gb841g9052d0010001", "【锻造强化 +1】"),
    "ARM1_DESC": ("h11c30011g3c6bg4e05gb841g9052d0010002", "经融合强化工坊淬炼：装备时额外获得 +1 护甲等级 (AC)。"),
    "ARM2_NAME": ("h11c30012g3c6bg4e05gb841g9052d0010001", "【锻造强化 +2】"),
    "ARM2_DESC": ("h11c30012g3c6bg4e05gb841g9052d0010002", "经融合强化工坊深度淬炼：装备时额外获得 +2 护甲等级 (AC)。"),
    "ARM3_NAME": ("h11c30013g3c6bg4e05gb841g9052d0010001", "【锻造强化 +3】"),
    "ARM3_DESC": ("h11c30013g3c6bg4e05gb841g9052d0010002", "经融合强化工坊神铸淬炼：装备时额外获得 +3 护甲等级 (AC) 与 +1 全豁免检定。"),

    "ACC1_NAME": ("h11c30021g3c6bg4e05gb841g9052d0010001", "【锻造强化 +1】"),
    "ACC1_DESC": ("h11c30021g3c6bg4e05gb841g9052d0010002", "经融合强化工坊淬炼：装备时额外获得 +1 全豁免检定与 +1 法术豁免 DC。"),
    "ACC2_NAME": ("h11c30022g3c6bg4e05gb841g9052d0010001", "【锻造强化 +2】"),
    "ACC2_DESC": ("h11c30022g3c6bg4e05gb841g9052d0010002", "经融合强化工坊深度淬炼：装备时额外获得 +2 全豁免检定与 +2 法术豁免 DC。"),
    "ACC3_NAME": ("h11c30023g3c6bg4e05gb841g9052d0010001", "【锻造强化 +3】"),
    "ACC3_DESC": ("h11c30023g3c6bg4e05gb841g9052d0010002", "经融合强化工坊神铸淬炼：装备时额外获得 +3 全豁免检定与 +3 法术豁免 DC。"),

    "CHAR_NAME": ("h11c30099g3c6bg4e05gb841g9052d0010001", "锻造强化共鸣"),
    "CHAR_DESC": ("h11c30099g3c6bg4e05gb841g9052d0010002", "来自已装备强化防具、饰品与神铸武器的永久强化属性加成。"),
}

ROOT_TEMPLATES_LSX = f'''<?xml version="1.0" encoding="utf-8"?>
<save>
\t<version major="4" minor="0" revision="9" build="328" lslib_meta="v1,bswap_guids" />
\t<region id="Templates">
\t\t<node id="Templates">
\t\t\t<children>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11a10001-3c6b-4e05-b841-9052d0010001" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_CRYSTAL_UNCOMMON" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="dc9e7cfb-3702-48c7-aa50-b6ce74250944" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['CRY_U_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['CRY_U_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_CRYSTAL_UNCOMMON" />
\t\t\t\t\t<attribute id="MaxStackAmount" type="int32" value="99" />
\t\t\t\t</node>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11a10002-3c6b-4e05-b841-9052d0010002" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_CRYSTAL_RARE" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="0371fa33-7dae-4980-8468-6d8e99824af6" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['CRY_R_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['CRY_R_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_CRYSTAL_RARE" />
\t\t\t\t\t<attribute id="MaxStackAmount" type="int32" value="99" />
\t\t\t\t</node>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11a10003-3c6b-4e05-b841-9052d0010003" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_CRYSTAL_EPIC" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="20626173-dd4d-497e-94f9-b2000a86def9" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['CRY_E_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['CRY_E_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_CRYSTAL_EPIC" />
\t\t\t\t\t<attribute id="MaxStackAmount" type="int32" value="99" />
\t\t\t\t</node>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11a10004-3c6b-4e05-b841-9052d0010004" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_CRYSTAL_LEGENDARY" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="55524c47-c62f-45ac-8505-426cb04707c9" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['CRY_L_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['CRY_L_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_CRYSTAL_LEGENDARY" />
\t\t\t\t\t<attribute id="MaxStackAmount" type="int32" value="99" />
\t\t\t\t</node>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11b20001-3c6b-4e05-b841-9052d0010001" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_FUSION_BOX" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="3e6aac21-333b-4812-a554-376c2d157ba9" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['FBOX_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['FBOX_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Icon" type="FixedString" value="Item_LOOT_Camp_Pack_Greater" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_FUSION_BOX" />
\t\t\t\t\t<children>
\t\t\t\t\t\t<node id="InventoryList" />
\t\t\t\t\t</children>
\t\t\t\t</node>
\t\t\t\t<node id="GameObjects">
\t\t\t\t\t<attribute id="MapKey" type="FixedString" value="11b20002-3c6b-4e05-b841-9052d0010002" />
\t\t\t\t\t<attribute id="Name" type="LSString" value="HB_UPGRADE_BOX" />
\t\t\t\t\t<attribute id="LevelName" type="FixedString" value="" />
\t\t\t\t\t<attribute id="Type" type="FixedString" value="item" />
\t\t\t\t\t<attribute id="ParentTemplateId" type="FixedString" value="3e6aac21-333b-4812-a554-376c2d157ba9" />
\t\t\t\t\t<attribute id="DisplayName" type="TranslatedString" handle="{HANDLES['UBOX_NAME'][0]}" version="1" />
\t\t\t\t\t<attribute id="Description" type="TranslatedString" handle="{HANDLES['UBOX_DESC'][0]}" version="1" />
\t\t\t\t\t<attribute id="Icon" type="FixedString" value="Item_CONT_GEN_Chest_Heavy_A" />
\t\t\t\t\t<attribute id="Stats" type="FixedString" value="HB_UPGRADE_BOX" />
\t\t\t\t\t<children>
\t\t\t\t\t\t<node id="InventoryList" />
\t\t\t\t\t</children>
\t\t\t\t</node>
\t\t\t</children>
\t\t</node>
\t</region>
</save>
'''

OBJECT_TXT = '''new entry "HB_CRYSTAL_UNCOMMON"
type "Object"
using "OBJ_GemGeneric"
data "RootTemplate" "11a10001-3c6b-4e05-b841-9052d0010001"
data "Rarity" "Uncommon"
data "ValueOverride" "60"
data "Weight" "0.01"

new entry "HB_CRYSTAL_RARE"
type "Object"
using "OBJ_GemGeneric"
data "RootTemplate" "11a10002-3c6b-4e05-b841-9052d0010002"
data "Rarity" "Rare"
data "ValueOverride" "150"
data "Weight" "0.01"

new entry "HB_CRYSTAL_EPIC"
type "Object"
using "OBJ_GemGeneric"
data "RootTemplate" "11a10003-3c6b-4e05-b841-9052d0010003"
data "Rarity" "VeryRare"
data "ValueOverride" "350"
data "Weight" "0.01"

new entry "HB_CRYSTAL_LEGENDARY"
type "Object"
using "OBJ_GemGeneric"
data "RootTemplate" "11a10004-3c6b-4e05-b841-9052d0010004"
data "Rarity" "Legendary"
data "ValueOverride" "800"
data "Weight" "0.01"

new entry "HB_FUSION_BOX"
type "Object"
using "OBJ_Bag"
data "RootTemplate" "11b20001-3c6b-4e05-b841-9052d0010001"
data "Rarity" "Legendary"
data "ValueOverride" "1"
data "Weight" "0.05"

new entry "HB_UPGRADE_BOX"
type "Object"
using "OBJ_Bag"
data "RootTemplate" "11b20002-3c6b-4e05-b841-9052d0010002"
data "Rarity" "Legendary"
data "ValueOverride" "1"
data "Weight" "0.05"
'''

ANIM_SHOUT = "dd86aa43-8189-4d9f-9a5c-454b5fe4a197,,;,,;39daf365-ec06-49a8-81f3-9032640699d7,,;5c400e93-0266-499c-a2e1-75d53358460f,,;cc5b0caf-3ed1-4711-a50d-11dc3f1fdc6a,,;,,;1715b877-4512-472e-9bd0-fd568a112e90,,;,,;,,"

def _mk_shout(entry, ping, icon, name_k, desc_k):
    return f'''new entry "{entry}"
type "SpellData"
data "SpellType" "Shout"
data "Level" "0"
data "AIFlags" "CanNotUse"
data "SpellProperties" "ApplyStatus(SELF,{ping},100,0)"
data "TargetConditions" "Self()"
data "Icon" "{icon}"
data "DisplayName" "{HANDLES[name_k][0]};1"
data "Description" "{HANDLES[desc_k][0]};1"
data "CastSound" "Action_Cast_Surge"
data "TargetSound" "Action_Impact_Surge"
data "SpellAnimation" "{ANIM_SHOUT}"
data "VerbalIntent" "Utility"
data "SpellStyleGroup" "Intent"
data "PreviewCursor" "Cast"
data "CastTextEvent" "Cast"
data "SpellFlags" "IgnoreSilence;Stealth;Invisible;ImmediateCast;AllowMoveAndCast;UnavailableInDialogs"
data "Sheathing" "DontChange"
'''

SPELL_SHOUT_TXT = "\n".join([
    _mk_shout("Shout_HB_OpenForgeUI",       "HB_PING_UI",      "Action_Transmutation_CreateTransmutersStone", "SP_UI_NAME",   "SP_UI_DESC"),
    _mk_shout("Shout_HB_TriggerFusion",     "HB_PING_FUSION",  "statIcons_ArcaneSynergy",                     "SP_FUS_NAME",  "SP_FUS_DESC"),
    _mk_shout("Shout_HB_TriggerUpgrade",    "HB_PING_UPGRADE", "Spell_Abjuration_ArmorOfAgathys",             "SP_UPG_NAME",  "SP_UPG_DESC"),
    _mk_shout("Shout_HB_TriggerWareFusion", "HB_PING_WFUSION", "statIcons_ArcaneAcuity",                      "SP_WFUS_NAME", "SP_WFUS_DESC"),
])


def build_status_boost_txt() -> str:
    lines = []

    def add_status(entry, disp_key, desc_key, icon, boosts, stack_id, flags, color=None):
        lines.append(f'new entry "{entry}"')
        lines.append('type "StatusData"')
        lines.append('data "StatusType" "BOOST"')
        lines.append(f'data "DisplayName" "{HANDLES[disp_key][0]};1"')
        if desc_key:
            lines.append(f'data "Description" "{HANDLES[desc_key][0]};1"')
        lines.append(f'data "Icon" "{icon}"')
        if stack_id:
            lines.append(f'data "StackId" "{stack_id}"')
            lines.append('data "StackType" "Overwrite"')
        if boosts:
            lines.append(f'data "Boosts" "{boosts}"')
        lines.append(f'data "StatusPropertyFlags" "{flags}"')
        if color:
            lines.append(f'data "FormatColor" "{color}"')
        lines.append('')

    item_flags = "IgnoreResting;DisableOverhead;DisableCombatlog;DisablePortraitIndicator"
    char_flags = "DisableOverhead;DisableCombatlog;DisablePortraitIndicator;ApplyToDead;IgnoreResting"
    msg_flags  = "ForceOverhead;DisablePortraitIndicator;DisableCombatlog"

    # Silent trigger ping statuses
    add_status("HB_PING_UI",      "SP_UI_NAME",   None, "Action_Transmutation_CreateTransmutersStone", "", "HB_PING_UI",   char_flags)
    add_status("HB_PING_FUSION",  "SP_FUS_NAME",  None, "statIcons_ArcaneSynergy",                     "", "HB_PING_FUS",  char_flags)
    add_status("HB_PING_UPGRADE", "SP_UPG_NAME",  None, "Spell_Abjuration_ArmorOfAgathys",             "", "HB_PING_UPG",  char_flags)
    add_status("HB_PING_WFUSION", "SP_WFUS_NAME", None, "statIcons_ArcaneAcuity",                      "", "HB_PING_WFUS", char_flags)

    # Overhead feedback toast statuses
    add_status("HB_MSG_FUSION_OK",   "MSG_FUS_OK",   None, "statIcons_ArcaneSynergy",         "", "HB_FORGE_MSG", msg_flags, "Green")
    add_status("HB_MSG_FUSION_LOW",  "MSG_FUS_LOW",  None, "statIcons_ArcaneSynergy",         "", "HB_FORGE_MSG", msg_flags, "Red")
    add_status("HB_MSG_FUSION_NO",   "MSG_FUS_NO",   None, "statIcons_ArcaneSynergy",         "", "HB_FORGE_MSG", msg_flags, "Red")
    add_status("HB_MSG_UPGRADE_OK",  "MSG_UPG_OK",   None, "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_MSG", msg_flags, "Green")
    add_status("HB_MSG_UPGRADE_NOG", "MSG_UPG_NOG",  None, "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_MSG", msg_flags, "Red")
    add_status("HB_MSG_UPGRADE_LOW", "MSG_UPG_LOW",  None, "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_MSG", msg_flags, "Red")
    add_status("HB_MSG_UPGRADE_MAX", "MSG_UPG_MAX",  None, "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_MSG", msg_flags, "Gold")
    add_status("HB_MSG_UPGRADE_NO",  "MSG_UPG_NO",   None, "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_MSG", msg_flags, "Red")
    add_status("HB_MSG_WFUS_OK",     "MSG_WFUS_OK",  None, "statIcons_ArcaneAcuity",          "", "HB_FORGE_MSG", msg_flags, "Green")
    add_status("HB_MSG_WFUS_LOW",    "MSG_WFUS_LOW", None, "statIcons_ArcaneAcuity",          "", "HB_FORGE_MSG", msg_flags, "Red")

    # Item-level persistent upgrade statuses
    add_status("HB_UPG_WPN_1", "WPN1_NAME", "WPN1_DESC", "statIcons_ArcaneSynergy", "WeaponEnchantment(1)", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_WPN_2", "WPN2_NAME", "WPN2_DESC", "statIcons_ArcaneSynergy", "WeaponEnchantment(2);WeaponDamage(1d4,Force)", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_WPN_3", "WPN3_NAME", "WPN3_DESC", "statIcons_ArcaneSynergy", "WeaponEnchantment(3);WeaponDamage(1d6,Force)", "HB_FORGE_ITEM", item_flags)

    add_status("HB_UPG_ARM_1", "ARM1_NAME", "ARM1_DESC", "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_ARM_2", "ARM2_NAME", "ARM2_DESC", "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_ARM_3", "ARM3_NAME", "ARM3_DESC", "Spell_Abjuration_ArmorOfAgathys", "", "HB_FORGE_ITEM", item_flags)

    add_status("HB_UPG_ACC_1", "ACC1_NAME", "ACC1_DESC", "statIcons_ArcaneAcuity", "", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_ACC_2", "ACC2_NAME", "ACC2_DESC", "statIcons_ArcaneAcuity", "", "HB_FORGE_ITEM", item_flags)
    add_status("HB_UPG_ACC_3", "ACC3_NAME", "ACC3_DESC", "statIcons_ArcaneAcuity", "", "HB_FORGE_ITEM", item_flags)

    # Character-level silent aggregated bonuses
    for i in range(1, 13):
        add_status(f"HB_CHAR_AC_{i}", "CHAR_NAME", "CHAR_DESC", "GenericIcon_Intent_Buff", f"AC({i})", "HB_CHAR_AC", char_flags)
    for i in range(1, 21):
        add_status(f"HB_CHAR_SAVE_{i}", "CHAR_NAME", "CHAR_DESC", "GenericIcon_Intent_Buff", f"RollBonus(SavingThrow,{i})", "HB_CHAR_SAVE", char_flags)
    for i in range(1, 21):
        add_status(f"HB_CHAR_DC_{i}", "CHAR_NAME", "CHAR_DESC", "GenericIcon_Intent_Buff", f"SpellSaveDC({i})", "HB_CHAR_DC", char_flags)
    for i in range(1, 3):
        add_status(f"HB_CHAR_CRIT_{i}", "CHAR_NAME", "CHAR_DESC", "GenericIcon_Intent_Buff", f"ReduceCriticalAttackThreshold({i})", "HB_CHAR_CRIT", char_flags)

    return "\n".join(lines) + "\n"


BOOTSTRAP_SERVER_LUA = r'''local MOD_UUID = "f9d2a718-3c6b-4e05-b841-9052d0010001"
local LootPools = Ext.Require("LootPools.lua")

Ext.Vars.RegisterModVariable(MOD_UUID, "DroppedStats", {
    Server = true,
    Client = false,
    SyncToClient = false,
    Persistent = true,
    WriteableOnServer = true
})

local TIER_ORDER = { "Uncommon", "Rare", "Epic", "Legendary" }
local TIER_RANK  = { Uncommon = 1, Rare = 2, Epic = 3, VeryRare = 3, Legendary = 4 }
local TIER_CN    = { Uncommon = "绿(精良)", Rare = "蓝(稀有)", Epic = "紫(珍奇)", Legendary = "橙(传奇)" }
local RANK_CN    = { [1] = "绿", [2] = "蓝", [3] = "紫", [4] = "橙" }

local CRYSTAL_TEMPLATES = {
    Uncommon  = "11a10001-3c6b-4e05-b841-9052d0010001",
    Rare      = "11a10002-3c6b-4e05-b841-9052d0010002",
    Epic      = "11a10003-3c6b-4e05-b841-9052d0010003",
    Legendary = "11a10004-3c6b-4e05-b841-9052d0010004",
}
local CRYSTAL_RANK_BY_TPL = {
    ["11a10001-3c6b-4e05-b841-9052d0010001"] = 1,
    ["11a10002-3c6b-4e05-b841-9052d0010002"] = 2,
    ["11a10003-3c6b-4e05-b841-9052d0010003"] = 3,
    ["11a10004-3c6b-4e05-b841-9052d0010004"] = 4,
}
local CRYSTAL_RANK_BY_STAT = {
    HB_CRYSTAL_UNCOMMON  = 1,
    HB_CRYSTAL_RARE      = 2,
    HB_CRYSTAL_EPIC      = 3,
    HB_CRYSTAL_LEGENDARY = 4,
}

local FUSION_BOX_TPL  = "11b20001-3c6b-4e05-b841-9052d0010001"
local UPGRADE_BOX_TPL = "11b20002-3c6b-4e05-b841-9052d0010002"

local SPELL_OPEN_UI = "Shout_HB_OpenForgeUI"
local SPELL_FUSION  = "Shout_HB_TriggerFusion"
local SPELL_UPGRADE = "Shout_HB_TriggerUpgrade"
local SPELL_WFUSION = "Shout_HB_TriggerWareFusion"

local CH_OPEN_UI    = "HBForge_OpenUI"
local CH_REQ_STATE  = "HBForge_RequestState"
local CH_STATE      = "HBForge_State"
local CH_FUSE_SEL   = "HBForge_FuseSelected"
local CH_FUSE_QUICK = "HBForge_FuseQuick"
local CH_UPG_ITEM   = "HBForge_UpgradeItem"

local UPGRADE_COSTS = { [0] = 2, [1] = 3, [2] = 4 }

local EQUIP_SLOTS = {
    "Breast", "Helmet", "Cloak", "Gloves", "Boots", "Amulet", "Ring", "Ring2",
    "Melee Main Weapon", "Melee Offhand Weapon", "Ranged Main Weapon", "Ranged Offhand Weapon",
    "MusicalInstrument"
}
local SKIP_SLOTS = {
    VanityBody = true, VanityBoots = true, Underwear = true,
}
local ARMOR_SLOTS = {
    Breast = true,
    ["Melee Offhand Weapon"] = true,
    MeleeOffHand = true,
    Shield = true,
}

local firstGearByBox = {}
local busyContainers = {}
local recentLogs = {}

local function AddRecentLog(line)
    table.insert(recentLogs, 1, line)
    while #recentLogs > 12 do
        table.remove(recentLogs)
    end
end

-- =========================================================
-- Core Helpers (FIXED Stack Resolution, Counting & Deletion!)
-- =========================================================
local function SafeRead(obj, key)
    if not obj then return nil end
    local ok, val = pcall(function() return obj[key] end)
    if ok then return val end
    return nil
end

local function CleanGuid(s)
    if type(s) ~= "string" then return "" end
    local g = s:match("([0-9a-fA-F]%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)$")
    return g and g:lower() or s:lower()
end

-- Returns: stackKey (dedup key), sampleGuid (real item entity with Template/Stats), stackRootEnt (if stacked), amount
local function ResolveStackInfo(itemGuid)
    local ent = Ext.Entity.Get(itemGuid)
    if not ent then return itemGuid, itemGuid, nil, 1 end

    local rootEnt = nil
    if ent.InventoryStack and ent.InventoryStack.Elements then
        rootEnt = ent
    elseif ent.InventoryStackMember and ent.InventoryStackMember.Stack then
        rootEnt = ent.InventoryStackMember.Stack
    end

    if rootEnt and rootEnt.InventoryStack and rootEnt.InventoryStack.Elements then
        local elems = rootEnt.InventoryStack.Elements
        local cnt = #elems
        local rootUuid = (rootEnt.Uuid and rootEnt.Uuid.EntityUuid) or itemGuid
        -- Pick a real member entity (which always has ServerItem/Data/Template)
        local sampleGuid = itemGuid
        if ent == rootEnt and cnt >= 1 and elems[1] and elems[1].Uuid and elems[1].Uuid.EntityUuid then
            sampleGuid = elems[1].Uuid.EntityUuid
        end
        return rootUuid, sampleGuid, rootEnt, (cnt >= 1 and cnt or 1)
    end

    local ok, exact, total = pcall(Osi.GetStackAmount, itemGuid)
    local amt = 1
    if ok then
        local eNum = tonumber(exact) or 0
        local tNum = tonumber(total) or 0
        local best = (tNum > eNum) and tNum or eNum
        if best >= 1 then amt = best end
    end
    return itemGuid, itemGuid, nil, amt
end

local function ResolveStackRoot(itemGuid)
    local _, sampleGuid = ResolveStackInfo(itemGuid)
    return sampleGuid
end

local function GetStackAmountSafe(itemGuid)
    local _, _, _, amt = ResolveStackInfo(itemGuid)
    return amt
end

local function DestroyItemOrStack(itemGuid, count)
    count = count or 1
    if count <= 0 then return true end
    local stackKey, sampleGuid, rootEnt, stackSize = ResolveStackInfo(itemGuid)
    if not rootEnt or not rootEnt.InventoryStack or not rootEnt.InventoryStack.Elements then
        pcall(Osi.RequestDelete, sampleGuid)
        return true
    end
    local elements = rootEnt.InventoryStack.Elements
    local realSize = #elements
    local rootUuid = (rootEnt.Uuid and rootEnt.Uuid.EntityUuid) or stackKey
    if realSize == 0 or count >= realSize then
        pcall(Osi.RequestDelete, rootUuid)
        for _, stackEnt in pairs(elements) do
            if stackEnt and stackEnt.Uuid and stackEnt.Uuid.EntityUuid then
                pcall(Osi.RequestDelete, stackEnt.Uuid.EntityUuid)
            end
        end
        return true
    end
    local deleted = 0
    for _, stackEnt in pairs(elements) do
        if deleted >= count then break end
        if stackEnt and stackEnt.Uuid and stackEnt.Uuid.EntityUuid then
            local suid = stackEnt.Uuid.EntityUuid
            if suid ~= rootUuid then
                pcall(Osi.RequestDelete, suid)
                deleted = deleted + 1
            end
        end
    end
    if deleted < count and (realSize - deleted) <= 1 then
        pcall(Osi.RequestDelete, rootUuid)
    end
    return true
end

local function GetItemTemplateGuid(itemGuid)
    local ok, tpl = pcall(Osi.GetTemplate, itemGuid)
    if ok and tpl then
        return CleanGuid(tpl)
    end
    local e = Ext.Entity.Get(itemGuid)
    if e and e.ServerItem and e.ServerItem.Template and e.ServerItem.Template.Id then
        return CleanGuid(e.ServerItem.Template.Id)
    end
    return ""
end

local function GetItemStatsId(itemGuid)
    local e = Ext.Entity.Get(itemGuid)
    if e and e.Data and e.Data.StatsId and e.Data.StatsId ~= "" then
        return e.Data.StatsId
    end
    local ok, sid = pcall(Osi.GetStatString, itemGuid)
    if ok and type(sid) == "string" and sid ~= "" then
        return sid
    end
    return nil
end

local function GetTemplateDisplayName(tplGuid, fallback)
    if tplGuid and tplGuid ~= "" then
        local okT, rt = pcall(Ext.Template.GetTemplate, tplGuid)
        if okT and rt and rt.DisplayName and rt.DisplayName.Handle then
            local h = SafeRead(rt.DisplayName.Handle, "Handle")
            if h and h ~= "" then
                local okL, s = pcall(Ext.Loca.GetTranslatedString, h)
                if okL and type(s) == "string" and s ~= "" then
                    return s
                end
            end
        end
    end
    return fallback or "未知装备"
end

local function GetEntityDisplayName(guid, fallback)
    local ent = Ext.Entity.Get(guid)
    if ent and ent.DisplayName and ent.DisplayName.NameKey then
        local okG, gs = pcall(function() return ent.DisplayName.NameKey:Get() end)
        if okG and type(gs) == "string" and gs ~= "" then return gs end
        if ent.DisplayName.NameKey.Handle then
            local h = SafeRead(ent.DisplayName.NameKey.Handle, "Handle")
            if h and h ~= "" then
                local okL, s = pcall(Ext.Loca.GetTranslatedString, h)
                if okL and type(s) == "string" and s ~= "" then return s end
            end
        end
    end
    local okD, dn = pcall(Osi.GetDisplayName, guid)
    if okD and type(dn) == "string" and dn ~= "" then
        local okR, rs = pcall(Osi.ResolveTranslatedString, dn)
        if okR and type(rs) == "string" and rs ~= "" then return rs end
    end
    local tpl = GetItemTemplateGuid(guid)
    if tpl ~= "" then
        local ts = GetTemplateDisplayName(tpl, "")
        if ts ~= "" then return ts end
    end
    return fallback or "未知"
end

local function ShowOverheadMsg(charGuid, msgStatusId)
    if not charGuid or charGuid == "" then return end
    pcall(Osi.ApplyStatus, charGuid, msgStatusId, 6.0, 1)
    Ext.Timer.WaitFor(1500, function()
        pcall(Osi.RemoveStatus, charGuid, msgStatusId)
    end)
end

local function IsItemMarkedAsWare(itemGuid)
    local rootGuid, ent = ResolveStackRoot(itemGuid)
    if not ent or not ent.ServerItem then return false end
    return SafeRead(ent.ServerItem, "DontAddToHotbar") == true
end

local function GetUpgradeLevel(itemGuid)
    for lvl = 3, 1, -1 do
        for _, cat in ipairs({ "WPN", "ARM", "ACC" }) do
            local ok, has = pcall(Osi.HasActiveStatus, itemGuid, "HB_UPG_" .. cat .. "_" .. lvl)
            if ok and has == 1 then
                return lvl, cat
            end
        end
    end
    return 0, nil
end

local function GetItemGearInfo(itemGuid)
    local rootGuid = ResolveStackRoot(itemGuid)
    local tpl = GetItemTemplateGuid(rootGuid)
    if tpl == FUSION_BOX_TPL or tpl == UPGRADE_BOX_TPL then
        return { kind = "box", tpl = tpl, guid = rootGuid }
    end

    local cRank = CRYSTAL_RANK_BY_TPL[tpl]
    local sid = GetItemStatsId(rootGuid)
    if not cRank and sid then
        cRank = CRYSTAL_RANK_BY_STAT[sid]
    end
    if cRank then
        return {
            kind = "crystal",
            rank = cRank,
            amount = GetStackAmountSafe(rootGuid),
            guid = rootGuid,
            tpl = tpl,
        }
    end

    if not sid then return { kind = "other", guid = rootGuid } end
    local okS, stat = pcall(Ext.Stats.Get, sid)
    if not okS or not stat then return { kind = "other", guid = rootGuid } end

    local stype = tostring(SafeRead(stat, "ModifierList") or "")
    local category = nil
    if stype == "Weapon" then
        category = "WPN"
    elseif stype == "Armor" then
        local slot = tostring(SafeRead(stat, "Slot") or "")
        if SKIP_SLOTS[slot] then
            return { kind = "other", guid = rootGuid }
        elseif ARMOR_SLOTS[slot] then
            category = "ARM"
        else
            category = "ACC"
        end
    end

    if not category then
        return { kind = "other", guid = rootGuid }
    end

    local rarity = tostring(SafeRead(stat, "Rarity") or "")
    local rank = TIER_RANK[rarity] or 0
    if rank == 0 then
        local ent = Ext.Entity.Get(rootGuid)
        if ent and ent.Value then
            local vr = SafeRead(ent.Value, "Rarity")
            if type(vr) == "number" and vr >= 1 and vr <= 4 then
                rank = vr
                rarity = TIER_ORDER[vr]
            elseif type(vr) == "string" and TIER_RANK[vr] then
                rank = TIER_RANK[vr]
                rarity = vr
            end
        end
    end
    local isStory = false
    local okSt, st = pcall(Osi.IsStoryItem, rootGuid)
    if okSt and st == 1 then isStory = true end

    return {
        kind = "gear",
        category = category,
        rank = rank,
        rarity = rarity,
        statId = sid,
        isStory = isStory,
        guid = rootGuid,
        tpl = tpl,
    }
end

-- Deduplicated container items (one real sampleGuid per stack!)
local function GetContainerItems(containerGuid)
    local items = {}
    local seen = {}
    local e = Ext.Entity.Get(containerGuid)
    if not e or not e.InventoryOwner or not e.InventoryOwner.Inventories then
        return items
    end
    for _, inv in pairs(e.InventoryOwner.Inventories) do
        if inv and inv.InventoryContainer and inv.InventoryContainer.Items then
            for _, itemObj in pairs(inv.InventoryContainer.Items) do
                local itemEnt = itemObj and itemObj.Item
                if itemEnt and itemEnt.Uuid and itemEnt.Uuid.EntityUuid then
                    local stackKey, sampleGuid = ResolveStackInfo(itemEnt.Uuid.EntityUuid)
                    if not seen[stackKey] then
                        seen[stackKey] = true
                        items[#items + 1] = sampleGuid
                    end
                end
            end
        end
    end
    return items
end

local function FindBoxInEntity(entity, targetTpl, depth)
    if not entity or (depth or 0) > 4 then return nil end
    local invOwner = entity.InventoryOwner
    if not invOwner or not invOwner.Inventories then return nil end
    for _, inv in pairs(invOwner.Inventories) do
        if inv and inv.InventoryContainer and inv.InventoryContainer.Items then
            for _, itemObj in pairs(inv.InventoryContainer.Items) do
                local itemEnt = itemObj and itemObj.Item
                if itemEnt and itemEnt.Uuid and itemEnt.Uuid.EntityUuid then
                    local guid = itemEnt.Uuid.EntityUuid
                    if GetItemTemplateGuid(guid) == targetTpl then
                        return guid
                    end
                    if itemEnt.InventoryOwner then
                        local nested = FindBoxInEntity(itemEnt, targetTpl, (depth or 0) + 1)
                        if nested then return nested end
                    end
                end
            end
        end
    end
    return nil
end

local function FindBoxForCaster(casterGuid, targetTpl)
    if casterGuid and casterGuid ~= "" then
        local ent = Ext.Entity.Get(casterGuid)
        local found = FindBoxInEntity(ent, targetTpl, 0)
        if found then return found end
    end
    local ok, party = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
    if ok and party then
        for _, ent in pairs(party) do
            local found = FindBoxInEntity(ent, targetTpl, 0)
            if found then return found end
        end
    end
    local okAll, items = pcall(Ext.Entity.GetAllEntitiesWithComponent, "ServerItem")
    if okAll and items then
        for _, ent in pairs(items) do
            if ent.ServerItem and ent.ServerItem.Template and ent.ServerItem.Template.Id then
                if CleanGuid(ent.ServerItem.Template.Id) == targetTpl and ent.Uuid and ent.Uuid.EntityUuid then
                    return ent.Uuid.EntityUuid
                end
            end
        end
    end
    return nil
end

local function ConsumeUnits(plan)
    for _, entry in ipairs(plan) do
        if entry.kind == "gear" then
            DestroyItemOrStack(entry.guid, 1)
        elseif entry.kind == "crystal" then
            DestroyItemOrStack(entry.guid, entry.take or 1)
        end
    end
end

-- =========================================================
-- Dropped Pool
-- =========================================================
local function GetDroppedTable()
    local vars = Ext.Vars.GetModVariables(MOD_UUID)
    if not vars then return {} end
    if not vars.DroppedStats then vars.DroppedStats = {} end
    return vars.DroppedStats
end

local function SaveDroppedTable(tbl)
    local vars = Ext.Vars.GetModVariables(MOD_UUID)
    if vars then vars.DroppedStats = tbl end
end

local function PickGearFromTier(tier, dropped)
    local pool = LootPools[tier]
    if not pool or #pool == 0 then return nil, nil end

    local function collect(ignoreDropped)
        local list = {}
        for i = 1, #pool do
            local sid = pool[i]
            if ignoreDropped or not dropped[sid] then
                local okS, stat = pcall(Ext.Stats.Get, sid)
                if okS and stat then
                    local rt = SafeRead(stat, "RootTemplate")
                    if rt and rt ~= "" then
                        list[#list + 1] = { sid = sid, tpl = rt }
                    end
                end
            end
        end
        return list
    end

    local candidates = collect(false)
    if #candidates == 0 then
        for i = 1, #pool do
            dropped[pool[i]] = nil
        end
        candidates = collect(true)
    end

    if #candidates == 0 then return nil, nil end
    local chosen = candidates[Ext.Math.Random(1, #candidates)]
    dropped[chosen.sid] = true
    return chosen.sid, chosen.tpl
end

-- =========================================================
-- Enemy Drops (Boosted Rates for Expanded 1179-Item Pool)
-- =========================================================
local function ClassifyRegionName(region)
    if type(region) ~= "string" or region == "" then return nil end
    local r = region:upper()
    if r:find("^BGO_") or r:find("^CTY_") or r:find("^WYR_") or r:find("^END_") then
        return 3
    elseif r:find("^SCL_") or r:find("^MOO_") or r:find("^SHA_") or r:find("^COL_") or r:find("^INT_") then
        return 2
    elseif r:find("^WLD_") or r:find("^CRE_") or r:find("^TUT_") or r:find("^HAG_") or r:find("^GOB_") or r:find("^PLA_") or r:find("^UND_") then
        return 1
    end
    return nil
end

local function GetActByRegion(character)
    local ok1, reg1 = pcall(Osi.GetRegion, character)
    local act = ok1 and ClassifyRegionName(reg1) or nil
    if act then return act end
    local okH, host = pcall(Osi.GetHostCharacter)
    if okH and host and host ~= "" then
        local ok2, reg2 = pcall(Osi.GetRegion, host)
        act = ok2 and ClassifyRegionName(reg2) or nil
        if act then return act end
    end
    return 1
end

local function GetEnemyRank(character)
    local okF, isFatal = pcall(Osi.HasPassive, character, "Fatal_Encounter")
    if okF and isFatal == 1 then return "boss" end
    local okD, isDang = pcall(Osi.HasPassive, character, "Dangerous_Encounter")
    if okD and isDang == 1 then return "elite" end
    return "normal"
end

local function PickTierByActAndRank(act, rank, enemyLevel)
    local r = Ext.Math.Random(1, 100)
    if act == 1 then
        if rank == "boss" then
            if r <= 45 then return "Rare"
            elseif r <= 92 then return "Epic"
            else return "Legendary" end
        elseif rank == "elite" or (enemyLevel and enemyLevel >= 6) then
            if r <= 15 then return "Uncommon"
            elseif r <= 80 then return "Rare"
            else return "Epic" end
        else
            if r <= 60 then return "Uncommon"
            elseif r <= 95 then return "Rare"
            else return "Epic" end
        end
    elseif act == 2 then
        if rank == "boss" then
            if r <= 10 then return "Rare"
            elseif r <= 70 then return "Epic"
            else return "Legendary" end
        elseif rank == "elite" then
            if r <= 35 then return "Rare"
            elseif r <= 90 then return "Epic"
            else return "Legendary" end
        else
            if r <= 20 then return "Uncommon"
            elseif r <= 80 then return "Rare"
            elseif r <= 98 then return "Epic"
            else return "Legendary" end
        end
    else
        if rank == "boss" then
            return (r <= 25) and "Epic" or "Legendary"
        elseif rank == "elite" then
            return (r <= 55) and "Epic" or "Legendary"
        else
            if r <= 25 then return "Rare"
            elseif r <= 85 then return "Epic"
            else return "Legendary" end
        end
    end
end

local function RollGearDropCount(rank)
    local r = Ext.Math.Random(1, 100)
    if rank == "boss" then
        return (r <= 30) and 3 or 2
    elseif rank == "elite" then
        if r <= 5 then return 3
        elseif r <= 25 then return 2
        else return 1 end
    else
        if r <= 1 then return 3
        elseif r <= 11 then return 2
        elseif r <= 61 then return 1
        else return 0 end
    end
end

local function RollCrystalDropCount(rank)
    local r = Ext.Math.Random(1, 100)
    if rank == "boss" then
        return (r <= 40) and 3 or 2
    elseif rank == "elite" then
        if r <= 5 then return 3
        elseif r <= 30 then return 2
        else return 1 end
    else
        if r <= 1 then return 3
        elseif r <= 11 then return 2
        elseif r <= 61 then return 1
        else return 0 end
    end
end

local function ShouldDropLoot(character)
    if not character or character == "" then return false end
    if Osi.IsCharacter(character) ~= 1 then return false end
    if Osi.IsPlayer(character) == 1 then return false end
    if Osi.IsPartyMember(character, 1) == 1 then return false end
    if Osi.IsSummon(character) == 1 then return false end
    local host = Osi.GetHostCharacter()
    if host and host ~= "" then
        local okE, isEnemy = pcall(Osi.IsEnemy, character, host)
        if okE and isEnemy == 1 then return true end
    end
    local okC, inCombat = pcall(Osi.IsInCombat, character)
    return okC and inCombat == 1
end

Ext.Osiris.RegisterListener("Died", 1, "after", function(character)
    pcall(function()
        if not ShouldDropLoot(character) then return end
        local act = GetActByRegion(character)
        local rank = GetEnemyRank(character)
        local okLvl, lvl = pcall(Osi.GetLevel, character)
        lvl = (okLvl and type(lvl) == "number") and lvl or 1

        local gearCount = RollGearDropCount(rank)
        local crystalCount = RollCrystalDropCount(rank)
        if gearCount <= 0 and crystalCount <= 0 then return end

        local dropped = GetDroppedTable()
        local changed = false

        for _ = 1, gearCount do
            local tier = PickTierByActAndRank(act, rank, lvl)
            local sid, tpl = PickGearFromTier(tier, dropped)
            if sid and tpl then
                pcall(Osi.TemplateAddTo, tpl, character, 1, 0)
                changed = true
            end
        end

        for _ = 1, crystalCount do
            local tier = PickTierByActAndRank(act, rank, lvl)
            local ctpl = CRYSTAL_TEMPLATES[tier]
            if ctpl then
                pcall(Osi.TemplateAddTo, ctpl, character, 1, 0)
            end
        end

        if changed then
            SaveDroppedTable(dropped)
        end
    end)
end)

-- =========================================================
-- Character Bonus Sync for Upgraded Equipment
-- =========================================================
local function ClearStatusSeries(charGuid, prefix, maxN)
    for i = 1, maxN do
        local st = prefix .. i
        local ok, has = pcall(Osi.HasActiveStatus, charGuid, st)
        if ok and has == 1 then
            pcall(Osi.RemoveStatus, charGuid, st)
        end
    end
end

local function SyncCharacterForgeBonuses(charGuid)
    if not charGuid or charGuid == "" then return end
    if Osi.IsCharacter(charGuid) ~= 1 then return end

    local ac, save, dc, crit = 0, 0, 0, 0
    local seenItems = {}

    for _, slot in ipairs(EQUIP_SLOTS) do
        local okE, item = pcall(Osi.GetEquippedItem, charGuid, slot)
        if okE and item and item ~= "" and not seenItems[item] then
            seenItems[item] = true
            local lvl, cat = GetUpgradeLevel(item)
            if lvl > 0 then
                if cat == "ARM" then
                    ac = ac + lvl
                    if lvl >= 3 then save = save + 1 end
                elseif cat == "ACC" then
                    save = save + lvl
                    dc = dc + lvl
                elseif cat == "WPN" then
                    if lvl >= 3 then crit = crit + 1 end
                end
            end
        end
    end

    ac   = math.min(12, ac)
    save = math.min(20, save)
    dc   = math.min(20, dc)
    crit = math.min(2, crit)

    if ac > 0 then pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_AC_" .. ac, -1.0, 1)
    else ClearStatusSeries(charGuid, "HB_CHAR_AC_", 12) end

    if save > 0 then pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_SAVE_" .. save, -1.0, 1)
    else ClearStatusSeries(charGuid, "HB_CHAR_SAVE_", 20) end

    if dc > 0 then pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_DC_" .. dc, -1.0, 1)
    else ClearStatusSeries(charGuid, "HB_CHAR_DC_", 20) end

    if crit > 0 then pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_CRIT_" .. crit, -1.0, 1)
    else ClearStatusSeries(charGuid, "HB_CHAR_CRIT_", 2) end
end

local function SyncAllPartyForgeBonuses()
    local ok, list = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
    if not ok or not list then return end
    for _, ent in pairs(list) do
        if ent and ent.Uuid and ent.Uuid.EntityUuid then
            SyncCharacterForgeBonuses(ent.Uuid.EntityUuid)
        end
    end
end

Ext.Osiris.RegisterListener("Equipped", 2, "after", function(_, charGuid)
    pcall(SyncCharacterForgeBonuses, charGuid)
end)

Ext.Osiris.RegisterListener("Unequipped", 2, "after", function(_, charGuid)
    pcall(SyncCharacterForgeBonuses, charGuid)
end)

-- =========================================================
-- Party Scanner (For Dedicated Forge UI + Ware Fusion + Crystal Lookup)
-- =========================================================
local function GetAllPartyCharGuids()
    local res = {}
    local seen = {}
    local function add(cid)
        if type(cid) == "string" and cid ~= "" then
            local k = CleanGuid(cid)
            if not seen[k] then
                seen[k] = true
                res[#res + 1] = cid
            end
        end
    end
    local okDb, rows = pcall(function() return Osi.DB_Players:Get(nil) end)
    if okDb and rows then
        for _, row in ipairs(rows) do
            if row and row[1] then add(row[1]) end
        end
    end
    local okP, party = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
    if okP and party then
        for _, ent in pairs(party) do
            if ent and ent.Uuid and ent.Uuid.EntityUuid then
                add(ent.Uuid.EntityUuid)
            end
        end
    end
    local okH, host = pcall(Osi.GetHostCharacter)
    if okH and host then add(host) end
    return res
end

local function CollectPartyEquippedMap()
    local eqMap = {}
    for _, cid in ipairs(GetAllPartyCharGuids()) do
        local cname = GetEntityDisplayName(cid, "队友")
        for _, slot in ipairs(EQUIP_SLOTS) do
            local okE, it = pcall(Osi.GetEquippedItem, cid, slot)
            if okE and it and it ~= "" then
                local root = ResolveStackRoot(it)
                eqMap[root] = { ownerGuid = cid, ownerName = cname, slot = slot }
                eqMap[CleanGuid(root)] = eqMap[root]
            end
        end
    end
    return eqMap
end

local function ScanPartyInventoryFull()
    local eqMap = CollectPartyEquippedMap()
    local partyChars = GetAllPartyCharGuids()
    local seen = {}
    local crystalStacks = { {}, {}, {}, {} }
    local crystalTotals = { 0, 0, 0, 0 }
    local fusables = {}
    local upgradeables = {}

    -- 1. First include all equipped items into upgradeables (always top of list!)
    local seenEq = {}
    for _, cid in ipairs(partyChars) do
        local cname = GetEntityDisplayName(cid, "队友")
        for _, slot in ipairs(EQUIP_SLOTS) do
            local okE, it = pcall(Osi.GetEquippedItem, cid, slot)
            if okE and it and it ~= "" then
                local root = ResolveStackRoot(it)
                if not seenEq[root] then
                    seenEq[root] = true
                    seen[root] = true
                    local info = GetItemGearInfo(root)
                    if info.kind == "gear" and not info.isStory and info.rank >= 1 and info.rank <= 4 then
                        local upgLvl = GetUpgradeLevel(root)
                        upgradeables[#upgradeables + 1] = {
                            guid = root,
                            name = GetEntityDisplayName(root, info.statId),
                            rank = info.rank,
                            tierCN = RANK_CN[info.rank] or "?",
                            owner = cname,
                            equipped = true,
                            upgLvl = upgLvl,
                            cat = info.category,
                            nextCost = UPGRADE_COSTS[upgLvl] or 0,
                        }
                    end
                end
            end
        end
    end

    -- 2. Recursively scan all party backpacks (including sorting bags AND forge boxes)
    local function walk(containerGuid, ownerName, depth)
        if depth > 4 or not containerGuid or containerGuid == "" then return end
        local items = GetContainerItems(containerGuid)
        for _, root in ipairs(items) do
            if not seen[root] then
                seen[root] = true
                local isEq = (eqMap[root] ~= nil or eqMap[CleanGuid(root)] ~= nil)
                if not isEq then
                    local okEq, eqFlag = pcall(Osi.IsEquipped, root)
                    if okEq and eqFlag == 1 then isEq = true end
                end
                if not isEq then
                    local info = GetItemGearInfo(root)
                    if info.kind == "crystal" and info.rank >= 1 and info.rank <= 4 then
                        crystalStacks[info.rank][#crystalStacks[info.rank] + 1] = {
                            guid = root,
                            rank = info.rank,
                            amount = info.amount,
                        }
                        crystalTotals[info.rank] = crystalTotals[info.rank] + info.amount
                    elseif info.kind == "gear" and not info.isStory and info.rank >= 1 and info.rank <= 4 then
                        local upgLvl = GetUpgradeLevel(root)
                        local nm = GetEntityDisplayName(root, info.statId)
                        local isWare = IsItemMarkedAsWare(root)
                        if upgLvl == 0 then
                            fusables[#fusables + 1] = {
                                guid = root,
                                name = nm,
                                rank = info.rank,
                                tierCN = RANK_CN[info.rank] or "?",
                                owner = ownerName,
                                isWare = isWare,
                                statId = info.statId,
                            }
                        end
                        upgradeables[#upgradeables + 1] = {
                            guid = root,
                            name = nm,
                            rank = info.rank,
                            tierCN = RANK_CN[info.rank] or "?",
                            owner = ownerName,
                            equipped = false,
                            upgLvl = upgLvl,
                            cat = info.category,
                            nextCost = UPGRADE_COSTS[upgLvl] or 0,
                        }
                    else
                        local e = Ext.Entity.Get(root)
                        if e and e.InventoryOwner and e.InventoryOwner.Inventories then
                            walk(root, ownerName, depth + 1)
                        end
                    end
                end
            end
        end
    end

    for _, cid in ipairs(partyChars) do
        walk(cid, GetEntityDisplayName(cid, "队友"), 0)
    end

    table.sort(fusables, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.isWare ~= b.isWare then return a.isWare end
        return a.name < b.name
    end)

    table.sort(upgradeables, function(a, b)
        if a.equipped ~= b.equipped then return a.equipped end
        if a.rank ~= b.rank then return a.rank > b.rank end
        if a.upgLvl ~= b.upgLvl then return a.upgLvl > b.upgLvl end
        return a.name < b.name
    end)

    return {
        crystalStacks = crystalStacks,
        crystalTotals = crystalTotals,
        fusables = fusables,
        upgradeables = upgradeables,
    }
end

local function BroadcastForgeState(statusMsg, statusColor)
    local snap = ScanPartyInventoryFull()
    local payload = {
        crystals = snap.crystalTotals,
        fusables = snap.fusables,
        upgradeables = snap.upgradeables,
        statusMsg = statusMsg or "",
        statusColor = statusColor or "info",
        recentLogs = recentLogs,
    }
    pcall(Ext.Net.BroadcastMessage, CH_STATE, Ext.Json.Stringify(payload))
end

-- =========================================================
-- Dedicated UI Handlers (Zero-Drag Fusion & In-Place Upgrade!)
-- =========================================================
local function RunFusionTriples(triples, recipient)
    local dropped = GetDroppedTable()
    local plan = {}
    local crystalTake = {}
    local outputs = {}

    for _, tri in ipairs(triples) do
        local sum = tri[1].rank + tri[2].rank + tri[3].rank
        local targetFloat = (sum / 3.0) + 1.0
        local baseRank = math.floor(targetFloat)
        local frac = targetFloat - baseRank
        local outRank = baseRank
        if frac > 0.01 and (Ext.Math.Random(1, 100) <= math.floor(frac * 100 + 0.5)) then
            outRank = outRank + 1
        end
        if outRank < 1 then outRank = 1 end
        if outRank > 4 then outRank = 4 end

        local outTier = TIER_ORDER[outRank]
        local sid, tpl = PickGearFromTier(outTier, dropped)
        if sid and tpl then
            local cname = GetTemplateDisplayName(tpl, sid)
            outputs[#outputs + 1] = { sid = sid, tpl = tpl, tier = outTier, rank = outRank, name = cname }
            for _, u in ipairs(tri) do
                if u.kind == "gear" then
                    plan[#plan + 1] = { kind = "gear", guid = u.guid }
                elseif u.kind == "crystal" then
                    crystalTake[u.guid] = (crystalTake[u.guid] or 0) + 1
                end
            end
        end
    end

    if #outputs == 0 then return {} end

    for cg, cnt in pairs(crystalTake) do
        plan[#plan + 1] = { kind = "crystal", guid = cg, take = cnt }
    end
    ConsumeUnits(plan)
    SaveDroppedTable(dropped)

    if recipient and recipient ~= "" then
        for _, out in ipairs(outputs) do
            pcall(Osi.TemplateAddTo, out.tpl, recipient, 1, 1)
            AddRecentLog(string.format("【%s】%s", TIER_CN[out.tier] or out.tier, out.name))
        end
    end
    return outputs
end

local function BuildTriplesFromUnits(byRank, allowMixLeftovers)
    local triples = {}
    local leftovers = {}
    for r = 1, 4 do
        local bucket = byRank[r]
        local idx = 1
        while idx + 2 <= #bucket do
            triples[#triples + 1] = { bucket[idx], bucket[idx + 1], bucket[idx + 2] }
            idx = idx + 3
        end
        while idx <= #bucket do
            leftovers[#leftovers + 1] = bucket[idx]
            idx = idx + 1
        end
    end
    if allowMixLeftovers then
        local lIdx = 1
        while lIdx + 2 <= #leftovers do
            triples[#triples + 1] = { leftovers[lIdx], leftovers[lIdx + 1], leftovers[lIdx + 2] }
            lIdx = lIdx + 3
        end
    end
    return triples
end

local function HandleUIFuseSelected(data)
    if busyContainers["__UI__"] then return end
    busyContainers["__UI__"] = true
    local msg, col = "", "info"
    pcall(function()
        local guids = (type(data) == "table" and type(data.guids) == "table") and data.guids or {}
        local eqMap = CollectPartyEquippedMap()
        local byRank = { {}, {}, {}, {} }
        local seen = {}
        local total = 0

        for _, g in ipairs(guids) do
            local root = ResolveStackRoot(g)
            if not seen[root] and not eqMap[root] and not eqMap[CleanGuid(root)] then
                seen[root] = true
                local okEq, eqFlag = pcall(Osi.IsEquipped, root)
                if not (okEq and eqFlag == 1) then
                    local info = GetItemGearInfo(root)
                    if info.kind == "gear" and not info.isStory and info.rank >= 1 and info.rank <= 4 and GetUpgradeLevel(root) == 0 then
                        byRank[info.rank][#byRank[info.rank] + 1] = { kind = "gear", guid = root, rank = info.rank }
                        total = total + 1
                    end
                end
            end
        end

        if total < 3 then
            msg = string.format("至少需要勾选 3 件装备（当前有效 %d 件）", total)
            col = "error"
            return
        end

        local triples = BuildTriplesFromUnits(byRank, true)
        local host = Osi.GetHostCharacter()
        local outputs = RunFusionTriples(triples, host)
        if #outputs > 0 then
            msg = string.format("批量融合成功！消耗 %d 件装备，获得 %d 件新装备（已发至主角背包）", #outputs * 3, #outputs)
            col = "ok"
            ShowOverheadMsg(host, "HB_MSG_FUSION_OK")
        else
            msg = "融合失败：未找到可用目标装备"
            col = "error"
        end
    end)
    Ext.Timer.WaitFor(180, function()
        busyContainers["__UI__"] = nil
        BroadcastForgeState(msg, col)
    end)
end

local function HandleUIFuseQuick(data)
    if busyContainers["__UI__"] then return end
    busyContainers["__UI__"] = true
    local msg, col = "", "info"
    pcall(function()
        local mode = (type(data) == "table") and data.mode or ""
        local snap = ScanPartyInventoryFull()
        local host = Osi.GetHostCharacter()
        local byRank = { {}, {}, {}, {} }
        local maxTriples = nil

        if mode == "wares" then
            for _, item in ipairs(snap.fusables) do
                if item.isWare then
                    byRank[item.rank][#byRank[item.rank] + 1] = { kind = "gear", guid = item.guid, rank = item.rank }
                end
            end
            local triples = BuildTriplesFromUnits(byRank, false)
            if #triples == 0 then
                msg = "全队背包中没有满 3 件的同品质「杂物」装备"
                col = "error"
                return
            end
            local outputs = RunFusionTriples(triples, host)
            msg = string.format("杂物批量融合成功！消耗 %d 件杂物，生成 %d 件新装备！", #outputs * 3, #outputs)
            col = "ok"
            ShowOverheadMsg(host, "HB_MSG_WFUS_OK")
            return
        end

        -- Crystal quick fusion: c_once_1..4 or c_all_1..4
        local kind, rStr = mode:match("^c_(%a+)_(%d)$")
        local r = tonumber(rStr)
        if kind and r and r >= 1 and r <= 4 then
            local avail = snap.crystalTotals[r] or 0
            if avail < 3 then
                msg = string.format("%s阶融合水晶不足 3 个（当前共 %d 个）", RANK_CN[r], avail)
                col = "error"
                return
            end
            local wantUnits = (kind == "once") and 3 or (math.floor(avail / 3) * 3)
            local added = 0
            for _, st in ipairs(snap.crystalStacks[r]) do
                local take = math.min(st.amount, wantUnits - added)
                for _ = 1, take do
                    byRank[r][#byRank[r] + 1] = { kind = "crystal", guid = st.guid, rank = r }
                    added = added + 1
                end
                if added >= wantUnits then break end
            end
            local triples = BuildTriplesFromUnits(byRank, false)
            local outputs = RunFusionTriples(triples, host)
            if #outputs > 0 then
                msg = string.format("水晶融合成功！消耗 %d 个%s阶水晶，生成 %d 件新装备！", #outputs * 3, RANK_CN[r], #outputs)
                col = "ok"
                ShowOverheadMsg(host, "HB_MSG_FUSION_OK")
            end
        end
    end)
    Ext.Timer.WaitFor(180, function()
        busyContainers["__UI__"] = nil
        BroadcastForgeState(msg, col)
    end)
end

local function HandleUIUpgradeItem(data)
    if busyContainers["__UI__"] then return end
    busyContainers["__UI__"] = true
    local msg, col = "", "info"
    pcall(function()
        local rawGuid = (type(data) == "table") and data.guid or nil
        if not rawGuid or rawGuid == "" then return end
        local root = ResolveStackRoot(rawGuid)
        local info = GetItemGearInfo(root)
        if info.kind ~= "gear" or info.isStory or info.rank < 1 then
            msg = "该物品不可强化"
            col = "error"
            return
        end
        local curLvl = GetUpgradeLevel(root)
        if curLvl >= 3 then
            msg = "该装备已达到最高强化等级 (+3)"
            col = "error"
            return
        end
        local need = UPGRADE_COSTS[curLvl] or 2
        local snap = ScanPartyInventoryFull()

        -- Gather eligible crystals (rank >= item.rank, lowest eligible tier first!)
        local totalAvail = 0
        for r = info.rank, 4 do
            totalAvail = totalAvail + (snap.crystalTotals[r] or 0)
        end
        if totalAvail < need then
            msg = string.format("同阶或高阶融合水晶不足：需要 %d 个（当前可用 %d 个）", need, totalAvail)
            col = "error"
            return
        end

        local plan = {}
        local remain = need
        for r = info.rank, 4 do
            for _, st in ipairs(snap.crystalStacks[r]) do
                if remain <= 0 then break end
                local take = math.min(remain, st.amount)
                plan[#plan + 1] = { kind = "crystal", guid = st.guid, take = take }
                remain = remain - take
            end
            if remain <= 0 then break end
        end

        ConsumeUnits(plan)
        local nextLvl = curLvl + 1
        local stId = "HB_UPG_" .. info.category .. "_" .. nextLvl
        pcall(Osi.ApplyStatus, root, stId, -1.0, 1)
        SyncAllPartyForgeBonuses()

        local nm = GetEntityDisplayName(root, info.statId)
        local line = string.format("强化成功：%s -> +%d（消耗 %d 水晶）", nm, nextLvl, need)
        AddRecentLog(line)
        msg = line
        col = "ok"
        ShowOverheadMsg(Osi.GetHostCharacter(), "HB_MSG_UPGRADE_OK")
    end)
    Ext.Timer.WaitFor(180, function()
        busyContainers["__UI__"] = nil
        BroadcastForgeState(msg, col)
    end)
end

Ext.RegisterNetListener(CH_REQ_STATE, function(_, _, _)
    pcall(BroadcastForgeState, "", "info")
end)

Ext.RegisterNetListener(CH_FUSE_SEL, function(_, payload, _)
    local ok, data = pcall(Ext.Json.Parse, payload)
    if ok then HandleUIFuseSelected(data) end
end)

Ext.RegisterNetListener(CH_FUSE_QUICK, function(_, payload, _)
    local ok, data = pcall(Ext.Json.Parse, payload)
    if ok then HandleUIFuseQuick(data) end
end)

Ext.RegisterNetListener(CH_UPG_ITEM, function(_, payload, _)
    local ok, data = pcall(Ext.Json.Parse, payload)
    if ok then HandleUIUpgradeItem(data) end
end)

-- =========================================================
-- Auto-Grant Boxes & Hotbar Buttons
-- =========================================================
local function PartyHasTemplate(tplGuid)
    local okH, host = pcall(Osi.GetHostCharacter)
    if okH and host and host ~= "" then
        local okC, cnt = pcall(Osi.TemplateIsInPartyInventory, tplGuid, host, 0)
        if okC and cnt and cnt > 0 then return true end
    end
    local okAll, items = pcall(Ext.Entity.GetAllEntitiesWithComponent, "ServerItem")
    if okAll and items then
        for _, ent in pairs(items) do
            if ent.ServerItem and ent.ServerItem.Template and ent.ServerItem.Template.Id then
                if CleanGuid(ent.ServerItem.Template.Id) == tplGuid then
                    return true
                end
            end
        end
    end
    return false
end

local function EnsureForgeBoxesAndSpells()
    local okH, host = pcall(Osi.GetHostCharacter)
    if not okH or not host or host == "" then return end

    if not PartyHasTemplate(FUSION_BOX_TPL) then
        pcall(Osi.TemplateAddTo, FUSION_BOX_TPL, host, 1, 1)
    end
    if not PartyHasTemplate(UPGRADE_BOX_TPL) then
        pcall(Osi.TemplateAddTo, UPGRADE_BOX_TPL, host, 1, 1)
    end

    for _, sp in ipairs({ SPELL_OPEN_UI, SPELL_FUSION, SPELL_WFUSION, SPELL_UPGRADE }) do
        local okHas, has = pcall(Osi.HasSpell, host, sp)
        if not okHas or has ~= 1 then
            pcall(Osi.AddSpell, host, sp, 0, 1)
        end
    end
end

-- =========================================================
-- Legacy Box Handlers (Also Upgraded with Fixed Stack Logic!)
-- =========================================================
local function ProcessFusionBox(boxGuid, casterGuid)
    if busyContainers[boxGuid] then return end
    busyContainers[boxGuid] = true
    pcall(function()
        local rawItems = GetContainerItems(boxGuid)
        local byRank = { {}, {}, {}, {} }
        local totalUnits = 0

        for _, g in ipairs(rawItems) do
            local info = GetItemGearInfo(g)
            if info.kind == "gear" and not info.isStory and info.rank >= 1 and info.rank <= 4 then
                byRank[info.rank][#byRank[info.rank] + 1] = { kind = "gear", guid = info.guid, rank = info.rank }
                totalUnits = totalUnits + 1
            elseif info.kind == "crystal" and info.rank >= 1 and info.rank <= 4 then
                for _ = 1, info.amount do
                    byRank[info.rank][#byRank[info.rank] + 1] = { kind = "crystal", guid = info.guid, rank = info.rank }
                end
                totalUnits = totalUnits + info.amount
            end
        end

        if totalUnits < 3 then
            ShowOverheadMsg(casterGuid, "HB_MSG_FUSION_LOW")
            Ext.Utils.Print(string.format("[装备融合匣] 材料不足 %d/3，匣内共 %d 个对象：", totalUnits, #rawItems))
            for _, g in ipairs(rawItems) do
                local inf = GetItemGearInfo(g)
                Ext.Utils.Print(string.format("  - guid=%s kind=%s rank=%s amt=%s sid=%s story=%s", tostring(g), tostring(inf.kind), tostring(inf.rank), tostring(inf.amount), tostring(inf.statId), tostring(inf.isStory)))
            end
            return
        end

        local triples = BuildTriplesFromUnits(byRank, true)
        local recipient = (casterGuid and casterGuid ~= "") and casterGuid or Osi.GetHostCharacter()
        local outputs = RunFusionTriples(triples, recipient)
        if #outputs > 0 then
            ShowOverheadMsg(recipient, "HB_MSG_FUSION_OK")
        end
    end)
    Ext.Timer.WaitFor(200, function() busyContainers[boxGuid] = nil end)
end

local function ProcessUpgradeBox(boxGuid, casterGuid)
    if busyContainers[boxGuid] then return end
    busyContainers[boxGuid] = true
    pcall(function()
        local rawItems = GetContainerItems(boxGuid)
        local gears = {}
        local crystals = {}
        local firstStillHere = false
        local firstGuid = firstGearByBox[boxGuid]

        for _, g in ipairs(rawItems) do
            local info = GetItemGearInfo(g)
            if info.kind == "gear" and not info.isStory and info.rank >= 1 then
                gears[#gears + 1] = info
                if firstGuid and info.guid == firstGuid then firstStillHere = true end
            elseif info.kind == "crystal" then
                crystals[#crystals + 1] = info
            end
        end

        if #gears == 0 then
            firstGearByBox[boxGuid] = nil
            ShowOverheadMsg(casterGuid, "HB_MSG_UPGRADE_NOG")
            return
        end

        local targetGear = nil
        if firstStillHere then
            for _, g in ipairs(gears) do
                if g.guid == firstGuid then targetGear = g; break end
            end
        end
        if not targetGear then
            table.sort(gears, function(a, b) return a.rank > b.rank end)
            targetGear = gears[1]
        end

        local curLvl = GetUpgradeLevel(targetGear.guid)
        if curLvl >= 3 then
            ShowOverheadMsg(casterGuid, "HB_MSG_UPGRADE_MAX")
            return
        end

        local need = UPGRADE_COSTS[curLvl] or 2
        local fodderCrystals = {}
        local fodderGears = {}
        local totalFodder = 0

        for _, c in ipairs(crystals) do
            if c.rank >= targetGear.rank then
                fodderCrystals[#fodderCrystals + 1] = c
                totalFodder = totalFodder + c.amount
            end
        end
        for _, g in ipairs(gears) do
            if g.guid ~= targetGear.guid and g.rank >= targetGear.rank then
                fodderGears[#fodderGears + 1] = g
                totalFodder = totalFodder + 1
            end
        end

        if totalFodder < need then
            ShowOverheadMsg(casterGuid, "HB_MSG_UPGRADE_LOW")
            return
        end

        table.sort(fodderCrystals, function(a, b) return a.rank < b.rank end)
        table.sort(fodderGears, function(a, b) return a.rank < b.rank end)

        local plan = {}
        local remain = need
        for _, c in ipairs(fodderCrystals) do
            if remain <= 0 then break end
            local take = math.min(remain, c.amount)
            plan[#plan + 1] = { kind = "crystal", guid = c.guid, take = take }
            remain = remain - take
        end
        for _, g in ipairs(fodderGears) do
            if remain <= 0 then break end
            plan[#plan + 1] = { kind = "gear", guid = g.guid }
            remain = remain - 1
        end

        ConsumeUnits(plan)
        local nextLvl = curLvl + 1
        local statusId = "HB_UPG_" .. targetGear.category .. "_" .. nextLvl
        pcall(Osi.ApplyStatus, targetGear.guid, statusId, -1.0, 1)

        local recipient = (casterGuid and casterGuid ~= "") and casterGuid or Osi.GetHostCharacter()
        if recipient and recipient ~= "" then
            pcall(Osi.ToInventory, targetGear.guid, recipient, 1, 1, 1)
            ShowOverheadMsg(recipient, "HB_MSG_UPGRADE_OK")
        end
        firstGearByBox[boxGuid] = nil
        SyncAllPartyForgeBonuses()
    end)
    Ext.Timer.WaitFor(200, function() busyContainers[boxGuid] = nil end)
end

local function TrackFirstGearInUpgradeBox(itemGuid, containerGuid)
    if not containerGuid or containerGuid == "" then return end
    if GetItemTemplateGuid(containerGuid) ~= UPGRADE_BOX_TPL then return end
    if not firstGearByBox[containerGuid] then
        local info = GetItemGearInfo(itemGuid)
        if info.kind == "gear" then
            firstGearByBox[containerGuid] = info.guid
        end
    end
end

Ext.Osiris.RegisterListener("AddedTo", 3, "after", function(itemGuid, containerGuid, _)
    pcall(TrackFirstGearInUpgradeBox, itemGuid, containerGuid)
end)

-- =========================================================
-- Hotbar Action Dispatcher
-- =========================================================
local lastTriggerAt = {}

local function DispatchForgeAction(caster, action)
    local key = tostring(caster) .. ":" .. action
    if lastTriggerAt[key] then return end
    lastTriggerAt[key] = true
    Ext.Timer.WaitFor(350, function() lastTriggerAt[key] = nil end)

    if action == "open_ui" then
        pcall(Ext.Net.BroadcastMessage, CH_OPEN_UI, "")
        BroadcastForgeState("", "info")
    elseif action == "fusion" then
        local boxGuid = FindBoxForCaster(caster, FUSION_BOX_TPL)
        if not boxGuid then ShowOverheadMsg(caster, "HB_MSG_FUSION_NO"); return end
        ProcessFusionBox(boxGuid, caster)
    elseif action == "wfusion" then
        HandleUIFuseQuick({ mode = "wares" })
    elseif action == "upgrade" then
        local boxGuid = FindBoxForCaster(caster, UPGRADE_BOX_TPL)
        if not boxGuid then ShowOverheadMsg(caster, "HB_MSG_UPGRADE_NO"); return end
        ProcessUpgradeBox(boxGuid, caster)
    end
end

Ext.Osiris.RegisterListener("UsingSpell", 5, "after", function(caster, spell, _, _, _)
    pcall(function()
        if spell == SPELL_OPEN_UI then DispatchForgeAction(caster, "open_ui")
        elseif spell == SPELL_FUSION then DispatchForgeAction(caster, "fusion")
        elseif spell == SPELL_WFUSION then DispatchForgeAction(caster, "wfusion")
        elseif spell == SPELL_UPGRADE then DispatchForgeAction(caster, "upgrade") end
    end)
end)

Ext.Osiris.RegisterListener("CastedSpell", 5, "after", function(caster, spell, _, _, _)
    pcall(function()
        if spell == SPELL_OPEN_UI then DispatchForgeAction(caster, "open_ui")
        elseif spell == SPELL_FUSION then DispatchForgeAction(caster, "fusion")
        elseif spell == SPELL_WFUSION then DispatchForgeAction(caster, "wfusion")
        elseif spell == SPELL_UPGRADE then DispatchForgeAction(caster, "upgrade") end
    end)
end)

Ext.Osiris.RegisterListener("StatusApplied", 4, "after", function(target, status, _, _)
    pcall(function()
        if status == "HB_PING_UI" then DispatchForgeAction(target, "open_ui")
        elseif status == "HB_PING_FUSION" then DispatchForgeAction(target, "fusion")
        elseif status == "HB_PING_WFUSION" then DispatchForgeAction(target, "wfusion")
        elseif status == "HB_PING_UPGRADE" then DispatchForgeAction(target, "upgrade") end
    end)
end)

Ext.Osiris.RegisterListener("LevelGameplayStarted", 2, "after", function(_, _)
    Ext.Timer.WaitFor(800, function()
        pcall(EnsureForgeBoxesAndSpells)
        pcall(SyncAllPartyForgeBonuses)
    end)
end)

Ext.Events.SessionLoaded:Subscribe(function()
    Ext.Timer.WaitFor(1200, function()
        pcall(EnsureForgeBoxesAndSpells)
        pcall(SyncAllPartyForgeBonuses)
    end)
end)
'''

BOOTSTRAP_CLIENT_LUA = r'''-- Dedicated In-Game ImGui Forge UI (Toggle with F9 or 【打开融合强化工坊】 hotbar button)
local CH_OPEN_UI    = "HBForge_OpenUI"
local CH_REQ_STATE  = "HBForge_RequestState"
local CH_STATE      = "HBForge_State"
local CH_FUSE_SEL   = "HBForge_FuseSelected"
local CH_FUSE_QUICK = "HBForge_FuseQuick"
local CH_UPG_ITEM   = "HBForge_UpgradeItem"

local RANK_COLORS = {
    [1] = { 0.25, 0.88, 0.35, 1.0 }, -- 绿
    [2] = { 0.30, 0.65, 1.00, 1.0 }, -- 蓝
    [3] = { 0.78, 0.40, 1.00, 1.0 }, -- 紫
    [4] = { 1.00, 0.68, 0.12, 1.0 }, -- 橙
}
local COL_OK    = { 0.30, 0.92, 0.45, 1.0 }
local COL_ERR   = { 1.00, 0.38, 0.35, 1.0 }
local COL_INFO  = { 0.85, 0.90, 1.00, 1.0 }
local COL_GOLD  = { 1.00, 0.84, 0.30, 1.0 }
local COL_MUTED = { 0.68, 0.70, 0.75, 1.0 }

local state = {
    crystals = { 0, 0, 0, 0 },
    fusables = {},
    upgradeables = {},
    recentLogs = {},
    statusMsg = "按 F9 可随时开关本窗口；无需任何拖动，勾选装备或点水晶按钮即可融合/强化！",
    statusColor = "info",
}

local selectedGuids = {}
local fuseRankFilter = 0 -- 0=All, 1..4=Rank
local fuseSearch = ""
local upgOnlyEquipped = true
local upgSearch = ""

local ui = {}

local function ClearChildren(parent)
    if not parent or not parent.Children then return end
    local copy = {}
    for _, ch in pairs(parent.Children) do
        copy[#copy + 1] = ch
    end
    for _, ch in ipairs(copy) do
        pcall(function() ch:Destroy() end)
    end
end

local function RequestRefresh()
    pcall(Ext.Net.PostMessageToServer, CH_REQ_STATE, "{}")
end

local function CountSelected()
    local n = 0
    for _, v in pairs(selectedGuids) do
        if v then n = n + 1 end
    end
    return n
end

local function UpdateFuseActionLabel()
    if not ui.fuseSelBtn or not ui.fuseCountTxt then return end
    local n = CountSelected()
    local groups = math.floor(n / 3)
    ui.fuseCountTxt.Label = string.format("已选 %d 件（可融合 %d 组，剩 %d 件）", n, groups, n - groups * 3)
    ui.fuseSelBtn.Label = string.format("【融合已选装备（批量 %d 组）】", groups)
end

local function MatchesSearch(text, query)
    if not query or query == "" then return true end
    return string.find(string.lower(tostring(text or "")), string.lower(query), 1, true) ~= nil
end

local function RebuildFusionList()
    if not ui.fuseListWin then return end
    ClearChildren(ui.fuseListWin)

    local tbl = ui.fuseListWin:AddTable("HBFuseTbl", 4)
    tbl.RowBg = true
    tbl.Borders = true
    tbl.SizingStretchProp = true
    tbl:AddColumn("选", nil, 1)
    tbl:AddColumn("品质", nil, 2)
    tbl:AddColumn("装备名称", nil, 10)
    tbl:AddColumn("归属 / 标记", nil, 4)

    local visibleItems = {}
    for _, item in ipairs(state.fusables or {}) do
        local okRank = (fuseRankFilter == 0 or item.rank == fuseRankFilter)
        local okSearch = MatchesSearch(item.name, fuseSearch) or MatchesSearch(item.owner, fuseSearch)
        if okRank and okSearch then
            visibleItems[#visibleItems + 1] = item
        end
    end

    ui.visibleFusables = visibleItems

    if #visibleItems == 0 then
        local r = tbl:AddRow()
        r:AddCell():AddText("-")
        r:AddCell():AddText("-")
        r:AddCell():AddText("当前筛选条件下没有可融合的未装备魔法装备")
        r:AddCell():AddText("-")
    else
        for idx, item in ipairs(visibleItems) do
            local r = tbl:AddRow()
            local c1 = r:AddCell()
            local chk = c1:AddCheckbox("##chk_" .. idx, selectedGuids[item.guid] == true)
            chk.OnChange = function(box)
                if box.Checked then
                    selectedGuids[item.guid] = true
                else
                    selectedGuids[item.guid] = nil
                end
                UpdateFuseActionLabel()
            end

            local c2 = r:AddCell()
            local tRank = c2:AddText("【" .. (item.tierCN or "?") .. "】")
            if RANK_COLORS[item.rank] then tRank:SetColor("Text", RANK_COLORS[item.rank]) end

            local c3 = r:AddCell()
            local tName = c3:AddText(item.name or "未知装备")
            if RANK_COLORS[item.rank] then tName:SetColor("Text", RANK_COLORS[item.rank]) end

            local c4 = r:AddCell()
            local tag = item.isWare and ((item.owner or "") .. " [杂物]") or (item.owner or "")
            local tOwn = c4:AddText(tag)
            if item.isWare then tOwn:SetColor("Text", COL_GOLD) else tOwn:SetColor("Text", COL_MUTED) end
        end
    end

    UpdateFuseActionLabel()
end

local function CalcEligibleCrystals(minRank)
    local total = 0
    for r = minRank, 4 do
        total = total + (state.crystals[r] or 0)
    end
    return total
end

local function RebuildUpgradeList()
    if not ui.upgListWin then return end
    ClearChildren(ui.upgListWin)

    local tbl = ui.upgListWin:AddTable("HBUpgTbl", 5)
    tbl.RowBg = true
    tbl.Borders = true
    tbl.SizingStretchProp = true
    tbl:AddColumn("品质", nil, 2)
    tbl:AddColumn("装备名称", nil, 9)
    tbl:AddColumn("状态 / 归属", nil, 4)
    tbl:AddColumn("强化", nil, 2)
    tbl:AddColumn("一键强化", nil, 5)

    local shown = 0
    for idx, item in ipairs(state.upgradeables or {}) do
        local okEq = (not upgOnlyEquipped) or item.equipped
        local okSearch = MatchesSearch(item.name, upgSearch) or MatchesSearch(item.owner, upgSearch)
        if okEq and okSearch then
            shown = shown + 1
            local r = tbl:AddRow()

            local c1 = r:AddCell()
            local tRank = c1:AddText("【" .. (item.tierCN or "?") .. "】")
            if RANK_COLORS[item.rank] then tRank:SetColor("Text", RANK_COLORS[item.rank]) end

            local c2 = r:AddCell()
            local tName = c2:AddText(item.name or "未知装备")
            if RANK_COLORS[item.rank] then tName:SetColor("Text", RANK_COLORS[item.rank]) end

            local c3 = r:AddCell()
            local ownTxt = (item.equipped and "★已穿·" or "背包·") .. (item.owner or "")
            local tOwn = c3:AddText(ownTxt)
            if item.equipped then tOwn:SetColor("Text", COL_GOLD) else tOwn:SetColor("Text", COL_MUTED) end

            local c4 = r:AddCell()
            local tLvl = c4:AddText("+" .. tostring(item.upgLvl or 0))
            if (item.upgLvl or 0) >= 3 then tLvl:SetColor("Text", COL_GOLD)
            elseif (item.upgLvl or 0) > 0 then tLvl:SetColor("Text", COL_OK) end

            local c5 = r:AddCell()
            if (item.upgLvl or 0) >= 3 then
                local doneTxt = c5:AddText("已满级 (+3)")
                doneTxt:SetColor("Text", COL_GOLD)
            else
                local cost = item.nextCost or 2
                local avail = CalcEligibleCrystals(item.rank)
                local lbl = string.format("强化+%d (需%d晶)##u_%d", (item.upgLvl or 0) + 1, cost, idx)
                local btn = c5:AddButton(lbl)
                if avail < cost then
                    btn:SetColor("Text", COL_MUTED)
                else
                    btn:SetColor("Text", COL_OK)
                end
                btn.OnClick = function()
                    pcall(Ext.Net.PostMessageToServer, CH_UPG_ITEM, Ext.Json.Stringify({ guid = item.guid }))
                end
            end
        end
    end

    if shown == 0 then
        local r = tbl:AddRow()
        r:AddCell():AddText("-")
        r:AddCell():AddText("当前筛选条件下没有可强化装备")
        r:AddCell():AddText("-")
        r:AddCell():AddText("-")
        r:AddCell():AddText("-")
    end
end

local function RebuildCrystalHeaderAndLogs()
    if ui.cryTxt then
        local c = state.crystals or { 0, 0, 0, 0 }
        ui.cryTxt[1].Label = string.format("微光(绿) x%d", c[1] or 0)
        ui.cryTxt[2].Label = string.format("星辉(蓝) x%d", c[2] or 0)
        ui.cryTxt[3].Label = string.format("秘法(紫) x%d", c[3] or 0)
        ui.cryTxt[4].Label = string.format("神铸(橙) x%d", c[4] or 0)
    end
    if ui.statusTxt then
        ui.statusTxt.Label = state.statusMsg or ""
        if state.statusColor == "ok" then ui.statusTxt:SetColor("Text", COL_OK)
        elseif state.statusColor == "error" then ui.statusTxt:SetColor("Text", COL_ERR)
        else ui.statusTxt:SetColor("Text", COL_INFO) end
    end
    if ui.logGroup then
        ClearChildren(ui.logGroup)
        local logs = state.recentLogs or {}
        if #logs == 0 then
            local t = ui.logGroup:AddText("暂无融合/强化记录")
            t:SetColor("Text", COL_MUTED)
        else
            local maxShow = math.min(5, #logs)
            for i = 1, maxShow do
                local t = ui.logGroup:AddText("• " .. tostring(logs[i]))
                t:SetColor("Text", COL_OK)
            end
        end
    end
end

local function CreateForgeWindow()
    if ui.win then return end
    local win = Ext.IMGUI.NewWindow("装备融合与强化工坊 (快捷键 F9)")
    win.Open = false
    win.Closeable = true
    win:SetStyle("WindowMinSize", 760, 620)
    ui.win = win

    -- Top crystal summary bar
    ui.cryTxt = {}
    local titleLbl = win:AddText("全队水晶库存：")
    titleLbl:SetColor("Text", COL_GOLD)
    for r = 1, 4 do
        local t = win:AddText("x0")
        t.SameLine = true
        t:SetColor("Text", RANK_COLORS[r])
        ui.cryTxt[r] = t
        if r < 4 then
            local sep = win:AddText(" | ")
            sep.SameLine = true
            sep:SetColor("Text", COL_MUTED)
        end
    end
    local refBtn = win:AddButton("刷新背包")
    refBtn.SameLine = true
    refBtn.OnClick = function() RequestRefresh() end

    ui.statusTxt = win:AddText(state.statusMsg)
    ui.statusTxt:SetColor("Text", COL_INFO)
    win:AddSeparator()

    local tabBar = win:AddTabBar("HBForgeTabs")

    -- ==================== TAB 1: FUSION ====================
    local tabFuse = tabBar:AddTabItem("装备融合（三合一）")

    -- Quick crystal & ware fusion row
    tabFuse:AddText("免拖动一键融合：").SameLine = false
    local quickDefs = {
        { lbl = "3绿晶→1蓝",  mode = "c_once_1", r = 1 },
        { lbl = "绿晶全融",   mode = "c_all_1",  r = 1 },
        { lbl = "3蓝晶→1紫",  mode = "c_once_2", r = 2 },
        { lbl = "蓝晶全融",   mode = "c_all_2",  r = 2 },
        { lbl = "3紫晶→1橙",  mode = "c_once_3", r = 3 },
        { lbl = "紫晶全融",   mode = "c_all_3",  r = 3 },
        { lbl = "3橙晶→重铸橙", mode = "c_once_4", r = 4 },
        { lbl = "橙晶全融",   mode = "c_all_4",  r = 4 },
    }
    for i, q in ipairs(quickDefs) do
        local b = tabFuse:AddButton(q.lbl)
        if i > 1 and i ~= 5 then b.SameLine = true end
        b:SetColor("Text", RANK_COLORS[q.r])
        b.OnClick = function()
            pcall(Ext.Net.PostMessageToServer, CH_FUSE_QUICK, Ext.Json.Stringify({ mode = q.mode }))
        end
    end
    local wareBtn = tabFuse:AddButton("一键融合全队「杂物」装备")
    wareBtn.SameLine = true
    wareBtn:SetColor("Text", COL_GOLD)
    wareBtn.OnClick = function()
        pcall(Ext.Net.PostMessageToServer, CH_FUSE_QUICK, Ext.Json.Stringify({ mode = "wares" }))
    end

    tabFuse:AddSeparator()

    -- Filter & selection row
    local fBtns = {
        { lbl = "全部", r = 0 },
        { lbl = "绿装", r = 1 },
        { lbl = "蓝装", r = 2 },
        { lbl = "紫装", r = 3 },
        { lbl = "橙装", r = 4 },
    }
    for i, fb in ipairs(fBtns) do
        local b = tabFuse:AddButton(fb.lbl .. "##flt")
        if i > 1 then b.SameLine = true end
        if RANK_COLORS[fb.r] then b:SetColor("Text", RANK_COLORS[fb.r]) end
        b.OnClick = function()
            fuseRankFilter = fb.r
            RebuildFusionList()
        end
    end
    local selAllBtn = tabFuse:AddButton("全选当前列表")
    selAllBtn.SameLine = true
    selAllBtn.OnClick = function()
        for _, it in ipairs(ui.visibleFusables or {}) do
            selectedGuids[it.guid] = true
        end
        RebuildFusionList()
    end
    local selWareBtn = tabFuse:AddButton("仅勾选杂物")
    selWareBtn.SameLine = true
    selWareBtn.OnClick = function()
        selectedGuids = {}
        for _, it in ipairs(ui.visibleFusables or {}) do
            if it.isWare then selectedGuids[it.guid] = true end
        end
        RebuildFusionList()
    end
    local clrBtn = tabFuse:AddButton("清空勾选")
    clrBtn.SameLine = true
    clrBtn.OnClick = function()
        selectedGuids = {}
        RebuildFusionList()
    end

    local searchIn = tabFuse:AddInputText("搜索装备/队友")
    searchIn.OnChange = function(inp)
        fuseSearch = inp.Text or ""
        RebuildFusionList()
    end

    ui.fuseListWin = tabFuse:AddChildWindow("HBFuseListChild")
    ui.fuseListWin.Size = { 0, 265 }
    ui.fuseListWin:SetColor("ChildBg", { 0.08, 0.09, 0.12, 0.85 })

    ui.fuseCountTxt = tabFuse:AddText("已选 0 件（可融合 0 组）")
    ui.fuseCountTxt:SetColor("Text", COL_GOLD)
    ui.fuseSelBtn = tabFuse:AddButton("【融合已选装备（批量 0 组）】")
    ui.fuseSelBtn.SameLine = true
    ui.fuseSelBtn:SetColor("Text", COL_OK)
    ui.fuseSelBtn.OnClick = function()
        local list = {}
        for g, v in pairs(selectedGuids) do
            if v then list[#list + 1] = g end
        end
        if #list < 3 then
            state.statusMsg = "请至少勾选 3 件装备再点融合！"
            state.statusColor = "error"
            RebuildCrystalHeaderAndLogs()
            return
        end
        selectedGuids = {}
        pcall(Ext.Net.PostMessageToServer, CH_FUSE_SEL, Ext.Json.Stringify({ guids = list }))
    end

    tabFuse:AddSeparatorText("最近产出记录")
    ui.logGroup = tabFuse:AddGroup("HBRecentLogGrp")

    -- ==================== TAB 2: UPGRADE ====================
    local tabUpg = tabBar:AddTabItem("装备强化（+1 / +2 / +3）")
    local tipUpg = tabUpg:AddText("直接原地强化全队身上穿戴或背包里的装备（无需脱下、无需拖动）：+1/+2/+3 分别消耗 2/3/4 个同阶或高阶融合水晶")
    tipUpg:SetColor("Text", COL_INFO)

    local chkEq = tabUpg:AddCheckbox("仅显示全队已穿戴装备", true)
    chkEq.OnChange = function(box)
        upgOnlyEquipped = box.Checked
        RebuildUpgradeList()
    end
    local upgSearchIn = tabUpg:AddInputText("搜索要强化的装备")
    upgSearchIn.SameLine = true
    upgSearchIn.OnChange = function(inp)
        upgSearch = inp.Text or ""
        RebuildUpgradeList()
    end

    ui.upgListWin = tabUpg:AddChildWindow("HBUpgListChild")
    ui.upgListWin.Size = { 0, 420 }
    ui.upgListWin:SetColor("ChildBg", { 0.08, 0.09, 0.12, 0.85 })
end

local function ToggleForgeWindow(forceOpen)
    local ok, err = pcall(CreateForgeWindow)
    if not ok then
        Ext.Utils.PrintError("[HBForge] CreateForgeWindow error: " .. tostring(err))
        return
    end
    if forceOpen == true then
        ui.win.Open = true
    else
        ui.win.Open = not ui.win.Open
    end
    if ui.win.Open then
        RequestRefresh()
    end
end

Ext.Utils.Print("[HBForge] Client Forge UI loaded! Press F9 or click 【打开融合强化工坊】.")

Ext.RegisterNetListener(CH_OPEN_UI, function(_, _, _)
    pcall(ToggleForgeWindow, true)
end)

Ext.RegisterNetListener(CH_STATE, function(_, payload, _)
    local ok, data = pcall(Ext.Json.Parse, payload)
    if not ok or type(data) ~= "table" then return end
    state.crystals = data.crystals or { 0, 0, 0, 0 }
    state.fusables = data.fusables or {}
    state.upgradeables = data.upgradeables or {}
    state.recentLogs = data.recentLogs or {}
    if data.statusMsg and data.statusMsg ~= "" then
        state.statusMsg = data.statusMsg
        state.statusColor = data.statusColor or "info"
    end

    -- Prune stale selectedGuids no longer in fusables
    local validMap = {}
    for _, it in ipairs(state.fusables) do validMap[it.guid] = true end
    for g, _ in pairs(selectedGuids) do
        if not validMap[g] then selectedGuids[g] = nil end
    end

    CreateForgeWindow()
    RebuildCrystalHeaderAndLogs()
    RebuildFusionList()
    RebuildUpgradeList()
end)

Ext.Events.KeyInput:Subscribe(function(e)
    if e and e.Event == "KeyDown" and e.Repeat == false and e.Key == "F9" then
        pcall(ToggleForgeWindow, nil)
    end
end)
'''


def write_loca_xml(path: Path) -> None:
    root = ET.Element("contentList")
    for key, (handle, text) in HANDLES.items():
        el = ET.SubElement(root, "content", {"contentuid": handle, "version": "1"})
        el.text = text
    tree = ET.ElementTree(root)
    ET.indent(tree, space="  ")
    path.parent.mkdir(parents=True, exist_ok=True)
    tree.write(path, encoding="utf-8", xml_declaration=True)


def run(cmd: list[str]) -> None:
    res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0:
        raise RuntimeError(f"Command failed: {' '.join(cmd)}\nSTDOUT: {res.stdout}\nSTDERR: {res.stderr}")


def main() -> None:
    SCRATCH.mkdir(parents=True, exist_ok=True)
    if not BAK_PAK.exists() and OLD_PAK.exists():
        shutil.copy2(OLD_PAK, BAK_PAK)

    src_pak = BAK_PAK if BAK_PAK.exists() else OLD_PAK
    if BUILD_DIR.exists():
        shutil.rmtree(BUILD_DIR)
    BUILD_DIR.mkdir(parents=True)
    run([str(DIVINE), "-g", "bg3", "-a", "extract-package", "-s", str(src_pak), "-d", str(BUILD_DIR)])

    # Localization XML + compiled .loca
    for lang in ("Chinese", "English"):
        xml_path = BUILD_DIR / "Localization" / lang / "HomeBrew_EnemyRandomDrops.xml"
        loca_path = BUILD_DIR / "Localization" / lang / "HomeBrew_EnemyRandomDrops.loca"
        write_loca_xml(xml_path)
        run([str(DIVINE), "-g", "bg3", "-a", "convert-loca", "-s", str(xml_path), "-d", str(loca_path)])

    # RootTemplates _merged.lsx -> _merged.lsf
    rt_dir = BUILD_DIR / "Public" / "HomeBrew_EnemyRandomDrops" / "RootTemplates"
    rt_dir.mkdir(parents=True, exist_ok=True)
    lsx_path = rt_dir / "_merged.lsx"
    lsf_path = rt_dir / "_merged.lsf"
    lsx_path.write_text(ROOT_TEMPLATES_LSX, encoding="utf-8")
    run([str(DIVINE), "-g", "bg3", "-a", "convert-resource", "-s", str(lsx_path), "-d", str(lsf_path), "-i", "lsx", "-o", "lsf"])
    lsx_path.unlink()

    # Stats Data
    stats_dir = BUILD_DIR / "Public" / "HomeBrew_EnemyRandomDrops" / "Stats" / "Generated" / "Data"
    stats_dir.mkdir(parents=True, exist_ok=True)
    (stats_dir / "Object.txt").write_text(OBJECT_TXT, encoding="utf-8")
    (stats_dir / "Spell_Shout.txt").write_text(SPELL_SHOUT_TXT, encoding="utf-8")
    (stats_dir / "Status_BOOST.txt").write_text(build_status_boost_txt(), encoding="utf-8")

    # Server + Client Lua + Merged LootPools.lua (with Treasure Trove +121 Legendaries!)
    lua_dir = BUILD_DIR / "Mods" / "HomeBrew_EnemyRandomDrops" / "ScriptExtender" / "Lua"
    (lua_dir / "BootstrapServer.lua").write_text(BOOTSTRAP_SERVER_LUA, encoding="utf-8")
    (lua_dir / "BootstrapClient.lua").write_text(BOOTSTRAP_CLIENT_LUA, encoding="utf-8")
    if MERGED_LP.exists():
        shutil.copy2(MERGED_LP, lua_dir / "LootPools.lua")

    if OUT_PAK.exists():
        OUT_PAK.unlink()
    run([str(DIVINE), "-g", "bg3", "-a", "create-package", "-s", str(BUILD_DIR), "-d", str(OUT_PAK), "-c", "lz4"])
    print(f"Built v4 pak: {OUT_PAK} ({OUT_PAK.stat().st_size} bytes)")

    if "--no-install" not in sys.argv:
        shutil.copy2(OUT_PAK, OLD_PAK)
        print(f"Installed v4 pak -> {OLD_PAK} ({OLD_PAK.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
