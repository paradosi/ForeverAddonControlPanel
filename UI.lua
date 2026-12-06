---- UI — the window: header, tabs, a footer with the reload state, drag, resize, scale
--
-- Views live in their own files (AddonsView, ProfilesView, PerfView) and register
-- with ns.RegisterView before the window is first built. Each view frame gets
-- :Refresh() when shown, and :Open(arg) when ShowUI names it with an argument.

local addonName, ns = ...
local T, W = ns.T, ns.W
local C = T.C
local PAD = T.PAD

local DEF_W, DEF_H = 900, 560
local MIN_W, MIN_H = 820, 440
local MAX_W, MAX_H = 1800, 1300
local HEAD, TABS, FOOT = 40, 34, 36
local frame
local views, viewDefs, current = {}, {}, nil

ns.HEAD, ns.FOOT = HEAD, FOOT

function ns.RegisterView(def)
    viewDefs[#viewDefs + 1] = def
end

function ns.MainFrame() return frame end

---- A right-click menu in the window's own look, at the pointer: a title, then a row per
---- action that glows on hover. A click elsewhere or Esc closes it. One menu, reused.
---- entries: { title = "…" } or { text = "…", func = fn, danger = true }
---- (from Forever Alts)

local menu
function ns.Menu(entries)
    if not menu then
        menu = CreateFrame("Frame", nil, UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        local bg = menu:CreateTexture(nil, "BACKGROUND"); T.Fill(bg, C.deep); bg:SetAllPoints()
        T.Border(menu, C.accent)
        menu.rows = {}
        menu:Hide()
        menu:SetScript("OnUpdate", function(m)
            if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not m:IsMouseOver() then
                m.closeArmed = true
            elseif m.closeArmed then
                m.closeArmed = false
                m:Hide()
            end
        end)
        menu:SetScript("OnKeyDown", function(m, key)
            if key == "ESCAPE" then m:SetPropagateKeyboardInput(false); m:Hide()
            else m:SetPropagateKeyboardInput(true) end
        end)
        menu:SetScript("OnShow", function(m) m:EnableKeyboard(true) end)
        menu:SetScript("OnHide", function(m) m:EnableKeyboard(false) end)
        menu.closeArmed = false
    end
    local ROW, width, y = 24, 200, -4
    for i, e in ipairs(entries) do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r:SetHeight(ROW)
            r.hover = r:CreateTexture(nil, "BACKGROUND"); T.Fill(r.hover, C.raised); r.hover:SetAllPoints(); r.hover:Hide()
            r.text = T.Text(r, T.mono, 11, C.primary)
            r.text:SetPoint("LEFT", 12, 0)
            r.text:SetPoint("RIGHT", -12, 0)
            r.func = false
            r:SetScript("OnEnter", function(b) if b.func then b.hover:Show() end end)
            r:SetScript("OnLeave", function(b) b.hover:Hide() end)
            r:SetScript("OnClick", function(b)
                if not b.func then return end
                menu:Hide()
                b.func()
            end)
            r.hoverGlow = false
            T.HoverGlow(r, { 1, 1 })
            r.keepGlow = function() return false end
            menu.rows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 2, y)
        r:SetPoint("TOPRIGHT", -2, y)
        if e.title then
            r.func = false
            r.text:SetFont(T.display, 13, "")
            r.text:SetText(e.title)
            r.text:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
            r:EnableMouse(false)
            r:SetHeight(ROW + 4)
            y = y - (ROW + 4)
        else
            r.func = e.func
            r.text:SetFont(T.mono, 11, "")
            local col = e.danger and C.place or C.secondary
            r.text:SetText(e.text)
            r.text:SetTextColor(col[1], col[2], col[3])
            r:EnableMouse(true)
            r:SetHeight(ROW)
            y = y - ROW
        end
        local w = r.text:GetStringWidth()
        if w and w > 0 then width = math.max(width, w + 28) end
        r:Show()
    end
    for i = #entries + 1, #menu.rows do menu.rows[i]:Hide(); menu.rows[i].func = false end
    menu:SetSize(width, -y + 4)
    menu:SetScale(ns.WindowScale())
    local x, cy = GetCursorPosition()
    local scale = menu:GetEffectiveScale()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 2, cy / scale - 2)
    menu.closeArmed = false
    menu:Show()
    return menu
end

---- Position, size and scale

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    ns.db.point = { point, relPoint, x, y }
end

function ns.ResetWindow()
    ns.settings.scale = 100
    ns.db.point, ns.db.size = nil, nil
    if not frame then return end
    frame:SetScale(1)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
    frame:SetSize(DEF_W, DEF_H)
