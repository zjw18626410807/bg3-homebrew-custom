local MOD_UUID = "f9d2a718-3c6b-4e05-b841-9052d0010001"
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
local TIER_CN    = { Uncommon = "精良(绿)", Rare = "稀有(蓝)", Epic = "珍奇(紫)", Legendary = "传奇(橙)" }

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

local SPELL_FUSION  = "Shout_HB_TriggerFusion"
local SPELL_UPGRADE = "Shout_HB_TriggerUpgrade"
local SPELL_WFUSION = "Shout_HB_TriggerWareFusion"

local UPGRADE_COSTS = { [0] = 2, [1] = 3, [2] = 4 }

local EQUIP_SLOTS = {
    "Breast", "Helmet", "Cloak", "Gloves", "Boots", "Amulet", "Ring", "Ring2",
    "Melee Main Weapon", "Melee Offhand Weapon", "Ranged Main Weapon", "Ranged Offhand Weapon"
}
local ARMOR_SLOTS = {
    Breast = true,
    ["Melee Offhand Weapon"] = true,
}
local ACC_SLOTS = {
    Helmet = true, Cloak = true, Gloves = true, Boots = true, Amulet = true, Ring = true,
}

local firstGearByBox = {}
local busyContainers = {}

-- =========================================================
-- Helpers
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
    local ok, sid = pcall(Osi.GetStatString, itemGuid)
    if ok and type(sid) == "string" and sid ~= "" then
        return sid
    end
    local e = Ext.Entity.Get(itemGuid)
    if e and e.Data and e.Data.StatsId and e.Data.StatsId ~= "" then
        return e.Data.StatsId
    end
    return nil
end

local function GetStackAmountSafe(itemGuid)
    local ok, amt = pcall(Osi.GetStackAmount, itemGuid)
    if ok and type(amt) == "number" and amt >= 1 then
        return amt
    end
    return 1
end

local function ShowOverheadMsg(charGuid, msgStatusId)
    if not charGuid or charGuid == "" then return end
    pcall(Osi.ApplyStatus, charGuid, msgStatusId, 6.0, 1)
    Ext.Timer.WaitFor(1500, function()
        pcall(Osi.RemoveStatus, charGuid, msgStatusId)
    end)
end

local function GetItemGearInfo(itemGuid)
    local tpl = GetItemTemplateGuid(itemGuid)
    if tpl == FUSION_BOX_TPL or tpl == UPGRADE_BOX_TPL then
        return { kind = "box", tpl = tpl }
    end

    local cRank = CRYSTAL_RANK_BY_TPL[tpl]
    local sid = GetItemStatsId(itemGuid)
    if not cRank and sid then
        cRank = CRYSTAL_RANK_BY_STAT[sid]
    end
    if cRank then
        return {
            kind = "crystal",
            rank = cRank,
            amount = GetStackAmountSafe(itemGuid),
            guid = itemGuid,
            tpl = tpl,
        }
    end

    if not sid then return { kind = "other" } end
    local okS, stat = pcall(Ext.Stats.Get, sid)
    if not okS or not stat then return { kind = "other" } end

    local stype = tostring(SafeRead(stat, "ModifierList") or "")
    local category = nil
    if stype == "Weapon" then
        category = "WPN"
    elseif stype == "Armor" then
        local slot = tostring(SafeRead(stat, "Slot") or "")
        if ARMOR_SLOTS[slot] then
            category = "ARM"
        elseif ACC_SLOTS[slot] then
            category = "ACC"
        end
    end

    if not category then
        return { kind = "other" }
    end

    local rarity = tostring(SafeRead(stat, "Rarity") or "Common")
    local rank = TIER_RANK[rarity] or 0
    local isStory = false
    local okSt, st = pcall(Osi.IsStoryItem, itemGuid)
    if okSt and st == 1 then isStory = true end

    return {
        kind = "gear",
        category = category,
        rank = rank,
        rarity = rarity,
        statId = sid,
        isStory = isStory,
        guid = itemGuid,
        tpl = tpl,
    }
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

