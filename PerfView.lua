---- PerfView — how much the addons cost: cards, a CPU graph, the top addons, memory
--
--   cards   addon CPU now and this session, slowest frame, frame rate, memory
--   graph   all addons' share of frame time, with the five busiest addons beside it
--   table   every loaded addon by CPU: now, session, slowest frame, memory, spikes
--   memory  all addons' memory, one point per reading (only while this window is open)

local _, ns = ...
local T, W = ns.T, ns.W
local C = T.C
local Perf = ns.Perf

local view
local TOP_K = 5

local function Card(parent, label)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(54)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); T.Fill(bg, C.raised)
    T.Border(f)
    f.label = T.Text(f, T.display, 10, C.muted)
    f.label:SetPoint("TOPLEFT", 10, -8)
    f.label:SetText(label)
    f.value = T.Text(f, T.mono, 17, C.primary)
    f.value:SetPoint("BOTTOMLEFT", 10, 8)
    f.sub = T.Text(f, T.mono, 10, C.muted, "RIGHT")
    f.sub:SetPoint("BOTTOMRIGHT", -10, 10)
    return f
end

local function Build(v)
    view = v

    -- Cards across the top, sharing the width
    local labels = { "ADDON CPU NOW", "THIS SESSION", "SLOWEST FRAME", "FRAME RATE", "ADDON MEMORY" }
    v.cards = {}
    for i, label in ipairs(labels) do v.cards[i] = Card(v, label) end
    function v:LayoutCards(width)
        local gap = 10
        local w = (width - gap * (#self.cards - 1)) / #self.cards
        for i, c in ipairs(self.cards) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", v, "TOPLEFT", (i - 1) * (w + gap), 0)
            c:SetWidth(w)
        end
    end
    v:SetScript("OnSizeChanged", function(self, w) self:LayoutCards(w) end)

    v.off = W.Note(v, v.cards[1], -40, "The game's addon profiler is off, so there are no CPU numbers. "
        .. "It is on by default; something has turned it off (the addonProfilerEnabled setting).", 500)

    -- The CPU graph
    local cpuTitle = T.Text(v, T.display, 11, C.accent)
    cpuTitle:SetPoint("TOPLEFT", v.cards[1], "BOTTOMLEFT", 0, -16)
    cpuTitle:SetText("CPU  ·  SHARE OF EACH FRAME")
    v.span = W.Segment(v, cpuTitle, 0, { { 60, "1 min" }, { 300, "5 min" }, { 600, "10 min" } }, function(s)
        ns.settings.perfSpan = s
        v:Refresh()
    end, 210)
    -- right-aligned above the graph: the first button sits the rest of the row's width in from the edge
    v.span.first:ClearAllPoints()
    v.span.first:SetPoint("TOPRIGHT", v.cards[#v.cards], "BOTTOMRIGHT", -(210 - v.span.first:GetWidth()), -10)
    for _, b in ipairs(v.span.buttons) do b:SetHeight(20) end

    v.cpu = ns.CreateGraph(v)
    v.cpu:SetPoint("TOPLEFT", cpuTitle, "BOTTOMLEFT", 0, -8)
    v.cpu:SetPoint("RIGHT", v, "RIGHT", 0, 0)

    -- Legend: a coloured dot and name per line
    v.legend = {}
    for i = 1, TOP_K + 1 do
        local dot = T.Dot(v, 7, ns.SERIES[i])
        local fs = T.Text(v, T.mono, 10, C.secondary)
        fs:SetPoint("LEFT", dot, "RIGHT", 5, 0)
        v.legend[i] = { dot = dot, text = fs }
    end
    function v:LayoutLegend(entries)
        local x = 0
        for i, l in ipairs(self.legend) do
            local e = entries[i]
            l.dot:SetShown(e ~= nil)
            l.text:SetShown(e ~= nil)
            if e then
                l.text:SetText(e)
                l.dot:ClearAllPoints()
                l.dot:SetPoint("TOPLEFT", self.cpu, "BOTTOMLEFT", x, -9)
                x = x + 18 + math.max(l.text:GetStringWidth() or 0, #e * 6) + 18
            end
        end
    end

    -- Bottom: the table, and memory beside it
    local tableTitle = T.Text(v, T.display, 11, C.accent)
    tableTitle:SetPoint("TOPLEFT", v.cpu, "BOTTOMLEFT", 0, -32)
    tableTitle:SetText("LOADED ADDONS BY CPU")
    local memTitle = T.Text(v, T.display, 11, C.accent)
    memTitle:SetText("MEMORY  ·  ALL ADDONS")
    v.memButton = W.Button(v, "Read now", 80)
    v.memButton:SetHeight(18)
    v.memButton:SetScript("OnClick", function()
        Perf.SampleMemory()
        v:Refresh()
    end)

    v.mem = ns.CreateGraph(v)
    v.mem:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
    v.mem:SetWidth(250)
    memTitle:SetPoint("BOTTOMLEFT", v.mem, "TOPLEFT", 0, 0)
    memTitle:SetPoint("TOP", tableTitle, "TOP")
    v.memButton:SetPoint("TOPRIGHT", v.mem, "TOPRIGHT", 0, 0)
    v.mem:SetPoint("TOP", tableTitle, "BOTTOM", 0, -28)

    local head = CreateFrame("Frame", nil, v)
    head:SetPoint("TOPLEFT", tableTitle, "BOTTOMLEFT", 0, -8)
    head:SetPoint("RIGHT", v.mem, "LEFT", -18, 0)
    head:SetHeight(16)
    local cols = {
        { "ADDON", 0, "LEFT" }, { "NOW", 150, "RIGHT" }, { "SESSION", 82, "RIGHT" },
        { "SLOWEST", 82, "RIGHT" }, { "OVER 50 MS", 82, "RIGHT" }, { "MEMORY", 74, "RIGHT" },
    }
    -- right-aligned columns are placed from the right edge
    local function Place(parent, fs, i, y)
        local right = 0
        for j = #cols, i + 1, -1 do right = right + cols[j][2] end
        if i == 1 then
            fs:SetPoint("LEFT", parent, "LEFT", 0, y or 0)
            fs:SetPoint("RIGHT", parent, "RIGHT", -(right + cols[2][2]), y or 0)
        else
            fs:SetPoint("RIGHT", parent, "RIGHT", -right, y or 0)
            fs:SetWidth(cols[i][2])
        end
    end
    for i, c in ipairs(cols) do
        local fs = T.Text(head, T.display, 10, C.muted, c[3])
        fs:SetText(c[1])
        Place(head, fs, i)
    end
    local line = T.Line(v, C.divider)
    line:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2); line:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)

    v.list = ns.CreateList(v, 22, function(row)
        row.cells = {}
        for i, c in ipairs(cols) do
            local fs = T.Text(row, i == 1 and T.display or T.mono, i == 1 and 11 or 10, C.secondary, c[3])
            Place(row, fs, i)
            row.cells[i] = fs
        end
        -- the share as a bar under the NOW number
        row.bar = T.Bar(row, 60, 2)
        row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -(82 * 3 + 74) - 0, 3)
        row:SetScript("OnClick", function(self)
            if self.item then ns.ShowUI("addons", self.item.title) end
        end)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.item.title, C.accent[1], C.accent[2], C.accent[3])
            GameTooltip:AddLine("Click: find it in the Addons tab", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
    end, function(row, item)
        local d = item.detail or {}
        row.cells[1]:SetText(item.title)
        row.cells[2]:SetText(ns.Pct(item.share))
        local hot = (item.share or 0) >= 0.05
        local c = hot and C.place or C.primary
        row.cells[2]:SetTextColor(c[1], c[2], c[3])
        row.cells[3]:SetText(ns.Pct(d.session))
        row.cells[4]:SetText(ns.Ms(d.peakMs))
        row.cells[5]:SetText(tostring(d.over50 or 0))
        local s = (d.over50 or 0) > 0 and C.place or C.muted
        row.cells[5]:SetTextColor(s[1], s[2], s[3])
        row.cells[6]:SetText(ns.Memory(Perf.Memory(item.name)))
        row.bar:SetValue(view.barTop > 0 and (item.share or 0) / view.barTop or 0)
        if hot then row.bar:SetFillColor(C.place) else row.bar:SetFillColor(C.accent) end
    end)
    v.list:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    v.list:SetPoint("BOTTOMRIGHT", v.mem, "BOTTOMLEFT", -18, 0)

    -- The CPU graph takes ~45% of what is left under the cards
    v:HookScript("OnSizeChanged", function(self, _, h)
        self.cpu:SetHeight(math.max(90, (h - 54 - 16 - 30) * 0.42))
    end)

    function v:Refresh()
        local available = Perf.Available()
        self.off:SetShown(not available)
        self.cpu:SetShown(available)
        local o = Perf.Overall()
        local cards = self.cards
        if o then
            cards[1].value:SetText(ns.Pct(o.recent))
            cards[1].sub:SetText(ns.Ms(o.recentMs) .. " / frame")
            cards[2].value:SetText(ns.Pct(o.session))
            cards[2].sub:SetText("")
            cards[3].value:SetText(ns.Ms(o.peakMs))
            cards[3].sub:SetText("all addons")
        else
            for i = 1, 3 do cards[i].value:SetText("—"); cards[i].sub:SetText("") end
        end
        cards[4].value:SetText(string.format("%.0f fps", GetFramerate() or 0))
        cards[4].sub:SetText(o and o.frameMs and ns.Ms(o.frameMs) .. " / frame" or "")
        cards[5].value:SetText(ns.Memory(Perf.MemoryTotal()))
        cards[5].sub:SetText(Perf.memAt and string.format("%d s ago", GetTime() - Perf.memAt) or "")

        local span = ns.settings.perfSpan or 300
        self.span:Set(span)
        local top = Perf.Top(TOP_K, span)
        local cat = ns.Catalog()
        local series = { { ring = Perf.total, color = ns.SERIES[1], label = "All addons" } }
        local legend = { "All addons " .. ns.Pct(Perf.total:Mean(span)) }
        for i, t in ipairs(top) do
            local e = cat.byName[t.name]
            local title = e and e.title or t.name
            series[i + 1] = { ring = Perf.Series(t.name), color = ns.SERIES[i + 1], label = title }
            legend[i + 1] = title .. " " .. ns.Pct(t.share)
        end
        self.cpu:SetSeries(series, { span = span, floor = 0.01,
            emptyText = "collecting: one reading a second" })
        self:LayoutLegend(legend)

        self.mem:SetSeries({ { ring = Perf.memTotal, color = ns.SERIES[2], label = "All addons" } },
            { span = math.min(Perf.memTotal.n, 120), format = ns.Memory, secondsPerSample = ns.settings.memInterval,
              emptyText = "one reading every " .. ns.settings.memInterval .. " s" })

        -- the table: every loaded addon with a CPU reading, busiest first
        local rows, barTop = {}, 0.0001
        for _, e in ipairs(cat.list) do
            if ns.Game.IsLoaded(e.name) then
                local share = Perf.Recent(e.name)
                rows[#rows + 1] = { name = e.name, title = e.title, share = share, detail = Perf.Detail(e.name) }
                barTop = math.max(barTop, share or 0)
            end
        end
        table.sort(rows, function(a, b)
            if (a.share or 0) ~= (b.share or 0) then return (a.share or 0) > (b.share or 0) end
            return a.title < b.title
        end)
        self.barTop = barTop
        self.list:SetData(rows, true)
        ns.SetStatus(string.format("%d addons loaded  ·  CPU read every second%s  ·  memory every %d s while this window is open",
            #rows, ns.settings.recordCPU and " (also while closed)" or "", ns.settings.memInterval))
    end

    -- Once a second: the cards, the graphs and the table, all at once
    function v:OnSample() self:Refresh() end
end

ns.RegisterView({ key = "perf", label = "PERFORMANCE", build = Build })
