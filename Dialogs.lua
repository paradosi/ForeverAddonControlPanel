---- Dialogs — the switch prompt, import/export, a name box and a confirm box,
---- all in the window's look (no StaticPopup: its skin is Blizzard's)

local _, ns = ...
local T, W = ns.T, ns.W
local C = T.C

local function Dialog(name, width, height, title)
    local d = CreateFrame("Frame", "FACP" .. name, UIParent)
    d:SetSize(width, height)
    d:SetPoint("CENTER", 0, 120)
    d:SetFrameStrata("DIALOG")
    d:SetToplevel(true)
    d:EnableMouse(true)
    d:SetMovable(true)
    d:SetClampedToScreen(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    local bg = d:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); T.Fill(bg, C.bg)
    T.Border(d)
    d.title = T.Text(d, T.display, 13, C.primary)
    d.title:SetPoint("TOPLEFT", 16, -14)
    d.title:SetText((title or ""):upper())
    T.GoldLine(d, -36)
    d:SetScale(ns.WindowScale and ns.WindowScale() or 1)
    d:Hide()
    tinsert(UISpecialFrames, "FACP" .. name)  -- Escape closes it
    return d
end

local function Body(d, y)
    local fs = T.Text(d, T.mono, 11, C.secondary)
    fs:SetPoint("TOPLEFT", 16, y or -48)
    fs:SetPoint("RIGHT", d, "RIGHT", -16, 0)
    fs:SetWordWrap(true)
    fs:SetJustifyV("TOP")
    return fs
end

local function Names(list, max)
    local cat, out = ns.Catalog(), {}
    for i = 1, math.min(#list, max) do
        local e = cat.byName[list[i]]
        out[i] = e and e.title or list[i]
    end
    local s = table.concat(out, ", ")
    if #list > max then s = s .. string.format(" and %d more", #list - max) end
    return s
end

---- "Profile X applies here: switch and reload?"

local prompt

function ns.ShowSwitchPrompt(p, on, off, onDecline, reason)
    if InCombatLockdown() then
        -- never in the middle of a fight: ask once it ends
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            ns.ShowSwitchPrompt(p, on, off, onDecline, reason)
        end)
        return
    end
    if not prompt then
        prompt = Dialog("Prompt", 460, 190, "Profile")
        prompt:ClearAllPoints()
        prompt:SetPoint("TOP", 0, -140)
        prompt.body = Body(prompt)
        prompt.switch = W.Button(prompt, "Switch and reload", 150)
        prompt.switch:SetPoint("BOTTOMLEFT", 16, 14)
        prompt.later = W.Button(prompt, "Not now", 90)
        prompt.later:SetPoint("LEFT", prompt.switch, "RIGHT", 8, 0)
        prompt.open = W.Button(prompt, "Show me", 90)
        prompt.open:SetPoint("BOTTOMRIGHT", -16, 14)
    end
    prompt.title:SetText(("Profile: " .. p.name):upper())
    local lines = {}
    lines[1] = (reason == "zone" and "Its rules match where you are now" or "Its rules match this character")
        .. " (" .. ns.Profiles.RulesText(p) .. ")."
    if #on > 0 then lines[#lines + 1] = "|cff78d196Turns on|r " .. Names(on, 5) end
    if #off > 0 then lines[#lines + 1] = "|cfff38278Turns off|r " .. Names(off, 5) end
    prompt.body:SetText(table.concat(lines, "\n\n"))
    prompt:SetHeight(math.max(150, (prompt.body:GetStringHeight() or 60) + 110))
    prompt.switch:SetScript("OnClick", function()
        ns.Profiles.Apply(p)
        ReloadUI()
    end)
    prompt.later:SetScript("OnClick", function()
        onDecline()
        prompt:Hide()
        ns.Print("staying as you are this session. /facp profile " .. p.name .. " switches by hand.")
    end)
    prompt.open:SetScript("OnClick", function()
        prompt:Hide()
        ns.ShowUI("profiles", p)
    end)
    prompt:Show()
end

---- A text box for export (read-only, selected) and import (paste, then Import)

local textDialog

