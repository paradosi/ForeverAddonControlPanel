---- Core — saved data, the event bus and the helpers every file shares

local addonName, ns = ...

ns.name = addonName

-- Settings, all account-wide. A new key here reaches old saves at load.
ns.defaults = {
    minimap      = true,   -- the button on the minimap's edge
    minimapAngle = 325,    -- where on the edge, in degrees (each Forever addon has its own)
    gameMenu     = true,   -- an "Addon Control Panel" button in the Esc menu, under AddOns
    scale        = 100,    -- the window's size in percent, 80-150
    scope        = "char", -- the Addons tab changes "char" (this character) or "all" (every character)
    sortKey      = "name", -- name | cpu | mem
    sortDesc     = false,
    filter       = "all",  -- all | enabled | disabled | loaded | problems
    autoProfiles = true,   -- offer to switch when a profile's rules start to apply
    zonePrompt   = true,   -- ...also when entering or leaving an instance, not just at login
    recordCPU    = true,   -- sample CPU every second even while the window is closed (graphs have history)
    memInterval  = 10,     -- seconds between memory readings while the window is open (an expensive call)
    perfSpan     = 300,    -- seconds of history the Performance graphs show
}

---- Event bus: any file can listen with ns:On(event, fn); fn gets (...) of the event

local events = CreateFrame("Frame")
local handlers = {}

function ns:On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        events:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

events:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event]) do fn(...) end
end)

-- Coalesce bursts into one call `delay` seconds after the first
local pending = {}
function ns:Debounce(key, delay, fn)
    if pending[key] then return end
    pending[key] = true
    C_Timer.After(delay, function()
        pending[key] = nil
        fn()
    end)
end

---- Saved data

local function Defaults(t, d)
    for k, v in pairs(d) do
        if t[k] == nil then t[k] = v end
    end
end

ns:On("ADDON_LOADED", function(name)
    if name ~= addonName then return end
    FACPDB = FACPDB or {}
    local db = FACPDB
    db.settings = db.settings or {}
    Defaults(db.settings, ns.defaults)
    db.profiles = db.profiles or {}  -- ordered: the first profile whose rules match wins
    db.locked = db.locked or {}      -- addon name -> true: profiles and "Disable all" never turn it off
    db.collapsed = db.collapsed or {}
    db.chars = db.chars or {}        -- "First Last" -> { class, level }: the characters rules can name
    ns.db, ns.settings = db, db.settings
end)

---- Who am I. Forever names are "First Last": UnitName returns the two halves
---- separately, so they are joined or two alts sharing a first name collide.

function ns.PlayerName()
    local first, last = UnitName("player")
    if not first or (canaccessvalue and not canaccessvalue(first)) then return nil end
    if last and (not canaccessvalue or canaccessvalue(last)) and last ~= "" then
        return first .. " " .. last
    end
    return first
end

---- Output

local PREFIX = "|cffe3b664FACP|r: "

function ns.Print(msg)
    print(PREFIX .. msg)
end

-- 0.0123 -> "1.2%"; nil -> "—"
function ns.Pct(share)
    if not share then return "—" end
    local p = share * 100
    if p >= 10 then return string.format("%.0f%%", p) end
    if p >= 0.1 then return string.format("%.1f%%", p) end
    if p > 0 then return "<0.1%" end
    return "0%"
end

-- kilobytes -> "840 KB" / "12.4 MB"
function ns.Memory(kb)
    if not kb or kb <= 0 then return "—" end
    if kb >= 1024 then return string.format("%.1f MB", kb / 1024) end
    return string.format("%.0f KB", kb)
end

function ns.Ms(ms)
    if not ms then return "—" end
    if ms >= 10 then return string.format("%.0f ms", ms) end
    return string.format("%.2f ms", ms)
end

function ns.Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

function ns.Plural(n, one, many) return n .. " " .. (n == 1 and one or (many or one .. "s")) end

-- The addon compartment (the puzzle-piece menu by the minimap)
function FACP_OnCompartmentClick(_, button)
    if button == "RightButton" then ns.OpenOptions() else ns.ToggleUI() end
end
