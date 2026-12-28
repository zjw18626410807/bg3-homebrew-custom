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
