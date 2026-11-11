local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Titan = AddonBrowserCenter.Titan or {}
local Titan = AddonBrowserCenter.Titan

Titan.ID = "AddonBrowserCenter"
Titan.ICON = "Interface\\Icons\\INV_Gizmo_02"

function AddonBrowserCenterTitan_GetTooltipText()
    return "Left-click: open Addon Browser Center"
end

function Titan:TryRegister()
    if self.button then return true end
    if type(TitanPanelButton_OnLoad) ~= "function" then return false end

    -- TitanPanelIconTemplate is owned by Titan Panel. Creating it dynamically keeps
    -- Addon Browser Center standalone when Titan is not installed. Titan's template
    -- fires its default OnLoad immediately, before dynamically-created frames can be
    -- given a registry table, so suppress only that synchronous callback and then
    -- register normally once the registry exists.
    local originalOnLoad = TitanPanelButton_OnLoad
    TitanPanelButton_OnLoad = function() end
    local ok, button = pcall(CreateFrame, "Button", "TitanPanelAddonBrowserCenterButton", UIParent, "TitanPanelIconTemplate")
    TitanPanelButton_OnLoad = originalOnLoad
    if not ok or not button then return false end

    button.registry = {
        id = self.ID,
        builtIn = 0,
        menuText = "Addon Browser Center",
        tooltipTitle = "Addon Browser Center",
        tooltipTextFunction = "AddonBrowserCenterTitan_GetTooltipText",
        icon = self.ICON,
        iconWidth = 16,
        iconButtonWidth = 16,
        category = "Interface",
        savedVariables = {
            ShowIcon = 1,
        },
    }

    if type(TITAN_PANEL_NONMOVABLE_PLUGINS) == "table" then
        local found = false
        for _, id in ipairs(TITAN_PANEL_NONMOVABLE_PLUGINS) do if id == self.ID then found = true break end end
        if not found and type(tinsert) == "function" then tinsert(TITAN_PANEL_NONMOVABLE_PLUGINS, self.ID) end
    end

    -- Dynamic frames inherit Titan's default scripts before registry data exists,
    -- so explicitly register again now that the registry is populated.
    pcall(originalOnLoad, button)

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "LeftButton" then
            if AddonBrowserCenter.UI then AddonBrowserCenter.UI:Toggle() end
        elseif type(TitanPanelButton_OnClick) == "function" then
            pcall(TitanPanelButton_OnClick, self, mouseButton)
        end
    end)
    button:SetScript("OnEnter", function(self)
        if type(TitanPanelButton_OnEnter) == "function" then pcall(TitanPanelButton_OnEnter, self) end
    end)
    button:SetScript("OnLeave", function(self)
        if type(TitanPanelButton_OnLeave) == "function" then pcall(TitanPanelButton_OnLeave, self) end
    end)

    self.button = button
    if AddonBrowserCenter.UI and AddonBrowserCenter.UI.RefreshAbout then AddonBrowserCenter.UI:RefreshAbout() end
    return true
end
