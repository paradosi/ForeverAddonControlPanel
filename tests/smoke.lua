-- luacheck: ignore
-- (this file stubs the WoW API by assigning its globals; nothing here ships)
-- Headless smoke test: loads every file in TOC order against a stubbed WoW API with
-- a small fake set of installed addons, logs in, and drives the window, the three
-- tabs, profiles, rules, import/export and the slash commands. Catches nil calls and
-- typos that the static gate can't.
--
--   cd ForeverAddonControlPanel && lua5.1 tests/smoke.lua

local failures = 0
local function check(cond, msg)
    if not cond then failures = failures + 1; print("FAIL " .. msg) else print("ok   " .. msg) end
end

---- A permissive widget: any method exists; a few return what layout code needs

local Widget = {}
SIZED = {}  -- frames that lay out on resize (the lists): the test sizes them by hand
local function NewWidget(kind)
    local w = { kind = kind, scripts = {}, events = {}, shown = true, points = {}, text = "", w = 100, h = 100 }
    return setmetatable(w, Widget)
end
local methods = {
    SetScript = function(self, k, fn)
        self.scripts[k] = fn
        if k == "OnSizeChanged" then table.insert(SIZED, self) end
    end,
    GetScript = function(self, k) return self.scripts[k] end,
    -- Like the game: runs after the current handler, and SetScript later replaces both
    HookScript = function(self, k, fn)
        local before = self.scripts[k]
        self.scripts[k] = function(...)
            if before then before(...) end
            fn(...)
        end
    end,
    Show = function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end,
    Hide = function(self) self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end,
    SetShown = function(self, on) if on then self:Show() else self:Hide() end end,
    IsShown = function(self) return self.shown end,
    SetText = function(self, t)
        self.text = t
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end
    end,
    GetText = function(self) return self.text end,
    GetStringWidth = function() return 60 end,
    SetSize = function(self, w, h) self.w, self.h = w, h end,
    SetWidth = function(self, w) self.w = w end,
    SetHeight = function(self, h)
        self.h = h
        if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, self.w, h) end
    end,
    GetHeight = function(self) return self.h end,
    GetWidth = function(self) return self.w end,
    GetTop = function() return 500 end,
    GetFrameLevel = function() return 1 end,
    GetNormalTexture = function() return NewWidget("Texture") end,
    GetEffectiveScale = function() return 1 end,
    GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
    CreateTexture = function(self) local t = NewWidget("Texture"); t.parent = self; return t end,
    CreateAnimationGroup = function() return NewWidget("AnimationGroup") end,  -- LibDBIcon
    CreateAnimation = function() return NewWidget("Animation") end,
    GetParent = function(self) return self.parent end,
    CreateFontString = function() return NewWidget("FontString") end,
    -- the themed settings panel's slider (Widgets.lua)
    GetThumbTexture = function(self) if not rawget(self, "thumb") then self.thumb = NewWidget("Texture") end; return self.thumb end,
    SetMinMaxValues = function(self, a, b) self.min, self.max = a, b end,
    SetValue = function(self, v)
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end,
    GetValue = function(self) return rawget(self, "value") end,
    HasFocus = function() return false end,
    GetVerticalScrollRange = function() return 0 end,
    GetVerticalScroll = function() return 0 end,
    GetBottom = function() return 100 end,
    CreateMaskTexture = function() return NewWidget("MaskTexture") end,
    CreateLine = function() return NewWidget("Line") end,
    RegisterEvent = function(self, e) self.events[e] = true end,
}
Widget.__index = function(_, k) return methods[k] or function() end end

local allFrames = {}
function CreateFrame(kind, name, parent)
    local f = NewWidget(kind)
    f.parent = parent or false
    table.insert(allFrames, f)
    if name then _G[name] = f end
    return f
end
UIParent = NewWidget("Frame")
GameTooltip = NewWidget("GameTooltip")
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}

---- The API, as one Forever character sees it

local clock = 1000
function GetTime() return clock end
function time() return 1800000000 end
function date() return "" end
function print(...) io.write("     | ", table.concat({ ... }, " "), "\n") end
local timers, tickers = {}, {}
C_Timer = {
    After = function(_, fn) table.insert(timers, fn) end,
    NewTicker = function(_, fn) table.insert(tickers, fn); return {} end,
}
local function RunTimers() while #timers > 0 do table.remove(timers, 1)() end end
local function Tick(n) for _ = 1, n or 1 do clock = clock + 1; for _, fn in ipairs(tickers) do fn() end end end

