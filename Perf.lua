---- Perf — CPU and memory per addon, sampled into ring buffers for the graphs
--
-- CPU comes from the game's addon profiler (C_AddOnProfiler), which is always
-- running on Retail-engine clients: no scriptProfile CVar, no reload, no cost to
-- turn on. Each second this reads every loaded addon's RecentAverageTime (its
-- milliseconds per frame over the last frames) and works out its share the way
-- Blizzard's AddOn List does:
--     addon / (application - all addons + addon)
-- i.e. its time against the time the game spent outside the *other* addons.
--
-- Memory is GetAddOnMemoryUsage after UpdateAddOnMemoryUsage(), which walks the
-- whole Lua heap and can hitch with many addons. Blizzard's list runs it at most
-- every 15 s; here it runs only while the window is open, every memInterval
-- seconds (10 by default), or when Refresh is pressed.

local _, ns = ...
local G = ns.Game

local Perf = {}
ns.Perf = Perf

Perf.CAPACITY = 600  -- ten minutes at one sample a second
local M = Enum.AddOnProfilerMetric

---- A fixed-size ring: Push adds the newest, Get(i) reads oldest (1) to newest (n)

local Ring = {}
Ring.__index = Ring

function Perf.NewRing(size)
    return setmetatable({ size = size, n = 0, head = 0, data = {} }, Ring)
end

function Ring:Push(v)
    self.head = self.head % self.size + 1
    self.data[self.head] = v
    if self.n < self.size then self.n = self.n + 1 end
end

function Ring:Get(i)
    if i < 1 or i > self.n then return nil end
    return self.data[(self.head - self.n + i - 1) % self.size + 1]
end

function Ring:Last() return self.n > 0 and self.data[self.head] or nil end

-- Mean of the newest `count` values (all if nil)
function Ring:Mean(count)
    count = math.min(count or self.n, self.n)
    if count == 0 then return nil end
    local sum = 0
    for i = self.n - count + 1, self.n do sum = sum + (self:Get(i) or 0) end
    return sum / count
end

function Ring:Max(count)
    count = math.min(count or self.n, self.n)
    local m = 0
    for i = self.n - count + 1, self.n do m = math.max(m, self:Get(i) or 0) end
    return m
end

---- State

local cpu = {}               -- addon name -> ring of shares (0..1)
local mem = {}               -- addon name -> latest KB
Perf.total = Perf.NewRing(Perf.CAPACITY)     -- all addons' share of frame time
Perf.fps = Perf.NewRing(Perf.CAPACITY)
Perf.memTotal = Perf.NewRing(120)            -- KB, one per memory reading
Perf.samples = 0
Perf.memAt = nil             -- GetTime() of the last memory reading
Perf.listeners = {}          -- fn() after each sample, for the open window

function Perf.Available()
    return C_AddOnProfiler and C_AddOnProfiler.IsEnabled() or false
end

local function Share(addonMs, appMs, overallMs)
    local rel = appMs - overallMs + addonMs
    if not addonMs or rel <= 0 then return 0 end
    return addonMs / rel
end