end

ns.SCALE_MIN, ns.SCALE_MAX = 80, 150

function ns.WindowScale()
    local pct = tonumber(ns.settings and ns.settings.scale) or 100
    return math.max(ns.SCALE_MIN, math.min(ns.SCALE_MAX, pct)) / 100
end

-- The window keeps its centre on screen as it grows or shrinks
function ns.ApplyScale()
    if not frame then return end
    local new, old = ns.WindowScale(), frame:GetScale() or 1
    if math.abs(new - old) < 0.001 then return end
    local cx, cy = frame:GetCenter()
    frame:SetScale(new)
    if cx and cy then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * old / new, cy * old / new)
        SavePosition()
    end
end

---- The footer: how many changes wait for a reload, and the Reload button

function ns.UpdateFooter()
    if not frame then return end
    local n = ns.Game.NeedsReload(ns.Catalog())
    if n > 0 then
        frame.status:SetText(ns.Hex(C.accent) .. ns.Plural(n, "change") .. " take effect after a reload|r")
        frame.reload:SetSelected(true)
    else
        frame.status:SetText(frame.statusText or "")
        frame.reload:SetSelected(false)
    end
end

-- A view's own line in the footer, shown while nothing waits for a reload
function ns.SetStatus(text)
    if not frame then return end
    frame.statusText = text
    ns.UpdateFooter()
end

local function Select(key)
    current = key
    for _, d in ipairs(viewDefs) do
        local v = views[d.key]
        v:SetShown(d.key == key)
        v.tab:SetSelected(d.key == key)
    end
    frame.statusText = nil
    views[key]:Refresh()
    ns.UpdateFooter()
end

