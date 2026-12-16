local RULE = "d548c49f-e9e4-4c4c-ae10-29707d26f93f"
local TOKEN = "DISABLE_ATTUNEMENT_" .. RULE
local server = Ext.IsServer()
local channel = Ext.Net.CreateChannel(ModuleUUID, "HB_DisableAttunement_v1")
local resourceNames = {Attunement=true, GreaterAttunement=true}
local statusNames = {ATTUNEMENT1=true, ATTUNEMENT2=true, ATTUNEMENT3=true, ATTUNEMENT4=true, GREATER_ATTUNEMENT=true}
local fields = {
    Armor={UseCosts=resourceNames, StatusOnEquip=statusNames, StatusInInventory=statusNames},
    Weapon={UseCosts=resourceNames, StatusOnEquip=statusNames, StatusInInventory=statusNames},
    Object={UseCosts=resourceNames, StatusInInventory=statusNames},
    SpellData={UseCosts=resourceNames, DualWieldingUseCosts=resourceNames, HitCosts=resourceNames},
    InterruptData={Cost=resourceNames},
    PassiveData={TooltipUseCosts=resourceNames},
}
local applied, ledger, active, published = false, {}, false, nil
local warned = {}
local function warn(key, text)
    if warned[key] then return end
    warned[key] = true
    Ext.Utils.PrintWarning("[HB Disable Attunement] " .. text)
end
local function diag(reason, count)
    if Ext.IO and Ext.IO.SaveFile then
        pcall(Ext.IO.SaveFile, "HomeBrew/Diagnostics/HB_DisableAttunement_" .. (server and "Server" or "Client") .. ".txt",
            ("DISABLE_ATTUNEMENT=%s\nEvent=%s\nChangedStats=%d\n"):format(tostring(applied), reason, count))
    end