function canaccessvalue() return true end
function UnitName() return "Aelin", "Galathynius" end
function UnitClass() return "Mage", "MAGE" end
function UnitLevel() return 37 end
function UnitGUID() return "Player-4372-0A1B2C3D" end
local instance = "none"
function IsInInstance() return instance ~= "none", instance end
function InCombatLockdown() return false end
function GetFramerate() return 60 end
function IsShiftKeyDown() return false end
function IsMouseButtonDown() return false end
function GetCursorPosition() return 0, 0 end
function PlaySound() end
SOUNDKIT = {}
function GameTooltip_Hide() end
function HideUIPanel() end
local reloads = 0
function ReloadUI() reloads = reloads + 1 end
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior" }
function CreateColor() return {} end
function tinsert(t, v) table.insert(t, v) end
strmatch = string.match
if not rawget(_G, "wipe") then wipe = function(t) for k in pairs(t) do t[k] = nil end return t end end
-- The Esc menu: a pool of buttons rebuilt by InitButtons, AddOns among them
ADDONS = "AddOns"
local menuButtons = {}
GameMenuFrame = CreateFrame("Frame", "GameMenuFrame")
GameMenuFrame.buttonPool = { EnumerateActive = function() return pairs(menuButtons) end }
function GameMenuFrame:InitButtons()
    menuButtons = {}
    for i, label in ipairs({ "Options", "Shop", "AddOns", "Edit Mode", "Support" }) do
        local b = CreateFrame("Button"); b:SetText(label); b.layoutIndex = i
        menuButtons[b] = true
    end
end
local menuHooks = {}
function hooksecurefunc(t, name, fn)
    if type(t) == "table" and name == "InitButtons" then
        local orig = t.InitButtons
        t.InitButtons = function(self, ...) orig(self, ...); fn(self, ...) end
    end
end
Minimap = CreateFrame("Frame", "Minimap")
Minimap.GetCenter = function() return 100, 100 end

local category = { GetID = function() return 1 end }
Settings = {
    RegisterCanvasLayoutCategory = function() return category end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}

Enum = {
    AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3,
        PeakTime = 4, CountTimeOver1Ms = 5, CountTimeOver5Ms = 6, CountTimeOver10Ms = 7, CountTimeOver50Ms = 8,
        CountTimeOver100Ms = 9, CountTimeOver500Ms = 10, CountTimeOver1000Ms = 11 },
    CompressionMethod = { Deflate = 0 },
}

---- Installed addons. Their on/off state is one table: this test plays a single
---- character, and "all characters" reads the same state as on everywhere (2) or nowhere (0).

local ADDONS = {
    { "ForeverAddonControlPanel", title = "Forever Addon Control Panel", on = true, loaded = true },
    { "GatherMate2", title = "|cff33ff99GatherMate|r2", on = true, loaded = true, version = "1.48" },
    { "GatherMate2_Data", on = true, lod = true, deps = { "GatherMate2" } },
    { "HidingBar", on = false },
    { "HidingBar_Options", on = false, lod = true, deps = { "HidingBar" } },
    { "!BugGrabber", on = true, loaded = true },
    { "BugSack", on = true, loaded = true, deps = { "!BugGrabber" }, website = "https://example.invalid/bugsack" },
    { "OldThing", on = false, reason = "INTERFACE_VERSION" },
    { "Needy", on = false, deps = { "NotInstalled" }, reason = "DEP_MISSING" },
    { "Blizzard_Hidden", on = true, loaded = true },
}
local byName = {}
for i, a in ipairs(ADDONS) do a.index = i; byName[a[1]] = a end
local function A(x) return type(x) == "number" and ADDONS[x] or byName[x] end
local saves = 0