local function Build()
    frame = CreateFrame("Frame", "FACPFrame", UIParent)
    local size = ns.db.size
    frame:SetSize(math.max(MIN_W, size and size[1] or DEF_W), math.max(MIN_H, size and size[2] or DEF_H))
    frame:SetResizable(true)
    frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    local p = ns.db.point
    if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER") end
    frame:SetScale(ns.WindowScale())
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition() end)
    table.insert(UISpecialFrames, "FACPFrame")  -- Escape closes it

    local bg = frame:CreateTexture(nil, "BACKGROUND"); T.Fill(bg, C.bg); bg:SetAllPoints()
    local head = frame:CreateTexture(nil, "BACKGROUND", nil, 1); T.Fill(head, C.deep)
    head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD)
    local foot = frame:CreateTexture(nil, "BACKGROUND", nil, 1); T.Fill(foot, C.deep)
    foot:SetPoint("BOTTOMLEFT"); foot:SetPoint("BOTTOMRIGHT"); foot:SetHeight(FOOT)
    T.Border(frame)
    T.GoldLine(frame, -HEAD)
    local footLine = T.Line(frame, C.border)
    footLine:SetPoint("BOTTOMLEFT", 0, FOOT); footLine:SetPoint("BOTTOMRIGHT", 0, FOOT)

    -- Header: gold dot, name, a chip, the close button
    local dot = T.Dot(frame, 8)
    dot:SetPoint("LEFT", frame, "TOPLEFT", PAD, -HEAD / 2)
    local title = T.Text(frame, T.display, 15, C.primary)
    title:SetPoint("LEFT", dot, "RIGHT", 9, 0)
    title:SetText("Forever Addon Control Panel")
    local chip = T.Chip(frame)
    chip:SetPoint("LEFT", title, "RIGHT", 14, 0)
    chip:SetText("FACP")

    local close = CreateFrame("Button", nil, frame)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", frame, "TOPRIGHT", -8, -HEAD / 2)
    close.text = T.Text(close, T.displayLight, 20, C.muted, "CENTER")
    close.text:SetPoint("CENTER", 0, 1)
    close.text:SetText("×")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(C.primary[1], C.primary[2], C.primary[3]) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    close:SetScript("OnClick", function() frame:Hide() end)
    close.hoverGlow = false
    T.HoverGlow(close, { 3, 3 })

    local gear = CreateFrame("Button", nil, frame)
    gear:SetSize(70, 24)
    gear:SetPoint("RIGHT", close, "LEFT", -6, 0)
    gear.text = T.Text(gear, T.display, 11, C.muted, "CENTER")
    gear.text:SetPoint("CENTER")
    gear.text:SetText("SETTINGS")
    gear:SetScript("OnEnter", function(self) self.text:SetTextColor(C.primary[1], C.primary[2], C.primary[3]) end)
    gear:SetScript("OnLeave", function(self) self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
    gear:SetScript("OnClick", function() ns.OpenOptions() end)
    gear.hoverGlow = false
    T.HoverGlow(gear, { 2, 2 })

    -- Tabs, with a gold underline on the selected one
    local tabLine = T.Line(frame, C.divider)
    tabLine:SetPoint("TOPLEFT", 0, -(HEAD + TABS)); tabLine:SetPoint("TOPRIGHT", 0, -(HEAD + TABS))
    local prev
    for _, d in ipairs(viewDefs) do
        local b = T.TextButton(frame, d.label, 11)
        b:SetHeight(TABS)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", PAD - 8, -HEAD) end
        b.underline = b:CreateTexture(nil, "ARTWORK")
        T.Fill(b.underline, C.accent)
        b.underline:SetHeight(2)
        b.underline:SetPoint("BOTTOMLEFT", 8, 0); b.underline:SetPoint("BOTTOMRIGHT", -8, 0)
        b:SetScript("OnClick", function() Select(d.key) end)
        b.glowInset = { 2, 7 }
        b.keepGlow = function(self) return self.selected end
        local SetSelected = b.SetSelected
        b.SetSelected = function(self, on)
            SetSelected(self, on)
            if on then
                self.hoverGlow = self.hoverGlow or T.Glow(self, nil, self.glowInset)
                self.hoverGlow:SetActive(true)
            elseif self.hoverGlow and not self:IsMouseOver() then
                self.hoverGlow:SetActive(false)
            end
        end

        local v = CreateFrame("Frame", nil, frame)
        v:SetPoint("TOPLEFT", PAD, -(HEAD + TABS + 12))
        v:SetPoint("BOTTOMRIGHT", -PAD, FOOT + 8)
        v.tab = b
        d.build(v)
        v:Hide()
        views[d.key] = v
        prev = b
    end

    -- Footer: status on the left; Reload on the right, gold when something waits for it
    frame.reload = W.Button(frame, "Reload UI", 100)
    frame.reload:SetPoint("RIGHT", frame, "BOTTOMRIGHT", -PAD - 14, FOOT / 2)
    frame.reload:SetScript("OnClick", function() ReloadUI() end)
    local version = T.Text(frame, T.mono, 10, C.muted, "RIGHT")
    version:SetPoint("RIGHT", frame.reload, "LEFT", -14, 0)
    version:SetText("v" .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "?") .. "   /facp")
    frame.status = T.Text(frame, T.mono, 10, C.muted)
    frame.status:SetPoint("LEFT", frame, "BOTTOMLEFT", PAD, FOOT / 2)
    frame.status:SetPoint("RIGHT", version, "LEFT", -24, 0)

    -- Resize grip in the bottom-right corner: Blizzard's chat-window grabber, tinted gold
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:GetNormalTexture():SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.8)
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        ns.db.size = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
        SavePosition()
    end)

    -- The fonts are surely loaded once the window is on screen: size the tabs to their labels
    local function FitTabs()
        for _, d in ipairs(viewDefs) do views[d.key].tab:Fit() end
    end
    frame:SetScript("OnShow", function()
        FitTabs()
        C_Timer.After(0, FitTabs)
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
        if current then views[current]:Refresh() end
        ns.UpdateFooter()
        -- a first memory reading at once, rather than after the interval
        if ns.Perf.Available() and not ns.Perf.memAt then ns.Perf.SampleMemory() end
    end)
    frame:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end)

    -- Live numbers: the open view hears about each new sample
    table.insert(ns.Perf.listeners, function()
        if frame:IsShown() and current and views[current].OnSample then views[current]:OnSample() end
    end)
end

-- key: "addons" | "profiles" | "perf"; arg goes to the view's :Open (a search, a profile)
function ns.ShowUI(key, arg)
    if not ns.db then return end
    if not frame then Build() end
    frame:Show()
    key = key or current or viewDefs[1].key
    if arg ~= nil and views[key].Open then views[key]:Open(arg) end
    Select(key)
end

function ns.ToggleUI()
    if frame and frame:IsShown() then frame:Hide() else ns.ShowUI() end
end

-- Redraw what is showing, once, shortly after a burst of changes
function ns.RefreshUI()
    if not frame or not frame:IsShown() or not current then return end
    ns:Debounce("ui", 0.1, function()
        if frame:IsShown() then views[current]:Refresh(); ns.UpdateFooter() end
    end)
end

-- An addon loaded on demand changes the list's state
ns:On("ADDON_LOADED", function() ns.RefreshUI() end)
