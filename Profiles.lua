---- Profiles — named lists of addons, and the rules that pick one by themselves
--
-- A profile is the complete list of addons that should be on: applying it turns
-- on everything in it and off everything else (except this addon and locked
-- ones). Addons it names that aren't installed are kept in it, for the PC or the
-- day they are.
--
-- Rules make a profile automatic. Each kind left empty matches anything; the
-- kinds that are set must all match:
--   chars     { ["First Last"] = true }      this character is one of them
--   classes   { MAGE = true }                its class is one of them
--   minLevel, maxLevel                       its level is in the range (either may be nil)
--   instances { none, party, raid, pvp, arena = true }   where it is (IsInInstance)
-- The first automatic profile in the list whose rules match is the one that
-- applies. When the addons that are on differ from it, a prompt offers to switch
-- and reload (at login, and on entering or leaving an instance).

local addonName, ns = ...
local G = ns.Game

local P = {}
ns.Profiles = P

P.INSTANCES = {
    { "none", "Open world" }, { "party", "Dungeon" }, { "raid", "Raid" },
    { "pvp", "Battleground" }, { "arena", "Arena" },
}
P.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function db() return ns.db end

function P.List() return db().profiles end

function P.Find(name)
    if not name then return nil end
    local lower = name:lower()
    for i, p in ipairs(db().profiles) do
        if p.name:lower() == lower then return p, i end
    end
end

-- "Raid", "Raid (2)", "Raid (3)"...
function P.UniqueName(base)
    base = (base and base:match("^%s*(.-)%s*$")) or ""
    if base == "" then base = "Profile" end
    if not P.Find(base) then return base end
    local stem = base:gsub("%s*%(%d+%)$", "")
    local i = 2
    while P.Find(stem .. " (" .. i .. ")") do i = i + 1 end
    return stem .. " (" .. i .. ")"
end

local function Copy(t)
    local c = {}
    for k, v in pairs(t or {}) do c[k] = v end
    return c
end

local function NewRules(r)
    r = r or {}
    return { chars = Copy(r.chars), classes = Copy(r.classes), instances = Copy(r.instances),
             minLevel = tonumber(r.minLevel), maxLevel = tonumber(r.maxLevel) }
end

-- A new profile at the end of the list; addons defaults to what is on now
function P.New(name, addons, rules, auto)
    local p = {
        name = P.UniqueName(name),
        addons = addons and Copy(addons) or G.EnabledSet(ns.Catalog(), "char"),
        rules = NewRules(rules),
        auto = auto and true or false,
    }
    p.addons[addonName] = nil  -- always on anyway; keeps exports tidy
    table.insert(db().profiles, p)
    return p
end

function P.Duplicate(p)
    return P.New(p.name, p.addons, p.rules, false)
end

function P.Delete(p)
    for i, q in ipairs(db().profiles) do
        if q == p then table.remove(db().profiles, i); return true end
    end
end

function P.Rename(p, name)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" or name == p.name then return false end
    local other = P.Find(name)
    if other and other ~= p then return false end
    p.name = name
    return true
end

-- Moves p up (-1) or down (+1) the list: order is priority for the rules
function P.Move(p, delta)
    local list = db().profiles
    for i, q in ipairs(list) do
        if q == p then
            local j = i + delta
            if j < 1 or j > #list then return end
            list[i], list[j] = list[j], list[i]
            return true
        end
    end
end

-- Replaces the profile's installed addons with what is on now; names of addons
-- that aren't installed are left in it
function P.Capture(p)
    local cat = ns.Catalog()
    for name in pairs(p.addons) do
        if cat.byName[name] then p.addons[name] = nil end
    end
    for name in pairs(G.EnabledSet(cat, "char")) do p.addons[name] = true end
    p.addons[addonName] = nil
end

function P.Count(p)
    local n, missing = 0, 0
    local cat = ns.Catalog()
    for name in pairs(p.addons) do
        n = n + 1
        if not cat.byName[name] then missing = missing + 1 end
    end
    return n, missing
end

---- What applying it would change, for this character: lists of names