local function GetContainerItems(containerGuid)
    local items = {}
    local e = Ext.Entity.Get(containerGuid)
    if not e or not e.InventoryOwner or not e.InventoryOwner.Inventories then
        return items
    end
    for _, inv in pairs(e.InventoryOwner.Inventories) do
        if inv and inv.InventoryContainer and inv.InventoryContainer.Items then
            for _, itemObj in pairs(inv.InventoryContainer.Items) do
                local itemEnt = itemObj and itemObj.Item
                if itemEnt and itemEnt.Uuid and itemEnt.Uuid.EntityUuid then
                    items[#items + 1] = itemEnt.Uuid.EntityUuid
                end
            end
        end
    end
    return items
end

-- Recursively find a box by template inside an inventory (character or nested bags)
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
    -- 1. Prefer box carried by caster
    if casterGuid and casterGuid ~= "" then
        local found = FindBoxInEntity(Ext.Entity.Get(casterGuid), targetTpl, 0)
        if found then return found end
    end
    -- 2. Check all party members
    local okP, party = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
    if okP and party then
        for _, ent in pairs(party) do
            local found = FindBoxInEntity(ent, targetTpl, 0)
            if found then return found end
        end
    end
    -- 3. Fallback: scan all ServerItems (e.g. box placed on ground or in camp chest)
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
            pcall(Osi.RequestDelete, entry.guid)
        elseif entry.kind == "crystal" then
            local cur = GetStackAmountSafe(entry.guid)
            local remain = cur - entry.take
            if remain <= 0 then
                pcall(Osi.RequestDelete, entry.guid)
            else
                pcall(Osi.SetStackAmount, entry.guid, remain)
            end
        end
    end
end

-- =========================================================
-- Dropped Pool (Prefers unseen, resets tier when exhausted -> duplicates allowed!)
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
-- Enemy Drops (Gear + Independent Crystal Drop, same 50%/10%/1% rate)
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
        -- 100% guaranteed: 30% -> 3 items, 70% -> 2 items
        return (r <= 30) and 3 or 2
    elseif rank == "elite" then
        -- 100% guaranteed: 5% -> 3 items, 20% -> 2 items, 75% -> 1 item
        if r <= 5 then return 3
        elseif r <= 25 then return 2
        else return 1 end
    else
        -- normal: 1% -> 3 items, 10% -> 2 items, 50% -> 1 item (61% total)
        if r <= 1 then return 3
        elseif r <= 11 then return 2
        elseif r <= 61 then return 1
        else return 0 end
    end
end

local function RollCrystalDropCount(rank)
    local r = Ext.Math.Random(1, 100)
    if rank == "boss" then
        -- 100% guaranteed: 40% -> 3 crystals, 60% -> 2 crystals
        return (r <= 40) and 3 or 2
    elseif rank == "elite" then
        -- 100% guaranteed: 5% -> 3 crystals, 25% -> 2 crystals, 70% -> 1 crystal
        if r <= 5 then return 3
        elseif r <= 30 then return 2
        else return 1 end
    else
        -- normal: 1% -> 3 crystals, 10% -> 2 crystals, 50% -> 1 crystal (61% total)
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
    if host and Osi.IsEnemy(character, host) ~= 1 then return false end
    return true
end

Ext.Osiris.RegisterListener("Died", 1, "after", function(character)
    pcall(function()
        if not ShouldDropLoot(character) then return end

        local act = GetActByRegion(character)
        local rank = GetEnemyRank(character)
        local enemyLevel = Osi.GetLevel(character) or 1

        -- 1) Tiered Equipment drop roll
        local gearCount = RollGearDropCount(rank)
        if gearCount > 0 then
            local dropped = GetDroppedTable()
            local changed = false
            for _ = 1, gearCount do
                local tier = PickTierByActAndRank(act, rank, enemyLevel)
                local sid, tpl = PickGearFromTier(tier, dropped)
                if sid and tpl then
                    changed = true
                    Osi.TemplateAddTo(tpl, character, 1, 0)
                end
            end
            if changed then SaveDroppedTable(dropped) end
        end

        -- 2) Independent Tiered Fusion Crystal drop roll
        local cryCount = RollCrystalDropCount(rank)
        if cryCount > 0 then
            for _ = 1, cryCount do
                local tier = PickTierByActAndRank(act, rank, enemyLevel)
                local ctpl = CRYSTAL_TEMPLATES[tier]
                if ctpl then
                    Osi.TemplateAddTo(ctpl, character, 1, 0)
                end
            end
        end
    end)