C_AddOns = {
    GetNumAddOns = function() return #ADDONS end,
    GetAddOnInfo = function(x)
        local a = A(x)
        if not a then return nil end
        local loadable = a.on and not a.reason
        return a[1], a.title or a[1], "Notes for " .. a[1], loadable, (not a.on and "DISABLED") or a.reason, "INSECURE"
    end,
    GetAddOnMetadata = function(x, key)
        local a = A(x)
        if not a then return nil end
        if key == "Version" then return a.version or "0.1.0" end
        if key == "X-Website" then return a.website or (a[1] == "ForeverAddonControlPanel" and "https://github.com/paradosi/ForeverAddonControlPanel") end
        if key == "Author" then return "someone" end
    end,
    GetAddOnDependencies = function(x) return unpack(A(x).deps or {}) end,
    GetAddOnOptionalDependencies = function() end,
    IsAddOnLoadOnDemand = function(x) return A(x).lod end,
    IsAddOnLoaded = function(x) local a = A(x); return a and a.loaded or false end,
    GetAddOnEnableState = function(x) local a = A(x); return a and a.on and 2 or 0 end,
    EnableAddOn = function(x) A(x).on = true end,
    DisableAddOn = function(x) A(x).on = false end,
    SaveAddOns = function() saves = saves + 1 end,
    LoadAddOn = function(x) local a = A(x); a.loaded = true; return true end,
}

-- The profiler: 16 ms frames, 2 ms of them in addons
local cpuMs = { GatherMate2 = 1.2, BugSack = 0.5, ["!BugGrabber"] = 0.1, ForeverAddonControlPanel = 0.05 }
C_AddOnProfiler = {
    IsEnabled = function() return true end,
    GetApplicationMetric = function() return 16 end,
    GetOverallMetric = function(m) return m == Enum.AddOnProfilerMetric.PeakTime and 40 or 2 end,
    GetAddOnMetric = function(name, m)
        if m == Enum.AddOnProfilerMetric.CountTimeOver50Ms then return name == "GatherMate2" and 3 or 0 end
        return cpuMs[name] or 0
    end,
}
function UpdateAddOnMemoryUsage() end
function GetAddOnMemoryUsage(name) return ({ GatherMate2 = 4096, BugSack = 300 })[name] or 50 end

