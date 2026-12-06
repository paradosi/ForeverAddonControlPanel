---- Slash — /facp and its subcommands

local _, ns = ...
local P = ns.Profiles

local HELP = {
    "/facp  ·  open or close the window",
    "/facp addons | profiles | perf  ·  open a tab",
    "/facp profile <name>  ·  switch to a profile and reload",
    "/facp why  ·  which profile's rules match here, and why the others don't",
    "/facp export <name>  ·  a share string for one profile",
    "/facp import  ·  paste a share string or a list of addon names",
    "/facp options  ·  settings",
    "/facp scale 80-150  ·  window size",
    "/facp reset  ·  window back to its default place, size and scale",
    "/facp minimap  ·  show or hide the minimap button",
    "/facp gamemenu  ·  show or hide the button in the game menu (Esc)",
}

local function Why()
    local list = P.List()
    if #list == 0 then ns.Print("no profiles yet: /facp profiles to make one."); return end
    local ctx = P.Context()
    ns.Print(string.format("here: %s, %s, level %d, %s.", ctx.char or "?", ctx.class or "?", ctx.level or 0, ctx.instance))
    for _, p in ipairs(list) do
        if not p.auto then
            ns.Print(p.name .. ": switched by hand only.")
        elseif not P.HasRules(p) then
            ns.Print(p.name .. ": automatic, but has no rules yet.")
        else
            local ok, fails = P.Matches(p, ctx)
            ns.Print(p.name .. (ok and ": matches." or (": doesn't match (" .. table.concat(fails, ", ") .. ").")))
        end
    end
    local active = P.Active(ctx)
    if active then ns.Print("applies here: " .. active.name .. ".") end
end

local function Switch(name)
    local p = P.Find(name)
    if not p then ns.Print("no profile called " .. name .. "."); return end
    local on, off = P.Diff(p)
    if #on + #off == 0 then ns.Print(p.name .. " is what's on already."); return end
    P.Apply(p)
    ReloadUI()
end

SLASH_FACP1 = "/facp"
SlashCmdList.FACP = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        ns.ToggleUI()
    elseif cmd == "addons" or cmd == "profiles" then
        ns.ShowUI(cmd)
    elseif cmd == "perf" or cmd == "performance" or cmd == "cpu" then
        ns.ShowUI("perf")
    elseif cmd == "profile" and rest ~= "" then
        Switch(rest)
    elseif cmd == "why" then
        Why()
    elseif cmd == "export" and rest ~= "" then
        local p = P.Find(rest)
        if p then ns.ShowExport("Export " .. p.name, ns.Codec.Export({ p }))
        else ns.Print("no profile called " .. rest .. ".") end
    elseif cmd == "import" then
        ns.ShowImport(function(list)
            local made = ns.Codec.Save(list)
            ns.Print("imported " .. ns.Plural(#made, "profile") .. ".")
            ns.ShowUI("profiles", made[1])
        end)
    elseif cmd == "options" or cmd == "settings" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "minimap" then
        ns.settings.minimap = not ns.settings.minimap
        ns.UpdateMinimapButton()
        ns.Print("minimap button " .. (ns.settings.minimap and "shown." or "hidden."))
    elseif cmd == "gamemenu" then
        ns.settings.gameMenu = not ns.settings.gameMenu
        ns.UpdateGameMenuButton()
        ns.Print("game menu button " .. (ns.settings.gameMenu and "shown." or "hidden."))
    elseif cmd == "scale" then
        local n = tonumber(rest)
        if not n then ns.Print("window scale is " .. ns.settings.scale .. "%: /facp scale 80-150."); return end
        ns.settings.scale = math.max(ns.SCALE_MIN, math.min(ns.SCALE_MAX, math.floor(n)))
        ns.ApplyScale()
        ns.Print("window scale " .. ns.settings.scale .. "%.")
    elseif cmd == "reset" then
        ns.ResetWindow()
        ns.Print("window reset.")
    else
        ns.Print("v" .. ns.VERSION .. (ns.WEBSITE and ("  ·  help and bug reports: " .. ns.WEBSITE) or ""))
        for _, line in ipairs(HELP) do print("   " .. line) end
    end
end
