---- Codec — profiles to a share string and back
--
--   FACP1:<base64 of deflate of CBOR of { v = 1, profiles = { ... } }>
--
-- built with the game's own C_EncodingUtil, so no library is needed. In the
-- payload, sets become sorted lists (smaller, and order-stable).
--
-- Import also takes a plain list of addon names, one per line or separated by
-- commas, which is what "Copy as list" gives, so a list can be shared with
-- someone who doesn't use this addon.
--
-- Pasted text is untrusted: everything read from it is checked for type and size,
-- and nothing in it is ever run.

local _, ns = ...

local Codec = {}
ns.Codec = Codec

local PREFIX = "FACP1:"
local MAX_PROFILES, MAX_ADDONS, MAX_NAME = 50, 1000, 64

local function SortedKeys(t)
    local k = {}
    for name, on in pairs(t or {}) do if on then k[#k + 1] = name end end
    table.sort(k)
    return k
end

local function Pack(p)
    local r = p.rules or {}
    return {
        name = p.name,
        auto = p.auto and true or nil,
        addons = SortedKeys(p.addons),
        rules = {
            chars = SortedKeys(r.chars), classes = SortedKeys(r.classes), instances = SortedKeys(r.instances),
            minLevel = r.minLevel, maxLevel = r.maxLevel,
        },
    }
end

function Codec.Export(profiles)
    local payload = { v = 1, profiles = {} }
    for i, p in ipairs(profiles) do payload.profiles[i] = Pack(p) end
    local cbor = C_EncodingUtil.SerializeCBOR(payload)
    local packed = C_EncodingUtil.CompressString(cbor, Enum.CompressionMethod.Deflate)
    return PREFIX .. C_EncodingUtil.EncodeBase64(packed)
end

-- One name per line: the profile's addons, titles beside them would break re-import
function Codec.ExportList(p)
    return table.concat(SortedKeys(p.addons), "\n")
end

---- Reading

local function Str(v, max)
    if type(v) ~= "string" then return nil end
    v = v:match("^%s*(.-)%s*$")
    if v == "" or #v > (max or MAX_NAME) or v:find("[%c|]") then return nil end
    return v
end

local function Set(list, max, allowed)
    local set = {}
    if type(list) ~= "table" then return set end
    local n = 0
    for _, v in ipairs(list) do
        local s = Str(v)
        if s and (not allowed or allowed[s]) then
            set[s] = true
            n = n + 1
            if n >= (max or MAX_ADDONS) then break end
        end
    end
    return set
end

local function Level(v)
    v = tonumber(v)
    if not v then return nil end
    return math.max(1, math.min(100, math.floor(v)))
end

local CLASS, INSTANCE = {}, {}
for _, c in ipairs(ns.Profiles.CLASSES) do CLASS[c] = true end
for _, i in ipairs(ns.Profiles.INSTANCES) do INSTANCE[i[1]] = true end

local function Unpack(t)
    if type(t) ~= "table" then return nil end
    local name = Str(t.name)
    if not name then return nil end
    local r = type(t.rules) == "table" and t.rules or {}
    return {
        name = name,
        auto = t.auto == true,
        addons = Set(t.addons),
        rules = {
            chars = Set(r.chars, 100), classes = Set(r.classes, 20, CLASS), instances = Set(r.instances, 10, INSTANCE),
            minLevel = Level(r.minLevel), maxLevel = Level(r.maxLevel),
        },
    }
end

-- Returns a list of plain profiles (not yet saved) or nil and a reason
function Codec.Import(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil, "nothing to import" end

    if text:sub(1, #PREFIX) == PREFIX then
        local body = text:sub(#PREFIX + 1):gsub("%s", "")
        local ok, payload = pcall(function()
            local packed = C_EncodingUtil.DecodeBase64(body)
            local cbor = packed and C_EncodingUtil.DecompressString(packed, Enum.CompressionMethod.Deflate)
            return cbor and C_EncodingUtil.DeserializeCBOR(cbor)
        end)
        if not ok or type(payload) ~= "table" then return nil, "this string is damaged or incomplete" end
        if payload.v ~= 1 then return nil, "this string is from a newer version of FACP" end
        local out = {}
        for _, t in ipairs(type(payload.profiles) == "table" and payload.profiles or {}) do
            local p = Unpack(t)
            if p then out[#out + 1] = p end
            if #out >= MAX_PROFILES then break end
        end
        if #out == 0 then return nil, "no profiles in this string" end
        return out
    end

    if text:find("^FACP%d+:") then return nil, "this string is from a newer version of FACP" end

    -- A plain list of addon names
    local names = {}
    for word in text:gmatch("[^,\n\r]+") do names[#names + 1] = word end
    local addons = Set(names)
    if next(addons) == nil then return nil, "no addon names found" end
    return { { name = "Imported", auto = false, addons = addons, rules = {} } }
end

-- What an import would bring, for the preview line
function Codec.Describe(profiles)
    local cat, parts = ns.Catalog(), {}
    for _, p in ipairs(profiles) do
        local n, missing = 0, 0
        for name in pairs(p.addons) do
            n = n + 1
            if not cat.byName[name] then missing = missing + 1 end
        end
        parts[#parts + 1] = string.format("%s: %s%s", p.name, ns.Plural(n, "addon"),
            missing > 0 and string.format(" (%d not installed)", missing) or "")
    end
    return table.concat(parts, "\n")
end

-- Saves imported profiles; a name already in use gets " (2)"
function Codec.Save(profiles)
    local made = {}
    for _, p in ipairs(profiles) do
        made[#made + 1] = ns.Profiles.New(p.name, p.addons, p.rules, p.auto)
    end
    return made
end
