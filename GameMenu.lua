---- GameMenu — an "Addon Control Panel" button in the Esc menu, under AddOns
--
-- Blizzard rebuilds the menu on every open (GameMenuFrameMixin:InitButtons):
-- it releases its button pool and adds each button with an increasing
-- layoutIndex, and its own AddButton marks the layout dirty, so the menu lays
-- itself out again afterwards.
--
-- The usual way in, calling GameMenuFrame:AddButton from a hook, would write
-- our (tainted) values into the menu's own tables: its pool, buttons list and
-- counters. Those also drive Log Out and Exit Game, and Logout() is protected on
-- Forever, so that risks "Interface action failed because of an AddOn". This
-- button is our own instead, made once from the same template and parented to
-- the menu. The hook only gives it a layoutIndex half a step after the AddOns
-- button's, so the vertical layout puts it right there. Nothing of Blizzard's is
-- written.
--
-- settings.gameMenu turns it off (the Settings tick, /facp gamemenu).

local _, ns = ...

local LABEL = "Addon Control Panel"
local button

local function Place(menu)
    if not ns.settings.gameMenu then
        button:Hide()
        button.layoutIndex = nil
        return
    end
    -- After AddOns; if the menu has none, just above Return to Game
    local after
    for b in menu.buttonPool:EnumerateActive() do
        if b:GetText() == ADDONS then after = b end
    end
    if after then
        button.layoutIndex = after.layoutIndex + 0.5
        button.topPadding = nil
    elseif menu.closeButton then
        button.layoutIndex = menu.closeButton.layoutIndex - 0.5
        button.topPadding = nil
    else
        button:Hide()
        return
    end
    button:Show()
end

ns:On("PLAYER_LOGIN", function()
    if not (GameMenuFrame and GameMenuFrame.InitButtons and GameMenuFrame.buttonPool) then return end
    button = CreateFrame("Button", "FACPGameMenuButton", GameMenuFrame, "GameMenuFrameButtonTemplate")
    button:SetText(LABEL)
    button:Hide()
    button:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
        GameMenuFrame:Hide()  -- as the menu's own Return to Game does
        ns.ShowUI()
    end)
    hooksecurefunc(GameMenuFrame, "InitButtons", Place)
end)

-- For /facp gamemenu and the Settings tick: takes effect the next time the menu opens
function ns.UpdateGameMenuButton()
    if button and not ns.settings.gameMenu then button:Hide(); button.layoutIndex = nil end
end
