---- Game — the only file that reads or changes the game's addon state; the rest works
---- on the plain tables it returns.
--
-- Per character means UnitGUID("player"), which is what Blizzard's own AddOn List
-- passes in game; nil means every character. Changes are written with SaveAddOns()
-- straight away and take effect at the next reload, as in Blizzard's list.

local addonName, ns = ...

local G = {}
ns.Game = G

-- Reasons GetAddOnInfo gives for an addon that can't load, worded for players.
-- DISABLED and DEMAND_LOADED are ordinary states, not problems.
G.PROBLEMS = {
    MISSING           = "missing",
    DEP_MISSING       = "needs an addon that isn't installed",
    DEP_DISABLED      = "needs an addon that is off",
    DEP_DEMAND_LOADED = "needs a load-on-demand addon",
    DEP_CORRUPT       = "needs a damaged addon",
    DEP_INCOMPATIBLE  = "needs an out-of-date addon",
    DEP_BANNED        = "needs a banned addon",
    INTERFACE_VERSION = "out of date",
    INCOMPATIBLE      = "out of date",
    CORRUPT           = "damaged",
    BANNED            = "banned by Blizzard",
    INSECURE          = "insecure",
}

function G.Character(scope)
    if scope == "all" then return nil end
    return UnitGUID("player")
end

