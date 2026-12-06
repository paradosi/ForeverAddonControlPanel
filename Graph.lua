---- Graph — line graphs and row sparklines, drawn from Perf's rings
--
-- A graph shows the newest `span` samples, squeezed into at most MAX_POINTS
-- columns. Each column takes the highest sample in it, so a one-second spike
-- still shows at five minutes' width. Lines are Line objects (CreateLine), made
-- once and reused; the first series also gets a faint filled area under it.
-- Hovering shows a cursor and every series' value at that moment.

local _, ns = ...
local T = ns.T
local C = T.C

local MAX_POINTS = 150

-- Series colours, after wowdb.dev's palette: gold first, then colours that stay
-- apart from it and from each other on navy
ns.SERIES = {
    { 0.890, 0.714, 0.392 },  -- gold
    { 0.400, 0.690, 0.949 },  -- blue
    { 0.953, 0.510, 0.471 },  -- coral
    { 0.471, 0.820, 0.588 },  -- green
    { 0.737, 0.588, 0.949 },  -- violet
    { 0.384, 0.835, 0.851 },  -- teal
}

-- Column values of a ring: the newest `span` samples in `points` columns (max of each)
local function Columns(ring, span, points)
    local out = {}
    if not ring or ring.n == 0 then return out end
    local from = math.max(1, ring.n - span + 1)
    local count = ring.n - from + 1
    -- the newest sample sits at the right edge; a short history fills from the right
    local per = span / points
    for col = 1, points do
        local lo = math.floor((col - 1) * per) + 1 - (span - count)
        local hi = math.floor(col * per) - (span - count)
        if hi >= 1 then
            local m
            for i = math.max(1, lo), math.max(1, hi) do
                local v = ring:Get(from + i - 1)
                if v and (not m or v > m) then m = v end
            end
            out[col] = m
        end
    end
    return out
end