local function TextDialog()
    if textDialog then return textDialog end
    local d = Dialog("Text", 520, 340, "Export")
    local box = CreateFrame("Frame", nil, d)
    box:SetPoint("TOPLEFT", 16, -48)
    box:SetPoint("BOTTOMRIGHT", -16, 78)
    local boxBg = box:CreateTexture(nil, "BACKGROUND"); boxBg:SetAllPoints(); T.Fill(boxBg, C.deep)
    T.Border(box)

    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -8, 8)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(T.mono, 11, "")
    edit:SetTextColor(C.primary[1], C.primary[2], C.primary[3])
    edit:SetWidth(470)
    edit:SetMaxLetters(0)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 30)))
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    edit:SetScript("OnEscapePressed", function() d:Hide() end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        -- keep the caret in view while typing or pasting
        local top, view = scroll:GetVerticalScroll(), scroll:GetHeight()
        y = -y
        if y < top then scroll:SetVerticalScroll(y)
        elseif y + h > top + view then scroll:SetVerticalScroll(y + h - view) end
    end)
    d.edit = edit

    d.note = T.Text(d, T.mono, 10, C.muted)
    d.note:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -8)
    d.note:SetPoint("RIGHT", d, "RIGHT", -16, 0)
    d.note:SetWordWrap(true)
    d.note:SetJustifyV("TOP")

    d.ok = W.Button(d, "Import", 110)
    d.ok:SetPoint("BOTTOMLEFT", 16, 14)
    d.close = W.Button(d, "Close", 90)
    d.close:SetPoint("BOTTOMRIGHT", -16, 14)
    d.close:SetScript("OnClick", function() d:Hide() end)
    textDialog = d
    return d
end

function ns.ShowExport(title, text, note)
    local d = TextDialog()
    d.title:SetText(title:upper())
    d.mode, d.text = "export", text
    d.edit:SetText(text)
    d.edit:SetScript("OnTextChanged", function(self, user)
        if user and self:GetText() ~= d.text then self:SetText(d.text); self:HighlightText() end
    end)
    d.note:SetText(note or "Ctrl+C to copy  ·  paste it into FACP's Import on any account")
    d.ok:Hide()
    d:Show()
    d.edit:SetFocus()
    d.edit:HighlightText()
end

-- onImport(profiles) runs with the profiles it read, after the player confirms
function ns.ShowImport(onImport)
    local d = TextDialog()
    d.title:SetText("IMPORT PROFILES")
    d.mode = "import"
    d.edit:SetText("")
    local parsed
    local hint = "Paste an FACP1: string, or addon names one per line or separated by commas"
    d.note:SetText(hint)
    d.edit:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if text == "" then parsed = nil; d.note:SetText(hint); d.ok:SetSelected(false); return end
        local result, err = ns.Codec.Import(text)
        parsed = result
        if result then
            d.note:SetText("|cff78d196Ready:|r " .. ns.Codec.Describe(result):gsub("\n", "  ·  "))
        else
            d.note:SetText("|cfff38278Can't import:|r " .. err)
        end
        d.ok:SetSelected(result ~= nil)
    end)
    d.ok:SetScript("OnClick", function()
        if not parsed then return end
        d:Hide()
        onImport(parsed)
    end)
    d.ok:SetSelected(false)
    d.ok:Show()
    d:Show()
    d.edit:SetFocus()
end

---- A name box: New profile, Rename

local inputDialog

function ns.AskName(title, default, onAccept)
    if not inputDialog then
        local d = Dialog("Input", 380, 128, "Name")
        local box = CreateFrame("EditBox", nil, d)
        box:SetPoint("TOPLEFT", 16, -50)
        box:SetPoint("TOPRIGHT", -16, -50)
        box:SetHeight(24)
        box:SetFont(T.mono, 11, "")
        box:SetTextColor(C.primary[1], C.primary[2], C.primary[3])
        box:SetTextInsets(8, 8, 0, 0)
        box:SetAutoFocus(false)
        box:SetMaxLetters(64)
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); T.Fill(bg, C.deep)
        T.Border(box)
        box:SetScript("OnEscapePressed", function() d:Hide() end)
        d.box = box
        d.ok = W.Button(d, "OK", 90)
        d.ok:SetPoint("BOTTOMLEFT", 16, 14)
        d.cancel = W.Button(d, "Cancel", 90)
        d.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
        d.cancel:SetScript("OnClick", function() d:Hide() end)
        inputDialog = d
    end
    local d = inputDialog
    d.title:SetText(title:upper())
    local function Accept()
        local text = d.box:GetText():match("^%s*(.-)%s*$")
        if text == "" then return end
        d:Hide()
        onAccept(text)
    end
    d.ok:SetScript("OnClick", Accept)
    d.box:SetScript("OnEnterPressed", Accept)
    d.box:SetText(default or "")
    d:Show()
    d.box:SetFocus()
    d.box:HighlightText()
end

---- Are you sure?

local confirmDialog

function ns.Confirm(title, text, button, onAccept)
    if not confirmDialog then
        local d = Dialog("Confirm", 400, 150, "Confirm")
        d.body = Body(d)
        d.ok = W.Button(d, "OK", 130)
        d.ok:SetPoint("BOTTOMLEFT", 16, 14)
        d.cancel = W.Button(d, "Cancel", 90)
        d.cancel:SetPoint("BOTTOMRIGHT", -16, 14)
        d.cancel:SetScript("OnClick", function() d:Hide() end)
        confirmDialog = d
    end
    local d = confirmDialog
    d.title:SetText(title:upper())
    d.body:SetText(text)
    d.ok:SetLabel(button or "OK")
    d.ok:SetScript("OnClick", function() d:Hide(); onAccept() end)
    d:Show()
end
