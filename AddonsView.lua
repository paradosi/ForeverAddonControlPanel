---- AddonsView — every installed addon: on/off, state, CPU, a sparkline, memory
--
-- Children (GatherMate2_Data, HidingBar_Options...) fold under their parent.
-- The tick changes this character or every character (the scope buttons), and
-- turning one on turns on what it requires. Turning a parent off turns its
-- children off too, since they can't load without it; Shift-click turns a parent
-- on with its children.

local addonName, ns = ...
local T, W = ns.T, ns.W
local C = T.C
local G, Perf, P = ns.Game, ns.Perf, ns.Profiles

local ROW = 26
local COL = { status = 92, cpu = 56, spark = 64, mem = 72 }

local STATUS_COLOR = {
    ["LOADED"]    = { 0.471, 0.820, 0.588 },
    ["ON DEMAND"] = { 0.400, 0.690, 0.949 },
    ["RELOAD"]    = C.accent,
    ["OFF"]       = C.muted,
    ["PROBLEM"]   = C.place,
}

local view

local function Scope() return ns.settings.scope end

---- Which rows show, in what order

local function Matches(e, query, filter)
    if query ~= "" and not (e.sortTitle:find(query, 1, true) or e.name:lower():find(query, 1, true)
        or (e.notes and e.notes:lower():find(query, 1, true))) then
        return false
    end
    if filter == "all" then return true end
    local enabled = G.IsEnabled(e.name, Scope())
    if filter == "enabled" then return enabled end
    if filter == "disabled" then return not enabled end
    if filter == "loaded" then return G.IsLoaded(e.name) end
    if filter == "problems" then return G.Problem(e.name) ~= nil and enabled end
    return true
end

local function SortValue(e, key)
    if key == "cpu" then return Perf.Recent(e.name) or -1 end
    if key == "mem" then return Perf.Memory(e.name) or -1 end
    return e.sortTitle
end