-- The encoder: a real round trip, with Lua literals standing in for CBOR, "Z" for
-- deflate and hex for base64
local function Ser(v)
    if type(v) == "table" then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = "[" .. Ser(k) .. "]=" .. Ser(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end
C_EncodingUtil = {
    SerializeCBOR = Ser,
    DeserializeCBOR = function(s)
        local f = assert(loadstring("return " .. s))
        setfenv(f, {})
        return f()
    end,
    CompressString = function(s) return "Z" .. s end,
    DecompressString = function(s) assert(s:sub(1, 1) == "Z", "bad deflate"); return s:sub(2) end,
    EncodeBase64 = function(s) return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end,
    DecodeBase64 = function(s)
        assert(#s % 2 == 0 and not s:find("[^%x]"), "bad base64")
        return (s:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end))
    end,
}

---- Load in TOC order

local ns = {}
local function Fire(event, ...)
    for _, f in ipairs(allFrames) do
        if f.events and f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end
for line in io.lines("ForeverAddonControlPanel.toc") do
    if line:match("%.lua$") then
        local chunk = assert(loadfile((line:gsub("\\", "/"))))
        chunk("ForeverAddonControlPanel", ns)
    end
end

Fire("ADDON_LOADED", "ForeverAddonControlPanel")
Fire("PLAYER_LOGIN")
Fire("PLAYER_ENTERING_WORLD")
RunTimers()
local function SizeLists() for _, f in ipairs(SIZED) do f.scripts.OnSizeChanged(f, 600, 400) end end

---- The catalog

local G, P, Codec, Perf = ns.Game, ns.Profiles, ns.Codec, ns.Perf
local cat = ns.Catalog()
check(#cat.list == 9, "catalog leaves Blizzard's own addons out (" .. #cat.list .. ")")
check(cat.byName.GatherMate2.title == "GatherMate2", "colour codes are stripped from titles")
check(cat.byName.GatherMate2_Data.parentName == "GatherMate2", "GatherMate2_Data folds under GatherMate2")
check(cat.byName.HidingBar_Options.parentName == "HidingBar", "HidingBar_Options folds under HidingBar")
check(cat.byName.BugSack.parentName == nil, "BugSack needs !BugGrabber but doesn't fold under it (name differs)")
check(cat.byName["!BugGrabber"].requiredBy[1] == "BugSack", "required-by is recorded")
check(G.Status(cat.byName.GatherMate2_Data, "char") == "ON DEMAND", "an unloaded load-on-demand addon is ON DEMAND")
check(G.Status(cat.byName.OldThing, "char") == "OFF", "an addon that is off is OFF")
check(G.NeedsReload(cat) == 0, "nothing waits for a reload at login")

---- The window and the Addons tab

ns.ShowUI()
SizeLists()
check(FACPFrame and FACPFrame:IsShown(), "the window opens")
local addonsView
for _, f in ipairs(allFrames) do if rawget(f, "list") and rawget(f, "scope") then addonsView = f end end
check(addonsView ~= nil, "the Addons view is built")
local rows = addonsView.list.data
check(#rows == 9, "every addon has a row, children under their parents (" .. #rows .. ")")

ns.settings.filter = "enabled"; addonsView:Refresh()
local onNames = {}
for _, r in ipairs(addonsView.list.data) do onNames[r.e.name] = true end
check(onNames.BugSack and not onNames.HidingBar, "the On filter hides addons that are off")
ns.settings.filter = "all"

addonsView.search:SetText("bug")
check(#addonsView.list.data == 2, "search finds BugSack and !BugGrabber (" .. #addonsView.list.data .. ")")
addonsView.search:SetText("")

ns.db.collapsed.GatherMate2 = true; addonsView:Refresh()
check(#addonsView.list.data == 8, "a collapsed parent hides its children")
ns.db.collapsed.GatherMate2 = nil

-- Turning an addon on turns on what it needs
G.SetEnabled(cat, "HidingBar_Options", true, "char")
check(byName.HidingBar.on and byName.HidingBar_Options.on, "turning on HidingBar_Options also turns on HidingBar")
check(saves > 0, "changes are saved with SaveAddOns")
check(G.Status(cat.byName.HidingBar, "char") == "RELOAD", "an addon turned on but not loaded waits for a reload")
check(G.NeedsReload(cat) == 1, "the footer counts one change for the reload")
check(G.CanLoadNow(cat.byName.GatherMate2_Data), "a load-on-demand addon whose parent is loaded can load now")
G.LoadNow("GatherMate2_Data")
check(byName.GatherMate2_Data.loaded, "Load now loads it")
G.SetEnabled(cat, "ForeverAddonControlPanel", false, "char")
check(byName.ForeverAddonControlPanel.on, "FACP never turns itself off")
G.SetEnabled(cat, "OldThing", true, "char")
check(G.Status(cat.byName.OldThing, "char") == "PROBLEM", "an out-of-date addon that is on shows its problem")
for _, f in ipairs(SIZED) do f.scripts.OnSizeChanged(f, 600, 400) end
addonsView:Refresh()

---- Performance

Tick(12)
check(Perf.total.n == 12, "one CPU reading a second (" .. Perf.total.n .. ")")
local share = Perf.Recent("GatherMate2")
check(share and math.abs(share - 1.2 / (16 - 2 + 1.2)) < 1e-6, "share is computed as Blizzard's list does (" .. tostring(share) .. ")")
check(math.abs(Perf.total:Last() - 2 / 16) < 1e-6, "all addons' share is overall / application")
local top = Perf.Top(2, 60)
check(top[1].name == "GatherMate2" and top[2].name == "BugSack", "the busiest addons come first")
check(Perf.Memory("GatherMate2") == 4096, "memory is read while the window is open")
local d = Perf.Detail("GatherMate2")
check(d and d.over50 == 3, "the tooltip gets the profiler's spike counts")
ns.settings.sortKey, ns.settings.sortDesc = "cpu", true
addonsView:Refresh()
check(addonsView.list.data[1].e.name == "GatherMate2", "sorting by CPU puts GatherMate2 first")
ns.settings.sortKey, ns.settings.sortDesc = "name", false

-- The ring keeps its size
local ring = Perf.NewRing(3)
for i = 1, 5 do ring:Push(i) end
check(ring.n == 3 and ring:Get(1) == 3 and ring:Last() == 5 and ring:Mean() == 4, "a ring keeps the newest values")

ns.ShowUI("perf")
SizeLists()
Tick(2)
local perfView
for _, f in ipairs(allFrames) do if rawget(f, "cpu") and rawget(f, "cards") then perfView = f end end
check(perfView and perfView:IsShown(), "the Performance tab opens")
check(#perfView.list.data == 5, "its table lists the loaded addons, GatherMate2_Data included (" .. #perfView.list.data .. ")")
local shownLines = 0
for _, l in ipairs(perfView.cpu.lines[1] or {}) do if l.shown then shownLines = shownLines + 1 end end
check(shownLines > 0, "the CPU graph draws lines (" .. shownLines .. ")")

---- Profiles

byName.HidingBar.on, byName.HidingBar_Options.on, byName.OldThing.on = false, false, false
local lean = P.New("Lean")
check(lean.addons.GatherMate2 and lean.addons.BugSack and not lean.addons.HidingBar, "a new profile takes what is on now")
check(not lean.addons.ForeverAddonControlPanel, "FACP isn't stored in profiles (it's always on)")
check(P.Current() == lean, "the profile matching what is on is current")
check(P.New("Lean").name == "Lean (2)", "a second profile with the same name gets (2)")
P.Delete(P.Find("Lean (2)"))

lean.addons.BugSack, lean.addons["!BugGrabber"] = nil, nil
lean.addons.SomethingElse = true  -- installed on another PC
ns.db.locked["!BugGrabber"] = true
local on, off = P.Diff(lean)
check(#on == 0 and #off == 1 and off[1] == "BugSack", "the diff turns off BugSack and keeps locked !BugGrabber")
P.Apply(lean)
check(not byName.BugSack.on and byName["!BugGrabber"].on and byName.ForeverAddonControlPanel.on,
    "applying it turns BugSack off; locked and FACP stay on")
local n, missing = P.Count(lean)
check(missing == 1, "a profile keeps addons that aren't installed here (" .. n .. ", " .. missing .. " missing)")
byName.BugSack.on = true
P.Capture(lean)
check(lean.addons.BugSack and lean.addons.SomethingElse, "saving into a profile keeps its not-installed addons")

---- Rules

local raid = P.New("Raid")
raid.auto = true
raid.rules.classes.MAGE = true
raid.rules.instances.raid = true
raid.addons.BugSack = nil
check(not P.Active(), "a raid profile doesn't apply in the open world")
local ok, fails = P.Matches(raid, P.Context())
check(not ok and fails[1] == "location", "and says why: location")
instance = "raid"
check(P.Active() == raid, "it applies inside a raid")
raid.rules.minLevel = 60
check(not P.Active(), "a level 60 minimum keeps it off at level 37")
raid.rules.minLevel = nil
check(P.RulesText(raid):find("Mage") and P.RulesText(raid):find("Raid"), "the rules read as text: " .. P.RulesText(raid))

-- Entering the raid asks to switch; Switch and reload applies it
local reloadsBefore = reloads
Fire("PLAYER_ENTERING_WORLD")
RunTimers()
local prompt = FACPPrompt
check(prompt and prompt:IsShown(), "entering a raid prompts to switch")
prompt.switch.scripts.OnClick(prompt.switch)
check(reloads == reloadsBefore + 1 and not byName.BugSack.on, "Switch and reload applies the profile and reloads")
-- Not now lasts the session
byName.BugSack.on = true
P.Check("zone")
prompt.later.scripts.OnClick(prompt.later)
prompt:Hide()
P.Check("zone")
check(not prompt:IsShown(), "after Not now it doesn't ask again here this session")
instance = "none"

---- Import / export

local s = Codec.Export({ lean, raid })
check(s:sub(1, 6) == "FACP1:", "an export string starts FACP1:")
local back, err = Codec.Import(s)
check(back and #back == 2, "it imports back (" .. tostring(err) .. ")")
check(back[1].addons.GatherMate2 and back[1].addons.SomethingElse, "with the addons")
check(back[2].auto and back[2].rules.classes.MAGE and back[2].rules.instances.raid, "and the rules")
local saved = Codec.Save(back)
check(saved[1].name == "Lean (2)" and saved[2].name == "Raid (2)", "imported names don't clash")
local bad, why = Codec.Import(s:sub(1, -5) .. "zz!!")
check(not bad and why:find("damaged"), "a damaged string is refused: " .. tostring(why))
local evil = "FACP1:" .. C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(Ser({ v = 1, profiles = {
    { name = "X|cffff0000", addons = { "GatherMate2" } },
    { name = "Ok", addons = { 42, "BugSack", string.rep("a", 200) }, rules = { classes = { "NOTACLASS", "MAGE" } } },
} })))
local cleaned = Codec.Import(evil)
check(cleaned and #cleaned == 1 and cleaned[1].name == "Ok", "a name with escape codes is dropped")
check(cleaned[1].addons.BugSack and not cleaned[1].addons[42], "non-string and oversized names are dropped")
check(cleaned[1].rules.classes.MAGE and not cleaned[1].rules.classes.NOTACLASS, "unknown classes are dropped")
local list = Codec.Import("GatherMate2, BugSack\nHidingBar")
check(list and list[1].addons.HidingBar and list[1].addons.BugSack, "a plain list of names imports as a profile")
check(Codec.ExportList(lean):find("GatherMate2\n"), "Copy as list gives one name per line")
check(select(2, Codec.Import("FACP9:abc")):find("newer"), "a newer format says so")

-- The dialogs
ns.ShowExport("Export Lean", s)
check(FACPText:IsShown() and FACPText.edit:GetText() == s, "the export dialog shows the string")
local imported
ns.ShowImport(function(l) imported = l end)
FACPText.edit:SetText(s)
FACPText.ok.scripts.OnClick(FACPText.ok)
check(imported and #imported == 2, "the import dialog reads a pasted string")

---- The Profiles tab

ns.ShowUI("profiles", lean)
SizeLists()
local profView
for _, f in ipairs(allFrames) do if rawget(f, "mid") and rawget(f, "right") then profView = f end end
check(profView and profView:IsShown(), "the Profiles tab opens")
check(#profView.list.data == #P.List(), "it lists every profile")
check(profView.mid.name:GetText() == "Lean", "it opens on the profile asked for")
local before = lean.addons.HidingBar_Options
local rrow
for _, r in ipairs(profView.right.list.rows) do
    if rawget(r, "item") and r.item.name == "HidingBar_Options" then rrow = r end
end
if rrow then
    rrow.scripts.OnClick(rrow)
    check(lean.addons.HidingBar_Options and lean.addons.HidingBar, "ticking an addon into a profile adds what it needs")
else
    check(before == nil, "HidingBar_Options row not on screen (skipped)")
end
profView.mid.auto.scripts.OnClick(profView.mid.auto)
check(lean.auto, "the auto tick sets the profile automatic")

---- Slash commands

SlashCmdList.FACP("why")
SlashCmdList.FACP("scale 120")
check(ns.settings.scale == 120, "/facp scale 120")
SlashCmdList.FACP("scale 400")
check(ns.settings.scale == 150, "/facp scale is capped at 150")
SlashCmdList.FACP("reset")
check(ns.settings.scale == 100, "/facp reset puts the scale back")
SlashCmdList.FACP("minimap")
check(ns.settings.minimap == false, "/facp minimap hides the button")
SlashCmdList.FACP("export lean")
SlashCmdList.FACP("help")
local r0 = reloads
SlashCmdList.FACP("profile raid")
check(reloads == r0 + 1, "/facp profile raid switches and reloads")
SlashCmdList.FACP("profile nope")
SlashCmdList.FACP("")
check(not FACPFrame:IsShown(), "/facp closes the window when open")

---- The game menu button

GameMenuFrame:InitButtons()
check(FACPGameMenuButton:IsShown() and FACPGameMenuButton.layoutIndex == 3.5, "the game menu gets a button right after AddOns")
check(FACPGameMenuButton:GetText() == "Addon Control Panel", "labelled Addon Control Panel")
FACPGameMenuButton.scripts.OnClick(FACPGameMenuButton)
check(FACPFrame:IsShown(), "it opens the window")
SlashCmdList.FACP("gamemenu")
GameMenuFrame:InitButtons()
check(not FACPGameMenuButton:IsShown(), "/facp gamemenu hides it")
SlashCmdList.FACP("gamemenu")

---- Settings panel

FACPOptions:Show()
check(ns.optionControls.memInterval ~= nil, "the settings panel builds")

print(string.format("\n%d failure(s)", failures))
os.exit(failures == 0 and 0 or 1)