end)

-- =========================================================
-- Equipped Gear Bonus Sync (Armor AC, Accessory Save/DC, Weapon+3 Crit)
-- =========================================================
local function ClearStatusSeries(charGuid, prefix, maxN)
    for i = 1, maxN do
        local sid = prefix .. i
        local ok, has = pcall(Osi.HasActiveStatus, charGuid, sid)
        if ok and has == 1 then
            pcall(Osi.RemoveStatus, charGuid, sid)
        end
    end
end

local function SyncCharacterForgeBonuses(charGuid)
    if not charGuid or charGuid == "" then return end
    local okP, isParty = pcall(Osi.IsPartyMember, charGuid, 1)
    if not okP or isParty ~= 1 then return end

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

    if ac > 0 then
        pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_AC_" .. ac, -1.0, 1)
    else
        ClearStatusSeries(charGuid, "HB_CHAR_AC_", 12)
    end
    if save > 0 then
        pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_SAVE_" .. save, -1.0, 1)
    else
        ClearStatusSeries(charGuid, "HB_CHAR_SAVE_", 20)
    end
    if dc > 0 then
        pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_DC_" .. dc, -1.0, 1)
    else
        ClearStatusSeries(charGuid, "HB_CHAR_DC_", 20)
    end
    if crit > 0 then
        pcall(Osi.ApplyStatus, charGuid, "HB_CHAR_CRIT_" .. crit, -1.0, 1)
    else
        ClearStatusSeries(charGuid, "HB_CHAR_CRIT_", 2)
    end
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
-- Auto-Grant Boxes & Active Trigger Buttons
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
        Ext.Utils.Print("[HomeBrewForge] 已发放【装备融合匣】至主角背包")
    end
    if not PartyHasTemplate(UPGRADE_BOX_TPL) then
        pcall(Osi.TemplateAddTo, UPGRADE_BOX_TPL, host, 1, 1)
        Ext.Utils.Print("[HomeBrewForge] 已发放【装备强化匣】至主角背包")
    end

    -- Grant the three 0-cost active buttons to the host character
    for _, sp in ipairs({ SPELL_FUSION, SPELL_WFUSION, SPELL_UPGRADE }) do
        local okHas, has = pcall(Osi.HasSpell, host, sp)
        if not okHas or has ~= 1 then
            pcall(Osi.AddSpell, host, sp, 0, 1)
        end
    end
end