end
local function filter(value, names)
    if type(value) ~= "string" or value == "" then return value end
    local kept, changed = {}, false
    for part in (value .. ";"):gmatch("(.-);") do
        local token = part:match("^%s*(.-)%s*$")
        local id = names == resourceNames and token:match("^([%w_]+)%s*:") or token
        if id and names[id] then changed = true else kept[#kept+1] = part end
    end
    if changed then return table.concat(kept, ";") end
    return value
end
local function plan()
    local edits = {}
    for kind, spec in pairs(fields) do
        for _, id in ipairs(Ext.Stats.GetStats(kind)) do
            local stat = assert(Ext.Stats.Get(id), "Missing stat " .. id)
            local changes = {}
            for field, names in pairs(spec) do
                local old = stat[field]
                local new = filter(old, names)
                if new ~= old then changes[field] = {old=old, new=new} end
            end
            if next(changes) then edits[#edits+1] = {id=id, fields=changes} end
        end
    end
    return edits
end
local function restore(entries)
    local failed = {}
    for _, entry in ipairs(entries) do
        local ok, err = pcall(function()
            local stat = assert(Ext.Stats.Get(entry.id), "Missing stat " .. entry.id)
            local changed = false
            for key, v in pairs(entry.fields) do
                local now = stat[key]
                if now == v.new and now ~= v.old then
                    stat[key] = v.old
                    assert(stat[key] == v.old, "restore readback " .. key)
                    changed = true
                elseif now ~= v.old then
                    error("external change to " .. key)
                end
            end
            if changed or entry.needsSync then stat:Sync() end
        end)
        if not ok then
            failed[#failed+1] = entry
            warn("restore:"..entry.id, "Could not restore " .. entry.id .. ": " .. tostring(err))
        end
    end
    return failed
end
local function apply(enabled, reason)
    if not enabled then
        if not applied and #ledger == 0 then return true end
        local count = #ledger
        ledger = restore(ledger)
        applied = false
        diag(reason, count - #ledger)
        return #ledger == 0
    end
    if applied then return true end
    if #ledger ~= 0 then
        ledger = restore(ledger)
        if #ledger ~= 0 then return false end
    end
    local ok, edits = pcall(plan)
    if not ok then warn("scan", "Stat scan failed: " .. tostring(edits)); return false end
    local written = {}
    local success, err = pcall(function()
        for _, entry in ipairs(edits) do
            local stat = assert(Ext.Stats.Get(entry.id))
            for key,v in pairs(entry.fields) do
                assert(stat[key] == v.old, "stat changed during preflight: "..entry.id.."."..key)
            end
            written[#written+1] = entry
            entry.needsSync = true
            for key,v in pairs(entry.fields) do
                stat[key] = v.new
                assert(stat[key] == v.new, "write readback: "..entry.id.."."..key)
            end
            stat:Sync()
            entry.needsSync = false
        end
    end)
    if not success then
        ledger = restore(written)
        warn("apply", "Attunement edit failed; rollback pending="..#ledger..": "..tostring(err))
        return false
    end
    ledger, applied = written, true
    diag(reason, #written)
    return true
end
local function reset(reason)
    active, published = false, nil
    warned = {}
    apply(false, reason)
end
Ext.Events.SessionLoading:Subscribe(function() reset("SessionLoading") end)
Ext.Events.GameStateChanged:Subscribe(function(e)
    local state = tostring(e.ToState)
    if state == "UnloadSession" or state == "Disconnect" or state == "MainMenu" then reset(state) end
end)
if server then
    local function readRule()
        return true
    end
    local function cleanActor(actor)
        if published ~= true or not applied then return end
        local ok, member = pcall(function() return Osi.IsPartyMember(actor, 1) end)
        if not ok or (member ~= 1 and member ~= true) then return end
        for name in pairs(statusNames) do
            local found, has = pcall(function() return Osi.HasActiveStatus(actor, name) end)
            if found and (has == 1 or has == true) then
                local removed, err = pcall(function() Osi.RemoveStatus(actor, name) end)
                if not removed then warn("remove:"..name, tostring(err)) end
            end
        end
    end
    local function cleanParty()
        if published ~= true or not applied then return end
        local ok, err = pcall(function()
            for _, entity in pairs(Ext.Entity.GetAllEntitiesWithComponent("PartyMember")) do
                local id = entity.Uuid and entity.Uuid.EntityUuid
                if id then cleanActor(tostring(id)) end
            end
        end)
        if not ok then warn("party", tostring(err)) end
    end
    local function refresh(reason, force)
        if not active then return false end
        local value = readRule()
        if value == nil then
            warn("rule", "Native ruleset unavailable at " .. reason .. "; waiting for the next lifecycle event.")
            return false
        end
        if published ~= nil and value ~= published then
            warn("locked", "Ignoring unexpected change to the creation-only ruleset during this session.")
            value = published
        end
        if not apply(value, reason) then return false end
        local changed = published ~= value
        published = value
        if changed or force then
            local ok, err = pcall(function() channel:Broadcast({Disabled=value}) end)
            if not ok then warn("broadcast", tostring(err)) end
        end
        return true
    end
    local function ready(reason, cleanup)
        active = true
        if refresh(reason, true) and cleanup then cleanParty() end
    end
    Ext.Events.SessionLoaded:Subscribe(function() ready("SessionLoaded", true) end)
    Ext.Events.ResetCompleted:Subscribe(function() ready("ResetCompleted", true) end)
    Ext.Osiris.RegisterListener("CharacterCreationStarted",0,"after",function() ready("CharacterCreationStarted", false) end)
    Ext.Osiris.RegisterListener("CharacterCreationFinished",0,"after",function() ready("CharacterCreationFinished", true) end)
    Ext.Osiris.RegisterListener("LevelGameplayStarted",2,"after",function() ready("LevelGameplayStarted", true) end)
    Ext.Osiris.RegisterListener("CharacterJoinedParty",1,"after",cleanActor)
    Ext.Osiris.RegisterListener("Equipped",2,"after",function(_, actor) cleanActor(actor) end)
    channel:SetHandler(function(_, user)
        if not active then return end
        if published == nil then refresh("client request", false) end
        if published ~= nil then pcall(function() channel:SendToClient({Disabled=published}, user) end) end
    end)
else
    local function request()
        active = true
        pcall(function() channel:SendToServer({Request=true}) end)
    end
    Ext.Events.SessionLoaded:Subscribe(request)
    Ext.Events.ResetCompleted:Subscribe(request)
    channel:SetHandler(function(data)
        if not active or type(data) ~= "table" or type(data.Disabled) ~= "boolean" then return end
        apply(data.Disabled, "server synchronization")
    end)
end
