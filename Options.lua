---- Options — the settings panel (Esc > Options > AddOns > Forever Addon Control Panel)
--
-- The wowdb.dev look, from Widgets.lua (shared byte-identical with
-- ForeverQuestItemBar, its source). Every control writes FACPDB.settings and takes
-- effect at once; the panel re-reads them each time it is shown.

local addonName, ns = ...
local T, W = ns.T, ns.W
local C = T.C

-- Both come from the TOC, so `wowdev bump` keeps the version current here
ns.VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
ns.WEBSITE = C_AddOns.GetAddOnMetadata(addonName, "X-Website")

local COL_W = W.COL_W
local category

function ns.OpenOptions()
    if category then Settings.OpenToCategory(category:GetID()) end
end

function ns.ShowSupportLink()
    if ns.WEBSITE then W.CopyDialog("Help and bug reports", ns.WEBSITE) end
end

local function Create()
    local s = ns.settings
    local panel, host, fit = W.Panel({
        name = "FACPOptions",
        title = "Forever Addon Control Panel",
        logo = "Interface\\AddOns\\ForeverAddonControlPanel\\media\\textures\\logo_64",
        version = ns.VERSION,
        sub = "your addons, profiles and what they cost  ·  changes apply live",
    })

    local function ColumnTop(x)
        local f = CreateFrame("Frame", nil, host)
        f:SetSize(1, 1)
        f:SetPoint("TOPLEFT", host, "TOPLEFT", x, -8)
        return f
    end
    local left, right = ColumnTop(18), ColumnTop(18 + COL_W + 40)

    local checks = {}
    local function Check(anchor, yOff, key, label)
        local c = W.Check(host, anchor, yOff, label)
        c.onChange = function(v)
            s[key] = v
            ns.RefreshUI()
        end
        checks[key] = c
        return c
    end

    ---- Left: the window, profiles

    local winSec = W.Section(host, left, 0, "Window")
    local scale = W.Slider(host, winSec, -14, "Window scale", ns.SCALE_MIN, ns.SCALE_MAX, 5, 5, "%")
    scale.onChange = function(v)
        s.scale = v
        ns.ApplyScale()
    end
    local scaleNote = W.Note(host, scale, -4,
        "text and spacing grow together; drag the corner for size  ·  /facp reset: back to 100%")
    local open = W.Button(host, "Open FACP", COL_W)
    open:SetPoint("TOPLEFT", scaleNote, "BOTTOMLEFT", 0, -12)
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        ns.ShowUI()
    end)
    local mini = Check(open, -14, "minimap", "Show the minimap button")
    mini.onChange = function(v)
        s.minimap = v
        ns.UpdateMinimapButton()
    end
    local miniNote = W.Note(host, mini, -4, "left-click: the window  ·  right-click: this  ·  drag to move it")
    local menu = Check(miniNote, -10, "gameMenu", "Add a button to the game menu (Esc)")
    menu.onChange = function(v)
        s.gameMenu = v
        ns.UpdateGameMenuButton()
    end
    local menuNote = W.Note(host, menu, -4, "Addon Control Panel, under AddOns")

    local profSec = W.Section(host, menuNote, -18, "Profiles")
    local auto = Check(profSec, -10, "autoProfiles", "Offer to switch profiles by their rules")
    local autoNote = W.Note(host, auto, -4,
        "at login, a profile whose rules match and differs from what's on asks to switch and reload")
    local zone = Check(autoNote, -10, "zonePrompt", "Also on entering or leaving an instance")
    local zoneNote = W.Note(host, zone, -4, "for profiles with Where rules (dungeon, raid...)  ·  never during combat")

    ---- Right: performance

    local perfSec = W.Section(host, right, 0, "Performance")
    local record = Check(perfSec, -10, "recordCPU", "Record CPU while the window is closed")
    local recordNote = W.Note(host, record, -4,
        "one reading a second, so the graphs have history when you open them; costs next to nothing")
    local memInt = W.Slider(host, recordNote, -14, "Memory reading every", 5, 60, 5, 5, "s")
    memInt.onChange = function(v) s.memInterval = v end
    local memNote = W.Note(host, memInt, -4,
        "only while the window is open: reading memory walks every addon's data and can stutter a frame")

    ---- Footer: help, and the slash commands

    local foot = T.Line(host, C.divider)
    foot:SetWidth(COL_W * 2 + 40)
    local function PlaceFoot()
        local l, r = zoneNote:GetBottom(), memNote:GetBottom()
        foot:ClearAllPoints()
        foot:SetPoint("TOP", (l and r and r < l) and memNote or zoneNote, "BOTTOM", 0, -20)
        foot:SetPoint("LEFT", host, "LEFT", 18, 0)
    end
    PlaceFoot()

    local help = W.Button(host, "Help and bug reports", 180)
    help:SetPoint("TOPLEFT", foot, "BOTTOMLEFT", 0, -12)
    help:SetScript("OnClick", ns.ShowSupportLink)
    help:SetShown(ns.WEBSITE ~= nil)

    local hint = T.Text(host, T.mono, 11, C.muted)
    hint:SetPoint("LEFT", help, "RIGHT", 16, 0)
    hint:SetText("/facp opens the window  ·  /facp help lists the rest")

    panel:SetScript("OnShow", function()
        scale:SetValue(s.scale)
        memInt:SetValue(s.memInterval)
        for key, c in pairs(checks) do c:SetChecked(s[key]) end
        PlaceFoot()
        fit(help)
    end)

    ns.optionControls = { scale = scale, memInterval = memInt, checks = checks, help = help, open = open }  -- tests

    category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
end

ns:On("PLAYER_LOGIN", Create)
