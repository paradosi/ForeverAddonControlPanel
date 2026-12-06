---- MinimapButton — the addon's button on the minimap's edge, through LibDBIcon
--
-- Shared byte-identical across the Forever addons (ForeverAlts is the source):
-- change it there and copy it to the others. Every addon has one, with a setting
-- to hide it (jim, 2026-11-27: "standard on all").
--
-- Until 2026-12-01 this file drew its own button in LibDBIcon's look. Minimap
-- button collectors (Leatrix Plus' "Combine addon buttons", HidingBar, ElvUI...)
-- only handle real LibDBIcon buttons, and Leatrix Plus put "This is a custom
-- button" where our tooltip should be. So it registers with LibDBIcon-1.0 now,
-- vendored in Libs/ (LibStub, CallbackHandler-1.0, LibDataBroker-1.1,
-- LibDBIcon-1.0) and listed in the TOC before this file, as the Flo addons do.
--
--   local button = ns.MinimapButton({
--       name    = "MyAddonMinimapButton",   -- also a global for the button
--       icon    = "Interface\\AddOns\\MyAddon\\media\\textures\\logo_64",
--       title   = "My Addon",               -- first tooltip line
--       lines   = { "Left-click: ...", "Right-click: ..." },
--       db      = savedTable,               -- holds .minimap (shown) and .minimapAngle
--       onClick = function(mouseButton) end,
--   })
--   button:Update()   -- after db.minimap changes: shows or hides, and places it
--
-- db.minimap == false hides it (nil counts as shown); db.minimapAngle is degrees
-- around the edge, 200 by default, and is saved as the button is dragged.
-- LibDBIcon wants its own table (hide, minimapPos); it gets a view onto those
-- two keys instead, so saved settings are unchanged from the hand-drawn button.

local _, ns = ...

function ns.MinimapButton(opts)
    local db = opts.db
    -- the broker name, shown by collectors: "ForeverAlts", not the frame name
    local name = opts.name:gsub("MinimapButton$", "")

    local view = setmetatable({}, {
        __index = function(_, key)
            if key == "hide" then return db.minimap == false end
            if key == "minimapPos" then return db.minimapAngle or 200 end
        end,
        __newindex = function(_, key, value)
            if key == "minimapPos" then
                db.minimapAngle = math.floor(value + 0.5) % 360
            elseif key == "hide" then
                db.minimap = not value
            end
        end,
    })

    local ldb = LibStub("LibDataBroker-1.1")
    local icons = LibStub("LibDBIcon-1.0")
    local object = ldb:GetDataObjectByName(name) or ldb:NewDataObject(name, {
        type = "launcher",
        label = opts.title,
        icon = opts.icon,
        OnClick = function(_, mouseButton) opts.onClick(mouseButton) end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(opts.title, 0.89, 0.71, 0.39)  -- wowdb.dev gold
            for _, line in ipairs(opts.lines or {}) do tooltip:AddLine(line, 1, 1, 1) end
            tooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
        end,
    })
    if not icons:IsRegistered(name) then icons:Register(name, object, view) end

    local button = icons:GetMinimapButton(name)
    _G[opts.name] = button
    function button:Update()
        icons:Refresh(name)
    end
    button:Update()
    return button
end