function ns.CreateGraph(parent)
    local g = CreateFrame("Frame", nil, parent)
    local bg = g:CreateTexture(nil, "BACKGROUND"); T.Fill(bg, C.deep); bg:SetAllPoints()
    T.Border(g)

    g.grid, g.labels = {}, {}
    for i = 1, 3 do
        local l = T.Line(g, C.divider, "BORDER")
        g.grid[i] = l
        local fs = T.Text(g, T.mono, 9, C.muted, "LEFT")
        g.labels[i] = fs
    end
    g.empty = T.Text(g, T.mono, 10, C.muted, "CENTER")
    g.empty:SetPoint("CENTER")

    g.lines, g.bars, g.series, g.opts, g.cols = {}, {}, {}, {}, {}
    g.points, g.hoverCol = false, false
    local cursor = g:CreateTexture(nil, "OVERLAY")
    T.Fill(cursor, { C.primary[1], C.primary[2], C.primary[3], 0.35 })
    cursor:SetWidth(1)
    cursor:Hide()

    local function Line(s, i)
        g.lines[s] = g.lines[s] or {}
        local l = g.lines[s][i]
        if not l then
            l = g:CreateLine(nil, "ARTWORK")
            l:SetThickness(s == 1 and 2 or 1.5)
            g.lines[s][i] = l
        end
        return l
    end

    local function Bar(i)
        local b = g.bars[i]
        if not b then
            b = g:CreateTexture(nil, "BORDER", nil, 1)
            g.bars[i] = b
        end
        return b
    end

    -- series = { { ring, color, label }, ... }; opts = { span, max (optional), format(v), floor }
    function g:SetSeries(series, opts)
        self.series, self.opts = series, opts
        self:Draw()
    end

    function g:Draw()
        local w, h = self:GetWidth(), self:GetHeight()
        local opts = self.opts or {}
        if not w or w < 20 or not h or h < 20 then return end
        local span = opts.span or 300
        local points = math.max(2, math.min(MAX_POINTS, math.floor(w / 3), span))
        self.points, self.cols = points, {}

        local top = opts.floor or 0
        for s, se in ipairs(self.series) do
            self.cols[s] = Columns(se.ring, span, points)
            for _, v in pairs(self.cols[s]) do top = math.max(top, v) end
        end
        top = opts.max or top
        if top <= 0 then top = 1 end
        top = top * 1.1
        self.top = top

        local any = false
        local step = w / (points - 1)
        for s, se in ipairs(self.series) do
            local col, c = self.cols[s], se.color
            for i = 1, points - 1 do
                local l = Line(s, i)
                local a, b = col[i], col[i + 1]
                if a and b then
                    any = true
                    l:SetColorTexture(c[1], c[2], c[3], s == 1 and 1 or 0.9)
                    l:SetStartPoint("BOTTOMLEFT", self, (i - 1) * step, 1 + a / top * (h - 2))
                    l:SetEndPoint("BOTTOMLEFT", self, i * step, 1 + b / top * (h - 2))
                    l:Show()
                else
                    l:Hide()
                end
            end
            for i = points, #(self.lines[s] or {}) do self.lines[s][i]:Hide() end
        end
        for s = #self.series + 1, #self.lines do
            for _, l in ipairs(self.lines[s]) do l:Hide() end
        end

        -- the area under the first series
        local first = self.series[1]
        for i = 1, points do
            local b = Bar(i)
            local v = first and self.cols[1][i]
            if v and v > 0 then
                local c = first.color
                b:SetColorTexture(c[1], c[2], c[3], 0.10)
                b:ClearAllPoints()
                b:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", math.max(0, (i - 1.5) * step), 1)
                b:SetSize(math.max(1, step), math.max(1, v / top * (h - 2)))
                b:Show()
            else
                b:Hide()
            end
        end
        for i = points + 1, #self.bars do self.bars[i]:Hide() end

        local fmt = opts.format or ns.Pct
        for i, l in ipairs(self.grid) do
            local y = h * i / 4
            l:ClearAllPoints()
            l:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, y)
            l:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, y)
            self.labels[i]:ClearAllPoints()
            self.labels[i]:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 4, y + 2)
            self.labels[i]:SetText(fmt(top * i / 4))
        end
        self.empty:SetText(any and "" or (opts.emptyText or "collecting…"))
    end

    g:SetScript("OnSizeChanged", function(self) self:Draw() end)

    -- Hover: a cursor and the values under it
    g:EnableMouse(true)
    g:SetScript("OnUpdate", function(self)
        if not self:IsMouseOver() or not self.points then
            if cursor:IsShown() then cursor:Hide(); GameTooltip:Hide() end
            return
        end
        local x = GetCursorPosition() / self:GetEffectiveScale() - self:GetLeft()
        local step = self:GetWidth() / (self.points - 1)
        local i = math.max(1, math.min(self.points, math.floor(x / step + 0.5) + 1))
        if i == self.hoverCol and cursor:IsShown() then return end
        self.hoverCol = i
        cursor:ClearAllPoints()
        cursor:SetPoint("TOP", self, "TOPLEFT", (i - 1) * step, 0)
        cursor:SetPoint("BOTTOM", self, "BOTTOMLEFT", (i - 1) * step, 0)
        cursor:Show()
        local opts = self.opts or {}
        local secs = math.floor(((self.points - i) * (opts.span or 300) / self.points) * (opts.secondsPerSample or 1))
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT", 12, 0)
        GameTooltip:AddLine(secs < 2 and "now" or (secs .. " s ago"), C.muted[1], C.muted[2], C.muted[3])
        local fmt = opts.format or ns.Pct
        for s, se in ipairs(self.series) do
            local v = self.cols[s] and self.cols[s][i]
            if v then
                local c = se.color
                GameTooltip:AddDoubleLine(se.label, fmt(v), c[1], c[2], c[3], 1, 1, 1)
            end
        end
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() cursor:Hide(); GameTooltip:Hide() end)
    return g
end

-- A row's sparkline: `count` thin bars of the newest samples, gold on a faint track
function ns.CreateSparkline(parent, width, height, count)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(width, height)
    local base = T.Line(s, C.divider)
    base:SetPoint("BOTTOMLEFT"); base:SetPoint("BOTTOMRIGHT")
    s.bars = {}
    local bw = width / count
    for i = 1, count do
        local b = s:CreateTexture(nil, "ARTWORK")
        T.Fill(b, C.accent)
        b:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", (i - 1) * bw, 0)
        b:SetWidth(math.max(1, bw - 1))
        b:Hide()
        s.bars[i] = b
    end
    -- top: the share that fills the height (shared across rows, so they compare)
    function s:SetRing(ring, top)
        local n = ring and ring.n or 0
        for i = 1, count do
            local v = ring and ring:Get(n - count + i)
            local b = self.bars[i]
            if v and v > 0 and top and top > 0 then
                b:SetHeight(math.max(1, math.min(1, math.sqrt(v / top)) * height))
                b:Show()
            else
                b:Hide()
            end
        end
    end
    return s
end