local function List(...)
    local t = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) == "string" and v ~= "" then t[#t + 1] = v end
    end
    return t
end

-- "|cff33ff99Name|r" -> "Name": titles carry colour codes, which would sort and search badly
local function Plain(s)
    return (s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("^%s+", "")
end
G.Plain = Plain

---- The catalog: every installed addon except Blizzard's own, with what the list,
---- the tooltips and the profiles need. Rebuilt on demand; cheap enough (~100 addons).

function G.Catalog()
    local cat = { list = {}, byName = {} }
    for index = 1, C_AddOns.GetNumAddOns() do
        local name, title, notes, _, _, security = C_AddOns.GetAddOnInfo(index)
        if name and not name:match("^Blizzard_") then
            local meta = function(key) return C_AddOns.GetAddOnMetadata(index, key) end
            local e = {
                index = index,
                name = name,
                titleRaw = title or name,
                title = Plain(title ~= "" and title or name),
                notes = notes,
                security = security,
                version = meta("Version"),
                author = meta("Author"),
                website = meta("X-Website"),
                group = meta("Group"),
                category = meta("Category-enUS") or meta("Category"),
                icon = meta("IconTexture"),
                deps = List(C_AddOns.GetAddOnDependencies(index)),
                optDeps = List(C_AddOns.GetAddOnOptionalDependencies(index)),
                lod = C_AddOns.IsAddOnLoadOnDemand(index) and true or false,
                children = {},
                requiredBy = {},
            }
            e.sortTitle = e.title:lower()
            cat.list[#cat.list + 1] = e
            cat.byName[name] = e
        end
    end

    for _, e in ipairs(cat.list) do
        for _, d in ipairs(e.deps) do
            local dep = cat.byName[d]
            if dep then table.insert(dep.requiredBy, e.name) end
        end
    end

    -- Children nest under their parent in the list: an addon whose Group metadata
    -- names another, or one that requires an addon its name starts with
    -- (GatherMate2_Data, HidingBar_Options, ForeverAurasOptions, AllClassPlan_Mage).
    for _, e in ipairs(cat.list) do
        local parent = e.group ~= e.name and cat.byName[e.group or ""]
        if not parent then
            for _, d in ipairs(e.deps) do
                local p = cat.byName[d]
                if p and #d < #e.name and e.name:sub(1, #d) == d and (not parent or #d > #parent.name) then
                    parent = p
                end
            end
        end
        e.parentName = parent and parent.name or nil
    end
    -- One level deep: a grandchild hangs off the top parent
    for _, e in ipairs(cat.list) do
        local p, guard = e.parentName, 0
        while p and cat.byName[p].parentName and guard < 10 do
            p, guard = cat.byName[p].parentName, guard + 1
        end
        e.parentName = p
        if p then table.insert(cat.byName[p].children, e.name) end
    end
    return cat
end

---- State, read fresh each time (another addon or Blizzard's list may change it)

-- 0 off, 1 on for some characters (scope "all" only), 2 on
function G.EnableState(name, scope)
    local state = C_AddOns.GetAddOnEnableState(name, G.Character(scope)) or 0
    if scope ~= "all" and state > 0 then return 2 end
    return state
end

function G.IsEnabled(name, scope)
    return G.EnableState(name, scope) > 0
end

function G.IsLoaded(name)
    return C_AddOns.IsAddOnLoaded(name) and true or false
end

-- Why it can't load (a key of G.PROBLEMS), or nil
function G.Problem(name)
    local _, _, _, loadable, reason = C_AddOns.GetAddOnInfo(name)
    if loadable or not reason or reason == "" then return nil end
    if G.PROBLEMS[reason] then return reason end
    return nil
end

-- What the row shows: "LOADED" | "ON DEMAND" | "RELOAD" | "OFF" | "PROBLEM"; and
-- whether a reload is needed for the current setting to take effect.
function G.Status(e, scope)
    local enabled, loaded = G.IsEnabled(e.name, scope), G.IsLoaded(e.name)
    if scope == "all" then enabled = G.IsEnabled(e.name, "char") end  -- what this session will do
    if enabled and loaded then return "LOADED", false end
    if not enabled and loaded then return "RELOAD", true end
    if not enabled then return "OFF", false end
    local problem = G.Problem(e.name)
    if problem then return "PROBLEM", false, problem end
    if e.lod then return "ON DEMAND", false end
    return "RELOAD", true
end

function G.NeedsReload(cat)
    local n = 0
    for _, e in ipairs(cat.list) do
        if select(2, G.Status(e, "char")) then n = n + 1 end
    end
    return n
end

---- Changes

-- Required addons of `name`, and theirs, that are installed
function G.RequiredChain(cat, name, out)
    out = out or {}
    local e = cat.byName[name]
    if not e then return out end
    for _, d in ipairs(e.deps) do
        if cat.byName[d] and not out[d] then
            out[d] = true
            G.RequiredChain(cat, d, out)
        end
    end
    return out
end

-- Turns `name` on or off for `scope`. Turning on also turns on what it requires.
-- This addon is never turned off from here. Returns the names it changed.
function G.SetEnabled(cat, name, on, scope)
    local changed = {}
    local char = G.Character(scope)
    if on then
        local want = G.RequiredChain(cat, name)
        want[name] = true
        for n in pairs(want) do
            if G.EnableState(n, scope) < 2 then
                C_AddOns.EnableAddOn(n, char)
                changed[#changed + 1] = n
            end
        end
    elseif name ~= addonName then
        C_AddOns.DisableAddOn(name, char)
        changed[1] = name
    end
    C_AddOns.SaveAddOns()
    return changed
end

-- Makes exactly `target` (name -> true) enabled for `scope`, among installed addons.
-- This addon and locked ones stay on. Returns the number of changes.
function G.ApplyTarget(cat, target, scope, locked)
    local char, n = G.Character(scope), 0
    for _, e in ipairs(cat.list) do
        local want = target[e.name] or e.name == addonName or (locked and locked[e.name]) or false
        local state = G.EnableState(e.name, scope)
        if want and state < 2 then
            C_AddOns.EnableAddOn(e.name, char); n = n + 1
        elseif not want and state > 0 then
            C_AddOns.DisableAddOn(e.name, char); n = n + 1
        end
    end
    C_AddOns.SaveAddOns()
    return n
end

-- The addons enabled for this character now (name -> true)
function G.EnabledSet(cat, scope)
    local set = {}
    for _, e in ipairs(cat.list) do
        if G.IsEnabled(e.name, scope or "char") then set[e.name] = true end
    end
    return set
end

-- A load-on-demand addon whose requirements are loaded can be loaded now, without a reload
function G.CanLoadNow(e)
    if not e.lod or G.IsLoaded(e.name) or not G.IsEnabled(e.name, "char") then return false end
    for _, d in ipairs(e.deps) do
        if not G.IsLoaded(d) then return false end
    end
    return true
end

function G.LoadNow(name)
    local ok, reason = C_AddOns.LoadAddOn(name)
    return ok, reason
end

-- The installed addons don't change during a session (only their state does), so
-- the catalog is built once, on first use
local catalog
function ns.Catalog()
    catalog = catalog or G.Catalog()
    return catalog
end