function P.Diff(p, cat)
    cat = cat or ns.Catalog()
    local on, off = {}, {}
    for _, e in ipairs(cat.list) do
        local want = p.addons[e.name] or e.name == addonName or db().locked[e.name]
        local is = G.IsEnabled(e.name, "char")
        if want and not is then on[#on + 1] = e.name end
        if is and not want then off[#off + 1] = e.name end
    end
    return on, off
end

function P.Apply(p)
    return G.ApplyTarget(ns.Catalog(), p.addons, "char", db().locked)
end

-- The profile that matches what is on now, if any (shown as current in the list)
function P.Current()
    local cat = ns.Catalog()
    for _, p in ipairs(db().profiles) do
        local on, off = P.Diff(p, cat)
        if #on == 0 and #off == 0 then return p end
    end
end

---- Rules

function P.Context()
    local _, class = UnitClass("player")
    local inInstance, kind = IsInInstance()
    return {
        char = ns.PlayerName(),
        class = class,
        level = UnitLevel("player"),
        instance = inInstance and kind or "none",
    }
end

local function Empty(t) return next(t or {}) == nil end

function P.HasRules(p)
    local r = p.rules
    return not (Empty(r.chars) and Empty(r.classes) and Empty(r.instances) and not r.minLevel and not r.maxLevel)
end

-- Whether its rules match `ctx`, and the kinds that don't (for /facp why)
function P.Matches(p, ctx)
    local r, fails = p.rules, {}
    if not Empty(r.chars) and not r.chars[ctx.char or ""] then fails[#fails + 1] = "character" end
    if not Empty(r.classes) and not r.classes[ctx.class or ""] then fails[#fails + 1] = "class" end
    if (r.minLevel and ctx.level < r.minLevel) or (r.maxLevel and ctx.level > r.maxLevel) then
        fails[#fails + 1] = "level"
    end
    if not Empty(r.instances) and not r.instances[ctx.instance] then fails[#fails + 1] = "location" end
    return #fails == 0, fails
end

-- The automatic profile that applies here, or nil
function P.Active(ctx)
    ctx = ctx or P.Context()
    for _, p in ipairs(db().profiles) do
        if p.auto and P.HasRules(p) and P.Matches(p, ctx) then return p end
    end
end

-- One line describing the rules: "Aelin Galathynius · Mage · 1–59 · Raid"
function P.RulesText(p)
    local r, parts = p.rules, {}
    local function Keys(t, label)
        local k = {}
        for name in pairs(t or {}) do k[#k + 1] = label and label(name) or name end
        table.sort(k)
        if #k > 0 then parts[#parts + 1] = table.concat(k, ", ") end
    end
    Keys(r.chars)
    Keys(r.classes, function(c)
        return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c
    end)
    if r.minLevel or r.maxLevel then
        parts[#parts + 1] = "level " .. (r.minLevel or 1) .. "–" .. (r.maxLevel or "max")
    end
    local names = {}
    for _, i in ipairs(P.INSTANCES) do names[i[1]] = i[2] end
    Keys(r.instances, function(k) return names[k] or k end)
    if #parts == 0 then return "no rules: switched by hand" end
    return table.concat(parts, "  ·  ")
end

---- The automatic check

local declined = {}  -- profile name + place -> true: "Not now" lasts the session

function P.Check(reason)
    if not ns.settings.autoProfiles then return end
    local ctx = P.Context()
    local p = P.Active(ctx)
    if not p then return end
    local on, off = P.Diff(p)
    if #on + #off == 0 then return end
    local key = p.name .. "|" .. ctx.instance
    if declined[key] then return end
    ns.ShowSwitchPrompt(p, on, off, function() declined[key] = true end, reason)
end

local function Remember()
    local name = ns.PlayerName()
    if not name then return end
    local _, class = UnitClass("player")
    db().chars[name] = { class = class, level = UnitLevel("player") }
end

ns:On("PLAYER_LOGIN", function()
    Remember()
    C_Timer.After(3, function() P.Check("login") end)
end)

ns:On("PLAYER_LEVEL_UP", function()
    C_Timer.After(1, function() Remember(); P.Check("level") end)
end)

local lastInstance
ns:On("PLAYER_ENTERING_WORLD", function()
    local _, kind = IsInInstance()
    kind = kind or "none"
    if lastInstance and kind ~= lastInstance and ns.settings.zonePrompt then
        C_Timer.After(2, function() P.Check("zone") end)
    end
    lastInstance = kind
end)