local function Rows()
    local cat = ns.Catalog()
    local query = (view.search:GetText() or ""):lower()
    local filter = ns.settings.filter
    local key, desc = ns.settings.sortKey, ns.settings.sortDesc

    local tops = {}
    for _, e in ipairs(cat.list) do
        if not e.parentName then
            local own = Matches(e, query, filter)
            local kids = {}
            for _, n in ipairs(e.children) do
                local c = cat.byName[n]
                if Matches(c, query, filter) then kids[#kids + 1] = c end
            end
            if own or #kids > 0 then tops[#tops + 1] = { e = e, kids = kids, own = own } end
        end
    end
    table.sort(tops, function(a, b)
        local va, vb = SortValue(a.e, key), SortValue(b.e, key)
        if va == vb then return a.e.sortTitle < b.e.sortTitle end
        if desc then return va > vb end
        return va < vb
    end)

    local rows = {}
    for _, t in ipairs(tops) do
        local open = not ns.db.collapsed[t.e.name] or query ~= ""
        rows[#rows + 1] = { e = t.e, depth = 0, kids = #t.e.children, open = open, dim = not t.own }
        if open then
            table.sort(t.kids, function(a, b) return a.sortTitle < b.sortTitle end)
            for _, c in ipairs(t.kids) do rows[#rows + 1] = { e = c, depth = 1 } end
        end
    end
    return rows
end

---- Actions

local function Toggle(e, shift)
    local cat = ns.Catalog()
    local scope = Scope()
    local on = G.EnableState(e.name, scope) ~= 2
    if e.name == addonName and not on then
        ns.Print("FACP stays on: it's what turns the others on and off.")
        return
    end
    G.SetEnabled(cat, e.name, on, scope)
    if not on then
        for _, n in ipairs(e.children) do G.SetEnabled(cat, n, false, scope) end
    elseif shift then
        for _, n in ipairs(e.children) do G.SetEnabled(cat, n, true, scope) end
    end
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    ns.RefreshUI()
end

-- Turns everything off but `e`, what it needs, this addon and locked ones: the way to
-- find which addon causes a problem
local function Isolate(e)
    local cat = ns.Catalog()
    local want = G.RequiredChain(cat, e.name)
    want[e.name] = true
    local n = G.ApplyTarget(cat, want, Scope(), ns.db.locked)
    ns.Print(string.format("only %s is on now (%s). Reload to try it; a profile brings the rest back.",
        e.title, ns.Plural(n, "change")))
    ns.RefreshUI()
end

local function RowMenu(e)
    local entries = { { title = e.title } }
    if G.CanLoadNow(e) then
        entries[#entries + 1] = { text = "Load now (no reload)", func = function()
            local ok, why = G.LoadNow(e.name)
            if not ok then ns.Print(e.title .. " didn't load: " .. tostring(why)) end
            ns.RefreshUI()
        end }
    end
    entries[#entries + 1] = { text = "Turn on only this one", func = function()
        ns.Confirm("Turn on only " .. e.title,
            "Every other addon is turned off for " .. (Scope() == "all" and "every character" or "this character")
            .. ", except what it needs, FACP and locked addons.\n\nSave a profile first to get them back in one click.",
            "Turn others off", function() Isolate(e) end)
    end }
    local locked = ns.db.locked[e.name]
    entries[#entries + 1] = { text = locked and "Unlock" or "Lock: profiles never turn it off", func = function()
        ns.db.locked[e.name] = (not locked) or nil
        ns.RefreshUI()
    end }
    for i, p in ipairs(P.List()) do
        if i > 8 then break end
        local inIt = p.addons[e.name]
        entries[#entries + 1] = { text = (inIt and "Remove from " or "Add to ") .. p.name, func = function()
            p.addons[e.name] = (not inIt) or nil
            ns.RefreshUI()
        end }
    end
    if e.website then
        entries[#entries + 1] = { text = "Website", func = function() W.CopyDialog(e.title, e.website) end }
    end
    ns.Menu(entries)
end

---- Tooltip

local function DepLine(names)
    local cat, out = ns.Catalog(), {}
    for _, n in ipairs(names) do
        local d = cat.byName[n]
        if not d then out[#out + 1] = ns.Hex(C.place) .. n .. " (not installed)|r"
        elseif not G.IsEnabled(n, "char") then out[#out + 1] = ns.Hex(C.accent) .. d.title .. " (off)|r"
        else out[#out + 1] = d.title end
    end
    return table.concat(out, ", ")
end

local function Tooltip(row)
    local e = row.item.e
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddDoubleLine(e.title, e.version or "", C.accent[1], C.accent[2], C.accent[3], 0.6, 0.6, 0.6)
    if e.title ~= e.name then GameTooltip:AddLine(e.name, 0.6, 0.6, 0.6) end
    if e.notes and e.notes ~= "" then GameTooltip:AddLine(e.notes, 1, 1, 1, true) end
    if e.author then GameTooltip:AddLine("by " .. e.author, 0.6, 0.6, 0.6) end
    GameTooltip:AddLine(" ")
    local problem = G.Problem(e.name)
    if problem then GameTooltip:AddLine("Can't load: " .. G.PROBLEMS[problem], C.place[1], C.place[2], C.place[3]) end
    if e.lod then GameTooltip:AddLine("Loads on demand, when something asks for it", 0.4, 0.69, 0.95) end
    if #e.deps > 0 then GameTooltip:AddLine("Needs: " .. DepLine(e.deps), 0.8, 0.8, 0.8, true) end
    if #e.optDeps > 0 then GameTooltip:AddLine("Works with: " .. DepLine(e.optDeps), 0.6, 0.6, 0.6, true) end
    if #e.requiredBy > 0 then GameTooltip:AddLine("Needed by: " .. DepLine(e.requiredBy), 0.8, 0.8, 0.8, true) end
    local d = Perf.Detail(e.name)
    if d then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("CPU now", ns.Pct(d.recent) .. "  ·  " .. ns.Ms(d.recentMs) .. "/frame", 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("CPU this session", ns.Pct(d.session), 0.8, 0.8, 0.8, 1, 1, 1)
        if d.encounter and d.encounter > 0 then
            GameTooltip:AddDoubleLine("CPU in boss fights", ns.Pct(d.encounter), 0.8, 0.8, 0.8, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Slowest frame", ns.Ms(d.peakMs), 0.8, 0.8, 0.8, 1, 1, 1)
        if (d.over50 or 0) > 0 then
            GameTooltip:AddDoubleLine("Frames over 50 / 100 / 1000 ms",
                string.format("%d / %d / %d", d.over50, d.over100 or 0, d.over1000 or 0), 0.8, 0.8, 0.8, C.place[1], C.place[2], C.place[3])
        end
    end
    local kb = Perf.Memory(e.name)
    if kb then GameTooltip:AddDoubleLine("Memory", ns.Memory(kb), 0.8, 0.8, 0.8, 1, 1, 1) end
    local inProfiles = {}
    for _, p in ipairs(P.List()) do if p.addons[e.name] then inProfiles[#inProfiles + 1] = p.name end end
    if #inProfiles > 0 or ns.db.locked[e.name] then GameTooltip:AddLine(" ") end
    if ns.db.locked[e.name] then GameTooltip:AddLine("Locked: profiles never turn it off", C.accent[1], C.accent[2], C.accent[3]) end
    if #inProfiles > 0 then GameTooltip:AddLine("In profiles: " .. table.concat(inProfiles, ", "), 0.8, 0.8, 0.8, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click the box: on/off" .. (#e.children > 0 and "  ·  Shift: with its parts" or "")
        .. "  ·  Right-click: more", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

---- Building

local function BuildRow(row)
    row.arrow = T.Text(row, T.mono, 11, C.muted, "CENTER")
    row.arrow:SetWidth(14)

    row.box = CreateFrame("Button", nil, row)
    row.box:SetSize(14, 14)
    local boxBg = row.box:CreateTexture(nil, "BACKGROUND"); boxBg:SetAllPoints(); T.Fill(boxBg, C.raised)
    T.Border(row.box)
    row.mark = row.box:CreateTexture(nil, "ARTWORK")
    row.mark:SetPoint("TOPLEFT", 3, -3); row.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    T.Fill(row.mark, C.accent)
    row.box:SetScript("OnClick", function(self)
        local r = self:GetParent()
        if r.item then Toggle(r.item.e, IsShiftKeyDown()) end
    end)
    row.box:SetScript("OnEnter", function(self) Tooltip(self:GetParent()) end)
    row.box:SetScript("OnLeave", GameTooltip_Hide)

    row.mem = T.Text(row, T.mono, 11, C.secondary, "RIGHT")
    row.mem:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.mem:SetWidth(COL.mem)
    row.spark = ns.CreateSparkline(row, COL.spark - 8, 14, 28)
    row.spark:SetPoint("RIGHT", row.mem, "LEFT", -8, 0)
    row.cpu = T.Text(row, T.mono, 11, C.secondary, "RIGHT")
    row.cpu:SetPoint("RIGHT", row.spark, "LEFT", -8, 0)
    row.cpu:SetWidth(COL.cpu)
    row.status = T.Text(row, T.display, 10, C.muted, "LEFT")
    row.status:SetPoint("RIGHT", row.cpu, "LEFT", -12, 0)
    row.status:SetWidth(COL.status)

    row.title = T.Text(row, T.display, 12, C.primary)
    row.title:SetPoint("RIGHT", row.status, "LEFT", -10, 0)

    row:SetScript("OnClick", function(self, button)
        local item = self.item
        if not item then return end
        if button == "RightButton" then RowMenu(item.e); return end
        if item.kids and item.kids > 0 then
            ns.db.collapsed[item.e.name] = item.open or nil
            view:Refresh()
        else
            Toggle(item.e, IsShiftKeyDown())
        end
    end)
    row:SetScript("OnEnter", Tooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateRow(row, item)
    local e = item.e
    local x = item.depth * 22
    row.arrow:ClearAllPoints()
    row.arrow:SetPoint("LEFT", row, "LEFT", x, 0)
    row.arrow:SetText(item.kids and item.kids > 0 and (item.open and "▾" or "▸") or "")
    row.box:ClearAllPoints()
    row.box:SetPoint("LEFT", row, "LEFT", x + 18, 0)
    row.title:SetPoint("LEFT", row.box, "RIGHT", 9, 0)

    local scope = Scope()
    local state = G.EnableState(e.name, scope)
    row.mark:SetShown(state > 0)
    row.mark:SetAlpha(state == 1 and 0.35 or 1)  -- on for some characters only

    local status, _, problem = G.Status(e, scope)
    local tcol = state > 0 and C.primary or C.muted
    if status == "PROBLEM" then tcol = C.place end
    local text = e.title
    if e.version then text = text .. "  " .. ns.Hex(C.muted) .. e.version .. "|r" end
    if item.kids and item.kids > 0 then text = text .. "  " .. ns.Hex(C.muted) .. "+" .. item.kids .. "|r" end
    if ns.db.locked[e.name] then text = text .. "  " .. ns.Hex(C.accent) .. "·|r" end
    row.title:SetText(text)
    row.title:SetTextColor(tcol[1], tcol[2], tcol[3])
    row:SetAlpha(item.dim and 0.55 or 1)

    local sc = STATUS_COLOR[status] or C.muted
    row.status:SetText(problem and G.PROBLEMS[problem]:upper() or status)
    row.status:SetTextColor(sc[1], sc[2], sc[3])

    local loaded = G.IsLoaded(e.name)
    local share = loaded and Perf.Recent(e.name)
    row.cpu:SetText(share and ns.Pct(share) or "")
    local hot = share and share >= 0.05
    local cc = hot and C.place or C.secondary
    row.cpu:SetTextColor(cc[1], cc[2], cc[3])
    row.spark:SetRing(loaded and Perf.Series(e.name), view.sparkTop)
    row.spark:SetShown(loaded and true or false)
    row.mem:SetText(loaded and ns.Memory(Perf.Memory(e.name)) or "")
end

local function Build(v)
    view = v

    v.search = T.SearchBox(v, "Search names and notes", function() v:Refresh() end)
    v.search:SetPoint("TOPLEFT", 0, 0)
    v.search:SetWidth(240)

    local anchor = CreateFrame("Frame", nil, v)
    anchor:SetSize(1, 1)
    anchor:SetPoint("TOPLEFT", v.search, "TOPRIGHT", 16, 0)
    v.scope = W.Segment(v, anchor, 0, { { "char", "This character" }, { "all", "All characters" } }, function(s)
        ns.settings.scope = s
        v:Refresh()
    end, 250)
    v.scope.first:ClearAllPoints()
    v.scope.first:SetPoint("TOPLEFT", v.search, "TOPRIGHT", 16, 0)

    v.disableAll = W.Button(v, "Disable all", 100)
    v.disableAll:SetPoint("TOPRIGHT", 0, 0)
    v.disableAll:SetScript("OnClick", function()
        ns.Confirm("Disable all", "Turns off every addon for "
            .. (Scope() == "all" and "every character" or "this character")
            .. " except FACP and locked addons.\n\nTakes effect when you reload.", "Disable all", function()
            local n = G.ApplyTarget(ns.Catalog(), {}, Scope(), ns.db.locked)
            ns.Print(ns.Plural(n, "addon") .. " turned off. Reload to apply.")
            ns.RefreshUI()
        end)
    end)
    v.enableAll = W.Button(v, "Enable all", 100)
    v.enableAll:SetPoint("RIGHT", v.disableAll, "LEFT", -8, 0)
    v.enableAll:SetScript("OnClick", function()
        local cat, all = ns.Catalog(), {}
        for _, e in ipairs(cat.list) do all[e.name] = true end
        local n = G.ApplyTarget(cat, all, Scope(), ns.db.locked)
        ns.Print(ns.Plural(n, "addon") .. " turned on. Reload to apply.")
        ns.RefreshUI()
    end)

    local filterAnchor = CreateFrame("Frame", nil, v)
    filterAnchor:SetSize(1, 1)
    filterAnchor:SetPoint("TOPLEFT", v.search, "BOTTOMLEFT", 0, 0)
    v.filter = W.Segment(v, filterAnchor, -10, {
        { "all", "All" }, { "enabled", "On" }, { "disabled", "Off" }, { "loaded", "Loaded" }, { "problems", "Problems" },
    }, function(f)
        ns.settings.filter = f
        v:Refresh()
    end, 420)

    v.counts = T.Text(v, T.mono, 10, C.muted, "RIGHT")
    v.counts:SetPoint("TOPRIGHT", v, "TOPRIGHT", 0, -42)

    -- Column headers; the sortable ones are buttons
    local head = CreateFrame("Frame", nil, v)
    head:SetPoint("TOPLEFT", 0, -70)
    head:SetPoint("TOPRIGHT", -8, -70)
    head:SetHeight(20)
    local line = T.Line(v, C.divider)
    line:SetPoint("TOPLEFT", head, "BOTTOMLEFT"); line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT")
    v.headers = {}
    local function Header(label, key, width, justify)
        local b = CreateFrame("Button", nil, head)
        b:SetSize(width, 20)
        b.text = T.Text(b, T.display, 10, C.muted, justify)
        b.text:SetAllPoints()
        b.label, b.key = label, key
        if key then
            b:SetScript("OnClick", function()
                if ns.settings.sortKey == key then
                    ns.settings.sortDesc = not ns.settings.sortDesc
                else
                    ns.settings.sortKey, ns.settings.sortDesc = key, key ~= "name"
                end
                v:Refresh()
            end)
            b:SetScript("OnEnter", function(self) self.text:SetTextColor(C.primary[1], C.primary[2], C.primary[3]) end)
            b:SetScript("OnLeave", function() v:PaintHeaders() end)
        end
        v.headers[#v.headers + 1] = b
        return b
    end
    local hMem = Header("MEMORY", "mem", COL.mem, "RIGHT")
    hMem:SetPoint("RIGHT", head, "RIGHT", -4, 0)
    local hSpark = Header("LAST 30 S", nil, COL.spark, "CENTER")
    hSpark:SetPoint("RIGHT", hMem, "LEFT", 0, 0)
    local hCpu = Header("CPU", "cpu", COL.cpu, "RIGHT")
    hCpu:SetPoint("RIGHT", hSpark, "LEFT", 0, 0)
    local hStatus = Header("STATE", nil, COL.status, "LEFT")
    hStatus:SetPoint("RIGHT", hCpu, "LEFT", -12, 0)
    local hName = Header("ADDON", "name", 200, "LEFT")
    hName:SetPoint("LEFT", head, "LEFT", 18, 0)

    function v:PaintHeaders()
        for _, b in ipairs(self.headers) do
            local on = b.key and b.key == ns.settings.sortKey
            local c = on and C.accent or C.muted
            b.text:SetTextColor(c[1], c[2], c[3])
            b.text:SetText(b.label .. (on and (ns.settings.sortDesc and " ▾" or " ▴") or ""))
        end
    end

    v.list = ns.CreateList(v, ROW, BuildRow, UpdateRow)
    v.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    v.list:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)

    function v:Refresh()
        self.scope:Set(ns.settings.scope)
        self.filter:Set(ns.settings.filter)
        self:PaintHeaders()
        local top = 0.01
        for _, e in ipairs(ns.Catalog().list) do
            local ring = Perf.Series(e.name)
            if ring then top = math.max(top, ring:Max(30)) end
        end
        self.sparkTop = top
        self.list:SetData(Rows(), true)

        local cat, on, loaded, problems = ns.Catalog(), 0, 0, 0
        for _, e in ipairs(cat.list) do
            if G.IsEnabled(e.name, "char") then
                on = on + 1
                if G.Problem(e.name) then problems = problems + 1 end
            end
            if G.IsLoaded(e.name) then loaded = loaded + 1 end
        end
        self.counts:SetText(string.format("%d installed  ·  %d on  ·  %d loaded%s", #cat.list, on, loaded,
            problems > 0 and ("  ·  " .. ns.Hex(C.place) .. problems .. " can't load|r") or ""))
        local o = Perf.Overall()
        ns.SetStatus(o and string.format("All addons: %s CPU  ·  %s memory", ns.Pct(o.recent), ns.Memory(Perf.MemoryTotal()))
            or "")
    end

    -- New numbers each second: redraw the rows on screen, and re-sort only when sorted by them
    function v:OnSample()
        if ns.settings.sortKey ~= "name" then self:Refresh() else self.list:Render() end
    end

    function v:Open(query)
        if type(query) == "string" then self.search:SetText(query) end
    end
end

ns.RegisterView({ key = "addons", label = "ADDONS", build = Build })
