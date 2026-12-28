-- Dedicated In-Game ImGui Forge UI (Toggle with F9 or 【打开融合强化工坊】 hotbar button)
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
