---- ProfilesView — the profile list, one profile's actions and rules, and its addons
--
--   left    the profiles, in priority order (the first automatic one that matches wins)
--   middle  switch to it, save into it, rename/duplicate/export/delete, move; its rules
--   right   its addons: tick to add or take out (not-installed ones listed too)

local addonName, ns = ...
local T, W = ns.T, ns.W
local C = T.C
local G, P, Codec = ns.Game, ns.Profiles, ns.Codec

local LEFT_W, MID_W = 220, 280
local view
local selected   -- the profile shown in the middle and right

local GREEN = { 0.471, 0.820, 0.588 }

local function Select(p)
    selected = p
    view:Refresh()
end

---- Toggle chips laid out in rows that wrap at `width`

local function Chip(host, label)
    local b = W.Button(host, label, math.max(44, #label * 7 + 18))
    b:SetHeight(20)
    return b
end

local function Flow(host, chips, anchor, yOff, width)
    local x, y, rowH = 0, yOff, 20
    for _, b in ipairs(chips) do
        local w = b:GetWidth()
        if x > 0 and x + w > width then x, y = 0, y - rowH - 6 end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
        b:Show()
        x = x + w + 6
    end
    return y - rowH
end

---- Left: the list

local function BuildLeft(v)
    local left = CreateFrame("Frame", nil, v)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(LEFT_W)

    local new = W.Button(left, "New", 64)
    new:SetPoint("TOPLEFT", 0, 0)
    new:SetScript("OnClick", function()
        ns.AskName("New profile from the addons on now", P.UniqueName("Profile"), function(name)
            Select(P.New(name))
        end)
    end)
    local import = W.Button(left, "Import", 64)
    import:SetPoint("LEFT", new, "RIGHT", 6, 0)
    import:SetScript("OnClick", function()
        ns.ShowImport(function(list)
            local made = Codec.Save(list)
            ns.Print("imported " .. ns.Plural(#made, "profile") .. ".")
            Select(made[1])
        end)
    end)
    local exportAll = W.Button(left, "Export all", 80)
    exportAll:SetPoint("LEFT", import, "RIGHT", 6, 0)
    exportAll:SetScript("OnClick", function()
        if #P.List() == 0 then return end
        ns.ShowExport("Export all profiles", Codec.Export(P.List()))
    end)

    local empty = W.Note(left, new, -16,
        "No profiles yet.\n\nNew saves the addons that are on now under a name. Make one per kind of play "
        .. "(questing, dungeons, raids, a lean one for slow moments) and switch with one click, or let rules "
        .. "switch for you.", LEFT_W - 10)

    local list = ns.CreateList(left, 46, function(row)
        row.bar = row:CreateTexture(nil, "ARTWORK")
        T.Fill(row.bar, C.accent)
        row.bar:SetPoint("TOPLEFT"); row.bar:SetPoint("BOTTOMLEFT"); row.bar:SetWidth(2)
        row.name = T.Text(row, T.display, 13, C.primary)
        row.name:SetPoint("TOPLEFT", 10, -7)
        row.name:SetPoint("RIGHT", -60, 0)
        row.chip = T.Text(row, T.display, 9, C.accent, "RIGHT")
        row.chip:SetPoint("TOPRIGHT", -8, -9)
        row.sub = T.Text(row, T.mono, 10, C.muted)
        row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
        row.sub:SetPoint("RIGHT", -8, 0)
        row:SetScript("OnClick", function(self, button)
            if not self.item then return end
            if button == "RightButton" then
                local p = self.item
                ns.Menu({
                    { title = p.name },
                    { text = "Switch and reload", func = function() P.Apply(p); ReloadUI() end },
                    { text = "Move up", func = function() P.Move(p, -1); view:Refresh() end },
                    { text = "Move down", func = function() P.Move(p, 1); view:Refresh() end },
                    { text = "Export", func = function() ns.ShowExport("Export " .. p.name, Codec.Export({ p })) end },
                    { text = "Copy as list of names", func = function()
                        ns.ShowExport(p.name .. " as a list", Codec.ExportList(p),
                            "one addon per line  ·  for anyone, with or without FACP  ·  Import reads it back")
                    end },
                })
                return
            end
            Select(self.item)
        end)
    end, function(row, p)
        row.bar:SetShown(p == selected)
        row.name:SetText(p.name)
        local c = p == selected and C.accent or C.primary
        row.name:SetTextColor(c[1], c[2], c[3])
        local n, missing = P.Count(p)
        local sub = ns.Plural(n, "addon")
        if missing > 0 then sub = sub .. " (" .. missing .. " missing)" end
        if p.auto and P.HasRules(p) then sub = sub .. "  ·  auto" end
        row.sub:SetText(sub)
        if p == view.current then
            row.chip:SetText("CURRENT"); row.chip:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
        elseif p == view.active then
            row.chip:SetText("APPLIES HERE"); row.chip:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
        else
            row.chip:SetText("")
        end
    end)
    list:SetPoint("TOPLEFT", new, "BOTTOMLEFT", 0, -12)
    list:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", 0, 0)
    v.list, v.empty = list, empty

    local sep = v:CreateTexture(nil, "BORDER")
    T.Fill(sep, C.divider)
    sep:SetWidth(1)
    sep:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    sep:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 12, 0)
end

---- Middle: actions and rules

local function BuildMiddle(v)
    -- Taller than a small window: it scrolls with the mouse wheel
    local scroll = CreateFrame("ScrollFrame", nil, v)
    scroll:SetPoint("TOPLEFT", LEFT_W + 26, 0)
    scroll:SetPoint("BOTTOMLEFT", LEFT_W + 26, 0)
    scroll:SetWidth(MID_W + 4)
    local mid = CreateFrame("Frame", nil, scroll)
    mid:SetSize(MID_W, 700)
    scroll:SetScrollChild(mid)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40)))
    end)
    v.mid, v.midScroll = mid, scroll

    mid.name = T.Text(mid, T.display, 18, C.primary)
    mid.name:SetPoint("TOPLEFT", 0, -2)
    mid.name:SetWidth(MID_W)
    mid.state = T.Text(mid, T.mono, 10, C.muted)
    mid.state:SetPoint("TOPLEFT", mid.name, "BOTTOMLEFT", 0, -4)
    mid.state:SetWidth(MID_W)
    mid.state:SetWordWrap(true)

    mid.switch = W.Button(mid, "Switch and reload", MID_W)
    mid.switch:SetPoint("TOPLEFT", 0, -58)
    mid.switch:SetScript("OnClick", function()
        if not selected then return end
        P.Apply(selected)
        ReloadUI()
    end)
    mid.save = W.Button(mid, "Save the addons on now into it", MID_W)
    mid.save:SetPoint("TOPLEFT", mid.switch, "BOTTOMLEFT", 0, -6)
    mid.save:SetScript("OnClick", function()
        if not selected then return end
        local p = selected
        ns.Confirm("Save into " .. p.name, "Replaces this profile's addons with the ones on for this character now.",
            "Save", function() P.Capture(p); view:Refresh() end)
    end)

    local small = {}
    local function Small(label, fn)
        local b = W.Button(mid, label, (MID_W - 18) / 4)
        b:SetScript("OnClick", function() if selected then fn(selected) end end)
        small[#small + 1] = b
        return b
    end
    Small("Rename", function(p)
        ns.AskName("Rename " .. p.name, p.name, function(name)
            if not P.Rename(p, name) then ns.Print("there is already a profile called " .. name .. ".") end
            view:Refresh()
        end)
    end)
    Small("Copy", function(p) Select(P.Duplicate(p)) end)
    Small("Export", function(p)
        ns.ShowExport("Export " .. p.name, Codec.Export({ p }),
            "Ctrl+C to copy  ·  FACP's Import reads it  ·  right-click a profile for more")
    end)
    Small("Delete", function(p)
        ns.Confirm("Delete " .. p.name, "Deletes the profile. Your addons stay as they are.", "Delete", function()
            P.Delete(p)
            selected = P.List()[1]
            view:Refresh()
        end)
    end)
    small[1]:SetPoint("TOPLEFT", mid.save, "BOTTOMLEFT", 0, -6)
    for i = 2, #small do small[i]:SetPoint("LEFT", small[i - 1], "RIGHT", 6, 0) end
    mid.small = small

    -- Rules
    local rulesSec = W.Section(mid, small[1], -18, "Rules", MID_W)
    mid.auto = W.Check(mid, rulesSec, -10, "Switch by itself when these match", MID_W)
    mid.auto.onChange = function(on)
        selected.auto = on
        view:Refresh()
    end
    mid.rulesNote = W.Note(mid, mid.auto, -4, "", MID_W)

    -- built empty; Refresh fills and places the chips
    mid.charLabel = T.Text(mid, T.display, 10, C.muted)
    mid.charLabel:SetText("CHARACTERS")
    mid.charChips = {}
    mid.classLabel = T.Text(mid, T.display, 10, C.muted)
    mid.classLabel:SetText("CLASSES")
    mid.classChips = {}
    for i, class in ipairs(P.CLASSES) do
        local label = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
        local b = Chip(mid, label)
        b.key = class
        b:SetScript("OnClick", function()
            selected.rules.classes[class] = (not selected.rules.classes[class]) or nil
            view:Refresh()
        end)
        mid.classChips[i] = b
    end
    mid.whereLabel = T.Text(mid, T.display, 10, C.muted)
    mid.whereLabel:SetText("WHERE")
    mid.whereChips = {}
    for i, it in ipairs(P.INSTANCES) do
        local b = Chip(mid, it[2])
        b.key = it[1]
        b:SetScript("OnClick", function()
            selected.rules.instances[it[1]] = (not selected.rules.instances[it[1]]) or nil
            view:Refresh()
        end)
        mid.whereChips[i] = b
    end

    local MAXL = 60  -- Forever's level cap
    mid.minLevel = W.Slider(mid, mid.rulesNote, 0, "Lowest level", 1, MAXL, 1, 1, nil, MID_W)
    mid.minLevel.onChange = function(val)
        selected.rules.minLevel = val > 1 and val or nil
        if selected.rules.maxLevel and selected.rules.maxLevel < val then
            selected.rules.maxLevel = val
            mid.maxLevel:SetValue(val)
        end
        view.list:Render()
        mid.rulesNote:SetText(P.RulesText(selected))
    end
    mid.maxLevel = W.Slider(mid, mid.minLevel, -6, "Highest level", 1, MAXL, 1, 1, nil, MID_W)
    mid.maxLevel.onChange = function(val)
        selected.rules.maxLevel = val < MAXL and val or nil
        if selected.rules.minLevel and selected.rules.minLevel > val then
            selected.rules.minLevel = val
            mid.minLevel:SetValue(val)
        end
        view.list:Render()
        mid.rulesNote:SetText(P.RulesText(selected))
    end

    -- Characters known to FACP (each logs in once with it); the chips list them
    function mid:LayoutRules()
        local names = {}
        for name in pairs(ns.db.chars) do names[#names + 1] = name end
        for name in pairs(selected.rules.chars) do
            if not ns.db.chars[name] then names[#names + 1] = name end
        end
        table.sort(names)
        for i, name in ipairs(names) do
            local b = self.charChips[i]
            if not b then
                b = Chip(self, name)
                self.charChips[i] = b
            end
            b:SetLabel(name)
            b:SetWidth(math.max(44, #name * 7 + 18))
            b:SetScript("OnClick", function()
                selected.rules.chars[name] = (not selected.rules.chars[name]) or nil
                view:Refresh()
            end)
            b:SetSelected(selected.rules.chars[name] and true or false)
        end
        for i = #names + 1, #self.charChips do self.charChips[i]:Hide() end
        local shown = {}
        for i = 1, #names do shown[i] = self.charChips[i] end

        self.charLabel:ClearAllPoints()
        self.charLabel:SetPoint("TOPLEFT", self.rulesNote, "BOTTOMLEFT", 0, -12)
        local y = Flow(self, shown, self.charLabel, -6, MID_W)
        self.classLabel:ClearAllPoints()
        self.classLabel:SetPoint("TOPLEFT", self.charLabel, "BOTTOMLEFT", 0, y - 12)
        for _, b in ipairs(self.classChips) do b:SetSelected(selected.rules.classes[b.key] and true or false) end
        y = Flow(self, self.classChips, self.classLabel, -6, MID_W)
        self.whereLabel:ClearAllPoints()
        self.whereLabel:SetPoint("TOPLEFT", self.classLabel, "BOTTOMLEFT", 0, y - 12)
        for _, b in ipairs(self.whereChips) do b:SetSelected(selected.rules.instances[b.key] and true or false) end
        y = Flow(self, self.whereChips, self.whereLabel, -6, MID_W)
        self.minLevel:ClearAllPoints()
        self.minLevel:SetPoint("TOPLEFT", self.whereLabel, "BOTTOMLEFT", 0, y - 14)
        self.minLevel:SetValue(selected.rules.minLevel or 1)
        self.maxLevel:SetValue(selected.rules.maxLevel or MAXL)
        -- the scroll child ends below the last slider
        local top, bottom = self:GetTop(), self.maxLevel:GetBottom()
        if top and bottom then self:SetHeight(top - bottom + 16) end
    end
end

---- Right: the profile's addons

local function BuildRight(v)
    local right = CreateFrame("Frame", nil, v)
    right:SetPoint("TOPLEFT", LEFT_W + 26 + MID_W + 24, 0)
    right:SetPoint("BOTTOMRIGHT")
    v.right = right

    local sep = v:CreateTexture(nil, "BORDER")
    T.Fill(sep, C.divider)
    sep:SetWidth(1)
    sep:SetPoint("TOPRIGHT", right, "TOPLEFT", -12, 0)
    sep:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -12, 0)

    right.search = T.SearchBox(right, "Search its addons", function() right.list:SetData(right:Rows()) end)
    right.search:SetPoint("TOPLEFT")
    right.search:SetPoint("TOPRIGHT")
    right.count = T.Text(right, T.mono, 10, C.muted)
    right.count:SetPoint("TOPLEFT", right.search, "BOTTOMLEFT", 0, -8)

    local all = W.Button(right, "All", 44)
    all:SetHeight(18)
    all:SetPoint("TOPRIGHT", right.search, "BOTTOMRIGHT", -50, -4)
    local none = W.Button(right, "None", 44)
    none:SetHeight(18)
    none:SetPoint("LEFT", all, "RIGHT", 6, 0)
    all:SetScript("OnClick", function()
        for _, item in ipairs(right:Rows()) do if item.e then selected.addons[item.name] = true end end
        view:Refresh()
    end)
    none:SetScript("OnClick", function()
        for _, item in ipairs(right:Rows()) do selected.addons[item.name] = nil end
        view:Refresh()
    end)

    function right:Rows()
        local out, seen = {}, {}
        if not selected then return out end
        local q = (self.search:GetText() or ""):lower()
        local cat = ns.Catalog()
        for _, e in ipairs(cat.list) do
            if e.name ~= addonName and (q == "" or e.sortTitle:find(q, 1, true) or e.name:lower():find(q, 1, true)) then
                out[#out + 1] = { name = e.name, e = e }
            end
            seen[e.name] = true
        end
        for name in pairs(selected.addons) do
            if not seen[name] and (q == "" or name:lower():find(q, 1, true)) then
                out[#out + 1] = { name = name, missing = true }
            end
        end
        table.sort(out, function(a, b)
            local ia, ib = selected.addons[a.name] and 0 or 1, selected.addons[b.name] and 0 or 1
            if ia ~= ib then return ia < ib end
            return (a.e and a.e.sortTitle or a.name:lower()) < (b.e and b.e.sortTitle or b.name:lower())
        end)
        return out
    end

    right.list = ns.CreateList(right, 22, function(row)
        row.box = CreateFrame("Frame", nil, row)
        row.box:SetSize(12, 12)
        row.box:SetPoint("LEFT", 2, 0)
        local bg = row.box:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); T.Fill(bg, C.raised)
        T.Border(row.box)
        row.mark = row.box:CreateTexture(nil, "ARTWORK")
        row.mark:SetPoint("TOPLEFT", 3, -3); row.mark:SetPoint("BOTTOMRIGHT", -3, 3)
        T.Fill(row.mark, C.accent)
        row.text = T.Text(row, T.display, 11, C.primary)
        row.text:SetPoint("LEFT", row.box, "RIGHT", 8, 0)
        row.text:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function(self)
            if not (self.item and selected) then return end
            local name = self.item.name
            selected.addons[name] = (not selected.addons[name]) or nil
            -- adding one adds what it needs
            if selected.addons[name] then
                for dep in pairs(G.RequiredChain(ns.Catalog(), name)) do selected.addons[dep] = true end
            end
            view.list:Render()
            right.list:Render()
            right:Count()
        end)
    end, function(row, item)
        local inIt = selected and selected.addons[item.name]
        row.mark:SetShown(inIt and true or false)
        if item.missing then
            row.text:SetText(item.name .. "  " .. ns.Hex(C.place) .. "not installed|r")
        else
            row.text:SetText(item.e.title)
        end
        local c = inIt and C.primary or C.muted
        row.text:SetTextColor(c[1], c[2], c[3])
    end)
    right.list:SetPoint("TOPLEFT", right.search, "BOTTOMLEFT", 0, -28)
    right.list:SetPoint("BOTTOMRIGHT")

    function right:Count()
        if not selected then return end
        local n, missing = P.Count(selected)
        self.count:SetText(ns.Plural(n, "addon") .. (missing > 0 and ("  ·  " .. missing .. " not installed") or ""))
    end
end

local function Build(v)
    view = v
    BuildLeft(v)
    BuildMiddle(v)
    BuildRight(v)

    function v:Refresh()
        local list = P.List()
        if selected and not P.Find(selected.name) then selected = nil end
        selected = selected or list[1]
        self.current, self.active = P.Current(), P.Active()
        self.list:SetData(list, true)
        self.empty:SetShown(#list == 0)
        self.midScroll:SetShown(selected ~= nil)
        self.right:SetShown(selected ~= nil)
        if not selected then
            ns.SetStatus("")
            return
        end
        local mid = self.mid
        mid.name:SetText(selected.name)
        local on, off = P.Diff(selected)
        if #on + #off == 0 then
            mid.state:SetText(ns.Hex(GREEN) .. "This is what's on now.|r")
        else
            mid.state:SetText(string.format("Switching turns %d on and %d off.", #on, #off))
        end
        mid.auto:SetChecked(selected.auto)
        local why = ""
        if selected.auto and P.HasRules(selected) then
            local ok, fails = P.Matches(selected, P.Context())
            why = ok and ("\n" .. ns.Hex(GREEN) .. "matches here|r")
                or ("\nnot here: " .. table.concat(fails, ", "))
        elseif selected.auto then
            why = "\nset at least one rule below"
        end
        mid.rulesNote:SetText(P.RulesText(selected) .. why)
        mid:LayoutRules()
        self.right.list:SetData(self.right:Rows(), true)
        self.right:Count()
        ns.SetStatus("Rules: empty kinds match anything  ·  the first automatic profile that matches wins  ·  right-click to reorder")
    end

    function v:Open(p)
        if type(p) == "table" then selected = p end
    end
end

ns.RegisterView({ key = "profiles", label = "PROFILES", build = Build })