-- The loaded addons this session (the only ones the profiler has numbers for)
local function Loaded()
    local out = {}
    for _, e in ipairs(ns.Catalog().list) do
        if G.IsLoaded(e.name) then out[#out + 1] = e.name end
    end
    return out
end

function Perf.Sample()
    if not Perf.Available() then return end
    local app = C_AddOnProfiler.GetApplicationMetric(M.RecentAverageTime) or 0
    local overall = C_AddOnProfiler.GetOverallMetric(M.RecentAverageTime) or 0
    Perf.total:Push(app > 0 and overall / app or 0)
    Perf.fps:Push(GetFramerate() or 0)
    for _, name in ipairs(Loaded()) do
        local ring = cpu[name]
        if not ring then
            ring = Perf.NewRing(Perf.CAPACITY)
            -- an addon loaded on demand mid-session starts with zeros, so its line
            -- lines up in time with the others
            for _ = 1, Perf.total.n - 1 do ring:Push(0) end
            cpu[name] = ring
        end
        ring:Push(Share(C_AddOnProfiler.GetAddOnMetric(name, M.RecentAverageTime) or 0, app, overall))
    end
    Perf.samples = Perf.samples + 1
    for _, fn in ipairs(Perf.listeners) do fn() end
end

function Perf.SampleMemory()
    UpdateAddOnMemoryUsage()
    local total = 0
    for _, name in ipairs(Loaded()) do
        local kb = GetAddOnMemoryUsage(name) or 0
        mem[name] = kb
        total = total + kb
    end
    Perf.memTotal:Push(total)
    Perf.memAt = GetTime()
end

---- Readers

function Perf.Series(name) return cpu[name] end

-- Share over the last `seconds` (default 10): what the list's CPU column shows
function Perf.Recent(name, seconds)
    local ring = cpu[name]
    return ring and ring:Mean(seconds or 10) or nil
end

function Perf.Memory(name) return mem[name] end

function Perf.MemoryTotal() return Perf.memTotal:Last() end

-- The profiler's own numbers for one addon, for its tooltip
function Perf.Detail(name)
    if not Perf.Available() or not G.IsLoaded(name) then return nil end
    local P = C_AddOnProfiler
    local function ShareOf(metric)
        return Share(P.GetAddOnMetric(name, metric) or 0, P.GetApplicationMetric(metric) or 0,
            P.GetOverallMetric(metric) or 0)
    end
    return {
        recent = ShareOf(M.RecentAverageTime),
        session = ShareOf(M.SessionAverageTime),
        encounter = ShareOf(M.EncounterAverageTime),
        recentMs = P.GetAddOnMetric(name, M.RecentAverageTime),
        peakMs = P.GetAddOnMetric(name, M.PeakTime),
        over5 = P.GetAddOnMetric(name, M.CountTimeOver5Ms),
        over10 = P.GetAddOnMetric(name, M.CountTimeOver10Ms),
        over50 = P.GetAddOnMetric(name, M.CountTimeOver50Ms),
        over100 = P.GetAddOnMetric(name, M.CountTimeOver100Ms),
        over1000 = P.GetAddOnMetric(name, M.CountTimeOver1000Ms),
    }
end

-- All addons together, for the Performance tab's cards
function Perf.Overall()
    if not Perf.Available() then return nil end
    local P = C_AddOnProfiler
    local function Of(metric)
        local app = P.GetApplicationMetric(metric) or 0
        return app > 0 and (P.GetOverallMetric(metric) or 0) / app or 0, P.GetOverallMetric(metric) or 0
    end
    local recent, recentMs = Of(M.RecentAverageTime)
    local session = Of(M.SessionAverageTime)
    return {
        recent = recent, recentMs = recentMs, session = session,
        peakMs = P.GetOverallMetric(M.PeakTime),
        frameMs = P.GetApplicationMetric(M.RecentAverageTime),
    }
end

-- The `k` addons with the most CPU over the last `seconds`: { { name, share }, ... }
function Perf.Top(k, seconds)
    local list = {}
    for name, ring in pairs(cpu) do
        local m = ring:Mean(seconds)
        if m and m > 0 then list[#list + 1] = { name = name, share = m } end
    end
    table.sort(list, function(a, b) return a.share > b.share end)
    for i = #list, (k or #list) + 1, -1 do list[i] = nil end
    return list
end

---- The clock

local function MemoryDue()
    local f = ns.MainFrame and ns.MainFrame()
    if not (f and f:IsShown()) then return false end
    return not Perf.memAt or GetTime() - Perf.memAt >= (ns.settings.memInterval or 10)
end

ns:On("PLAYER_LOGIN", function()
    C_Timer.NewTicker(1, function()
        local f = ns.MainFrame and ns.MainFrame()
        if ns.settings.recordCPU or (f and f:IsShown()) then Perf.Sample() end
        if MemoryDue() then Perf.SampleMemory() end
    end)
end)