-- =========================================================
-- Active Fusion Trigger (Batch-fuses ALL valid triples in 【装备融合匣】!)
-- =========================================================
local function ProcessFusionBox(boxGuid, casterGuid)
    if busyContainers[boxGuid] then return end
    busyContainers[boxGuid] = true
    local ok, err = pcall(function()
        local rawItems = GetContainerItems(boxGuid)
        -- Flatten every item/crystal stack into logical units for clean batch grouping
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
            Ext.Utils.Print(string.format("[装备融合匣] 有效材料不足：当前 %d/3 个。", totalUnits))
            return
        end

        -- 1. First form all same-tier triples (3绿->蓝, 3蓝->紫, 3紫->橙, 3橙->新橙)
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

        -- 2. Then form mixed triples from any >=3 leftovers (weighted rarity)
        local lIdx = 1
        while lIdx + 2 <= #leftovers do
            triples[#triples + 1] = { leftovers[lIdx], leftovers[lIdx + 1], leftovers[lIdx + 2] }
            lIdx = lIdx + 3
        end

        if #triples == 0 then
            ShowOverheadMsg(casterGuid, "HB_MSG_FUSION_LOW")
            return
        end

        local recipient = (casterGuid and casterGuid ~= "") and casterGuid or Osi.GetHostCharacter()
        local dropped = GetDroppedTable()
        local crystalTake = {}
        local gearDelete = {}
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
                outputs[#outputs + 1] = { sid = sid, tpl = tpl, tier = outTier }
                for _, u in ipairs(tri) do
                    if u.kind == "gear" then
                        gearDelete[#gearDelete + 1] = u.guid
                    elseif u.kind == "crystal" then
                        crystalTake[u.guid] = (crystalTake[u.guid] or 0) + 1
                    end
                end
            end
        end

        if #outputs == 0 then return end

        local plan = {}
        for _, g in ipairs(gearDelete) do
            plan[#plan + 1] = { kind = "gear", guid = g }
        end
        for cg, cnt in pairs(crystalTake) do
            plan[#plan + 1] = { kind = "crystal", guid = cg, take = cnt }
        end
        ConsumeUnits(plan)
        SaveDroppedTable(dropped)

        if recipient and recipient ~= "" then
            for _, out in ipairs(outputs) do
                Osi.TemplateAddTo(out.tpl, recipient, 1, 1)
            end
            ShowOverheadMsg(recipient, "HB_MSG_FUSION_OK")
            Ext.Utils.Print(string.format("[装备融合匣] 一键批量融合完成：共生成 %d 件新装备！", #outputs))
        end
    end)
    if not ok then
        Ext.Utils.PrintWarning("[HomeBrewForge] Fusion error: " .. tostring(err))
    end
    Ext.Timer.WaitFor(200, function() busyContainers[boxGuid] = nil end)
end

-- =========================================================
-- Zero-Drag Ware Fusion (Fuses ALL marked Wares magic gear across party!)
-- =========================================================
local function IsItemMarkedAsWare(itemGuid)
    local ent = Ext.Entity.Get(itemGuid)
    if not ent or not ent.ServerItem then return false end
    return SafeRead(ent.ServerItem, "DontAddToHotbar") == true
end

local function CollectPartyEquippedSet()
    local eq = {}
    local ok, party = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
    if not ok or not party then return eq end
    for _, ent in pairs(party) do
        if ent and ent.Uuid and ent.Uuid.EntityUuid then
            local cid = ent.Uuid.EntityUuid
            for _, slot in ipairs(EQUIP_SLOTS) do
                local okE, it = pcall(Osi.GetEquippedItem, cid, slot)
                if okE and it and it ~= "" then
                    eq[it] = true
                    eq[CleanGuid(it)] = true
                end
            end
        end
    end
    return eq
end

local function CollectWareGearRecursive(containerGuid, equippedSet, seen, outByRank, depth)
    if depth > 2 or not containerGuid or containerGuid == "" then return end
    local items = GetContainerItems(containerGuid)
    for _, g in ipairs(items) do
        if not seen[g] then
            seen[g] = true
            local tpl = GetItemTemplateGuid(g)
            if tpl ~= FUSION_BOX_TPL and tpl ~= UPGRADE_BOX_TPL then
                local isEq = equippedSet[g] or equippedSet[CleanGuid(g)]
                if not isEq then
                    local okEq, eqFlag = pcall(Osi.IsEquipped, g)
                    if okEq and eqFlag == 1 then isEq = true end
                end
                if not isEq then
                    if IsItemMarkedAsWare(g) then
                        local info = GetItemGearInfo(g)
                        if info.kind == "gear" and not info.isStory and info.rank >= 1 and info.rank <= 4 then
                            local upgLvl = GetUpgradeLevel(g)
                            if upgLvl == 0 then
                                outByRank[info.rank][#outByRank[info.rank] + 1] = info
                            end
                        end
                    else
                        -- Descend into regular sorting bags (never into forge boxes)
                        local e = Ext.Entity.Get(g)
                        if e and e.InventoryOwner and e.InventoryOwner.Inventories then
                            CollectWareGearRecursive(g, equippedSet, seen, outByRank, depth + 1)
                        end
                    end
                end
            end
        end
    end
end

local function ProcessWareFusion(casterGuid)
    if busyContainers["__WARE_FUSION__"] then return end
    busyContainers["__WARE_FUSION__"] = true
    local ok, err = pcall(function()
        local equippedSet = CollectPartyEquippedSet()
        local seen = {}
        local byRank = { {}, {}, {}, {} }

        local okP, party = pcall(Ext.Entity.GetAllEntitiesWithComponent, "PartyMember")
        if okP and party then
            for _, ent in pairs(party) do
                if ent and ent.Uuid and ent.Uuid.EntityUuid then
                    CollectWareGearRecursive(ent.Uuid.EntityUuid, equippedSet, seen, byRank, 0)
                end
            end
        elseif casterGuid and casterGuid ~= "" then
            CollectWareGearRecursive(casterGuid, equippedSet, seen, byRank, 0)
        end

        -- Strictly same-tier 3-to-1 triples (never mixes 2 Legendaries + 1 Green!)
        local triples = {}
        for r = 1, 4 do
            local bucket = byRank[r]
            local idx = 1
            while idx + 2 <= #bucket do
                triples[#triples + 1] = { rank = r, items = { bucket[idx], bucket[idx + 1], bucket[idx + 2] } }
                idx = idx + 3
            end
        end

        if #triples == 0 then
            ShowOverheadMsg(casterGuid, "HB_MSG_WFUS_LOW")
            Ext.Utils.Print("[一键融合杂物] 未找到满 3 件的同品质已标记杂物装备。")
            return
        end

        local recipient = (casterGuid and casterGuid ~= "") and casterGuid or Osi.GetHostCharacter()
        local dropped = GetDroppedTable()
        local plan = {}
        local outputs = {}

        for _, tri in ipairs(triples) do
            local outRank = math.min(4, tri.rank + 1)
            local outTier = TIER_ORDER[outRank]
            local sid, tpl = PickGearFromTier(outTier, dropped)
            if sid and tpl then
                outputs[#outputs + 1] = { sid = sid, tpl = tpl, tier = outTier }
                for _, itemInfo in ipairs(tri.items) do
                    plan[#plan + 1] = { kind = "gear", guid = itemInfo.guid }
                end
            end
        end

        if #outputs == 0 then return end

        ConsumeUnits(plan)
        SaveDroppedTable(dropped)

        if recipient and recipient ~= "" then
            for _, out in ipairs(outputs) do
                Osi.TemplateAddTo(out.tpl, recipient, 1, 1)
            end
            ShowOverheadMsg(recipient, "HB_MSG_WFUS_OK")
            Ext.Utils.Print(string.format("[一键融合杂物] 批量融合完成！消耗 %d 件杂物装备，生成 %d 件新装备！", #outputs * 3, #outputs))
        end
    end)
    if not ok then
        Ext.Utils.PrintWarning("[HomeBrewForge] WareFusion error: " .. tostring(err))
    end
    Ext.Timer.WaitFor(250, function() busyContainers["__WARE_FUSION__"] = nil end)
end

-- =========================================================
-- Active Upgrade Trigger (Only runs when player clicks 【执行装备强化】!)
-- =========================================================
local function ProcessUpgradeBox(boxGuid, casterGuid)
    if busyContainers[boxGuid] then return end
    busyContainers[boxGuid] = true
    local ok, err = pcall(function()
        local rawItems = GetContainerItems(boxGuid)
        local gears = {}
        local crystals = {}
        local firstStillHere = false
        local firstGuid = firstGearByBox[boxGuid]

        for _, g in ipairs(rawItems) do
            local info = GetItemGearInfo(g)
            if info.kind == "gear" then
                info.upgLvl = GetUpgradeLevel(g)
                gears[#gears + 1] = info
                if firstGuid and CleanGuid(g) == CleanGuid(firstGuid) then
                    firstStillHere = true
                end
            elseif info.kind == "crystal" then
                crystals[#crystals + 1] = info
            end
        end

        local recipient = (casterGuid and casterGuid ~= "") and casterGuid or Osi.GetHostCharacter()

        if #gears == 0 then
            firstGearByBox[boxGuid] = nil
            ShowOverheadMsg(recipient, "HB_MSG_UPGRADE_NOG")
            Ext.Utils.Print("[装备强化匣] 请先在强化匣内放入 1 件要强化的装备。")
            return
        end

        local target = nil
        if #gears == 1 then
            target = gears[1]
        elseif firstStillHere then
            for _, g in ipairs(gears) do
                if CleanGuid(g.guid) == CleanGuid(firstGuid) then
                    target = g
                    break
                end
            end
        end
        if not target then
            table.sort(gears, function(a, b)
                if a.upgLvl ~= b.upgLvl then return a.upgLvl > b.upgLvl end
                return a.rank > b.rank
            end)
            target = gears[1]
        end

        local curLvl = target.upgLvl or 0
        if curLvl >= 3 then
            if recipient and recipient ~= "" then
                pcall(Osi.ToInventory, target.guid, recipient, 1, 1, 0)
            end
            firstGearByBox[boxGuid] = nil
            ShowOverheadMsg(recipient, "HB_MSG_UPGRADE_MAX")
            Ext.Utils.Print("[装备强化匣] 该装备已达到最高强化等级 (+3)，已退回背包。")
            return
        end

        local minReqRank = math.max(1, target.rank)
        local need = UPGRADE_COSTS[curLvl] or 2

        local eligible = {}
        for _, g in ipairs(gears) do
            if g.guid ~= target.guid and not g.isStory and g.rank >= minReqRank then
                eligible[#eligible + 1] = { kind = "gear", guid = g.guid, rank = g.rank, amount = 1 }
            end
        end
        for _, c in ipairs(crystals) do
            if c.rank >= minReqRank then
                eligible[#eligible + 1] = { kind = "crystal", guid = c.guid, rank = c.rank, amount = c.amount }
            end
        end

        table.sort(eligible, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            if a.kind ~= b.kind then return a.kind == "crystal" end
            return false
        end)

        local totalAvail = 0
        for _, e in ipairs(eligible) do totalAvail = totalAvail + e.amount end
        if totalAvail < need then
            ShowOverheadMsg(recipient, "HB_MSG_UPGRADE_LOW")
            Ext.Utils.Print(string.format("[装备强化匣] 强化材料不足：需要 %d 个品质 >= %d 的水晶/废装，当前仅 %d 个。", need, minReqRank, totalAvail))
            return
        end

        local plan = {}
        local rem = need
        for _, e in ipairs(eligible) do
            if rem <= 0 then break end
            if e.kind == "gear" then
                plan[#plan + 1] = { kind = "gear", guid = e.guid }
                rem = rem - 1
            else
                local take = math.min(rem, e.amount)
                plan[#plan + 1] = { kind = "crystal", guid = e.guid, take = take }
                rem = rem - take
            end
        end

        local nextLvl = curLvl + 1
        local statusId = "HB_UPG_" .. target.category .. "_" .. nextLvl

        ConsumeUnits(plan)
        pcall(Osi.ApplyStatus, target.guid, statusId, -1.0, 1)
        firstGearByBox[boxGuid] = nil

        if recipient and recipient ~= "" then
            pcall(Osi.ToInventory, target.guid, recipient, 1, 1, 0)
            ShowOverheadMsg(recipient, "HB_MSG_UPGRADE_OK")
        end

        Ext.Timer.WaitFor(200, function()
            pcall(SyncAllPartyForgeBonuses)
        end)

        Ext.Utils.Print(string.format("[装备强化匣] 强化成功！%s 已升级至 +%d（消耗 %d 个材料），已退回背包。", target.statId or "装备", nextLvl, need))
    end)
    if not ok then
        Ext.Utils.PrintWarning("[HomeBrewForge] Upgrade error: " .. tostring(err))
    end
    Ext.Timer.WaitFor(200, function() busyContainers[boxGuid] = nil end)
end

-- =========================================================
-- Track first gear dropped into Upgrade Box (NO auto-consume!)
-- =========================================================
local function TrackFirstGearInUpgradeBox(itemGuid, containerGuid)
    if not containerGuid or containerGuid == "" then return end
    if GetItemTemplateGuid(containerGuid) ~= UPGRADE_BOX_TPL then return end
    if not firstGearByBox[containerGuid] then
        local info = GetItemGearInfo(itemGuid)
        if info.kind == "gear" then
            firstGearByBox[containerGuid] = itemGuid
        end
    end
end

Ext.Osiris.RegisterListener("AddedTo", 3, "after", function(itemGuid, containerGuid, _)
    pcall(TrackFirstGearInUpgradeBox, itemGuid, containerGuid)
end)

Ext.Entity.Subscribe("InventoryMember", function(ent)
    pcall(function()
        if not ent or not ent.Uuid or not ent.InventoryMember then return end
        local inv = ent.InventoryMember.Inventory
        if not inv or not inv.InventoryIsOwned or not inv.InventoryIsOwned.Owner then return end
        local ownerEnt = inv.InventoryIsOwned.Owner
        if not ownerEnt or not ownerEnt.Uuid then return end
        TrackFirstGearInUpgradeBox(ent.Uuid.EntityUuid, ownerEnt.Uuid.EntityUuid)
    end)
end)

-- =========================================================
-- Active Hotbar Spell Button Listener (Triple-Hooked + Debounced)
-- =========================================================
local lastTriggerAt = {}

local function DispatchForgeAction(caster, action)
    local key = tostring(caster) .. ":" .. action
    if lastTriggerAt[key] then return end
    lastTriggerAt[key] = true
    Ext.Timer.WaitFor(400, function() lastTriggerAt[key] = nil end)

    if action == "fusion" then
        local boxGuid = FindBoxForCaster(caster, FUSION_BOX_TPL)
        if not boxGuid then
            ShowOverheadMsg(caster, "HB_MSG_FUSION_NO")
            Ext.Utils.Print("[装备融合匣] 未找到【装备融合匣】")
            return
        end
        ProcessFusionBox(boxGuid, caster)
    elseif action == "wfusion" then
        ProcessWareFusion(caster)
    elseif action == "upgrade" then
        local boxGuid = FindBoxForCaster(caster, UPGRADE_BOX_TPL)
        if not boxGuid then
            ShowOverheadMsg(caster, "HB_MSG_UPGRADE_NO")
            Ext.Utils.Print("[装备强化匣] 未找到【装备强化匣】")
            return
        end
        ProcessUpgradeBox(boxGuid, caster)
    end
end

Ext.Osiris.RegisterListener("UsingSpell", 5, "after", function(caster, spell, _, _, _)
    pcall(function()
        if spell == SPELL_FUSION then
            DispatchForgeAction(caster, "fusion")
        elseif spell == SPELL_WFUSION then
            DispatchForgeAction(caster, "wfusion")
        elseif spell == SPELL_UPGRADE then
            DispatchForgeAction(caster, "upgrade")
        end
    end)
end)

Ext.Osiris.RegisterListener("CastedSpell", 5, "after", function(caster, spell, _, _, _)
    pcall(function()
        if spell == SPELL_FUSION then
            DispatchForgeAction(caster, "fusion")
        elseif spell == SPELL_WFUSION then
            DispatchForgeAction(caster, "wfusion")
        elseif spell == SPELL_UPGRADE then
            DispatchForgeAction(caster, "upgrade")
        end
    end)
end)

Ext.Osiris.RegisterListener("StatusApplied", 4, "after", function(target, status, _, _)
    pcall(function()
        if status == "HB_PING_FUSION" then
            DispatchForgeAction(target, "fusion")
        elseif status == "HB_PING_WFUSION" then
            DispatchForgeAction(target, "wfusion")
        elseif status == "HB_PING_UPGRADE" then
            DispatchForgeAction(target, "upgrade")
        end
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
