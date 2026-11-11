local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.UI = AddonBrowserCenter.UI or {}
local UI = AddonBrowserCenter.UI

UI.ROW_HEIGHT = 24
UI.MAX_ROWS = 24
UI.PROFILE_ROW_HEIGHT = 26
UI.MAX_PROFILE_ROWS = 18
UI.MIGRATION_ROW_HEIGHT = 28
UI.MAX_MIGRATION_ROWS = 12
UI.PERFORMANCE_ROW_HEIGHT = 24
UI.MAX_PERFORMANCE_ROWS = 20
UI.addonScrollOffset = 0
UI.profileScrollOffset = 0
UI.folderScrollOffset = 0
UI.performanceScrollOffset = 0
UI.activeTab = "addons"
UI.displayItems = {}
UI.profileItems = {}
UI.folderItems = {}
UI.isSizing = false
UI.resizeRefreshElapsed = 0
UI.windowsDateExportMode = "raw"
UI.windowsDateExportSource = "firstSeen"
UI.windowsDateExportScrollValue = 0
UI.migrationItems = {}
UI.migrationSelected = {}
UI.migrationSelectionInitialized = false
UI.migrationSetSignature = nil
UI.performanceItems = {}
UI.performanceLive = false
UI.performanceElapsed = 0
UI.buttons = {}
UI.editBoxes = {}
UI.panels = {}
UI.labels = {}
UI.selectedAddons = {}
UI.selectionAnchor = nil
UI.contextMenuButtons = {}
UI.choiceMenuButtons = {}
UI.themePickerButtons = {}
UI.confirmCallback = nil
UI.DEP_ROW_HEIGHT = 24
UI.MAX_DEP_ROWS = 16
UI.depTreeItems = {}
UI.depScrollOffset = 0
UI.depExpandedRequired = {}
UI.depExpandedDependents = {}
UI.MODULE_ROW_HEIGHT = 30
UI.moduleRows = {}

local function unpackColor(color)
    return color[1], color[2], color[3], color[4] or 1
end

local function setTextColor(fontString, color)
    if fontString and color then
        fontString:SetTextColor(unpackColor(color))
    end
end

local function shortText(value, maxChars)
    value = tostring(value or "")
    maxChars = tonumber(maxChars) or 16
    if string.len(value) <= maxChars then return value end
    if maxChars <= 3 then return string.sub(value, 1, maxChars) end
    return string.sub(value, 1, maxChars - 3) .. "..."
end

local function makeBackdrop(frame, edgeSize)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = edgeSize or 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
end

-- Use a private tooltip instance so addons that hook the global GameTooltip cannot append unrelated lines.
local GameTooltip = _G.AddonBrowserCenterPrivateTooltip
if not GameTooltip then
    GameTooltip = CreateFrame("GameTooltip", "AddonBrowserCenterPrivateTooltip", UIParent, "GameTooltipTemplate")
end

function UI:GetPrivateTooltip()
    return GameTooltip
end

function UI:BeginPrivateTooltip(owner, anchor)
    GameTooltip:Hide()
    if GameTooltip.ClearLines then GameTooltip:ClearLines() end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    return GameTooltip
end

function UI:HidePrivateTooltip()
    GameTooltip:Hide()
    if GameTooltip.ClearLines then GameTooltip:ClearLines() end
end

function UI:GetSelectionCount()
    local count = 0
    for name, selected in pairs(self.selectedAddons or {}) do
        if selected and AddonBrowserCenter.Registry.byName[name] then count = count + 1 end
    end
    return count
end

function UI:IsAddonSelected(name)
    return name and self.selectedAddons and self.selectedAddons[name] == true
end

function UI:GetSelectedAddonNames()
    local result, seen = {}, {}
    for _, entry in ipairs(self.displayItems or {}) do
        if entry.type == "addon" and entry.addon and self:IsAddonSelected(entry.addon.name) then
            result[#result + 1] = entry.addon.name
            seen[entry.addon.name] = true
        end
    end
    for name, selected in pairs(self.selectedAddons or {}) do
        if selected and not seen[name] and AddonBrowserCenter.Registry.byName[name] then
            result[#result + 1] = name
        end
    end
    return result
end

function UI:ClearSelection(silent)
    self.selectedAddons = {}
    self.selectionAnchor = nil
    AddonBrowserCenter.DB.data.config.selectedAddon = nil
    if not silent then
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
    end
end

function UI:SelectOnly(name, silent)
    self.selectedAddons = {}
    if name and AddonBrowserCenter.Registry.byName[name] then
        self.selectedAddons[name] = true
        self.selectionAnchor = name
        AddonBrowserCenter.DB.data.config.selectedAddon = name
    else
        self.selectionAnchor = nil
        AddonBrowserCenter.DB.data.config.selectedAddon = nil
    end
    if not silent then
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
    end
end

function UI:SelectAddonNames(names, silent)
    self.selectedAddons = {}
    local first
    for _, name in ipairs(names or {}) do
        if AddonBrowserCenter.Registry.byName[name] then
            self.selectedAddons[name] = true
            if not first then first = name end
        end
    end
    self.selectionAnchor = first
    AddonBrowserCenter.DB.data.config.selectedAddon = first
    if not silent then
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
    end
end

function UI:ToggleAddonSelection(name, silent)
    if not name or not AddonBrowserCenter.Registry.byName[name] then return end
    if self.selectedAddons[name] then self.selectedAddons[name] = nil else self.selectedAddons[name] = true end
    self.selectionAnchor = name
    if self.selectedAddons[name] then
        AddonBrowserCenter.DB.data.config.selectedAddon = name
    else
        local remaining = self:GetSelectedAddonNames()
        AddonBrowserCenter.DB.data.config.selectedAddon = remaining[1]
    end
    if not silent then
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
    end
end

function UI:SelectAddonRange(targetName, additive, silent)
    if not targetName then return end
    local anchor = self.selectionAnchor
    if not anchor or not AddonBrowserCenter.Registry.byName[anchor] then
        self:SelectOnly(targetName, silent)
        return
    end
    local anchorIndex, targetIndex
    for index, entry in ipairs(self.displayItems or {}) do
        if entry.type == "addon" and entry.addon then
            if entry.addon.name == anchor then anchorIndex = index end
            if entry.addon.name == targetName then targetIndex = index end
        end
    end
    if not anchorIndex or not targetIndex then
        self:SelectOnly(targetName, silent)
        return
    end
    if not additive then self.selectedAddons = {} end
    local first, last = math.min(anchorIndex, targetIndex), math.max(anchorIndex, targetIndex)
    for index = first, last do
        local entry = self.displayItems[index]
        if entry and entry.type == "addon" and entry.addon then self.selectedAddons[entry.addon.name] = true end
    end
    AddonBrowserCenter.DB.data.config.selectedAddon = targetName
    if not silent then
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
    end
end

function UI:HandleAddonRowSelection(name, button)
    if not name then return end
    self:HideChoiceMenu()
    local ctrl = type(IsControlKeyDown) == "function" and IsControlKeyDown()
    local shift = type(IsShiftKeyDown) == "function" and IsShiftKeyDown()
    if button == "RightButton" then
        if not self:IsAddonSelected(name) then self:SelectOnly(name, true) end
        AddonBrowserCenter.DB.data.config.selectedAddon = name
        self:RefreshAddonRows()
        self:RefreshInspector()
        self:RefreshFooter()
        self:RefreshDiagnostics()
        self:ShowAddonContextMenu()
        return
    end
    if shift then
        self:SelectAddonRange(name, ctrl, true)
    elseif ctrl then
        self:ToggleAddonSelection(name, true)
    else
        self:SelectOnly(name, true)
    end
    self:HideAddonContextMenu()
    self:RefreshAddonRows()
    self:RefreshInspector()
    self:RefreshFooter()
    self:RefreshDiagnostics()
end

function UI:GetDisableImpact(names)
    local selected = {}
    for _, name in ipairs(names or {}) do selected[name] = true end

    local impacted, direct, seen = {}, {}, {}
    for _, rootName in ipairs(names or {}) do
        for _, dependent in ipairs(AddonBrowserCenter.Registry:GetDependents(rootName)) do
            if not selected[dependent] and AddonBrowserCenter.State:IsEnabled(dependent) then
                direct[dependent] = true
            end
        end
        for _, dependent in ipairs(AddonBrowserCenter.Registry:GetRecursiveDependents(rootName)) do
            if not selected[dependent] and AddonBrowserCenter.State:IsEnabled(dependent) and not seen[dependent] then
                seen[dependent] = true
                impacted[#impacted + 1] = dependent
            end
        end
    end

    table.sort(impacted, function(a, b) return AddonBrowserCenter:NaturalLess(a, b) end)
    local directCount, protected = 0, {}
    for _, name in ipairs(impacted) do
        if direct[name] then directCount = directCount + 1 end
        if AddonBrowserCenter.DB:IsProtected(name) then protected[#protected + 1] = name end
    end
    return impacted, directCount, #impacted - directCount, protected
end

function UI:GetDependentDisablePolicy()
    local cfg = AddonBrowserCenter.DB.data.config
    local policy = cfg.dependentDisablePolicy
    if policy ~= "include" and policy ~= "block" then policy = "warn" end
    return policy
end

function UI:GetDependentDisablePolicyLabel(policy)
    policy = policy or self:GetDependentDisablePolicy()
    if policy == "include" then return "Include Dependents" end
    if policy == "block" then return "Block" end
    return "Warn"
end

function UI:DescribeDisableImpact(names, impacted, directCount, indirectCount, protected)
    local preview = {}
    for i = 1, math.min(#impacted, 7) do preview[#preview + 1] = impacted[i] end
    local suffix = #impacted > 7 and (" and " .. (#impacted - 7) .. " more") or ""
    local selectedCount = #(names or {})
    local text = string.format("Disabling %d selected addon%s affects %d enabled dependent addon%s (%d direct, %d indirect).", selectedCount, selectedCount == 1 and "" or "s", #impacted, #impacted == 1 and "" or "s", directCount or 0, indirectCount or 0)
    if #preview > 0 then text = text .. "\n\nAffected: " .. table.concat(preview, ", ") .. suffix end
    if protected and #protected > 0 then text = text .. "\n\nProtected dependents: " .. table.concat(protected, ", ") end
    return text
end

function UI:StageAddonNames(names, value, includeDependencies)
    local failures = {}
    for _, name in ipairs(names or {}) do
        local ok, err = AddonBrowserCenter.State:Set(name, value, includeDependencies ~= false)
        if not ok and err then failures[#failures + 1] = name .. ": " .. tostring(err) end
    end
    for _, text in ipairs(failures) do AddonBrowserCenter:Print(text) end
    self:RefreshAddonList()
    self:RefreshInspector()
    self:RefreshFooter()
    self:RefreshDiagnostics()
    self:RefreshDependencies()
end

function UI:RequestDisableNames(names, onStaged)
    local installed, seen = {}, {}
    for _, name in ipairs(names or {}) do
        if AddonBrowserCenter.Registry.byName[name] and not seen[name] then
            seen[name] = true
            installed[#installed + 1] = name
        end
    end
    if #installed == 0 then AddonBrowserCenter:Print("No installed addons to disable.") return false end

    local impacted, directCount, indirectCount, protected = self:GetDisableImpact(installed)
    local function stage(list)
        UI:StageAddonNames(list, false, false)
        if onStaged then onStaged(list) end
    end

    if #impacted == 0 then
        stage(installed)
        return true
    end

    local policy = self:GetDependentDisablePolicy()
    local explanation = self:DescribeDisableImpact(installed, impacted, directCount, indirectCount, protected)

    if policy == "block" then
        AddonBrowserCenter:Print("Disable blocked by dependency policy. " .. string.gsub(explanation, "\n", " "))
        return false
    end

    if policy == "include" then
        if #protected > 0 then
            AddonBrowserCenter:Print("Disable blocked: protected dependent addon(s) would be broken: " .. table.concat(protected, ", ") .. ". Unprotect them first or use Warn policy.")
            return false
        end
        local combined = {}
        for _, name in ipairs(installed) do combined[#combined + 1] = name end
        for _, name in ipairs(impacted) do combined[#combined + 1] = name end
        AddonBrowserCenter:Print(string.format("Dependency policy included %d enabled dependent addon%s in the pending disable batch.", #impacted, #impacted == 1 and "" or "s"))
        stage(combined)
        return true
    end

    self:Confirm(explanation .. "\n\nContinue while leaving those dependent addons enabled?", function()
        stage(installed)
    end, "Disable Anyway", "Dependency impact")
    return nil
end

function UI:StageSelection(value, includeDependencies)
    local names = self:GetSelectedAddonNames()
    if #names == 0 then AddonBrowserCenter:Print("Select one or more addons first.") return end
    if not value then
        self:RequestDisableNames(names)
        return
    end
    self:StageAddonNames(names, true, includeDependencies)
end

function UI:RequestToggleAddon(name)
    if not name then return end
    local target = not AddonBrowserCenter.State:IsEnabled(name)
    if not target then
        self:RequestDisableNames({name})
        return
    end
    self:StageAddonNames({name}, true, true)
end

function UI:SetSelectionProtected(value)
    local names = self:GetSelectedAddonNames()
    if #names == 0 then AddonBrowserCenter:Print("Select one or more addons first.") return end
    for _, name in ipairs(names) do
        if name ~= AddonBrowserCenter.NAME then
            AddonBrowserCenter.DB:SetProtected(name, value)
            if value then AddonBrowserCenter.State:Set(name, true, true) end
        end
    end
    self:RefreshAll()
end

function UI:CreateConfirmDialog(parent)
    if self.confirmFrame then return end
    local frame = self:CreatePanel(parent)
    self.confirmFrame = frame
    frame:SetWidth(420)
    frame:SetHeight(154)
    frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel((parent:GetFrameLevel() or 1) + 50)
    frame:EnableMouse(true)
    frame:Hide()
    self.confirmTitle = self:CreateLabel(frame, "Confirm", "GameFontNormalLarge", "CENTER")
    self.confirmTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -16)
    self.confirmTitle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -16)
    self.confirmText = self:CreateLabel(frame, "", "GameFontHighlightSmall", "CENTER")
    self.confirmText:SetPoint("TOPLEFT", frame, "TOPLEFT", 22, -48)
    self.confirmText:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -22, -48)
    self.confirmText:SetHeight(50)
    self.confirmText:SetJustifyV("TOP")
    self.confirmCancel = self:CreateButton(frame, "Cancel", 100, 26)
    self.confirmCancel:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -6, 14)
    self.confirmCancel:SetScript("OnClick", function()
        UI.confirmCallback = nil
UI.DEP_ROW_HEIGHT = 24
UI.MAX_DEP_ROWS = 16
UI.depTreeItems = {}
UI.depScrollOffset = 0
UI.depExpandedRequired = {}
UI.depExpandedDependents = {}
        frame:Hide()
    end)
    self.confirmAccept = self:CreateButton(frame, "Confirm", 100, 26)
    self.confirmAccept:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 6, 14)
    self.confirmAccept.danger = true
    self.confirmAccept:SetScript("OnClick", function()
        local callback = UI.confirmCallback
        UI.confirmCallback = nil
UI.DEP_ROW_HEIGHT = 24
UI.MAX_DEP_ROWS = 16
UI.depTreeItems = {}
UI.depScrollOffset = 0
UI.depExpandedRequired = {}
UI.depExpandedDependents = {}
        frame:Hide()
        if callback then callback() end
    end)
end

function UI:Confirm(message, callback, confirmText, title)
    if not self.confirmFrame then return end
    self.confirmCallback = callback
    self.confirmTitle:SetText(title or "Confirm")
    self.confirmText:SetText(message or "Are you sure?")
    self.confirmAccept.label:SetText(confirmText or "Confirm")
    self.confirmAccept.danger = true
    self:StyleButton(self.confirmAccept)
    self.confirmFrame:Show()
end

function UI:CreateChoiceMenu(parent)
    if self.choiceMenu then return end
    local menu = self:CreatePanel(parent)
    self.choiceMenu = menu
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel((parent:GetFrameLevel() or 1) + 90)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()

    for i = 1, 24 do
        local button = self:CreateButton(menu, "", 190, 24)
        button:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, -6 - ((i - 1) * 26))
        button:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, -6 - ((i - 1) * 26))
        button:Hide()
        self.choiceMenuButtons[i] = button
    end
end

function UI:HideChoiceMenu()
    if self.choiceMenu then self.choiceMenu:Hide() end
    self.choiceMenuAnchor = nil
end

function UI:ShowChoiceMenu(anchor, items, width)
    if not self.choiceMenu or not anchor then return end
    if self.choiceMenu:IsShown() and self.choiceMenuAnchor == anchor then
        self:HideChoiceMenu()
        return
    end
    self:HideAddonContextMenu()
    local menu = self.choiceMenu
    self.choiceMenuAnchor = anchor
    local count = math.min(#items, #self.choiceMenuButtons)
    menu:SetWidth(width or 210)
    menu:SetHeight(12 + count * 26)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)

    for i, button in ipairs(self.choiceMenuButtons) do
        local item = items[i]
        if i <= count and item then
            local menuItem = item
            button.label:SetText((menuItem.checked and "* " or "") .. (menuItem.label or ""))
            button.active = menuItem.checked and true or false
            button.danger = false
            if menuItem.header then
                button:EnableMouse(false)
                button:SetScript("OnClick", nil)
            else
                button:EnableMouse(true)
                button:SetScript("OnClick", function()
                    local keepOpen = menuItem.keepOpen == true
                    local reopen = menuItem.reopen
                    UI:HideChoiceMenu()
                    if menuItem.action then menuItem.action() end
                    if keepOpen and reopen then reopen() end
                end)
            end
            self:StyleButton(button)
            if menuItem.header then
                local theme = AddonBrowserCenter.Themes:GetCurrent()
                setTextColor(button.label, theme.accent)
            end
            button:Show()
        else
            button:EnableMouse(true)
            button:Hide()
        end
    end
    menu:Show()
end

function UI:CreateThemePicker(parent)
    if self.themePicker then return end

    local blocker = CreateFrame("Button", nil, parent)
    self.themePickerBlocker = blocker
    blocker:SetAllPoints(parent)
    blocker:SetFrameLevel((parent:GetFrameLevel() or 1) + 70)
    blocker:EnableMouse(true)
    blocker:Hide()
    blocker:SetScript("OnClick", function() UI:HideThemePicker() end)

    local picker = self:CreatePanel(blocker)
    self.themePicker = picker
    picker:SetWidth(438)
    picker:SetHeight(246)
    picker:SetFrameLevel((blocker:GetFrameLevel() or 1) + 10)
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)

    local title = self:CreateLabel(picker, "Choose Theme", "GameFontNormalLarge", "LEFT")
    self.themePickerTitle = title
    title:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, -12)

    local hint = self:CreateLabel(picker, "10 themes - choose directly; no cycling.", "GameFontHighlightSmall", "RIGHT")
    self.themePickerHint = hint
    hint:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -14, -15)

    local families = {
        { family = "Classic", x = 14 },
        { family = "Modern", x = 224 },
    }
    for _, family in ipairs(families) do
        local familyLabel = self:CreateLabel(picker, family.family, "GameFontNormal", "LEFT")
        familyLabel:SetPoint("TOPLEFT", picker, "TOPLEFT", family.x, -44)
        familyLabel.themePickerFamily = true

        local darkLabel = self:CreateLabel(picker, "Dark", "GameFontHighlightSmall", "LEFT")
        darkLabel:SetPoint("TOPLEFT", picker, "TOPLEFT", family.x, -66)
        darkLabel.themePickerSubheader = true

        local darkIndex = 0
        local lightIndex = 0
        for _, name in ipairs(AddonBrowserCenter.Themes.order or {}) do
            local data = AddonBrowserCenter.Themes.data[name]
            if data and data.family == family.family then
                local y
                if data.tone == "Dark" then
                    darkIndex = darkIndex + 1
                    y = -84 - ((darkIndex - 1) * 28)
                else
                    lightIndex = lightIndex + 1
                    y = -184 - ((lightIndex - 1) * 28)
                end
                local themeName = name
                local button = self:CreateButton(picker, themeName, 198, 24)
                button:SetPoint("TOPLEFT", picker, "TOPLEFT", family.x, y)
                button.themeName = themeName
                button.label:ClearAllPoints()
                button.label:SetPoint("LEFT", button, "LEFT", 28, 0)
                button.label:SetPoint("RIGHT", button, "RIGHT", -6, 0)
                button.label:SetJustifyH("LEFT")
                button.swatch = button:CreateTexture(nil, "ARTWORK")
                button.swatch:SetTexture("Interface\\Buttons\\WHITE8X8")
                button.swatch:SetWidth(12)
                button.swatch:SetHeight(12)
                button.swatch:SetPoint("LEFT", button, "LEFT", 8, 0)
                button:SetScript("OnClick", function()
                    AddonBrowserCenter.Themes:Set(themeName)
                    UI:ApplyTheme()
                    UI:HideThemePicker()
                end)
                self.themePickerButtons[#self.themePickerButtons + 1] = button
            end
        end

        local lightLabel = self:CreateLabel(picker, "Light", "GameFontHighlightSmall", "LEFT")
        lightLabel:SetPoint("TOPLEFT", picker, "TOPLEFT", family.x, -166)
        lightLabel.themePickerSubheader = true
    end

    picker:Hide()
end

function UI:StyleThemePicker()
    if not self.themePicker then return end
    local currentTheme, currentName = AddonBrowserCenter.Themes:GetCurrent()
    self.themePicker:SetBackdropColor(unpackColor(currentTheme.panel))
    self.themePicker:SetBackdropBorderColor(unpackColor(currentTheme.border))
    if self.themePickerTitle then setTextColor(self.themePickerTitle, currentTheme.text) end
    if self.themePickerHint then setTextColor(self.themePickerHint, currentTheme.muted) end

    for _, label in ipairs(self.labels) do
        if label.themePickerFamily then
            setTextColor(label, currentTheme.accent)
        elseif label.themePickerSubheader then
            setTextColor(label, currentTheme.muted)
        end
    end

    for _, button in ipairs(self.themePickerButtons or {}) do
        local data = AddonBrowserCenter.Themes.data[button.themeName]
        button.active = button.themeName == currentName
        button.danger = false
        if button.label then
            button.label:SetText((button.active and "[x] " or "[ ] ") .. button.themeName)
        end
        if button.swatch and data then
            button.swatch:SetVertexColor(unpackColor(data.accent))
        end
        self:StyleButton(button)
    end
end

function UI:HideThemePicker()
    if self.themePicker then self.themePicker:Hide() end
    if self.themePickerBlocker then self.themePickerBlocker:Hide() end
end

function UI:ShowThemePicker()
    if not self.themePicker or not self.themeButton then return end
    if self.themePickerBlocker:IsShown() then
        self:HideThemePicker()
        return
    end
    self:HideChoiceMenu()
    self:HideAddonContextMenu()
    if self.confirmFrame then self.confirmFrame:Hide() end
    self.themePicker:ClearAllPoints()
    self.themePicker:SetPoint("TOPRIGHT", self.themeButton, "BOTTOMRIGHT", 0, -4)
    self:StyleThemePicker()
    self.themePickerBlocker:Show()
    self.themePicker:Show()
end

function UI:CreateAddonContextMenu(parent)
    if self.contextMenu then return end
    local menu = self:CreatePanel(parent)
    self.contextMenu = menu
    menu:SetWidth(196)
    menu:SetHeight(308)
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel((parent:GetFrameLevel() or 1) + 80)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu:Hide()
    local defs = {
        {"Enable Selected", function() UI:StageSelection(true, true) end},
        {"Disable Selected", function() UI:StageSelection(false, false) end},
        {"Protect Selected", function() UI:SetSelectionProtected(true) end},
        {"Unprotect Selected", function() UI:SetSelectionProtected(false) end},
        {"Load Now", function()
            local names = UI:GetSelectedAddonNames()
            if #names ~= 1 then AddonBrowserCenter:Print("Load Now requires exactly one selected addon.") return end
            local ok, reason = AddonBrowserCenter.State:LoadNow(names[1])
            if ok then AddonBrowserCenter:Print("Loaded '" .. names[1] .. "'.") else AddonBrowserCenter:Print(reason or "Could not load addon.") end
            UI:RefreshAll()
        end},
        {"Dependency Inspector", function()
            if AddonBrowserCenter.DB.data.config.mode ~= "advanced" then UI:SetMode("advanced", true) end
            UI:SetTab("dependencies")
        end},
        {"Manage Folders", function()
            if AddonBrowserCenter.DB.data.config.mode ~= "advanced" then UI:SetMode("advanced", true) end
            UI:SetTab("folders")
        end},
        {"Troubleshoot Selection", function()
            if AddonBrowserCenter.DB.data.config.mode ~= "advanced" then UI:SetMode("advanced", true) end
            AddonBrowserCenter.DB.data.config.troubleshootingSource = "selection"
            UI:SetTab("troubleshooting")
        end},
        {"Clear Selection", function() UI:ClearSelection() end},
    }
    for i, def in ipairs(defs) do
        local button = self:CreateButton(menu, def[1], 176, 26)
        button:SetPoint("TOPLEFT", menu, "TOPLEFT", 10, -10 - ((i - 1) * 32))
        button:SetScript("OnClick", function()
            menu:Hide()
            def[2]()
        end)
        self.contextMenuButtons[i] = button
    end
end

function UI:ShowAddonContextMenu()
    if not self.contextMenu or self:GetSelectionCount() == 0 then return end
    local x, y = 0, 0
    if type(GetCursorPosition) == "function" then x, y = GetCursorPosition() end
    local scale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if scale == 0 then scale = 1 end
    self.contextMenu:ClearAllPoints()
    self.contextMenu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, y / scale - 4)
    local names = self:GetSelectedAddonNames()
    local one = #names == 1 and AddonBrowserCenter.Registry:Get(names[1]) or nil
    local loadButton = self.contextMenuButtons[5]
    if loadButton then
        loadButton.active = one and one.lod and one.enabled and not one.loaded or false
        self:StyleButton(loadButton)
    end
    self.contextMenu:Show()
end

function UI:HideAddonContextMenu()
    if self.contextMenu then self.contextMenu:Hide() end
end

function UI:GetAddonStatus(item)
    if not item then return "Unknown", "muted" end
    local desired = AddonBrowserCenter.State:IsEnabled(item.name)
    local pending = AddonBrowserCenter.State:IsPending(item.name)
    if #item.missingDependencies > 0 then return "Missing deps (" .. #item.missingDependencies .. ")", "bad" end
    if not item.loadable and item.reason ~= "" and item.reason ~= "DISABLED" then return "Blocked: " .. tostring(item.reason), "bad" end
    if pending then return desired and "Enable pending" or "Disable pending", "warn" end
    if item.loaded then return "Loaded", "good" end
    if item.lod then return desired and "LoD - unloaded" or "LoD - disabled", desired and "accent" or "disabled" end
    if desired then return "Enabled - unloaded", "muted" end
    return "Disabled", "disabled"
end

function UI:IsShown()
    return self.frame and self.frame:IsShown()
end

function UI:CreatePanel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    makeBackdrop(panel, 8)
    self.panels[#self.panels + 1] = panel
    return panel
end

function UI:CreateLabel(parent, text, fontObject, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontNormal")
    fs:SetText(text or "")
    fs:SetJustifyH(justify or "LEFT")
    self.labels[#self.labels + 1] = fs
    return fs
end

function UI:CreateButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent)
    button:SetWidth(width or 100)
    button:SetHeight(height or 24)
    makeBackdrop(button, 8)

    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.label:SetPoint("CENTER", 0, 0)
    button.label:SetText(text or "")
    button.label:SetJustifyH("CENTER")

    button:SetScript("OnEnter", function(self)
        self.hover = true
        UI:StyleButton(self)
    end)
    button:SetScript("OnLeave", function(self)
        self.hover = false
        UI:StyleButton(self)
    end)

    self.buttons[#self.buttons + 1] = button
    return button
end

function UI:CreateEditBox(parent, width, height)
    local edit = CreateFrame("EditBox", nil, parent)
    edit:SetWidth(width or 220)
    edit:SetHeight(height or 24)
    makeBackdrop(edit, 8)
    edit:SetFontObject(ChatFontNormal)
    edit:SetAutoFocus(false)
    edit:SetTextInsets(7, 7, 0, 0)
    edit:SetMaxLetters(128)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    self.editBoxes[#self.editBoxes + 1] = edit
    return edit
end

function UI:StyleButton(button)
    if not button then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local bg = t.panel2
    local border = t.border

    if button.moduleState == "unloaded" then
        bg = t.panel
        border = t.disabled
    elseif button.moduleState == "disabled" then
        border = t.warn or t.disabled
        if button.active then bg = t.select end
    elseif button.danger then
        border = t.bad
    elseif button.active then
        bg = t.select
        border = t.accent
    elseif button.hover then
        bg = t.select
        border = t.accent
    end

    button:SetBackdropColor(unpackColor(bg))
    button:SetBackdropBorderColor(unpackColor(border))
    if button.moduleState == "unloaded" then
        setTextColor(button.label, t.disabled)
    elseif button.moduleState == "disabled" then
        setTextColor(button.label, t.muted or t.text)
    else
        setTextColor(button.label, button.danger and t.bad or t.text)
    end
end

function UI:ApplyTheme()
    if not self.frame then return end
    local t, themeName = AddonBrowserCenter.Themes:GetCurrent()

    self.frame:SetBackdropColor(unpackColor(t.bg))
    self.frame:SetBackdropBorderColor(unpackColor(t.border))
    self.titleBar:SetBackdropColor(unpackColor(t.panel))
    self.titleBar:SetBackdropBorderColor(unpackColor(t.border))

    for _, panel in ipairs(self.panels) do
        panel:SetBackdropColor(unpackColor(t.panel))
        panel:SetBackdropBorderColor(unpackColor(t.border))
    end
    for _, edit in ipairs(self.editBoxes) do
        edit:SetBackdropColor(unpackColor(t.panel2))
        edit:SetBackdropBorderColor(unpackColor(t.border))
        edit:SetTextColor(unpackColor(t.text))
    end
    for _, button in ipairs(self.buttons) do
        self:StyleButton(button)
    end
    for _, label in ipairs(self.labels) do
        setTextColor(label, t.text)
    end

    setTextColor(self.titleText, t.text)
    setTextColor(self.subtitleText, t.muted)
    setTextColor(self.statusText, t.muted)
    if self.themeButton then
        self.themeButton.label:SetText(themeName)
    end
    self:StyleThemePicker()

    self:RefreshAddonRows()
    self:RefreshInspector()
    self:RefreshLoadedModules()
    self:RefreshModules()
    self:RefreshSettings()
    self:RefreshAbout()
    self:RefreshFooter()
    self:RefreshTabs()
end

function UI:GetModulePanel(key)
    local fields = {
        profiles = "profilesPanel",
        migration = "migrationPanel",
        folders = "foldersPanel",
        dependencies = "dependenciesPanel",
        loadmetadata = "loadMetadataPanel",
        performance = "performancePanel",
        troubleshooting = "troubleshootingPanel",
        diagnostics = "diagnosticsPanel",
    }
    local field = fields[key]
    return field and self[field] or nil
end

function UI:EnsureModulePanel(key)
    local existing = self:GetModulePanel(key)
    if existing then return existing end
    if not self.frame then return nil end

    if key == "profiles" then self:CreateProfilesPanel(self.frame)
    elseif key == "migration" then self:CreateMigrationPanel(self.frame)
    elseif key == "folders" then self:CreateFoldersPanel(self.frame)
    elseif key == "dependencies" then self:CreateDependenciesPanel(self.frame)
    elseif key == "loadmetadata" then self:CreateLoadMetadataPanel(self.frame)
    elseif key == "performance" then self:CreatePerformancePanel(self.frame)
    elseif key == "troubleshooting" then self:CreateTroubleshootingPanel(self.frame)
    elseif key == "diagnostics" then self:CreateDiagnosticsPanel(self.frame)
    end
    return self:GetModulePanel(key)
end

function UI:RefreshModule(key)
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded(key) then return end
    if key == "profiles" then self:RefreshProfiles()
    elseif key == "migration" then self:RefreshMigration()
    elseif key == "folders" then self:RefreshFolders()
    elseif key == "dependencies" then self:RefreshDependencies()
    elseif key == "loadmetadata" then self:RefreshLoadMetadata()
    elseif key == "performance" then self:RefreshPerformance()
    elseif key == "troubleshooting" then self:RefreshTroubleshooting()
    elseif key == "diagnostics" then self:RefreshDiagnostics()
    end
end

function UI:RefreshLoadedModules()
    for _, key in ipairs(AddonBrowserCenter.Modules.order or {}) do
        if AddonBrowserCenter.Modules:IsRuntimeLoaded(key) then
            self:RefreshModule(key)
        end
    end
end

function UI:OnModuleRuntimeStateChanged(key, oldState, newState)
    if newState == "loaded" then
        self:EnsureModulePanel(key)
        self:Layout()
        self:ApplyTheme()
        self:RefreshModule(key)
    elseif oldState == "loaded" and newState == "disabled" then
        if key == "performance" then self:StopPerformanceLiveLoop() end
    end

    local def = AddonBrowserCenter.Modules:GetDefinition(key)
    if def and self.activeTab == def.tab then self:SetTab(def.tab, true) end
    self:RefreshModules()
    self:RefreshTabs()
end

function UI:GetModuleTabButton(key)
    local map = {
        profiles = self.profilesTab,
        migration = self.migrationTab,
        folders = self.foldersTab,
        dependencies = self.dependenciesTab,
        loadmetadata = self.loadMetadataTab,
        performance = self.performanceTab,
        troubleshooting = self.troubleshootingTab,
        diagnostics = self.diagnosticsTab,
    }
    return map[key]
end

function UI:UpdateModuleTabStates()
    for _, key in ipairs(AddonBrowserCenter.Modules.order or {}) do
        local button = self:GetModuleTabButton(key)
        if button then button.moduleState = AddonBrowserCenter.Modules:GetRuntimeState(key) end
    end
end

function UI:AttachModuleTabTooltip(button, key)
    if not button then return end
    button:SetScript("OnEnter", function(self)
        self.hover = true
        UI:StyleButton(self)
        local def = AddonBrowserCenter.Modules:GetDefinition(key)
        local runtime = AddonBrowserCenter.Modules:GetRuntimeState(key)
        local configured = AddonBrowserCenter.Modules:GetConfiguredState(key)
        local tooltip = UI:BeginPrivateTooltip(self, "ANCHOR_BOTTOM")
        tooltip:SetText(def and def.label or key)
        if runtime == "unloaded" then
            tooltip:AddLine("This module is unloaded for the current session.", 0.65, 0.65, 0.65, true)
            tooltip:AddLine("Re-enable it in Advanced -> Modules and reload the UI to use it again.", 1, 0.82, 0.28, true)
        elseif runtime == "disabled" then
            tooltip:AddLine("This module is disabled. It remains available in memory and can be enabled immediately.", 1, 0.82, 0.28, true)
        else
            tooltip:AddLine("Module is loaded and active.", 0.45, 1, 0.55, true)
        end
        if runtime ~= configured then
            tooltip:AddLine("Pending after reload: " .. string.upper(string.sub(configured,1,1)) .. string.sub(configured,2), 0.72, 0.82, 1, true)
        end
        if def and def.weight then tooltip:AddLine("Estimated weight: " .. tostring(def.weight), 0.72, 0.82, 1, true) end
        if def and def.description then tooltip:AddLine(def.description, 0.75, 0.82, 1, true) end
        tooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.hover = false
        UI:StyleButton(self)
        UI:HidePrivateTooltip()
    end)
end

function UI:ShowModuleStateMenu(key, anchor)
    local def = AddonBrowserCenter.Modules:GetDefinition(key)
    if not def then return end
    local configured = AddonBrowserCenter.Modules:GetConfiguredState(key)
    local items = {
        { label = string.upper(def.label), header = true },
    }
    for _, state in ipairs({"loaded", "disabled", "unloaded"}) do
        local value = state
        local label = state == "loaded" and "Loaded" or (state == "disabled" and "Disabled" or "Unloaded")
        items[#items + 1] = {
            label = label,
            checked = configured == value,
            action = function()
                local ok, result = AddonBrowserCenter.Modules:SetState(key, value)
                if not ok then
                    AddonBrowserCenter:Print(result)
                elseif result == "reload" then
                    AddonBrowserCenter:Print(def.label .. " state will change to " .. label .. " after /reload.")
                elseif result == "immediate" then
                    AddonBrowserCenter:Print(def.label .. " is now " .. label .. ".")
                end
                UI:RefreshModules()
                UI:RefreshTabs()
                if UI.activeTab == def.tab then UI:SetTab(def.tab, true) end
            end,
        }
    end
    self:ShowChoiceMenu(anchor, items, 220)
end

function UI:RefreshModuleGate(key)
    if not self.moduleGatePanel then return end
    local def = AddonBrowserCenter.Modules:GetDefinition(key)
    if not def then return end
    local runtime = AddonBrowserCenter.Modules:GetRuntimeState(key)
    local configured = AddonBrowserCenter.Modules:GetConfiguredState(key)
    self.moduleGateKey = key
    self.moduleGateTitle:SetText(def.label .. " - " .. (runtime == "unloaded" and "Unloaded" or "Disabled"))
    if runtime == "unloaded" then
        local text = "This module was not initialized for the current session. Its tab remains visible so the interface does not rearrange itself."
        if configured ~= runtime then text = text .. "\n\nA state change is already pending. Reload the UI to apply it."
        else text = text .. "\n\nSet it to Loaded or Disabled in Modules, then reload the UI." end
        self.moduleGateText:SetText(text)
        self.moduleGateAction.label:SetText(configured == "loaded" and "Reload UI Now" or "Set Loaded + Reload")
    else
        self.moduleGateText:SetText("This module is disabled. Its code remains available, but its panel refreshes, polling, and module-specific work are inactive. You can enable it immediately without reloading.")
        self.moduleGateAction.label:SetText("Enable Now")
    end
end

function UI:ShowModuleGate(key)
    self:RefreshModuleGate(key)
    if self.moduleGatePanel then self.moduleGatePanel:Show() end
end

function UI:HideContentPanels()
    local fields = {
        "addonsPanel", "profilesPanel", "migrationPanel", "foldersPanel", "dependenciesPanel", "loadMetadataPanel",
        "performancePanel", "troubleshootingPanel", "diagnosticsPanel", "settingsPanel", "modulesPanel", "aboutPanel", "moduleGatePanel",
    }
    for _, field in ipairs(fields) do
        local panel = self[field]
        if panel then panel:Hide() end
    end
end

function UI:GetStartupDefinitions(mode)
    if mode == "basic" then
        return {
            { key = "last", label = "Last selected tab" },
            { key = "addons", label = "Addons" },
            { key = "profiles", label = "Sets / Profiles" },
        }
    end
    return {
        { key = "last", label = "Last selected tab" },
        { key = "addons", label = "Addons" },
        { key = "profiles", label = "Profiles" },
        { key = "migration", label = "Import" },
        { key = "folders", label = "Folders" },
        { key = "dependencies", label = "Dependencies" },
        { key = "loadmetadata", label = "Load Metadata" },
        { key = "performance", label = "Performance" },
        { key = "troubleshooting", label = "Troubleshooting" },
        { key = "diagnostics", label = "Diagnostics" },
        { key = "settings", label = "Settings" },
        { key = "modules", label = "Modules" },
        { key = "about", label = "About" },
    }
end

function UI:GetStartupLabel(mode, key)
    for _, def in ipairs(self:GetStartupDefinitions(mode)) do
        if def.key == key then return def.label end
    end
    return "Last selected tab"
end

function UI:IsTabValidForMode(tab, mode)
    for _, def in ipairs(self:GetStartupDefinitions(mode)) do
        if def.key ~= "last" and def.key == tab then return true end
    end
    return false
end

function UI:IsTabUsableForStartup(tab, mode)
    if not self:IsTabValidForMode(tab, mode) then return false end
    local moduleKey = AddonBrowserCenter.Modules:GetKeyForTab(tab)
    if moduleKey and AddonBrowserCenter.Modules:IsRuntimeUnloaded(moduleKey) then return false end
    return true
end

function UI:RememberCurrentTab(mode, tab)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.lastTabs = cfg.lastTabs or { basic = "addons", advanced = "addons" }
    mode = mode == "advanced" and "advanced" or "basic"
    if self:IsTabValidForMode(tab, mode) then cfg.lastTabs[mode] = tab end
end

function UI:GetRememberedTab(mode)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.lastTabs = cfg.lastTabs or { basic = "addons", advanced = "addons" }
    mode = mode == "advanced" and "advanced" or "basic"
    local tab = cfg.lastTabs[mode] or "addons"
    if not self:IsTabUsableForStartup(tab, mode) then return "addons" end
    return tab
end

function UI:ResolveStartupTab(mode)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.startupTabs = cfg.startupTabs or { basic = "last", advanced = "last" }
    mode = mode == "advanced" and "advanced" or "basic"
    local target = cfg.startupTabs[mode] or "last"
    if target == "last" then target = self:GetRememberedTab(mode) end
    if not self:IsTabUsableForStartup(target, mode) then target = "addons" end
    return target
end

function UI:ShowStartupChoiceMenu(mode, anchor)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.startupTabs = cfg.startupTabs or { basic = "last", advanced = "last" }
    local current = cfg.startupTabs[mode] or "last"
    local items = {{ label = string.upper(mode) .. " MODE STARTUP", header = true }}
    for _, def in ipairs(self:GetStartupDefinitions(mode)) do
        local key, label = def.key, def.label
        local moduleKey = AddonBrowserCenter.Modules:GetKeyForTab(key)
        if moduleKey then
            local runtime = AddonBrowserCenter.Modules:GetRuntimeState(moduleKey)
            if runtime == "unloaded" then label = label .. " (Unloaded -> Addons)"
            elseif runtime == "disabled" then label = label .. " (Disabled)" end
        end
        items[#items + 1] = {
            label = label,
            checked = current == key,
            action = function()
                cfg.startupTabs[mode] = key
                UI:RefreshSettings()
            end,
        }
    end
    self:ShowChoiceMenu(anchor, items, 240)
end

function UI:LayoutTabs()
    if not self.tabBar or not self.addonsTab or not self.profilesTab then return end
    local mode = AddonBrowserCenter.DB.data.config.mode or "basic"
    local order, widths
    if mode == "advanced" then
        order = { self.addonsTab, self.profilesTab, self.migrationTab, self.foldersTab, self.dependenciesTab, self.loadMetadataTab, self.performanceTab, self.troubleshootingTab, self.diagnosticsTab, self.settingsTab, self.modulesTab, self.aboutTab }
        widths = { 56, 58, 46, 56, 82, 88, 72, 92, 70, 60, 60, 48 }
    else
        order = { self.addonsTab, self.profilesTab }
        local profileWidth = 116
        if self.profilesTab.label and self.profilesTab.label.GetStringWidth then
            profileWidth = math.max(116, math.min(156, math.ceil((self.profilesTab.label:GetStringWidth() or 92) + 24)))
        end
        widths = { 68, profileWidth }
    end
    local previous
    for i, button in ipairs(order) do
        button:ClearAllPoints()
        button:SetWidth(widths[i])
        if previous then button:SetPoint("LEFT", previous, "RIGHT", 2, 0) else button:SetPoint("LEFT", self.tabBar, "LEFT", 0, 0) end
        previous = button
    end
end

function UI:Initialize()
    if self.frame then return end

    local cfg = AddonBrowserCenter.DB.data.config

    local frame = CreateFrame("Frame", "AddonBrowserCenter_MainFrame", UIParent)
    self.frame = frame
    if UISpecialFrames then
        table.insert(UISpecialFrames, "AddonBrowserCenter_MainFrame")
    end
    frame:SetWidth(cfg.width or 920)
    frame:SetHeight(cfg.height or 620)
    frame:SetPoint(cfg.point or "CENTER", UIParent, cfg.relativePoint or "CENTER", cfg.x or 0, cfg.y or 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    if frame.SetMinResize then frame:SetMinResize(860, 540) end
    if frame.SetMaxResize then frame:SetMaxResize(1180, 800) end
    frame:EnableMouse(true)
    makeBackdrop(frame, 12)
    frame:Hide()

    frame:SetScript("OnSizeChanged", function(self, width, height)
        if UI.restoringSize then return end
        AddonBrowserCenter.DB.data.config.width = math.floor(width + 0.5)
        AddonBrowserCenter.DB.data.config.height = math.floor(height + 0.5)
        if UI.isSizing then
            UI:ScheduleResizeRefresh()
            return
        end
        UI:Layout()
        UI:ScheduleResizeRefresh()
    end)
    frame:SetScript("OnShow", function()
        AddonBrowserCenter.Registry:Refresh(true)
        AddonBrowserCenter.State:SyncRegistryWithoutLosingStaged()
        UI:HideAddonContextMenu()
        if UI.confirmFrame then UI.confirmFrame:Hide() end
        UI:Layout()
        UI:RefreshAll()
    end)
    frame:SetScript("OnHide", function()
        UI:HideThemePicker()
        UI:HideChoiceMenu()
        UI:HideAddonContextMenu()
        if UI.HideWindowsDateExport then UI:HideWindowsDateExport() end
    end)

    local titleBar = self:CreatePanel(frame)
    self.titleBar = titleBar
    titleBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -8)
    titleBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
    titleBar:SetHeight(42)
    titleBar:EnableMouse(true)
    titleBar:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then frame:StartMoving() end
    end)
    titleBar:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        UI:SavePosition()
    end)

    self.titleText = self:CreateLabel(titleBar, "Addon Browser Center", "GameFontNormalLarge", "LEFT")
    self.titleText:SetPoint("LEFT", titleBar, "LEFT", 12, 6)
    self.subtitleText = self:CreateLabel(titleBar, "v" .. AddonBrowserCenter.VERSION, "GameFontNormalSmall", "LEFT")
    self.subtitleText:SetPoint("TOPLEFT", self.titleText, "BOTTOMLEFT", 0, 0)

    local close = self:CreateButton(titleBar, "X", 26, 26)
    self.closeButton = close
    close:SetPoint("RIGHT", titleBar, "RIGHT", -8, 0)
    close:SetScript("OnClick", function() frame:Hide() end)

    local mode = self:CreateButton(titleBar, "Basic", 96, 26)
    self.modeButton = mode
    mode:SetPoint("RIGHT", close, "LEFT", -8, 0)
    mode:SetScript("OnClick", function()
        if AddonBrowserCenter.DB.data.config.mode == "basic" then
            UI:SetMode("advanced")
        else
            UI:SetMode("basic")
        end
    end)

    local theme = self:CreateButton(titleBar, "Theme", 154, 26)
    self.themeButton = theme
    theme:SetPoint("RIGHT", mode, "LEFT", -8, 0)
    theme:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    theme:SetScript("OnClick", function()
        UI:ShowThemeChoiceMenu()
    end)
    theme:SetScript("OnEnter", function(self)
        self.hover = true
        UI:StyleButton(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Theme")
        GameTooltip:AddLine("Click to choose a theme", 1,1,1)
        GameTooltip:AddLine("Organized by Classic/Modern and Dark/Light", 0.7,0.8,1, true)
        GameTooltip:Show()
    end)
    theme:SetScript("OnLeave", function(self)
        self.hover = false
        UI:StyleButton(self)
        GameTooltip:Hide()
    end)

    -- Tabs
    local tabs = CreateFrame("Frame", nil, frame)
    self.tabBar = tabs
    tabs:SetHeight(30)
    tabs:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, -6)
    tabs:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", 0, -6)

    self.addonsTab = self:CreateButton(tabs, "Addons", 56, 26)
    self.addonsTab:SetPoint("LEFT", tabs, "LEFT", 0, 0)
    self.addonsTab:SetScript("OnClick", function() UI:SetTab("addons") end)

    self.profilesTab = self:CreateButton(tabs, "Profiles", 58, 26)
    self.profilesTab:SetPoint("LEFT", self.addonsTab, "RIGHT", 2, 0)
    self.profilesTab:SetScript("OnClick", function() UI:SetTab("profiles") end)

    self.migrationTab = self:CreateButton(tabs, "Import", 46, 26)
    self.migrationTab:SetPoint("LEFT", self.profilesTab, "RIGHT", 2, 0)
    self.migrationTab:SetScript("OnClick", function() UI:SetTab("migration") end)

    self.foldersTab = self:CreateButton(tabs, "Folders", 56, 26)
    self.foldersTab:SetPoint("LEFT", self.migrationTab, "RIGHT", 2, 0)
    self.foldersTab:SetScript("OnClick", function() UI:SetTab("folders") end)

    self.dependenciesTab = self:CreateButton(tabs, "Dependencies", 82, 26)
    self.dependenciesTab:SetPoint("LEFT", self.foldersTab, "RIGHT", 2, 0)
    self.dependenciesTab:SetScript("OnClick", function() UI:SetTab("dependencies") end)

    self.loadMetadataTab = self:CreateButton(tabs, "Load Metadata", 88, 26)
    self.loadMetadataTab:SetPoint("LEFT", self.dependenciesTab, "RIGHT", 2, 0)
    self.loadMetadataTab:SetScript("OnClick", function() UI:SetTab("loadmetadata") end)

    self.performanceTab = self:CreateButton(tabs, "Performance", 72, 26)
    self.performanceTab:SetPoint("LEFT", self.loadMetadataTab, "RIGHT", 2, 0)
    self.performanceTab:SetScript("OnClick", function() UI:SetTab("performance") end)

    self.troubleshootingTab = self:CreateButton(tabs, "Troubleshooting", 92, 26)
    self.troubleshootingTab:SetPoint("LEFT", self.performanceTab, "RIGHT", 2, 0)
    self.troubleshootingTab:SetScript("OnClick", function() UI:SetTab("troubleshooting") end)

    self.diagnosticsTab = self:CreateButton(tabs, "Diagnostics", 70, 26)
    self.diagnosticsTab:SetPoint("LEFT", self.troubleshootingTab, "RIGHT", 2, 0)
    self.diagnosticsTab:SetScript("OnClick", function() UI:SetTab("diagnostics") end)

    self.settingsTab = self:CreateButton(tabs, "Settings", 60, 26)
    self.settingsTab:SetPoint("LEFT", self.diagnosticsTab, "RIGHT", 2, 0)
    self.settingsTab:SetScript("OnClick", function() UI:SetTab("settings") end)

    self.modulesTab = self:CreateButton(tabs, "Modules", 60, 26)
    self.modulesTab:SetPoint("LEFT", self.settingsTab, "RIGHT", 2, 0)
    self.modulesTab:SetScript("OnClick", function() UI:SetTab("modules") end)

    self.aboutTab = self:CreateButton(tabs, "About", 48, 26)
    self.aboutTab:SetPoint("LEFT", self.modulesTab, "RIGHT", 2, 0)
    self.aboutTab:SetScript("OnClick", function() UI:SetTab("about") end)

    for _, key in ipairs(AddonBrowserCenter.Modules.order or {}) do
        UI:AttachModuleTabTooltip(UI:GetModuleTabButton(key), key)
    end

    self:CreateAddonsPanel(frame)
    self:CreateSettingsPanel(frame)
    self:CreateModulesPanel(frame)
    self:CreateModuleGatePanel(frame)
    for _, key in ipairs(AddonBrowserCenter.Modules.order or {}) do
        if AddonBrowserCenter.Modules:IsRuntimeLoaded(key) then self:EnsureModulePanel(key) end
    end
    self:CreateAboutPanel(frame)
    self:CreateFooter(frame)
    self:CreateResizeGrip(frame)
    self:CreateGameMenuButton()
    self:CreateConfirmDialog(frame)
    self:CreateAddonContextMenu(frame)
    self:CreateChoiceMenu(frame)
    self:CreateThemePicker(frame)
    if self.CreateWindowsDateExportDialog then self:CreateWindowsDateExportDialog(frame) end
    if cfg.selectedAddon and AddonBrowserCenter.Registry.byName[cfg.selectedAddon] then
        self.selectedAddons[cfg.selectedAddon] = true
        self.selectionAnchor = cfg.selectedAddon
    end

    self.initializingMode = true
    self:SetMode(cfg.mode or "basic", true)
    self.initializingMode = false
    self:SetTab(self:GetRememberedTab(cfg.mode or "basic"), true, true)
    self:Layout()
    self:ApplyTheme()
    self:RefreshAll()
end


function UI:GetFilterDefinitions()
    return {
        { key = "all", label = "All" },
        { key = "enabled", label = "Enabled" },
        { key = "disabled", label = "Disabled" },
        { key = "loaded", label = "Loaded" },
        { key = "lod", label = "Load-on-Demand" },
        { key = "protected", label = "Protected" },
        { key = "newSession", label = "New This Session" },
        { key = "updatedSession", label = "Updated This Session" },
        { key = "returnedSession", label = "Returned This Session" },
        { key = "recentlyUpdated", label = "Updated in Last 30 Days" },
        { key = "problems", label = "Problems" },
    }
end

function UI:GetActiveFilters()
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.filters = cfg.filters or {}
    local result = {}
    for _, def in ipairs(self:GetFilterDefinitions()) do
        if def.key ~= "all" and cfg.filters[def.key] then result[#result + 1] = def.key end
    end
    return result
end

function UI:ClearFilters()
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.filters = {}
    cfg.filter = "all"
    self.addonScrollOffset = 0
    self:RefreshAddonList()
end

function UI:SetSingleFilter(key)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.filters = {}
    if key and key ~= "all" then cfg.filters[key] = true; cfg.filter = key else cfg.filter = "all" end
    self.addonScrollOffset = 0
    self:RefreshAddonList()
end

function UI:ToggleCombinedFilter(key)
    if not key or key == "all" then self:ClearFilters(); return end
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.filters = cfg.filters or {}
    if cfg.filters[key] then
        cfg.filters[key] = nil
    else
        cfg.filters[key] = true
    end
    cfg.filter = "all"
    self.addonScrollOffset = 0
    self:RefreshAddonList()
end

function UI:PassesCombinedFilters(item)
    local active = self:GetActiveFilters()
    if #active == 0 then return true end
    local matchAny = AddonBrowserCenter.DB.data.config.filterMatch == "any"
    if matchAny then
        for _, key in ipairs(active) do if self:PassesFilter(item, key) then return true end end
        return false
    end
    for _, key in ipairs(active) do if not self:PassesFilter(item, key) then return false end end
    return true
end

function UI:GetFolderFilterDefinitions()
    local defs = {
        { key = "all", label = "All" },
        { key = "unfiled", label = "No Folder" },
    }
    if AddonBrowserCenter.Folders then
        for _, info in ipairs(AddonBrowserCenter.Folders:List()) do
            defs[#defs + 1] = { key = info.name, label = info.name }
        end
    end
    return defs
end

function UI:GetSortDefinitions()
    return {
        { key = "title", label = "Title" },
        { key = "name", label = "Addon Folder" },
        { key = "author", label = "Author" },
        { key = "version", label = "Version" },
        { key = "status", label = "Status" },
        { key = "enabled", label = "Enabled" },
        { key = "loaded", label = "Loaded" },
        { key = "lod", label = "Load-on-Demand" },
        { key = "memory", label = "Memory" },
        { key = "cpu", label = "CPU" },
        { key = "folder", label = "Virtual Folder" },
        { key = "firstSeen", label = "First Seen" },
        { key = "lastSeen", label = "Last Seen" },
        { key = "lastUpdated", label = "Last Version Change" },
        { key = "seenSessions", label = "Seen Sessions" },
        { key = "returns", label = "Return Count" },
    }
end

function UI:GetGroupDefinitions()
    return {
        { key = "none", label = "None" },
        { key = "category", label = "Metadata Category" },
        { key = "author", label = "Author" },
        { key = "folder", label = "Virtual Folder" },
    }
end

function UI:GetColumnDefinitions()
    return {
        {key="state",label="State",sortKey="enabled",preferredWidth=58,minWidth=54,priority=60},
        {key="title",label="Addon",sortKey="title",preferredWidth=250,minWidth=130,priority=100,flexible=true},
        {key="internalName",label="Folder Name",sortKey="name",preferredWidth=132,minWidth=96,priority=30},
        {key="author",label="Author",sortKey="author",preferredWidth=110,minWidth=86,priority=45},
        {key="version",label="Version",sortKey="version",preferredWidth=78,minWidth=68,priority=35},
        {key="interface",label="Interface",sortKey="interface",preferredWidth=82,minWidth=70,priority=28},
        {key="lod",label="Load-on-Demand",sortKey="lod",preferredWidth=108,minWidth=92,priority=34},
        {key="category",label="Category",sortKey="category",preferredWidth=112,minWidth=88,priority=24},
        {key="folder",label="Folder",sortKey="folder",preferredWidth=100,minWidth=82,priority=25},
        {key="dependencies",label="Dependencies",sortKey="dependencies",preferredWidth=96,minWidth=82,priority=20},
        {key="dependents",label="Dependents",sortKey="dependents",preferredWidth=88,minWidth=76,priority=18},
        {key="protected",label="Protected",sortKey="protected",preferredWidth=82,minWidth=72,priority=38},
        {key="firstSeen",label="First Seen",sortKey="firstSeen",preferredWidth=104,minWidth=94,priority=70},
        {key="lastSeen",label="Last Seen",sortKey="lastSeen",preferredWidth=104,minWidth=94,priority=26},
        {key="lastUpdated",label="Last Updated",sortKey="lastUpdated",preferredWidth=104,minWidth=94,priority=29},
        {key="seenSessions",label="Sessions",sortKey="seenSessions",preferredWidth=72,minWidth=66,priority=18},
        {key="returns",label="Returns",sortKey="returns",preferredWidth=70,minWidth=64,priority=16},
        {key="memory",label="Memory",sortKey="memory",preferredWidth=86,minWidth=76,priority=42},
        {key="cpu",label="CPU",sortKey="cpu",preferredWidth=86,minWidth=76,priority=32},
        {key="status",label="Status",sortKey="status",preferredWidth=112,minWidth=94,priority=65},
    }
end
function UI:GetColumnDefinitionMap() local m={}; for _,d in ipairs(self:GetColumnDefinitions()) do m[d.key]=d end; return m end
function UI:GetOrderedColumnDefinitions()
    local cfg=AddonBrowserCenter.DB.data.config; cfg.columnOrder=cfg.columnOrder or {}; local map=self:GetColumnDefinitionMap(); local result,seen={},{}
    for _,key in ipairs(cfg.columnOrder) do if map[key] and not seen[key] then result[#result+1]=map[key]; seen[key]=true end end
    for _,d in ipairs(self:GetColumnDefinitions()) do if not seen[d.key] then result[#result+1]=d; cfg.columnOrder[#cfg.columnOrder+1]=d.key; seen[d.key]=true end end
    return result
end
function UI:IsColumnEnabled(key) local c=AddonBrowserCenter.DB.data.config; c.columns=c.columns or {}; return c.columns[key]~=false end
function UI:GetEnabledColumnCount() local n=0; for _,d in ipairs(self:GetColumnDefinitions()) do if self:IsColumnEnabled(d.key) then n=n+1 end end; return n end
function UI:GetColumnPreferredWidth(d) local c=AddonBrowserCenter.DB.data.config; c.columnWidths=c.columnWidths or {}; local v=tonumber(c.columnWidths[d.key]); local min=tonumber(d.minWidth) or 60; if v and v>=min then return math.min(420,v) end; return tonumber(d.preferredWidth) or min end
function UI:SetColumnPreferredWidth(key,width) local c=AddonBrowserCenter.DB.data.config; local d=self:GetColumnDefinitionMap()[key]; if not d then return end; c.columnWidths=c.columnWidths or {}; width=math.max(d.minWidth or 40,math.min(420,tonumber(width) or d.preferredWidth or 80)); c.columnWidths[key]=math.floor(width+.5); c.columnPreset="custom"; self:LayoutAddonColumns(); self:RefreshAddonRows() end
function UI:AdjustColumnWidth(key,delta) local d=self:GetColumnDefinitionMap()[key]; if d then self:SetColumnPreferredWidth(key,self:GetColumnPreferredWidth(d)+(tonumber(delta) or 0)) end end
function UI:MoveColumn(key,direction) local c=AddonBrowserCenter.DB.data.config; local keys={}; for _,d in ipairs(self:GetOrderedColumnDefinitions()) do keys[#keys+1]=d.key end; local idx; for i,v in ipairs(keys) do if v==key then idx=i break end end; if not idx then return end; local target=idx+(direction<0 and -1 or 1); if target<1 or target>#keys then return end; keys[idx],keys[target]=keys[target],keys[idx]; c.columnOrder=keys; c.columnPreset="custom"; self:LayoutAddonColumns(); self:RefreshAddonRows() end
function UI:SetColumnEnabled(key,enabled) local c=AddonBrowserCenter.DB.data.config; c.columns=c.columns or {}; if enabled==false and self:IsColumnEnabled(key) and self:GetEnabledColumnCount()<=1 then AddonBrowserCenter:Print("At least one addon-list column must remain visible."); return false end; c.columns[key]=enabled and true or false; c.columnPreset="custom"; self:LayoutAddonColumns(); self:RefreshAddonRows(); self:RefreshColumnHeaders(); return true end
function UI:ShowAllColumns() local c=AddonBrowserCenter.DB.data.config; c.columns=c.columns or {}; for _,d in ipairs(self:GetColumnDefinitions()) do c.columns[d.key]=true end; c.columnPreset="custom"; self:LayoutAddonColumns(); self:RefreshAddonRows(); self:RefreshColumnHeaders() end
function UI:ApplyColumnPreset(name)
    local c=AddonBrowserCenter.DB.data.config; local presets={classic={"state","title","author","version","folder","firstSeen","status"},compact={"state","title","version","status"},metadata={"state","title","internalName","version","interface","lod","category","status"},relationships={"state","title","folder","dependencies","dependents","protected","status"},performance={"state","title","memory","cpu","status"},history={"state","title","version","firstSeen","lastUpdated","seenSessions","returns","status"}}; local selected=presets[name]; if not selected then return end
    local enabled={}; for _,k in ipairs(selected) do enabled[k]=true end; c.columns=c.columns or {}; for _,d in ipairs(self:GetColumnDefinitions()) do c.columns[d.key]=enabled[d.key] and true or false end; c.columnOrder={}; for _,k in ipairs(selected) do c.columnOrder[#c.columnOrder+1]=k end; for _,d in ipairs(self:GetColumnDefinitions()) do if not enabled[d.key] then c.columnOrder[#c.columnOrder+1]=d.key end end; c.columnPreset=name; self:LayoutAddonColumns(); self:RefreshAddonRows(); self:RefreshColumnHeaders()
end
function UI:ResetColumnLayout() local c=AddonBrowserCenter.DB.data.config; c.columnWidths={}; c.columnOrder={"state","title","author","version","folder","firstSeen","lastSeen","lastUpdated","seenSessions","returns","memory","cpu","status","internalName","interface","lod","category","dependencies","dependents","protected"}; self:ApplyColumnPreset("classic") end
function UI:ShowColumnPresetMenu(anchor)
    local items={{label="LAYOUT PRESETS",header=true}}; local current=AddonBrowserCenter.DB.data.config.columnPreset or "custom"; for _,p in ipairs({{"classic","Classic"},{"compact","Compact"},{"metadata","Metadata"},{"relationships","Relationships"},{"performance","Performance"},{"history","History"}}) do local key,label=p[1],p[2]; items[#items+1]={label=label,checked=current==key,action=function() UI:ApplyColumnPreset(key) end} end; items[#items+1]={label="Reset Column Layout",action=function() UI:ResetColumnLayout() end}; self:ShowChoiceMenu(anchor or self.listHeader,items,230)
end
function UI:ShowColumnChoiceMenu(anchor)
    local items={{label="VISIBLE COLUMNS",header=true}}; for _,d in ipairs(self:GetOrderedColumnDefinitions()) do local key=d.key; local label=d.label; if self.columnAutoHidden and self.columnAutoHidden[key] then label=label.." (auto-hidden)" end; items[#items+1]={label=label,checked=self:IsColumnEnabled(key),action=function() UI:SetColumnEnabled(key,not UI:IsColumnEnabled(key)) end} end; items[#items+1]={label="Layout Presets...",action=function() UI:ShowColumnPresetMenu(UI.listHeader) end}; items[#items+1]={label="Reset Column Layout",action=function() UI:ResetColumnLayout() end}; self:ShowChoiceMenu(anchor or self.listHeader,items,250)
end
function UI:ShowColumnHeaderMenu(header)
    if not header or not header.columnKey then return end; local key=header.columnKey; local d=self:GetColumnDefinitionMap()[key]; if not d then return end; local width=self:GetColumnPreferredWidth(d); local items={{label=string.upper(d.label),header=true},{label="Move Left",action=function() UI:MoveColumn(key,-1) end},{label="Move Right",action=function() UI:MoveColumn(key,1) end},{label="Narrower (-20 px)",action=function() UI:AdjustColumnWidth(key,-20) end},{label="Wider (+20 px)",action=function() UI:AdjustColumnWidth(key,20) end},{label="Reset Width ("..tostring(d.preferredWidth or width).." px)",action=function() UI:SetColumnPreferredWidth(key,d.preferredWidth or width) end},{label="Hide This Column",action=function() UI:SetColumnEnabled(key,false) end},{label="Choose Columns / Presets...",action=function() UI:ShowColumnChoiceMenu(UI.listHeader) end}}; self:ShowChoiceMenu(header,items,240)
end

function UI:CycleConfigChoice(field, definitions)
    local cfg = AddonBrowserCenter.DB.data.config
    local current = cfg[field]
    local index = 1
    for i, def in ipairs(definitions) do
        if def.key == current then index = i break end
    end
    index = index + 1
    if index > #definitions then index = 1 end
    cfg[field] = definitions[index].key
    self.addonScrollOffset = 0
    self:HideChoiceMenu()
    self:RefreshAddonList()
end

function UI:ShowFilterChoiceMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.filters = cfg.filters or {}
    local function reopen() UI:ShowFilterChoiceMenu() end
    local items = {
        { label = "MATCH MODE", header = true },
        { label = "Match All selected filters", checked = (cfg.filterMatch or "all") ~= "any", keepOpen = true, reopen = reopen, action = function() cfg.filterMatch = "all"; UI:RefreshAddonList() end },
        { label = "Match Any selected filter", checked = cfg.filterMatch == "any", keepOpen = true, reopen = reopen, action = function() cfg.filterMatch = "any"; UI:RefreshAddonList() end },
        { label = "FILTERS", header = true },
        { label = "Clear All Filters", checked = #UI:GetActiveFilters() == 0, keepOpen = true, reopen = reopen, action = function() UI:ClearFilters() end },
    }
    for _, def in ipairs(self:GetFilterDefinitions()) do
        if def.key ~= "all" then
            local key = def.key
            items[#items + 1] = { label = def.label, checked = cfg.filters[key] == true, keepOpen = true, reopen = reopen, action = function() UI:ToggleCombinedFilter(key) end }
        end
    end
    self:ShowChoiceMenu(self.filterButton, items, 260)
end

function UI:ShowSortChoiceMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {}
    for _, def in ipairs(self:GetSortDefinitions()) do
        local key = def.key
        items[#items + 1] = {
            label = def.label,
            checked = cfg.sortKey == key,
            action = function()
                cfg.sortKey = key
                UI.addonScrollOffset = 0
                UI:RefreshAddonList()
            end,
        }
    end
    local oldestNewest = cfg.sortKey == "firstSeen" or cfg.sortKey == "lastSeen" or cfg.sortKey == "lastUpdated"
    items[#items + 1] = {
        label = oldestNewest and "Order: Oldest first" or "Order: Ascending",
        checked = cfg.sortAscending ~= false,
        action = function()
            cfg.sortAscending = true
            UI:RefreshAddonList()
        end,
    }
    items[#items + 1] = {
        label = oldestNewest and "Order: Newest first" or "Order: Descending",
        checked = cfg.sortAscending == false,
        action = function()
            cfg.sortAscending = false
            UI:RefreshAddonList()
        end,
    }
    self:ShowChoiceMenu(self.sortButton, items, 230)
end

function UI:ShowGroupChoiceMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {}
    items[#items + 1] = {
        label = "Expand All Groups",
        action = function()
            cfg.collapsedGroups = {}
            UI.addonScrollOffset = 0
            UI:RefreshAddonList()
        end,
    }
    items[#items + 1] = {
        label = "Collapse All Groups",
        action = function()
            cfg.collapsedGroups = cfg.collapsedGroups or {}
            for _, entry in ipairs(UI.displayItems or {}) do
                if entry.type == "group" and entry.key then cfg.collapsedGroups[entry.key] = true end
            end
            UI.addonScrollOffset = 0
            UI:RefreshAddonList()
        end,
    }
    items[#items + 1] = { label = "---" }
    for _, def in ipairs(self:GetGroupDefinitions()) do
        local key = def.key
        items[#items + 1] = {
            label = def.label,
            checked = cfg.groupBy == key,
            action = function()
                cfg.groupBy = key
                UI.addonScrollOffset = 0
                UI:RefreshAddonList()
            end,
        }
    end
    self:ShowChoiceMenu(self.groupButton, items, 220)
end

function UI:ShowFolderChoiceMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {}
    for _, def in ipairs(self:GetFolderFilterDefinitions()) do
        local key = def.key
        items[#items + 1] = {
            label = def.label,
            checked = (cfg.folderFilter or "all") == key,
            action = function()
                cfg.folderFilter = key
                UI.addonScrollOffset = 0
                UI:RefreshAddonList()
            end,
        }
    end
    if cfg.mode == "advanced" then
        items[#items + 1] = {
            label = "Manage Folders...",
            action = function() UI:SetTab("folders") end,
        }
    end
    self:ShowChoiceMenu(self.folderFilterButton, items, 230)
end

function UI:ShowThemeChoiceMenu()
    self:ShowThemePicker()
end

function UI:AddDropdownTooltip(button, title, extraLine)
    button:SetScript("OnEnter", function(self)
        self.hover = true
        UI:StyleButton(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(title)
        GameTooltip:AddLine("Left-click: open menu", 1, 1, 1)
        GameTooltip:AddLine("Right-click: cycle to next option", 1, 1, 1)
        if extraLine then GameTooltip:AddLine(extraLine, 0.7, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.hover = false
        UI:StyleButton(self)
        GameTooltip:Hide()
    end)
end

function UI:SortByColumn(key)
    local cfg = AddonBrowserCenter.DB.data.config
    if cfg.sortKey == key then
        cfg.sortAscending = not (cfg.sortAscending ~= false)
    else
        cfg.sortKey = key
        cfg.sortAscending = true
    end
    self.addonScrollOffset = 0
    self:HideChoiceMenu()
    self:RefreshAddonList()
end

function UI:CreateColumnHeader(parent, text, sortKey, columnKey)
    local button = self:CreateButton(parent, text, 80, 20)
    button.sortKey = sortKey
    button.columnKey = columnKey
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            UI:ShowColumnHeaderMenu(self)
        else
            UI:SortByColumn(self.sortKey)
        end
    end)
    button:SetScript("OnEnter", function(self)
        self.hover = true
        UI:StyleButton(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(text)
        if sortKey == "firstSeen" then
            GameTooltip:AddLine("Left-click: sort by the date Addon Browser Center first saw the addon.", 1,1,1, true)
            GameTooltip:AddLine("WoW does not expose the real filesystem install date.", 0.75,0.82,1, true)
        else
            GameTooltip:AddLine("Left-click: sort by this column. Click again to reverse the order.", 1,1,1, true)
        end
        GameTooltip:AddLine("Right-click: move, resize, hide, or choose column layouts.", 0.7,0.85,1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        self.hover = false
        UI:StyleButton(self)
        GameTooltip:Hide()
    end)
    return button
end

function UI:FormatShortDate(timestamp)
    timestamp = tonumber(timestamp) or 0
    if timestamp <= 0 then return "Unknown" end
    if type(date) == "function" then
        local ok, value = pcall(date, "%Y-%m-%d", timestamp)
        if ok and value then return value end
    end
    return tostring(timestamp)
end

function UI:CreateAddonsPanel(parent)
    local panel = self:CreatePanel(parent)
    self.addonsPanel = panel

    local toolbar = CreateFrame("Frame", nil, panel)
    self.addonsToolbar = toolbar
    toolbar:SetHeight(32)
    toolbar:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
    toolbar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)

    local search = self:CreateEditBox(toolbar, 178, 24)
    self.searchBox = search
    search:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
    search:SetText("")
    search:SetScript("OnTextChanged", function()
        UI.addonScrollOffset = 0
        if UI.searchHint then
            if UI.searchBox:GetText() == "" and not UI.searchBox:HasFocus() then UI.searchHint:Show() else UI.searchHint:Hide() end
        end
        UI:RefreshAddonList()
    end)

    local searchHint = self:CreateLabel(search, "Search addons...", "GameFontHighlightSmall", "LEFT")
    self.searchHint = searchHint
    searchHint:SetPoint("LEFT", search, "LEFT", 8, 0)
    local function updateSearchHint()
        if UI.searchBox:GetText() == "" and not UI.searchBox:HasFocus() then
            UI.searchHint:Show()
        else
            UI.searchHint:Hide()
        end
    end
    search:SetScript("OnEditFocusGained", updateSearchHint)
    search:SetScript("OnEditFocusLost", updateSearchHint)

    local filter = self:CreateButton(toolbar, "Filter: All", 88, 24)
    self.filterButton = filter
    filter:SetPoint("LEFT", search, "RIGHT", 8, 0)
    filter:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    filter:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            local defs = UI:GetFilterDefinitions(); local active = UI:GetActiveFilters(); local current = (#active == 1) and active[1] or "all"; local index=1
            for i,def in ipairs(defs) do if def.key==current then index=i break end end; index=index+1; if index>#defs then index=1 end
            UI:SetSingleFilter(defs[index].key)
        else
            UI:ShowFilterChoiceMenu()
        end
    end)
    self:AddDropdownTooltip(filter, "Filter", "Combine multiple addon-state/history filters. Click an active filter again to remove only that filter. Choose Match All or Match Any. Right-click still cycles a single filter.")

    local sort = self:CreateButton(toolbar, "Sort: Title", 110, 24)
    self.sortButton = sort
    sort:SetPoint("LEFT", filter, "RIGHT", 6, 0)
    sort:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    sort:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            UI:CycleConfigChoice("sortKey", UI:GetSortDefinitions())
        else
            UI:ShowSortChoiceMenu()
        end
    end)
    self:AddDropdownTooltip(sort, "Sort", "First Seen is tracked by Addon Browser Center from v1.03.000 onward; WoW does not expose filesystem install dates.")

    local group = self:CreateButton(toolbar, "Group: None", 96, 24)
    self.groupButton = group
    group:SetPoint("LEFT", sort, "RIGHT", 6, 0)
    group:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    group:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            UI:CycleConfigChoice("groupBy", UI:GetGroupDefinitions())
        else
            UI:ShowGroupChoiceMenu()
        end
    end)
    self:AddDropdownTooltip(group, "Group", "Virtual Folder grouping uses the first alphabetical folder when an addon belongs to more than one.")

    local folderFilter = self:CreateButton(toolbar, "Folders: All", 112, 24)
    self.folderFilterButton = folderFilter
    folderFilter:SetPoint("LEFT", group, "RIGHT", 6, 0)
    folderFilter:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    folderFilter:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            UI:CycleConfigChoice("folderFilter", UI:GetFolderFilterDefinitions())
        else
            UI:ShowFolderChoiceMenu()
        end
    end)
    self:AddDropdownTooltip(folderFilter, "Folders", "Choose a virtual folder independently of the main Filter. Right-click cycles folders.")

    self.addonCountText = self:CreateLabel(toolbar, "0 addons", "GameFontNormalSmall", "RIGHT")
    self.addonCountText:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    self.addonCountText:SetWidth(190)

    local list = self:CreatePanel(panel)
    self.addonListPanel = list
    list:EnableMouse(true)
    list:SetScript("OnMouseDown", function(_, button)
        UI:HideChoiceMenu()
        if button == "LeftButton" then
            UI:HideAddonContextMenu()
            UI:ClearSelection()
        end
    end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        UI:SetAddonScrollOffset(UI.addonScrollOffset - delta * 3)
    end)
    list:SetScript("OnSizeChanged", function()
        if UI.frame and UI.frame:IsShown() and not UI.isSizing then UI:LayoutAddonColumns() end
    end)

    local header = CreateFrame("Frame", nil, list)
    self.listHeader = header
    header:SetHeight(22)
    header:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6)
    header:SetPoint("TOPRIGHT", list, "TOPRIGHT", -22, -6)
    header:EnableMouse(true)
    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then UI:ShowColumnChoiceMenu(header) end
    end)
    header:SetScript("OnSizeChanged", function()
        if UI.frame and UI.frame:IsShown() and not UI.isSizing then UI:LayoutAddonColumns() end
    end)

    self.headerState = self:CreateColumnHeader(header, "State", "enabled", "state")
    self.headerAddon = self:CreateColumnHeader(header, "Addon", "title", "title")
    self.headerInternalName = self:CreateColumnHeader(header, "Folder Name", "name", "internalName")
    self.headerAuthor = self:CreateColumnHeader(header, "Author", "author", "author")
    self.headerVersion = self:CreateColumnHeader(header, "Version", "version", "version")
    self.headerInterface = self:CreateColumnHeader(header, "Interface", "interface", "interface")
    self.headerLoD = self:CreateColumnHeader(header, "Load-on-Demand", "lod", "lod")
    self.headerCategory = self:CreateColumnHeader(header, "Category", "category", "category")
    self.headerFolder = self:CreateColumnHeader(header, "Folder", "folder", "folder")
    self.headerDependencies = self:CreateColumnHeader(header, "Dependencies", "dependencies", "dependencies")
    self.headerDependents = self:CreateColumnHeader(header, "Dependents", "dependents", "dependents")
    self.headerProtected = self:CreateColumnHeader(header, "Protected", "protected", "protected")
    self.headerFirstSeen = self:CreateColumnHeader(header, "First Seen", "firstSeen", "firstSeen")
    self.headerLastSeen = self:CreateColumnHeader(header, "Last Seen", "lastSeen", "lastSeen")
    self.headerLastUpdated = self:CreateColumnHeader(header, "Last Updated", "lastUpdated", "lastUpdated")
    self.headerSeenSessions = self:CreateColumnHeader(header, "Sessions", "seenSessions", "seenSessions")
    self.headerReturns = self:CreateColumnHeader(header, "Returns", "returns", "returns")
    self.headerMemory = self:CreateColumnHeader(header, "Memory", "memory", "memory")
    self.headerCPU = self:CreateColumnHeader(header, "CPU", "cpu", "cpu")
    self.headerInfo = self:CreateColumnHeader(header, "Status", "status", "status")

    local viewport = CreateFrame("Frame", nil, list)
    self.addonViewport = viewport
    viewport:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    viewport:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -20, 6)

    self.addonRows = {}
    for i = 1, self.MAX_ROWS do
        local row = CreateFrame("Button", nil, viewport)
        row:SetHeight(self.ROW_HEIGHT)
        row:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, -(i - 1) * self.ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, -(i - 1) * self.ROW_HEIGHT)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")

        row.check = CreateFrame("Button", nil, row)
        row.check:SetWidth(18)
        row.check:SetHeight(18)
        row.check:SetPoint("LEFT", row, "LEFT", 5, 0)
        makeBackdrop(row.check, 7)
        row.check.mark = row.check:CreateTexture(nil, "ARTWORK")
        row.check.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.check.mark:SetPoint("TOPLEFT", row.check, "TOPLEFT", -3, 3)
        row.check.mark:SetPoint("BOTTOMRIGHT", row.check, "BOTTOMRIGHT", 3, -3)

        row.pending = self:CreateLabel(row, "", "GameFontNormalSmall", "CENTER")
        row.pending:SetWidth(24)
        row.pending:SetPoint("LEFT", row.check, "RIGHT", 1, 0)

        row.title = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.title:SetHeight(self.ROW_HEIGHT)
        row.internalName = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.internalName:SetHeight(self.ROW_HEIGHT)

        row.author = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.author:SetHeight(self.ROW_HEIGHT)
        row.version = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.version:SetHeight(self.ROW_HEIGHT)
        row.interface = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.interface:SetHeight(self.ROW_HEIGHT)
        row.lod = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.lod:SetHeight(self.ROW_HEIGHT)
        row.category = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.category:SetHeight(self.ROW_HEIGHT)
        row.folder = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.folder:SetHeight(self.ROW_HEIGHT)
        row.dependencies = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.dependencies:SetHeight(self.ROW_HEIGHT)
        row.dependents = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.dependents:SetHeight(self.ROW_HEIGHT)
        row.protected = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.protected:SetHeight(self.ROW_HEIGHT)
        row.firstSeen = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.firstSeen:SetHeight(self.ROW_HEIGHT)
        row.lastSeen = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.lastSeen:SetHeight(self.ROW_HEIGHT)
        row.lastUpdated = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.lastUpdated:SetHeight(self.ROW_HEIGHT)
        row.seenSessions = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.seenSessions:SetHeight(self.ROW_HEIGHT)
        row.returns = self:CreateLabel(row, "", "GameFontHighlightSmall", "CENTER")
        row.returns:SetHeight(self.ROW_HEIGHT)
        row.memory = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.memory:SetHeight(self.ROW_HEIGHT)
        row.cpu = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.cpu:SetHeight(self.ROW_HEIGHT)
        row.status = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.status:SetHeight(self.ROW_HEIGHT)

        row.groupTitle = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.groupTitle:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.groupTitle:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.groupTitle:SetHeight(self.ROW_HEIGHT)
        row.groupTitle:Hide()

        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if self.itemType == "group" then
                UI:HideChoiceMenu()
                if button == "LeftButton" then
                    local collapsed = AddonBrowserCenter.DB.data.config.collapsedGroups
                    collapsed[self.groupKey] = not collapsed[self.groupKey]
                    UI:HideAddonContextMenu()
                    UI:RefreshAddonList()
                end
            elseif self.addonName then
                UI:HandleAddonRowSelection(self.addonName, button)
            end
        end)
        row.check:SetScript("OnClick", function(self)
            local parentRow = self:GetParent()
            if parentRow.addonName then
                UI:RequestToggleAddon(parentRow.addonName)
            end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.addonName then return end
            local item = AddonBrowserCenter.Registry:Get(self.addonName)
            if not item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(item.title, 1, 0.82, 0)
            if item.name ~= item.title then GameTooltip:AddLine(item.name, 0.65,0.75,0.85) end
            if item.notes ~= "" then GameTooltip:AddLine(item.notes, 1,1,1, true) end
            if item.author ~= "" then GameTooltip:AddDoubleLine("Author", item.author, 0.7,0.7,0.7, 1,1,1) end
            if item.version ~= "" then GameTooltip:AddDoubleLine("Version", item.version, 0.7,0.7,0.7, 1,1,1) end
            if item.interface ~= "" then GameTooltip:AddDoubleLine("Interface", item.interface, 0.7,0.7,0.7, 1,1,1) end
            local status = UI:GetAddonStatus(item)
            GameTooltip:AddDoubleLine("Status", status, 0.7,0.7,0.7, 1,1,1)
            GameTooltip:AddDoubleLine("Memory", AddonBrowserCenter:FormatMemory(item.memory), 0.7,0.7,0.7, 1,1,1)
            if AddonBrowserCenter.Registry:IsCPUProfilingEnabled() then
                GameTooltip:AddDoubleLine("CPU sample", string.format("%.2f ms/s", tonumber(item.cpu) or 0), 0.7,0.7,0.7, 1,1,1)
            end
            local folders = AddonBrowserCenter.Folders:GetAddonFolders(item.name)
            if #folders > 0 then GameTooltip:AddLine("Folders: " .. table.concat(folders, ", "), 0.65,0.85,1, true) end
            if (tonumber(item.firstSeen) or 0) > 0 then
                GameTooltip:AddDoubleLine("First seen by Addon Browser Center", AddonBrowserCenter:FormatDateTime(item.firstSeen), 0.7,0.7,0.7, 1,1,1)
            end
            if item.firstSeenVersion and item.firstSeenVersion ~= "" then GameTooltip:AddDoubleLine("First observed version", item.firstSeenVersion, 0.7,0.7,0.7, 1,1,1) end
            if (tonumber(item.lastVersionChangeAt) or 0) > 0 then
                GameTooltip:AddDoubleLine("Last version change", AddonBrowserCenter:FormatDateTime(item.lastVersionChangeAt), 0.7,0.7,0.7, 1,1,1)
                if item.previousVersion and item.previousVersion ~= "" then GameTooltip:AddDoubleLine("Previous version", item.previousVersion, 0.7,0.7,0.7, 1,1,1) end
            end
            GameTooltip:AddDoubleLine("Seen sessions", tostring(tonumber(item.seenSessions) or 0), 0.7,0.7,0.7, 1,1,1)
            if (tonumber(item.returnCount) or 0) > 0 then GameTooltip:AddDoubleLine("Returned after absence", tostring(item.returnCount), 0.7,0.7,0.7, 1,1,1) end
            if item.newThisSession then GameTooltip:AddLine("Newly detected this session", 0.35,0.85,1) end
            if item.updatedThisSession then GameTooltip:AddLine("Version changed this session", 0.35,0.85,1) end
            if item.returnedThisSession then GameTooltip:AddLine("Returned this session", 0.35,0.85,1) end
            if AddonBrowserCenter.State:IsPending(item.name) then
                GameTooltip:AddLine("Pending: " .. (AddonBrowserCenter.State:IsEnabled(item.name) and "enable" or "disable"), 1,0.72,0.20)
            end
            if AddonBrowserCenter.DB:IsProtected(item.name) then GameTooltip:AddLine("Protected from bulk disable/profile removal", 0.35,0.75,1) end
            if #item.dependencies > 0 then GameTooltip:AddLine("Dependencies: " .. table.concat(item.dependencies, ", "), 0.75,0.85,1, true) end
            if #item.missingDependencies > 0 then GameTooltip:AddLine("Missing: " .. table.concat(item.missingDependencies, ", "), 1,0.3,0.3, true) end
            local dependents = AddonBrowserCenter.Registry:GetDependents(item.name)
            if #dependents > 0 then GameTooltip:AddLine("Required by: " .. table.concat(dependents, ", "), 0.78,0.86,1, true) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: select  |  Ctrl-click: toggle", 0.65,0.72,0.80)
            GameTooltip:AddLine("Shift-click: range  |  Right-click: actions", 0.65,0.72,0.80)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        self.addonRows[i] = row
    end

    self:CreateAddonScrollBar(list)

    local inspector = self:CreatePanel(panel)
    self.inspectorPanel = inspector
    self.inspectorTitle = self:CreateLabel(inspector, "Addon details", "GameFontNormal", "LEFT")
    self.inspectorTitle:SetPoint("TOPLEFT", inspector, "TOPLEFT", 10, -10)
    self.inspectorTitle:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", -10, -10)

    self.inspectorBody = self:CreateLabel(inspector, "Select an addon.", "GameFontHighlightSmall", "LEFT")
    self.inspectorBody:SetPoint("TOPLEFT", self.inspectorTitle, "BOTTOMLEFT", 0, -10)
    self.inspectorBody:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -10, 46)
    self.inspectorBody:SetJustifyV("TOP")

    self.protectButton = self:CreateButton(inspector, "Protect", 116, 24)
    self.protectButton:SetPoint("BOTTOMLEFT", inspector, "BOTTOMLEFT", 10, 10)
    self.protectButton:SetScript("OnClick", function()
        local names = UI:GetSelectedAddonNames()
        if #names > 1 then
            local allProtected = true
            for _, name in ipairs(names) do
                if name ~= AddonBrowserCenter.NAME and not AddonBrowserCenter.DB:IsProtected(name) then allProtected = false break end
            end
            UI:SetSelectionProtected(not allProtected)
            return
        end
        local name = AddonBrowserCenter.DB.data.config.selectedAddon
        if not name or name == AddonBrowserCenter.NAME then return end
        AddonBrowserCenter.DB:SetProtected(name, not AddonBrowserCenter.DB:IsProtected(name))
        if AddonBrowserCenter.DB:IsProtected(name) then AddonBrowserCenter.State:Set(name, true, true) end
        UI:RefreshAll()
    end)

    self.refreshMemoryButton = self:CreateButton(inspector, "Refresh Memory", 124, 24)
    self.refreshMemoryButton:SetPoint("LEFT", self.protectButton, "RIGHT", 8, 0)
    self.refreshMemoryButton:SetScript("OnClick", function()
        AddonBrowserCenter.Registry:UpdateMemory()
        UI:RefreshAddonList()
        UI:RefreshInspector()
        UI:RefreshDiagnostics()
    end)
end

function UI:CreateAddonScrollBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    self.addonScrollBar = bar
    bar:SetWidth(16)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -30)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 6)

    local up = self:CreateButton(bar, "^", 16, 16)
    up:SetPoint("TOP", bar, "TOP", 0, 0)
    up:SetScript("OnClick", function() UI:SetAddonScrollOffset(UI.addonScrollOffset - 1) end)

    local down = self:CreateButton(bar, "v", 16, 16)
    down:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    down:SetScript("OnClick", function() UI:SetAddonScrollOffset(UI.addonScrollOffset + 1) end)

    local track = CreateFrame("Frame", nil, bar)
    self.addonScrollTrack = track
    track:SetPoint("TOP", up, "BOTTOM", 0, -2)
    track:SetPoint("BOTTOM", down, "TOP", 0, 2)
    track:SetWidth(12)
    track.bg = track:CreateTexture(nil, "BACKGROUND")
    track.bg:SetAllPoints(track)
    track.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    track:EnableMouse(true)

    local thumb = CreateFrame("Button", nil, track)
    self.addonScrollThumb = thumb
    thumb:SetWidth(12)
    thumb:SetHeight(30)
    thumb.bg = thumb:CreateTexture(nil, "ARTWORK")
    thumb.bg:SetAllPoints(thumb)
    thumb.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:EnableMouse(true)

    local function updateDrag()
        if not thumb.dragging then return end
        local _, cursorY = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        cursorY = cursorY / scale
        local top = track:GetTop()
        local bottom = track:GetBottom()
        if not top or not bottom then return end
        local travel = (top - bottom) - thumb:GetHeight()
        if travel <= 0 then return end
        local y = top - cursorY - thumb.dragOffset
        if y < 0 then y = 0 end
        if y > travel then y = travel end
        local maxOffset = UI:GetAddonMaxOffset()
        local offset = math.floor((y / travel) * maxOffset + 0.5)
        UI:SetAddonScrollOffset(offset)
    end

    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local _, cursorY = GetCursorPosition()
        cursorY = cursorY / UIParent:GetEffectiveScale()
        local top = self:GetTop() or cursorY
        self.dragOffset = top - cursorY
        self.dragging = true
        self:SetScript("OnUpdate", updateDrag)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)
    track:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local _, cursorY = GetCursorPosition()
        cursorY = cursorY / UIParent:GetEffectiveScale()
        local thumbTop = thumb:GetTop() or cursorY
        local thumbBottom = thumb:GetBottom() or cursorY
        local page = math.max(1, UI:GetVisibleAddonRows() - 1)
        if cursorY > thumbTop then
            UI:SetAddonScrollOffset(UI.addonScrollOffset - page)
        elseif cursorY < thumbBottom then
            UI:SetAddonScrollOffset(UI.addonScrollOffset + page)
        end
    end)
end

function UI:ShowProfileSortMenu()
    local cfg=AddonBrowserCenter.DB.data.config; local items={}
    local defs={{"name","Name"},{"count","Addon Count"},{"saved","Last Saved"},{"used","Last Used"}}
    for _,d in ipairs(defs) do local key,label=d[1],d[2]; items[#items+1]={label=label,checked=(cfg.profileSortKey or "name")==key,action=function() cfg.profileSortKey=key; UI.profileScrollOffset=0; UI:RefreshProfiles() end} end
    items[#items+1]={label="Ascending",checked=cfg.profileSortAscending~=false,action=function() cfg.profileSortAscending=true; UI:RefreshProfiles() end}
    items[#items+1]={label="Descending",checked=cfg.profileSortAscending==false,action=function() cfg.profileSortAscending=false; UI:RefreshProfiles() end}
    self:ShowChoiceMenu(self.profileSortButton,items,210)
end

function UI:CreateProfilesPanel(parent)
    local panel = self:CreatePanel(parent)
    self.profilesPanel = panel

    local top = CreateFrame("Frame", nil, panel)
    top:SetHeight(34)
    top:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -10)
    top:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -10)

    self.profileScopeButton = self:CreateButton(top, "Scope: Account", 132, 24)
    self.profileScopeButton:SetPoint("LEFT", top, "LEFT", 0, 0)
    self.profileScopeButton:SetScript("OnClick", function()
        local cfg = AddonBrowserCenter.DB.data.config
        cfg.profileScope = (cfg.profileScope == "account") and "character" or "account"
        cfg.selectedProfile = nil
        UI.profileScrollOffset = 0
        UI:RefreshProfiles()
    end)

    self.profileNameBox = self:CreateEditBox(top, 230, 24)
    self.profileNameBox:SetPoint("LEFT", self.profileScopeButton, "RIGHT", 8, 0)

    self.saveProfileButton = self:CreateButton(top, "Save Current", 112, 24)
    self.saveProfileButton:SetPoint("LEFT", self.profileNameBox, "RIGHT", 8, 0)
    self.saveProfileButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter:Trim(UI.profileNameBox:GetText())
        local scope = AddonBrowserCenter.DB.data.config.profileScope
        if name == "" then AddonBrowserCenter:Print("Enter a profile name") return end
        local existing = AddonBrowserCenter.Profiles:Get(name, scope)
        local function saveNow()
            local ok, err = AddonBrowserCenter.Profiles:Save(name, scope)
            if ok then
                AddonBrowserCenter.DB.data.config.selectedProfile = name
                AddonBrowserCenter:Print("Saved profile '" .. name .. "'.")
                UI:RefreshProfiles()
            else
                AddonBrowserCenter:Print(err)
            end
        end
        if existing then
            UI:Confirm("Replace the existing profile '" .. name .. "' with the current pending addon selection?", saveNow, "Replace", "Overwrite profile")
        else
            saveNow()
        end
    end)

    self.profileHint = self:CreateLabel(top, "Profiles save the addon selection currently shown here. Changes take effect after Apply.", "GameFontHighlightSmall", "RIGHT")
    self.profileHint:SetPoint("RIGHT", top, "RIGHT", 0, 0)
    self.profileHint:SetWidth(300)

    self.profileSearchBox = self:CreateEditBox(panel, 190, 24)
    self.profileSearchBox:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -4)
    self.profileSearchBox:SetScript("OnTextChanged", function(self)
        AddonBrowserCenter.DB.data.config.profileSearch = self:GetText() or ""
        UI.profileScrollOffset = 0
        UI:RefreshProfiles()
    end)
    self.profileSortButton = self:CreateButton(panel, "Sort: Name", 126, 24)
    self.profileSortButton:SetPoint("LEFT", self.profileSearchBox, "RIGHT", 8, 0)
    self.profileSortButton:SetScript("OnClick", function() UI:ShowProfileSortMenu() end)

    local list = self:CreatePanel(panel)
    self.profileListPanel = list
    list:SetWidth(300)
    list:SetPoint("TOPLEFT", self.profileSearchBox, "BOTTOMLEFT", 0, -8)
    list:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 10)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        UI:SetProfileScrollOffset(UI.profileScrollOffset - delta * 2)
    end)

    self.profileRows = {}
    for i = 1, self.MAX_PROFILE_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.text = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.text:SetPoint("LEFT", row, "LEFT", 7, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -45, 0)
        row.count = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.count:SetPoint("RIGHT", row, "RIGHT", -7, 0)
        row.count:SetWidth(38)
        row:SetScript("OnClick", function(self)
            AddonBrowserCenter.DB.data.config.selectedProfile = self.profileName
            UI.profileNameBox:SetText(self.profileName or "")
            UI:RefreshProfileRows()
            UI:RefreshProfileDetails()
        end)
        self.profileRows[i] = row
    end

    local detail = self:CreatePanel(panel)
    self.profileDetailPanel = detail
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    detail:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -52)
    detail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)

    self.profileTitle = self:CreateLabel(detail, "Select a profile", "GameFontNormalLarge", "LEFT")
    self.profileTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -14)
    self.profileTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)

    self.profileNoteBox = self:CreateEditBox(detail, 210, 24)
    self.profileNoteBox:SetPoint("TOPLEFT", self.profileTitle, "BOTTOMLEFT", 0, -8)
    self.profileSaveNoteButton = self:CreateButton(detail, "Save Note", 78, 24)
    self.profileSaveNoteButton:SetPoint("LEFT", self.profileNoteBox, "RIGHT", 8, 0)
    self.profileSaveNoteButton:SetScript("OnClick", function()
        local cfg=AddonBrowserCenter.DB.data.config; if not cfg.selectedProfile then return end
        AddonBrowserCenter.Profiles:SetNote(cfg.selectedProfile,cfg.profileScope,UI.profileNoteBox:GetText() or ""); UI:RefreshProfileDetails()
    end)
    self.profileDepsButton = self:CreateButton(detail, "Dependencies: On", 128, 24)
    self.profileDepsButton:SetPoint("LEFT", self.profileSaveNoteButton, "RIGHT", 8, 0)
    self.profileDepsButton:SetScript("OnClick", function()
        local cfg=AddonBrowserCenter.DB.data.config; local p=cfg.selectedProfile and AddonBrowserCenter.Profiles:Get(cfg.selectedProfile,cfg.profileScope); if not p then return end
        AddonBrowserCenter.Profiles:SetIncludeDependencies(cfg.selectedProfile,cfg.profileScope,p.includeDependencies==false); UI:RefreshProfileDetails()
    end)

    self.profileDetails = self:CreateLabel(detail, "", "GameFontHighlightSmall", "LEFT")
    self.profileDetails:SetPoint("TOPLEFT", self.profileNoteBox, "BOTTOMLEFT", 0, -10)
    self.profileDetails:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)
    self.profileDetails:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -14, 84)
    self.profileDetails:SetJustifyV("TOP")

    self.profileReplaceButton = self:CreateButton(detail, "Use Profile", 110, 26)
    self.profileReplaceButton:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 46)
    self.profileReplaceButton:SetScript("OnClick", function() UI:StageSelectedProfile("replace") end)

    self.profileAddButton = self:CreateButton(detail, "Add Profile", 100, 26)
    self.profileAddButton:SetPoint("LEFT", self.profileReplaceButton, "RIGHT", 8, 0)
    self.profileAddButton:SetScript("OnClick", function() UI:StageSelectedProfile("add") end)

    self.profileDisableButton = self:CreateButton(detail, "Disable Profile Addons", 140, 26)
    self.profileDisableButton:SetPoint("LEFT", self.profileAddButton, "RIGHT", 8, 0)
    self.profileDisableButton:SetScript("OnClick", function() UI:StageSelectedProfile("disable") end)

    self.profileRenameButton = self:CreateButton(detail, "Rename", 82, 26)
    self.profileRenameButton:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 12)
    self.profileRenameButton:SetScript("OnClick", function()
        local oldName = AddonBrowserCenter.DB.data.config.selectedProfile
        if not oldName then return end
        local newName = UI.profileNameBox:GetText()
        local scope = AddonBrowserCenter.DB.data.config.profileScope
        local ok, err = AddonBrowserCenter.Profiles:Rename(oldName, newName, scope)
        if ok then
            AddonBrowserCenter.DB.data.config.selectedProfile = AddonBrowserCenter:Trim(newName)
            UI:RefreshProfiles()
        else
            AddonBrowserCenter:Print(err)
        end
    end)

    self.profileDuplicateButton = self:CreateButton(detail, "Duplicate", 88, 26)
    self.profileDuplicateButton:SetPoint("LEFT", self.profileRenameButton, "RIGHT", 8, 0)
    self.profileDuplicateButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedProfile
        if not name then return end
        local scope = AddonBrowserCenter.DB.data.config.profileScope
        local newName = AddonBrowserCenter:Trim(UI.profileNameBox:GetText())
        if newName == "" or newName == name then
            local base, n = name .. " Copy", 1
            newName = base
            while AddonBrowserCenter.Profiles:Get(newName, scope) do
                n = n + 1
                newName = base .. " " .. n
            end
        end
        local ok, err = AddonBrowserCenter.Profiles:Duplicate(name, newName, scope)
        if ok then
            AddonBrowserCenter.DB.data.config.selectedProfile = newName
            UI.profileNameBox:SetText(newName)
            AddonBrowserCenter:Print("Duplicated profile as '" .. newName .. "'.")
            UI:RefreshProfiles()
        else
            AddonBrowserCenter:Print(err)
        end
    end)

    self.profileCopyScopeButton = self:CreateButton(detail, "Copy Scope", 94, 26)
    self.profileCopyScopeButton:SetPoint("LEFT", self.profileDuplicateButton, "RIGHT", 8, 0)
    self.profileCopyScopeButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedProfile
        if not name then return end
        local fromScope = AddonBrowserCenter.DB.data.config.profileScope
        local toScope = fromScope == "account" and "character" or "account"
        local newName = name
        if AddonBrowserCenter.Profiles:Get(newName, toScope) then
            local base, n = name .. " Copy", 1
            newName = base
            while AddonBrowserCenter.Profiles:Get(newName, toScope) do
                n = n + 1
                newName = base .. " " .. n
            end
        end
        local ok, err = AddonBrowserCenter.Profiles:CopyToScope(name, fromScope, toScope, newName)
        if ok then
            AddonBrowserCenter:Print("Copied profile to " .. (toScope == "account" and "Account" or "Character") .. " scope as '" .. newName .. "'.")
        else
            AddonBrowserCenter:Print(err)
        end
    end)

    self.profileDeleteButton = self:CreateButton(detail, "Delete", 78, 26)
    self.profileDeleteButton.danger = true
    self.profileDeleteButton:SetPoint("LEFT", self.profileCopyScopeButton, "RIGHT", 8, 0)
    self.profileDeleteButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedProfile
        if not name then return end
        local scope = AddonBrowserCenter.DB.data.config.profileScope
        UI:Confirm("Delete profile '" .. name .. "'? This cannot be undone.", function()
            local ok, err = AddonBrowserCenter.Profiles:Delete(name, scope)
            if ok then
                AddonBrowserCenter.DB.data.config.selectedProfile = nil
                UI.profileNameBox:SetText("")
                AddonBrowserCenter:Print("Deleted profile '" .. name .. "'.")
                UI:RefreshProfiles()
            else
                AddonBrowserCenter:Print(err)
            end
        end, "Delete", "Delete profile")
    end)
end


function UI:GetMigrationConflictLabel(policy)
    if policy == "skip" then return "Skip Existing" end
    if policy == "replace" then return "Replace Existing" end
    return "Keep Both"
end

function UI:GetMigrationSelectedTokens()
    local result = {}
    for _, item in ipairs(self.migrationItems or {}) do
        if item and self.migrationSelected[item.token] then result[#result + 1] = item.token end
    end
    return result
end

function UI:ShowMigrationScopeMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {
        { label = "Account Profiles", checked = cfg.importScope == "account", action = function()
            cfg.importScope = "account"
            UI:RefreshMigration()
        end },
        { label = "Character Profiles", checked = cfg.importScope == "character", action = function()
            cfg.importScope = "character"
            UI:RefreshMigration()
        end },
    }
    self:ShowChoiceMenu(self.migrationScopeButton, items, 210)
end

function UI:ShowMigrationConflictMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {
        { label = "Keep Both", checked = cfg.importConflictPolicy == "keep_both", action = function()
            cfg.importConflictPolicy = "keep_both"
            UI:RefreshMigration()
        end },
        { label = "Skip Existing", checked = cfg.importConflictPolicy == "skip", action = function()
            cfg.importConflictPolicy = "skip"
            UI:RefreshMigration()
        end },
        { label = "Replace Existing", checked = cfg.importConflictPolicy == "replace", action = function()
            cfg.importConflictPolicy = "replace"
            UI:RefreshMigration()
        end },
    }
    self:ShowChoiceMenu(self.migrationConflictButton, items, 220)
end

function UI:CreateMigrationPanel(parent)
    local panel = self:CreatePanel(parent)
    self.migrationPanel = panel

    self.migrationTitle = self:CreateLabel(panel, "Migration / Import", "GameFontNormalLarge", "LEFT")
    self.migrationTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.migrationSubtitle = self:CreateLabel(panel, "Import saved addon sets from supported managers into Addon Browser Center profiles. Source data is read-only and is never modified.", "GameFontHighlightSmall", "LEFT")
    self.migrationSubtitle:SetPoint("TOPLEFT", self.migrationTitle, "BOTTOMLEFT", 0, -8)
    self.migrationSubtitle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -42)
    self.migrationSubtitle:SetJustifyV("TOP")

    local controls = CreateFrame("Frame", nil, panel)
    self.migrationControls = controls
    controls:SetHeight(30)
    controls:SetPoint("TOPLEFT", self.migrationSubtitle, "BOTTOMLEFT", 0, -12)
    controls:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -82)

    self.migrationSourceButton = self:CreateButton(controls, "Source: ACP", 124, 26)
    self.migrationSourceButton:SetPoint("LEFT", controls, "LEFT", 0, 0)
    self.migrationSourceButton:SetScript("OnClick", function()
        AddonBrowserCenter:Print("ACP is the supported migration source in v1.07.000. Additional importers can be added without changing the profile database.")
    end)

    self.migrationScopeButton = self:CreateButton(controls, "To: Account", 132, 26)
    self.migrationScopeButton:SetPoint("LEFT", self.migrationSourceButton, "RIGHT", 8, 0)
    self.migrationScopeButton:SetScript("OnClick", function() UI:ShowMigrationScopeMenu() end)

    self.migrationConflictButton = self:CreateButton(controls, "Conflicts: Keep Both", 166, 26)
    self.migrationConflictButton:SetPoint("LEFT", self.migrationScopeButton, "RIGHT", 8, 0)
    self.migrationConflictButton:SetScript("OnClick", function() UI:ShowMigrationConflictMenu() end)

    self.migrationProtectedButton = self:CreateButton(controls, "Protected: Import", 144, 26)
    self.migrationProtectedButton:SetPoint("LEFT", self.migrationConflictButton, "RIGHT", 8, 0)
    self.migrationProtectedButton:SetScript("OnClick", function()
        local cfg = AddonBrowserCenter.DB.data.config
        cfg.importProtected = not (cfg.importProtected == true)
        UI:RefreshMigration()
    end)

    local list = self:CreatePanel(panel)
    self.migrationListPanel = list
    list:SetWidth(390)
    list:SetPoint("TOPLEFT", controls, "BOTTOMLEFT", 0, -10)
    list:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 48)

    self.migrationRows = {}
    for i = 1, self.MAX_MIGRATION_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(self.MIGRATION_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - ((i - 1) * self.MIGRATION_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - ((i - 1) * self.MIGRATION_ROW_HEIGHT))
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.check = self:CreateLabel(row, "[ ]", "GameFontNormalSmall", "LEFT")
        row.check:SetPoint("LEFT", row, "LEFT", 7, 0)
        row.check:SetWidth(24)
        row.nameText = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.nameText:SetPoint("LEFT", row.check, "RIGHT", 3, 0)
        row.nameText:SetPoint("RIGHT", row, "RIGHT", -112, 0)
        row.countText = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.countText:SetPoint("RIGHT", row, "RIGHT", -7, 0)
        row.countText:SetWidth(100)
        row:SetScript("OnClick", function(self)
            if not self.setToken then return end
            UI.migrationSelected[self.setToken] = not UI.migrationSelected[self.setToken]
            UI:RefreshMigrationRows()
            UI:RefreshMigrationDetails()
        end)
        self.migrationRows[i] = row
    end

    self.migrationSelectAll = self:CreateButton(panel, "Select All", 88, 26)
    self.migrationSelectAll:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 14)
    self.migrationSelectAll:SetScript("OnClick", function()
        for _, item in ipairs(UI.migrationItems or {}) do UI.migrationSelected[item.token] = true end
        UI.migrationSelectionInitialized = true
        UI:RefreshMigrationRows()
        UI:RefreshMigrationDetails()
    end)

    self.migrationSelectNone = self:CreateButton(panel, "Select None", 92, 26)
    self.migrationSelectNone:SetPoint("LEFT", self.migrationSelectAll, "RIGHT", 8, 0)
    self.migrationSelectNone:SetScript("OnClick", function()
        UI.migrationSelected = {}
        UI.migrationSelectionInitialized = true
        UI:RefreshMigrationRows()
        UI:RefreshMigrationDetails()
    end)

    local detail = self:CreatePanel(panel)
    self.migrationDetailPanel = detail
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    detail:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -122)
    detail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 48)

    self.migrationStatusTitle = self:CreateLabel(detail, "ACP Migration", "GameFontNormalLarge", "LEFT")
    self.migrationStatusTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -14)
    self.migrationStatusTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)

    self.migrationStatus = self:CreateLabel(detail, "", "GameFontHighlightSmall", "LEFT")
    self.migrationStatus:SetPoint("TOPLEFT", self.migrationStatusTitle, "BOTTOMLEFT", 0, -10)
    self.migrationStatus:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -44)
    self.migrationStatus:SetJustifyV("TOP")

    self.migrationEnableACPButton = self:CreateButton(detail, "Enable ACP + Reload", 150, 26)
    self.migrationEnableACPButton:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 14)
    self.migrationEnableACPButton:SetScript("OnClick", function()
        UI:Confirm("ACP is installed but its SavedVariables are not available in this session. Enable ACP and reload once so Addon Browser Center can read ACP_Data? You can disable ACP again after importing.", function()
            local ok, err = AddonBrowserCenter.Migration:EnableACPForImport()
            if not ok then AddonBrowserCenter:Print(err) return end
            ReloadUI()
        end, "Enable + Reload", "Prepare ACP Import")
    end)

    self.migrationImportButton = self:CreateButton(detail, "Import Selected", 130, 26)
    self.migrationImportButton:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -14, 14)
    self.migrationImportButton:SetScript("OnClick", function()
        local cfg = AddonBrowserCenter.DB.data.config
        local tokens = UI:GetMigrationSelectedTokens()
        if #tokens == 0 then AddonBrowserCenter:Print("Select at least one ACP set to import.") return end
        local preview = AddonBrowserCenter.Migration:PreviewACPImport(tokens, cfg.importScope, cfg.importConflictPolicy)
        local scopeLabel = cfg.importScope == "character" and "Character" or "Account"
        local bits = {"Import " .. tostring(preview.import) .. " profile(s) into " .. scopeLabel .. " scope?"}
        if preview.renamed > 0 then bits[#bits + 1] = tostring(preview.renamed) .. " name conflict(s) will be kept as separate ACP copies." end
        if preview.skip > 0 then bits[#bits + 1] = tostring(preview.skip) .. " existing profile(s) will be skipped." end
        if preview.replace > 0 then bits[#bits + 1] = tostring(preview.replace) .. " existing profile(s) will be replaced." end
        if preview.missingAddons > 0 then bits[#bits + 1] = tostring(preview.missingAddons) .. " addon reference(s) are currently not installed; their names will still be preserved in the imported profiles." end
        if cfg.importProtected then bits[#bits + 1] = "ACP protected-addon choices will also be imported." end
        UI:Confirm(table.concat(bits, "\n"), function()
            local ok, result = AddonBrowserCenter.Migration:ImportACP(tokens, cfg.importScope, cfg.importConflictPolicy, cfg.importProtected)
            if not ok then AddonBrowserCenter:Print(result) return end
            AddonBrowserCenter:Print("ACP import complete: " .. tostring(result.imported) .. " profile(s) imported, " .. tostring(result.skipped) .. " skipped, " .. tostring(result.protectedImported) .. " protected addon(s) copied.")
            UI:RefreshProfiles()
            UI:RefreshMigration()
            UI:RefreshDiagnostics()
        end, cfg.importConflictPolicy == "replace" and "Replace & Import" or "Import", "Import ACP Sets")
    end)
end

function UI:RefreshMigrationRows()
    if not self.migrationRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    for i, row in ipairs(self.migrationRows) do
        local item = self.migrationItems and self.migrationItems[i]
        if item then
            row.setToken = item.token
            local selected = self.migrationSelected[item.token] == true
            row.check:SetText(selected and "[x]" or "[ ]")
            row.nameText:SetText(item.name or "Unnamed Set")
            local counts = tostring(item.count or 0) .. " addons"
            if (item.missingCount or 0) > 0 then counts = counts .. " / " .. tostring(item.missingCount) .. " missing" end
            row.countText:SetText(counts)
            row.bg:SetVertexColor(unpackColor(selected and t.select or t.panel2))
            setTextColor(row.check, selected and t.accent or t.muted)
            setTextColor(row.nameText, t.text)
            setTextColor(row.countText, (item.missingCount or 0) > 0 and t.warn or t.muted)
            row:Show()
        else
            row.setToken = nil
            row:Hide()
        end
    end
end

function UI:RefreshMigrationDetails()
    if not self.migrationStatus then return end
    local status = AddonBrowserCenter.Migration:GetACPStatus()
    local cfg = AddonBrowserCenter.DB.data.config
    local selected = self:GetMigrationSelectedTokens()
    local lines = {}

    if not status.installed then
        lines[#lines + 1] = "ACP was not detected in the installed addon list."
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Install/restore ACP if you need to migrate its saved sets, then reload the game."
    elseif not status.dataAvailable then
        lines[#lines + 1] = "ACP is installed, but ACP_Data is not loaded in this session."
        lines[#lines + 1] = ""
        lines[#lines + 1] = "WoW addons cannot read another addon's SavedVariables file directly. Enable ACP for one reload, return here, import the data, then disable ACP again if you no longer need it."
    else
        lines[#lines + 1] = "ACP data is available. Found " .. tostring(status.setCount) .. " saved set(s)."
        lines[#lines + 1] = tostring(#selected) .. " set(s) selected for import."
        if status.protectedCount > 0 then lines[#lines + 1] = tostring(status.protectedCount) .. " ACP protected-addon entr" .. (status.protectedCount == 1 and "y" or "ies") .. " available." end
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Destination: " .. (cfg.importScope == "character" and "Character profiles" or "Account profiles")
        lines[#lines + 1] = "Name conflicts: " .. self:GetMigrationConflictLabel(cfg.importConflictPolicy)
        lines[#lines + 1] = "Protected addons: " .. (cfg.importProtected and "Import" or "Do not import")
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Missing addons are preserved by internal addon name so the profile remains useful if those addons return later."
        lines[#lines + 1] = "ACP's runtime Default set is not stored in ACP_Data, so it cannot be recovered as a named saved set. Numeric and class/custom sets stored in ACP_Data.AddonSet are importable."
    end

    local history = AddonBrowserCenter.Migration:GetHistory()
    if #history > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Recent imports:"
        for i = #history, math.max(1, #history - 2), -1 do
            local h = history[i]
            lines[#lines + 1] = "- " .. AddonBrowserCenter:FormatDateTime(h.importedAt) .. ": " .. tostring(h.imported or 0) .. " imported to " .. (h.scope == "character" and "Character" or "Account")
        end
    end

    self.migrationStatus:SetText(table.concat(lines, "\n"))
    if status.installed and not status.dataAvailable then self.migrationEnableACPButton:Show() else self.migrationEnableACPButton:Hide() end
    if status.dataAvailable and status.setCount > 0 then self.migrationImportButton:Show() else self.migrationImportButton:Hide() end
    self.migrationImportButton.active = status.dataAvailable and #selected > 0
    self:StyleButton(self.migrationImportButton)
end

function UI:RefreshMigration()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("migration") then return end
    if not self.migrationPanel then return end
    local cfg = AddonBrowserCenter.DB.data.config
    self.migrationItems = AddonBrowserCenter.Migration:GetACPSets()

    local signatureParts = {}
    for _, item in ipairs(self.migrationItems) do signatureParts[#signatureParts + 1] = item.token end
    local signature = table.concat(signatureParts, "|")
    if signature ~= self.migrationSetSignature then
        self.migrationSetSignature = signature
        self.migrationSelected = {}
        for _, item in ipairs(self.migrationItems) do self.migrationSelected[item.token] = true end
        self.migrationSelectionInitialized = true
    end

    self.migrationScopeButton.label:SetText("To: " .. (cfg.importScope == "character" and "Character" or "Account"))
    self.migrationConflictButton.label:SetText("Conflicts: " .. self:GetMigrationConflictLabel(cfg.importConflictPolicy))
    self.migrationProtectedButton.label:SetText("Protected: " .. (cfg.importProtected and "Import" or "Ignore"))
    self.migrationProtectedButton.active = cfg.importProtected and true or false
    self:StyleButton(self.migrationScopeButton)
    self:StyleButton(self.migrationConflictButton)
    self:StyleButton(self.migrationProtectedButton)
    self:RefreshMigrationRows()
    self:RefreshMigrationDetails()
end

function UI:GetDependentDisablePolicyDefinitions()
    return {
        { key = "warn", label = "Warn + Ask", description = "Show the full enabled dependent impact and let you explicitly continue." },
        { key = "include", label = "Include Dependents", description = "Automatically add enabled recursive dependents to the same pending disable batch." },
        { key = "block", label = "Block", description = "Refuse a disable while enabled dependents would be left behind." },
    }
end

function UI:ShowDependentDisablePolicyMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {{ label = "DEPENDENT DISABLE POLICY", header = true }}
    for _, def in ipairs(self:GetDependentDisablePolicyDefinitions()) do
        local key = def.key
        items[#items + 1] = {
            label = def.label,
            checked = self:GetDependentDisablePolicy() == key,
            action = function()
                cfg.dependentDisablePolicy = key
                UI:RefreshDependencies()
            end,
        }
    end
    self:ShowChoiceMenu(self.depPolicyButton, items, 230)
end

function UI:GetDependencyChildren(name, direction, dependentCache)
    if direction == "dependents" then
        dependentCache = dependentCache or {}
        if not dependentCache[name] then dependentCache[name] = AddonBrowserCenter.Registry:GetDependents(name) end
        return dependentCache[name]
    end
    local item = AddonBrowserCenter.Registry:Get(name)
    return item and item.dependencies or {}
end

function UI:AppendDependencyBranch(target, parentName, direction, depth, expanded, path, dependentCache)
    local children = self:GetDependencyChildren(parentName, direction, dependentCache)
    for _, childName in ipairs(children or {}) do
        local child = AddonBrowserCenter.Registry:Get(childName)
        local cycle = path[childName] == true
        local grandChildren = child and self:GetDependencyChildren(childName, direction, dependentCache) or {}
        local hasChildren = not cycle and child and #grandChildren > 0
        local isExpanded = hasChildren and expanded[childName] == true
        target[#target + 1] = {
            type = "node",
            direction = direction,
            name = childName,
            title = child and child.title or childName,
            depth = depth,
            missing = child == nil,
            cycle = cycle,
            hasChildren = hasChildren and true or false,
            expanded = isExpanded and true or false,
        }
        if isExpanded then
            path[childName] = true
            self:AppendDependencyBranch(target, childName, direction, depth + 1, expanded, path, dependentCache)
            path[childName] = nil
        end
    end
end

function UI:BuildDependencyTreeItems(rootName)
    local result = {}
    local item = rootName and AddonBrowserCenter.Registry:Get(rootName)
    if not item then return result end
    local dependentCache = {}

    result[#result + 1] = { type = "section", label = "REQUIRED DEPENDENCIES", count = #item.dependencies }
    if #item.dependencies == 0 then
        result[#result + 1] = { type = "empty", label = "(none)" }
    else
        self:AppendDependencyBranch(result, rootName, "required", 0, self.depExpandedRequired, {[rootName]=true}, dependentCache)
    end

    result[#result + 1] = { type = "section", label = "OPTIONAL DEPENDENCIES", count = #item.optionalDependencies }
    if #item.optionalDependencies == 0 then
        result[#result + 1] = { type = "empty", label = "(none)" }
    else
        for _, optionalName in ipairs(item.optionalDependencies) do
            local optionalItem = AddonBrowserCenter.Registry:Get(optionalName)
            result[#result + 1] = {
                type = "node", direction = "optional", name = optionalName,
                title = optionalItem and optionalItem.title or optionalName,
                depth = 0, missing = optionalItem == nil, cycle = false, hasChildren = false, expanded = false,
            }
        end
    end

    local directDependents = AddonBrowserCenter.Registry:GetDependents(rootName)
    result[#result + 1] = { type = "section", label = "REQUIRED BY", count = #directDependents }
    if #directDependents == 0 then
        result[#result + 1] = { type = "empty", label = "(none)" }
    else
        self:AppendDependencyBranch(result, rootName, "dependents", 0, self.depExpandedDependents, {[rootName]=true}, dependentCache)
    end
    return result
end

function UI:MarkDependencyTreeExpanded(rootName, direction, expandedMap, seen, dependentCache)
    seen = seen or {}
    dependentCache = dependentCache or {}
    if seen[rootName] then return end
    seen[rootName] = true
    for _, childName in ipairs(self:GetDependencyChildren(rootName, direction, dependentCache) or {}) do
        local child = AddonBrowserCenter.Registry:Get(childName)
        if child then
            local grandchildren = self:GetDependencyChildren(childName, direction, dependentCache)
            if #grandchildren > 0 then expandedMap[childName] = true end
            self:MarkDependencyTreeExpanded(childName, direction, expandedMap, seen, dependentCache)
        end
    end
end

function UI:ExpandAllDependencyTrees()
    local root = AddonBrowserCenter.DB.data.config.selectedAddon
    if not root or not AddonBrowserCenter.Registry:Get(root) then return end
    self.depExpandedRequired = {}
    self.depExpandedDependents = {}
    self:MarkDependencyTreeExpanded(root, "required", self.depExpandedRequired)
    self:MarkDependencyTreeExpanded(root, "dependents", self.depExpandedDependents)
    self.depScrollOffset = 0
    self:RefreshDependencies()
end

function UI:CollapseAllDependencyTrees()
    self.depExpandedRequired = {}
    self.depExpandedDependents = {}
    self.depScrollOffset = 0
    self:RefreshDependencies()
end

function UI:GetVisibleDependencyRows()
    if not self.depTreeListPanel then return 1 end
    local h = (self.depTreeListPanel:GetHeight() or 0) - 12
    local count = math.floor(h / self.DEP_ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_DEP_ROWS then count = self.MAX_DEP_ROWS end
    return count
end

function UI:SetDependencyScrollOffset(offset)
    local visible = self:GetVisibleDependencyRows()
    local maxOffset = math.max(0, #(self.depTreeItems or {}) - visible)
    offset = math.max(0, math.min(maxOffset, tonumber(offset) or 0))
    self.depScrollOffset = offset
    self:RefreshDependencyTreeRows()
end

function UI:InspectDependencyNode(name)
    if not name or not AddonBrowserCenter.Registry:Get(name) then return end
    AddonBrowserCenter.DB.data.config.selectedAddon = name
    self:SelectOnly(name, false)
    self.depScrollOffset = 0
    self:RefreshDependencies()
    self:RefreshAddonRows()
    self:RefreshInspector()
end

function UI:RefreshDependencyTreeRows()
    if not self.depTreeRows then return end
    local visible = self:GetVisibleDependencyRows()
    local maxOffset = math.max(0, #(self.depTreeItems or {}) - visible)
    self.depScrollOffset = math.max(0, math.min(maxOffset, tonumber(self.depScrollOffset) or 0))
    local t = AddonBrowserCenter.Themes:GetCurrent()

    for i, row in ipairs(self.depTreeRows) do
        local data = (i <= visible) and self.depTreeItems[self.depScrollOffset + i] or nil
        row.data = data
        if data then
            row:Show()
            if data.type == "section" then
                row.text:SetText(data.label .. " (" .. tostring(data.count or 0) .. ")")
                row.state:SetText("")
                row.bg:SetVertexColor(unpackColor(t.panel2))
                setTextColor(row.text, t.accent)
                row:EnableMouse(false)
            elseif data.type == "empty" then
                row.text:SetText("    " .. tostring(data.label or "(none)"))
                row.state:SetText("")
                row.bg:SetVertexColor(unpackColor(t.panel))
                setTextColor(row.text, t.disabled)
                row:EnableMouse(false)
            else
                local prefix = string.rep("    ", tonumber(data.depth) or 0)
                local marker = data.cycle and "[cycle] " or (data.hasChildren and (data.expanded and "[-] " or "[+] ") or "    ")
                row.text:SetText(prefix .. marker .. tostring(data.title or data.name) .. " (" .. tostring(data.name or "") .. ")")
                local installed = AddonBrowserCenter.Registry:Get(data.name)
                local stateText
                if data.missing then stateText = "Missing"
                elseif data.direction == "optional" then stateText = AddonBrowserCenter.State:IsEnabled(data.name) and "Optional / Enabled" or "Optional / Disabled"
                elseif installed.loaded then stateText = "Loaded"
                elseif AddonBrowserCenter.State:IsEnabled(data.name) then stateText = "Enabled"
                else stateText = "Disabled" end
                row.state:SetText(stateText)
                if row.hover then row.bg:SetVertexColor(unpackColor(t.select)) else row.bg:SetVertexColor(unpackColor(t.panel)) end
                setTextColor(row.text, data.missing and t.bad or t.text)
                setTextColor(row.state, data.missing and t.bad or (AddonBrowserCenter.State:IsEnabled(data.name) and t.accent or t.muted))
                row:EnableMouse(true)
            end
        else
            row:Hide()
        end
    end
end

function UI:CreateDependenciesPanel(parent)
    local panel = self:CreatePanel(parent)
    self.dependenciesPanel = panel

    self.depTitle = self:CreateLabel(panel, "Dependency Inspector", "GameFontNormalLarge", "LEFT")
    self.depTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.depHint = self:CreateLabel(panel, "Expandable required / required-by trees. Left-click [+] rows to expand; right-click an installed row to inspect it.", "GameFontHighlightSmall", "LEFT")
    self.depHint:SetPoint("TOPLEFT", self.depTitle, "BOTTOMLEFT", 0, -8)
    self.depHint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -16)

    self.depSummary = self:CreateLabel(panel, "", "GameFontHighlightSmall", "LEFT")
    self.depSummary:SetPoint("TOPLEFT", self.depHint, "BOTTOMLEFT", 0, -8)
    self.depSummary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -8)
    self.depSummary:SetHeight(34)
    self.depSummary:SetJustifyV("TOP")

    self.depPolicyButton = self:CreateButton(panel, "Dependent Disable: Warn", 176, 24)
    self.depPolicyButton:SetPoint("TOPLEFT", self.depSummary, "BOTTOMLEFT", 0, -6)
    self.depPolicyButton:SetScript("OnClick", function() UI:ShowDependentDisablePolicyMenu() end)
    self:AddDropdownTooltip(self.depPolicyButton, "Dependent Disable Policy", "Warn + Ask is the safe default. Include Dependents stages recursive enabled dependents too. Block refuses a disable that would leave enabled dependents behind.")

    self.depExpandAllButton = self:CreateButton(panel, "Expand All", 86, 24)
    self.depExpandAllButton:SetPoint("LEFT", self.depPolicyButton, "RIGHT", 8, 0)
    self.depExpandAllButton:SetScript("OnClick", function() UI:ExpandAllDependencyTrees() end)

    self.depCollapseAllButton = self:CreateButton(panel, "Collapse All", 90, 24)
    self.depCollapseAllButton:SetPoint("LEFT", self.depExpandAllButton, "RIGHT", 8, 0)
    self.depCollapseAllButton:SetScript("OnClick", function() UI:CollapseAllDependencyTrees() end)

    local list = self:CreatePanel(panel)
    self.depTreeListPanel = list
    list:SetPoint("TOPLEFT", self.depPolicyButton, "BOTTOMLEFT", 0, -8)
    list:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -8)
    list:SetPoint("BOTTOM", panel, "BOTTOM", 0, 56)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) UI:SetDependencyScrollOffset((UI.depScrollOffset or 0) - (delta or 0) * 2) end)

    self.depTreeRows = {}
    for i = 1, self.MAX_DEP_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(self.DEP_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - ((i - 1) * self.DEP_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - ((i - 1) * self.DEP_ROW_HEIGHT))
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.text = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.text:SetPoint("LEFT", row, "LEFT", 7, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -150, 0)
        row.state = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.state:SetPoint("RIGHT", row, "RIGHT", -7, 0)
        row.state:SetWidth(138)
        row:SetScript("OnClick", function(self, button)
            local data = self.data
            if not data or data.type ~= "node" or data.missing then return end
            if button == "RightButton" then
                UI:InspectDependencyNode(data.name)
                return
            end
            if data.hasChildren then
                local expanded = data.direction == "dependents" and UI.depExpandedDependents or UI.depExpandedRequired
                if expanded[data.name] then expanded[data.name] = nil else expanded[data.name] = true end
                UI:RefreshDependencies()
            else
                UI:InspectDependencyNode(data.name)
            end
        end)
        row:SetScript("OnEnter", function(self)
            self.hover = true
            UI:RefreshDependencyTreeRows()
            local data = self.data
            if data and data.type == "node" then
                local tooltip = UI:BeginPrivateTooltip(self, "ANCHOR_RIGHT")
                tooltip:SetText(tostring(data.title or data.name))
                tooltip:AddLine(tostring(data.name or ""), 0.72, 0.82, 1, true)
                if data.missing then tooltip:AddLine("Required dependency is not installed.", 1, 0.3, 0.3, true)
                elseif data.hasChildren then tooltip:AddLine("Left-click to expand/collapse. Right-click to inspect this addon.", 1, 1, 1, true)
                else tooltip:AddLine("Click to inspect this addon.", 1, 1, 1, true) end
                tooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(self) self.hover = false; UI:HidePrivateTooltip(); UI:RefreshDependencyTreeRows() end)
        self.depTreeRows[i] = row
    end

    self.depEnableButton = self:CreateButton(panel, "Enable Required", 118, 26)
    self.depEnableButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 16)
    self.depEnableButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedAddon
        if not name then AddonBrowserCenter:Print("Select an addon first.") return end
        AddonBrowserCenter.State:Set(name, true, true)
        UI:RefreshAll()
    end)

    self.depSelectRequiredButton = self:CreateButton(panel, "Select Required", 118, 26)
    self.depSelectRequiredButton:SetPoint("LEFT", self.depEnableButton, "RIGHT", 8, 0)
    self.depSelectRequiredButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedAddon
        if not name then AddonBrowserCenter:Print("Select an addon first.") return end
        UI:SelectAddonNames(AddonBrowserCenter.Registry:GetRecursiveDependencies(name))
        UI:SetTab("addons")
    end)

    self.depSelectDependentsButton = self:CreateButton(panel, "Select Required By", 130, 26)
    self.depSelectDependentsButton:SetPoint("LEFT", self.depSelectRequiredButton, "RIGHT", 8, 0)
    self.depSelectDependentsButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedAddon
        if not name then AddonBrowserCenter:Print("Select an addon first.") return end
        UI:SelectAddonNames(AddonBrowserCenter.Registry:GetRecursiveDependents(name))
        UI:SetTab("addons")
    end)

    self.depBackButton = self:CreateButton(panel, "Back to Addons", 110, 26)
    self.depBackButton:SetPoint("LEFT", self.depSelectDependentsButton, "RIGHT", 8, 0)
    self.depBackButton:SetScript("OnClick", function() UI:SetTab("addons") end)
end

function UI:CreateLoadMetadataPanel(parent)
    local panel = self:CreatePanel(parent)
    self.loadMetadataPanel = panel

    self.loadMetaTitle = self:CreateLabel(panel, "Load Metadata", "GameFontNormalLarge", "LEFT")
    self.loadMetaTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.loadMetaSearch = self:CreateEditBox(panel, 260, 24)
    self.loadMetaSearch:SetPoint("TOPLEFT", self.loadMetaTitle, "BOTTOMLEFT", 0, -10)
    self.loadMetaSearch:SetScript("OnTextChanged", function() UI.loadMetaScrollOffset = 0; UI:RefreshLoadMetadata() end)

    self.loadMetaHint = self:CreateLabel(panel, "Search addon title/folder. Select a row to inspect LoadOnDemand and X-LoadOn metadata.", "GameFontHighlightSmall", "LEFT")
    self.loadMetaHint:SetPoint("LEFT", self.loadMetaSearch, "RIGHT", 10, 0)
    self.loadMetaHint:SetPoint("RIGHT", panel, "RIGHT", -16, 0)

    local list = self:CreatePanel(panel)
    self.loadMetaListPanel = list
    list:SetWidth(300)
    list:SetPoint("TOPLEFT", self.loadMetaSearch, "BOTTOMLEFT", 0, -8)
    list:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 16)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) UI:SetLoadMetadataScrollOffset((UI.loadMetaScrollOffset or 0) - delta * 2) end)

    self.loadMetaRows = {}
    for i = 1, self.MAX_PROFILE_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row); row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.text = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.text:SetPoint("LEFT", row, "LEFT", 7, 0); row.text:SetPoint("RIGHT", row, "RIGHT", -62, 0)
        row.flag = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.flag:SetPoint("RIGHT", row, "RIGHT", -7, 0); row.flag:SetWidth(52)
        row:SetScript("OnClick", function(self)
            UI.loadMetaSelected = self.addonName
            AddonBrowserCenter.DB.data.config.selectedAddon = self.addonName
            UI:RefreshLoadMetadataRows(); UI:RefreshLoadMetadataDetails()
        end)
        self.loadMetaRows[i] = row
    end

    local detail = self:CreatePanel(panel)
    self.loadMetaDetailPanel = detail
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    detail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 16)
    self.loadMetaDetailTitle = self:CreateLabel(detail, "Select an addon", "GameFontNormalLarge", "LEFT")
    self.loadMetaDetailTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -14)
    self.loadMetaDetailTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)
    self.loadMetaDetails = self:CreateLabel(detail, "", "GameFontHighlightSmall", "LEFT")
    self.loadMetaDetails:SetPoint("TOPLEFT", self.loadMetaDetailTitle, "BOTTOMLEFT", 0, -12)
    self.loadMetaDetails:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -12)
    self.loadMetaDetails:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -14, 14)
    self.loadMetaDetails:SetJustifyV("TOP")
end

function UI:GetVisibleLoadMetadataRows()
    if not self.loadMetaListPanel then return 1 end
    local count = math.floor(((self.loadMetaListPanel:GetHeight() or 0) - 12) / self.PROFILE_ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_PROFILE_ROWS then count = self.MAX_PROFILE_ROWS end
    return count
end

function UI:SetLoadMetadataScrollOffset(offset)
    local visible = self:GetVisibleLoadMetadataRows()
    local maxOffset = math.max(0, #(self.loadMetaItems or {}) - visible)
    offset = math.floor(tonumber(offset) or 0)
    if offset < 0 then offset = 0 elseif offset > maxOffset then offset = maxOffset end
    self.loadMetaScrollOffset = offset
    self:RefreshLoadMetadataRows()
end

function UI:RefreshLoadMetadata()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("loadmetadata") then return end
    if not self.loadMetaRows then return end
    self.loadMetaItems = {}
    local query = AddonBrowserCenter:Lower(AddonBrowserCenter:Trim(self.loadMetaSearch and self.loadMetaSearch:GetText() or ""))
    for _, item in ipairs(AddonBrowserCenter.Registry.items or {}) do
        local hay = AddonBrowserCenter:Lower((item.title or "") .. " " .. (item.name or ""))
        if query == "" or string.find(hay, query, 1, true) then self.loadMetaItems[#self.loadMetaItems + 1] = item end
    end
    table.sort(self.loadMetaItems, function(a,b) return AddonBrowserCenter:NaturalLess(a.title or a.name, b.title or b.name) end)
    local maxOffset = math.max(0, #self.loadMetaItems - self:GetVisibleLoadMetadataRows())
    if (self.loadMetaScrollOffset or 0) > maxOffset then self.loadMetaScrollOffset = maxOffset end
    self:RefreshLoadMetadataRows(); self:RefreshLoadMetadataDetails()
end

function UI:RefreshLoadMetadataRows()
    if not self.loadMetaRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local visible = self:GetVisibleLoadMetadataRows()
    for i,row in ipairs(self.loadMetaRows) do
        local item = i <= visible and self.loadMetaItems[(self.loadMetaScrollOffset or 0) + i] or nil
        if item then
            row:Show(); row.addonName = item.name; row.text:SetText(item.title or item.name)
            local m = item.loadMetadata or (AddonBrowserCenter.LoadMetadata and AddonBrowserCenter.LoadMetadata:Get(item)) or {}
            local hasExtra = (m.loadWith and m.loadWith ~= "") or (#(m.loadManagers or {}) > 0) or (#(m.xLoadOn or {}) > 0)
            row.flag:SetText(item.lod and "LoD" or (hasExtra and "Meta" or ""))
            row.bg:SetVertexColor(unpackColor(self.loadMetaSelected == item.name and t.select or (((self.loadMetaScrollOffset or 0)+i)%2==0 and t.rowAlt or t.row)))
            setTextColor(row.text,t.text); setTextColor(row.flag,t.muted)
        else row:Hide(); row.addonName=nil end
    end
end

function UI:RefreshLoadMetadataDetails()
    if not self.loadMetaDetails then return end
    local item = self.loadMetaSelected and AddonBrowserCenter.Registry:Get(self.loadMetaSelected)
    if not item then self.loadMetaDetailTitle:SetText("Select an addon"); self.loadMetaDetails:SetText("Select an installed addon to inspect its loading metadata."); return end
    local m = item.loadMetadata or (AddonBrowserCenter.LoadMetadata and AddonBrowserCenter.LoadMetadata:Get(item)) or {}
    self.loadMetaDetailTitle:SetText((item.title or item.name) .. "  (" .. item.name .. ")")
    local lines = {
        "Version: " .. ((item.version ~= "" and item.version) or "(not declared)"),
        "Interface: " .. ((item.interface ~= "" and item.interface) or "(not declared)"),
        "Load-on-Demand: " .. (item.lod and "Yes" or "No"),
        "Loaded now: " .. (item.loaded and "Yes" or "No"),
    }
    if m.loadWith and m.loadWith ~= "" then lines[#lines+1] = "LoadWith: " .. m.loadWith end
    if #(m.loadManagers or {}) > 0 then lines[#lines+1] = "LoadManagers: " .. table.concat(m.loadManagers, ", ") end
    if item.category and item.category ~= "" then lines[#lines+1] = "Category: " .. item.category end
    if item.partOf and item.partOf ~= "" then lines[#lines+1] = "Part of: " .. item.partOf end
    if #(m.xLoadOn or {}) > 0 then
        lines[#lines+1] = ""; lines[#lines+1] = "X-LoadOn metadata:"
        for _,v in ipairs(m.xLoadOn) do lines[#lines+1] = "  " .. v.key .. ": " .. v.value end
    end
    local rawKeys = {}
    for k,v in pairs(m.raw or {}) do if string.sub(k,1,9) ~= "X-LoadOn-" and k ~= "LoadWith" and k ~= "LoadManagers" and k ~= "LoadOnDemand" then rawKeys[#rawKeys+1]={k,v} end end
    table.sort(rawKeys,function(a,b) return AddonBrowserCenter:NaturalLess(a[1],b[1]) end)
    if #rawKeys>0 then lines[#lines+1]=""; lines[#lines+1]="Other metadata:"; for _,v in ipairs(rawKeys) do lines[#lines+1]="  "..v[1]..": "..v[2] end end
    self.loadMetaDetails:SetText(table.concat(lines,"\n"))
end

function UI:ShowFolderSortMenu()
    local cfg=AddonBrowserCenter.DB.data.config; local items={}; local defs={{"name","Name"},{"count","Total"},{"installed","Installed"},{"enabled","Enabled"}}
    for _,d in ipairs(defs) do local key,label=d[1],d[2]; items[#items+1]={label=label,checked=(cfg.folderSortKey or "name")==key,action=function() cfg.folderSortKey=key; UI.folderScrollOffset=0; UI:RefreshFolders() end} end
    items[#items+1]={label="Ascending",checked=cfg.folderSortAscending~=false,action=function() cfg.folderSortAscending=true; UI:RefreshFolders() end}; items[#items+1]={label="Descending",checked=cfg.folderSortAscending==false,action=function() cfg.folderSortAscending=false; UI:RefreshFolders() end}
    self:ShowChoiceMenu(self.folderSortButton,items,200)
end

function UI:CreateFoldersPanel(parent)
    local panel = self:CreatePanel(parent)
    self.foldersPanel = panel

    local top = CreateFrame("Frame", nil, panel)
    top:SetHeight(34)
    top:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -10)
    top:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -10)

    self.folderNameBox = self:CreateEditBox(top, 240, 24)
    self.folderNameBox:SetPoint("LEFT", top, "LEFT", 0, 0)

    self.folderCreateButton = self:CreateButton(top, "Create Folder", 110, 24)
    self.folderCreateButton:SetPoint("LEFT", self.folderNameBox, "RIGHT", 8, 0)
    self.folderCreateButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter:Trim(UI.folderNameBox:GetText())
        local ok, err = AddonBrowserCenter.Folders:Create(name)
        if ok then
            AddonBrowserCenter.DB.data.config.selectedFolder = name
            AddonBrowserCenter:Print("Created folder '" .. name .. "'.")
            UI:RefreshFolders()
            UI:RefreshAddonList()
        else
            AddonBrowserCenter:Print(err)
        end
    end)

    self.folderHint = self:CreateLabel(top, "Virtual folders organize addons inside Addon Browser Center; they do not move files on disk.", "GameFontHighlightSmall", "RIGHT")
    self.folderHint:SetPoint("RIGHT", top, "RIGHT", 0, 0)
    self.folderHint:SetWidth(430)

    self.folderSearchBox=self:CreateEditBox(panel,180,24)
    self.folderSearchBox:SetPoint("TOPLEFT",top,"BOTTOMLEFT",0,-4)
    self.folderSearchBox:SetScript("OnTextChanged",function(self) AddonBrowserCenter.DB.data.config.folderSearch=self:GetText() or ""; UI.folderScrollOffset=0; UI:RefreshFolders() end)
    self.folderSortButton=self:CreateButton(panel,"Sort: Name",118,24); self.folderSortButton:SetPoint("LEFT",self.folderSearchBox,"RIGHT",8,0); self.folderSortButton:SetScript("OnClick",function() UI:ShowFolderSortMenu() end)
    self.folderImportMetaButton=self:CreateButton(panel,"Import Categories",122,24); self.folderImportMetaButton:SetPoint("LEFT",self.folderSortButton,"RIGHT",8,0); self.folderImportMetaButton:SetScript("OnClick",function() local c,a=AddonBrowserCenter.Folders:ImportMetadataCategories(); AddonBrowserCenter:Print("Category import: "..c.." folder(s) created, "..a.." addon assignment(s) added."); UI:RefreshFolders(); UI:RefreshAddonList() end)

    local list = self:CreatePanel(panel)
    self.folderListPanel = list
    list:SetWidth(300)
    list:SetPoint("TOPLEFT", self.folderSearchBox, "BOTTOMLEFT", 0, -8)
    list:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 10, 10)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        UI:SetFolderScrollOffset(UI.folderScrollOffset - delta * 2)
    end)

    self.folderRows = {}
    for i = 1, self.MAX_PROFILE_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - (i - 1) * self.PROFILE_ROW_HEIGHT)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.text = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.text:SetPoint("LEFT", row, "LEFT", 7, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -45, 0)
        row.count = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.count:SetPoint("RIGHT", row, "RIGHT", -7, 0)
        row.count:SetWidth(38)
        row:SetScript("OnClick", function(self)
            AddonBrowserCenter.DB.data.config.selectedFolder = self.folderName
            UI.folderNameBox:SetText(self.folderName or "")
            UI:RefreshFolderRows()
            UI:RefreshFolderDetails()
        end)
        self.folderRows[i] = row
    end

    local detail = self:CreatePanel(panel)
    self.folderDetailPanel = detail
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    detail:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -52)
    detail:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -10, 10)

    self.folderTitle = self:CreateLabel(detail, "Select a folder", "GameFontNormalLarge", "LEFT")
    self.folderTitle:SetPoint("TOPLEFT", detail, "TOPLEFT", 14, -14)
    self.folderTitle:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)

    self.folderDetails = self:CreateLabel(detail, "", "GameFontHighlightSmall", "LEFT")
    self.folderDetails:SetPoint("TOPLEFT", self.folderTitle, "BOTTOMLEFT", 0, -12)
    self.folderDetails:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14, -14)
    self.folderDetails:SetPoint("BOTTOM", detail, "BOTTOM", 0, 118)
    self.folderDetails:SetJustifyV("TOP")

    self.folderEnableButton=self:CreateButton(detail,"Enable Folder",104,26); self.folderEnableButton:SetPoint("BOTTOMLEFT",detail,"BOTTOMLEFT",14,80); self.folderEnableButton:SetScript("OnClick",function() local n=AddonBrowserCenter.DB.data.config.selectedFolder; if not n then return end; local ok,c=AddonBrowserCenter.Folders:Stage(n,true); if ok then AddonBrowserCenter:Print("Staged "..c.." folder addon(s) enabled."); UI:RefreshAll() else AddonBrowserCenter:Print(c) end end)
    self.folderDisableButton=self:CreateButton(detail,"Disable Folder",108,26); self.folderDisableButton:SetPoint("LEFT",self.folderEnableButton,"RIGHT",8,0); self.folderDisableButton:SetScript("OnClick",function() local n=AddonBrowserCenter.DB.data.config.selectedFolder; if not n then return end; local names=AddonBrowserCenter.Folders:GetAddonNames(n,true); UI:RequestDisableNames(names,function(list) AddonBrowserCenter:Print("Staged "..#list.." folder/dependent addon(s) disabled."); UI:RefreshAll() end) end)
    self.folderSaveProfileButton=self:CreateButton(detail,"Save as Profile",112,26); self.folderSaveProfileButton:SetPoint("LEFT",self.folderDisableButton,"RIGHT",8,0); self.folderSaveProfileButton:SetScript("OnClick",function() local cfg=AddonBrowserCenter.DB.data.config; local n=cfg.selectedFolder; if not n then return end; local names=AddonBrowserCenter.Folders:GetAddonNames(n,false); local ok,res=AddonBrowserCenter.Profiles:SaveFromAddonNames(n,cfg.profileScope or "account",names,"Saved from virtual folder: "..n); if ok then AddonBrowserCenter:Print("Saved folder '"..n.."' as profile."); UI:RefreshProfiles() else AddonBrowserCenter:Print(res) end end)

    self.folderAddSelectedButton = self:CreateButton(detail, "Add Selected", 105, 26)
    self.folderAddSelectedButton:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 46)
    self.folderAddSelectedButton:SetScript("OnClick", function()
        local folderName = AddonBrowserCenter.DB.data.config.selectedFolder
        local names = UI:GetSelectedAddonNames()
        if not folderName then AddonBrowserCenter:Print("Select a folder first.") return end
        if #names == 0 then AddonBrowserCenter:Print("Select addons in the Addons tab first.") return end
        local ok, count = AddonBrowserCenter.Folders:AddAddons(folderName, names)
        if ok then AddonBrowserCenter:Print("Added " .. count .. " addon(s) to '" .. folderName .. "'.") else AddonBrowserCenter:Print(count) end
        UI:RefreshFolders()
        UI:RefreshAddonList()
        UI:RefreshInspector()
    end)

    self.folderRemoveSelectedButton = self:CreateButton(detail, "Remove Selected", 118, 26)
    self.folderRemoveSelectedButton:SetPoint("LEFT", self.folderAddSelectedButton, "RIGHT", 8, 0)
    self.folderRemoveSelectedButton:SetScript("OnClick", function()
        local folderName = AddonBrowserCenter.DB.data.config.selectedFolder
        local names = UI:GetSelectedAddonNames()
        if not folderName then AddonBrowserCenter:Print("Select a folder first.") return end
        if #names == 0 then AddonBrowserCenter:Print("Select addons in the Addons tab first.") return end
        local ok, count = AddonBrowserCenter.Folders:RemoveAddons(folderName, names)
        if ok then AddonBrowserCenter:Print("Removed " .. count .. " addon(s) from '" .. folderName .. "'.") else AddonBrowserCenter:Print(count) end
        UI:RefreshFolders()
        UI:RefreshAddonList()
        UI:RefreshInspector()
    end)

    self.folderRenameButton = self:CreateButton(detail, "Rename", 90, 26)
    self.folderRenameButton:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 14, 12)
    self.folderRenameButton:SetScript("OnClick", function()
        local oldName = AddonBrowserCenter.DB.data.config.selectedFolder
        if not oldName then return end
        local newName = UI.folderNameBox:GetText()
        local ok, err = AddonBrowserCenter.Folders:Rename(oldName, newName)
        if ok then
            UI:RefreshFolders()
            UI:RefreshAddonList()
        else
            AddonBrowserCenter:Print(err)
        end
    end)

    self.folderDeleteButton = self:CreateButton(detail, "Delete", 90, 26)
    self.folderDeleteButton.danger = true
    self.folderDeleteButton:SetPoint("LEFT", self.folderRenameButton, "RIGHT", 8, 0)
    self.folderDeleteButton:SetScript("OnClick", function()
        local name = AddonBrowserCenter.DB.data.config.selectedFolder
        if not name then return end
        UI:Confirm("Delete virtual folder '" .. name .. "'? Addons and profiles are not deleted.", function()
            local ok, err = AddonBrowserCenter.Folders:Delete(name)
            if ok then
                UI.folderNameBox:SetText("")
                UI:RefreshFolders()
                UI:RefreshAddonList()
                AddonBrowserCenter:Print("Deleted folder '" .. name .. "'.")
            else
                AddonBrowserCenter:Print(err)
            end
        end, "Delete", "Delete folder")
    end)
end

function UI:CreatePerformancePanel(parent)
    local panel = self:CreatePanel(parent)
    self.performancePanel = panel

    self.performanceTitle = self:CreateLabel(panel, "Performance", "GameFontNormalLarge", "LEFT")
    self.performanceTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.performanceSummary = self:CreateLabel(panel, "", "GameFontHighlightSmall", "RIGHT")
    self.performanceSummary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -18)
    self.performanceSummary:SetWidth(430)

    local controls = CreateFrame("Frame", nil, panel)
    self.performanceControls = controls
    controls:SetHeight(30)
    controls:SetPoint("TOPLEFT", self.performanceTitle, "BOTTOMLEFT", 0, -12)
    controls:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -12)

    self.performanceRefreshButton = self:CreateButton(controls, "Refresh Now", 104, 26)
    self.performanceRefreshButton:SetPoint("LEFT", controls, "LEFT", 0, 0)
    self.performanceRefreshButton:SetScript("OnClick", function()
        AddonBrowserCenter.Registry:UpdatePerformance()
        UI:RefreshPerformance()
        UI:RefreshAddonList()
        UI:RefreshDiagnostics()
    end)

    self.performanceLiveButton = self:CreateButton(controls, "Live: Off", 88, 26)
    self.performanceLiveButton:SetPoint("LEFT", self.performanceRefreshButton, "RIGHT", 8, 0)
    self.performanceLiveButton:SetScript("OnClick", function()
        UI:SetPerformanceLive(not UI.performanceLive)
    end)

    self.performanceResetCPUButton = self:CreateButton(controls, "Reset CPU Sample", 118, 26)
    self.performanceResetCPUButton:SetPoint("LEFT", self.performanceLiveButton, "RIGHT", 8, 0)
    self.performanceResetCPUButton:SetScript("OnClick", function()
        if not AddonBrowserCenter.Registry:IsCPUProfilingEnabled() then
            AddonBrowserCenter:Print("CPU profiling is off. Enable it first if you want CPU measurements.")
            return
        end
        AddonBrowserCenter.Registry:ResetCPUSample()
        AddonBrowserCenter.Registry:UpdatePerformance()
        UI.performanceScrollOffset = 0
        UI:RefreshPerformance()
        UI:RefreshAddonList()
    end)

    self.performanceCPUButton = self:CreateButton(controls, "CPU Profiling", 128, 26)
    self.performanceCPUButton:SetPoint("LEFT", self.performanceResetCPUButton, "RIGHT", 8, 0)
    self.performanceCPUButton:SetScript("OnClick", function()
        if not AddonBrowserCenter.Registry:IsCPUProfilingAvailable() or type(SetCVar) ~= "function" then
            AddonBrowserCenter:Print("This client does not expose the CPU profiling controls Addon Browser Center needs.")
            return
        end
        local enabled = AddonBrowserCenter.Registry:IsCPUProfilingEnabled()
        local verb = enabled and "disable" or "enable"
        local warning = enabled
            and "Disable WoW addon CPU profiling and reload the UI?"
            or "Enable WoW addon CPU profiling and reload the UI? CPU profiling adds measurable overhead and should only be left on while troubleshooting performance."
        UI:Confirm(warning, function()
            SetCVar("scriptProfile", enabled and "0" or "1")
            ReloadUI()
        end, enabled and "Disable + Reload" or "Enable + Reload", (enabled and "Disable" or "Enable") .. " CPU Profiling")
    end)

    local list = self:CreatePanel(panel)
    self.performanceListPanel = list
    list:SetPoint("TOPLEFT", controls, "BOTTOMLEFT", 0, -8)
    list:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 50)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        UI:SetPerformanceScrollOffset(UI.performanceScrollOffset - delta * 3)
    end)

    local header = CreateFrame("Frame", nil, list)
    self.performanceHeader = header
    header:SetHeight(22)
    header:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6)
    header:SetPoint("TOPRIGHT", list, "TOPRIGHT", -22, -6)

    local function perfHeader(text, key, width, point, relative)
        local b = UI:CreateButton(header, text, width, 20)
        if point == "LEFT" then b:SetPoint("LEFT", header, "LEFT", 0, 0) else b:SetPoint("LEFT", relative, "RIGHT", 0, 0) end
        b:SetScript("OnClick", function() UI:SortPerformanceBy(key) end)
        b.perfKey = key
        return b
    end

    self.performanceHeaderAddon = perfHeader("Addon", "title", 320, "LEFT")
    self.performanceHeaderMemory = perfHeader("Memory", "memory", 112, "RIGHT", self.performanceHeaderAddon)
    self.performanceHeaderMemoryPct = perfHeader("Memory %", "memoryPercent", 96, "RIGHT", self.performanceHeaderMemory)
    self.performanceHeaderCPU = perfHeader("CPU ms/s", "cpu", 112, "RIGHT", self.performanceHeaderMemoryPct)
    self.performanceHeaderCPUPct = perfHeader("CPU %", "cpuPercent", 88, "RIGHT", self.performanceHeaderCPU)

    local viewport = CreateFrame("Frame", nil, list)
    self.performanceViewport = viewport
    viewport:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    viewport:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -20, 6)

    self.performanceRows = {}
    for i = 1, self.MAX_PERFORMANCE_ROWS do
        local row = CreateFrame("Button", nil, viewport)
        row:SetHeight(self.PERFORMANCE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, -(i - 1) * self.PERFORMANCE_ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, -(i - 1) * self.PERFORMANCE_ROW_HEIGHT)
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.title = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.memory = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.memoryPct = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.cpu = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.cpuPct = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row:SetScript("OnClick", function(self)
            if self.addonName then
                UI:SelectOnly(self.addonName, true)
                AddonBrowserCenter.DB.data.config.selectedAddon = self.addonName
                UI:SetTab("addons")
                UI:RefreshAll()
            end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.addonName then return end
            local item = AddonBrowserCenter.Registry:Get(self.addonName)
            if not item then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(item.title)
            GameTooltip:AddDoubleLine("Memory", AddonBrowserCenter:FormatMemory(item.memory), 0.7,0.7,0.7, 1,1,1)
            GameTooltip:AddDoubleLine("Memory share", string.format("%.1f%%", item.memoryPercent or 0), 0.7,0.7,0.7, 1,1,1)
            if AddonBrowserCenter.Registry:IsCPUProfilingEnabled() then
                GameTooltip:AddDoubleLine("CPU", string.format("%.2f ms/s", item.cpu or 0), 0.7,0.7,0.7, 1,1,1)
                GameTooltip:AddDoubleLine("CPU share", string.format("%.1f%%", item.cpuPercent or 0), 0.7,0.7,0.7, 1,1,1)
            else
                GameTooltip:AddLine("CPU profiling is off.", 0.85,0.72,0.35)
            end
            GameTooltip:AddLine("Click to select this addon in the Addons tab.", 0.7,0.82,1, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        self.performanceRows[i] = row
    end

    self:CreatePerformanceScrollBar(list)

    self.performanceWarning = self:CreateLabel(panel, "CPU profiling is opt-in and adds overhead. Live refresh only runs while this Performance tab is visible.", "GameFontHighlightSmall", "LEFT")
    self.performanceWarning:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 18)
    self.performanceWarning:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 18)

    panel:SetScript("OnHide", function() UI:StopPerformanceLiveLoop() end)
end

function UI:CreatePerformanceScrollBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    self.performanceScrollBar = bar
    bar:SetWidth(16)
    bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, -30)
    bar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 6)

    local up = self:CreateButton(bar, "^", 16, 16)
    up:SetPoint("TOP", bar, "TOP", 0, 0)
    up:SetScript("OnClick", function() UI:SetPerformanceScrollOffset(UI.performanceScrollOffset - 1) end)
    local down = self:CreateButton(bar, "v", 16, 16)
    down:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    down:SetScript("OnClick", function() UI:SetPerformanceScrollOffset(UI.performanceScrollOffset + 1) end)

    local track = CreateFrame("Frame", nil, bar)
    self.performanceScrollTrack = track
    track:SetPoint("TOP", up, "BOTTOM", 0, -2)
    track:SetPoint("BOTTOM", down, "TOP", 0, 2)
    track:SetWidth(12)
    track.bg = track:CreateTexture(nil, "BACKGROUND")
    track.bg:SetAllPoints(track)
    track.bg:SetTexture("Interface\\Buttons\\WHITE8X8")

    local thumb = CreateFrame("Button", nil, track)
    self.performanceScrollThumb = thumb
    thumb:SetWidth(12)
    thumb:SetHeight(30)
    thumb.bg = thumb:CreateTexture(nil, "ARTWORK")
    thumb.bg:SetAllPoints(thumb)
    thumb.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:EnableMouse(true)
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging = true
        local _, cursorY = GetCursorPosition()
        cursorY = cursorY / (UIParent:GetEffectiveScale() or 1)
        self.dragOffset = (self:GetTop() or cursorY) - cursorY
        self:SetScript("OnUpdate", function(self)
            if not self.dragging then return end
            local _, y = GetCursorPosition()
            y = y / (UIParent:GetEffectiveScale() or 1)
            local top, bottom = track:GetTop(), track:GetBottom()
            if not top or not bottom then return end
            local travel = (top - bottom) - self:GetHeight()
            if travel <= 0 then return end
            local pos = top - y - (self.dragOffset or 0)
            if pos < 0 then pos = 0 end
            if pos > travel then pos = travel end
            UI:SetPerformanceScrollOffset(math.floor((pos / travel) * UI:GetPerformanceMaxOffset() + 0.5))
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)
end

function UI:GetVisiblePerformanceRows()
    if not self.performanceViewport then return 1 end
    local h = self.performanceViewport:GetHeight() or 0
    local count = math.floor(h / self.PERFORMANCE_ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_PERFORMANCE_ROWS then count = self.MAX_PERFORMANCE_ROWS end
    return count
end

function UI:GetPerformanceMaxOffset()
    return math.max(0, #self.performanceItems - self:GetVisiblePerformanceRows())
end

function UI:SetPerformanceScrollOffset(offset)
    local maxOffset = self:GetPerformanceMaxOffset()
    offset = math.floor(tonumber(offset) or 0)
    if offset < 0 then offset = 0 end
    if offset > maxOffset then offset = maxOffset end
    self.performanceScrollOffset = offset
    self:RefreshPerformanceRows()
end

function UI:UpdatePerformanceScrollBar()
    if not self.performanceScrollThumb or not self.performanceScrollTrack then return end
    local total = #self.performanceItems
    local visible = self:GetVisiblePerformanceRows()
    local maxOffset = math.max(0, total - visible)
    local trackHeight = self.performanceScrollTrack:GetHeight() or 1
    if total <= visible or maxOffset == 0 then self.performanceScrollThumb:Hide() return end
    self.performanceScrollThumb:Show()
    local thumbHeight = math.max(24, trackHeight * (visible / total))
    if thumbHeight > trackHeight then thumbHeight = trackHeight end
    self.performanceScrollThumb:SetHeight(thumbHeight)
    local travel = trackHeight - thumbHeight
    self.performanceScrollThumb:ClearAllPoints()
    self.performanceScrollThumb:SetPoint("TOP", self.performanceScrollTrack, "TOP", 0, -travel * (self.performanceScrollOffset / maxOffset))
    local t = AddonBrowserCenter.Themes:GetCurrent()
    self.performanceScrollTrack.bg:SetVertexColor(unpackColor(t.bg))
    self.performanceScrollThumb.bg:SetVertexColor(unpackColor(t.accent))
end

function UI:SortPerformanceBy(key)
    local cfg = AddonBrowserCenter.DB.data.config.performance
    if cfg.sortKey == key then
        cfg.sortAscending = not (cfg.sortAscending ~= false)
    else
        cfg.sortKey = key
        cfg.sortAscending = (key == "title")
    end
    self.performanceScrollOffset = 0
    self:RefreshPerformance()
end

function UI:BuildPerformanceItems()
    local cfg = AddonBrowserCenter.DB.data.config.performance
    local list = {}
    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        if item.loaded then list[#list + 1] = item end
    end
    local key = cfg.sortKey or "memory"
    local asc = cfg.sortAscending == true
    table.sort(list, function(a, b)
        local va, vb
        if key == "title" then va, vb = AddonBrowserCenter:NaturalKey(a.title), AddonBrowserCenter:NaturalKey(b.title)
        else va, vb = tonumber(a[key]) or 0, tonumber(b[key]) or 0 end
        if va == vb then va, vb = AddonBrowserCenter:Lower(a.title), AddonBrowserCenter:Lower(b.title) end
        if asc then return va < vb else return va > vb end
    end)
    self.performanceItems = list
end

function UI:RefreshPerformanceRows()
    if not self.performanceRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local cpuEnabled = AddonBrowserCenter.Registry:IsCPUProfilingEnabled()
    local visible = self:GetVisiblePerformanceRows()
    for i, row in ipairs(self.performanceRows) do
        if i <= visible then
            local item = self.performanceItems[self.performanceScrollOffset + i]
            if item then
                row:Show()
                row.addonName = item.name
                row.bg:SetVertexColor(unpackColor(((self.performanceScrollOffset + i) % 2 == 0) and t.rowAlt or t.row))
                row.title:SetText(item.title)
                row.memory:SetText(AddonBrowserCenter:FormatMemory(item.memory))
                row.memoryPct:SetText(string.format("%.1f%%", item.memoryPercent or 0))
                row.cpu:SetText(cpuEnabled and string.format("%.2f", item.cpu or 0) or "Off")
                row.cpuPct:SetText(cpuEnabled and string.format("%.1f%%", item.cpuPercent or 0) or "-")
                setTextColor(row.title, t.text)
                setTextColor(row.memory, t.muted)
                setTextColor(row.memoryPct, t.muted)
                setTextColor(row.cpu, cpuEnabled and t.text or t.disabled)
                setTextColor(row.cpuPct, cpuEnabled and t.muted or t.disabled)
            else row:Hide() end
        else row:Hide() end
    end
    self:UpdatePerformanceScrollBar()
end

function UI:LayoutPerformanceColumns()
    if not self.performanceHeader or not self.performanceRows then return end
    local width = self.performanceHeader:GetWidth() or 780
    local memoryW, memPctW, cpuW, cpuPctW = 112, 96, 112, 88
    local addonW = math.max(180, width - memoryW - memPctW - cpuW - cpuPctW)
    local headers = { self.performanceHeaderAddon, self.performanceHeaderMemory, self.performanceHeaderMemoryPct, self.performanceHeaderCPU, self.performanceHeaderCPUPct }
    local widths = { addonW, memoryW, memPctW, cpuW, cpuPctW }
    local x = 0
    for i, h in ipairs(headers) do h:ClearAllPoints(); h:SetPoint("LEFT", self.performanceHeader, "LEFT", x, 0); h:SetWidth(widths[i]); x = x + widths[i] end
    for _, row in ipairs(self.performanceRows) do
        local fields = { row.title, row.memory, row.memoryPct, row.cpu, row.cpuPct }
        local rx = 0
        for i, f in ipairs(fields) do f:ClearAllPoints(); f:SetPoint("LEFT", row, "LEFT", rx + 4, 0); f:SetWidth(math.max(1, widths[i] - 8)); rx = rx + widths[i] end
    end
end

function UI:RefreshPerformanceHeaders()
    if not self.performanceHeaderAddon then return end
    local cfg = AddonBrowserCenter.DB.data.config.performance
    local asc = cfg.sortAscending == true
    local defs = {
        { self.performanceHeaderAddon, "Addon", "title" },
        { self.performanceHeaderMemory, "Memory", "memory" },
        { self.performanceHeaderMemoryPct, "Memory %", "memoryPercent" },
        { self.performanceHeaderCPU, "CPU ms/s", "cpu" },
        { self.performanceHeaderCPUPct, "CPU %", "cpuPercent" },
    }
    for _, d in ipairs(defs) do
        d[1].label:SetText(d[2] .. ((cfg.sortKey == d[3]) and (asc and " ^" or " v") or ""))
        d[1].active = cfg.sortKey == d[3]
        self:StyleButton(d[1])
    end
end

function UI:RefreshPerformance()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("performance") then return end
    if not self.performancePanel then return end
    if self.performancePanel:IsShown() then AddonBrowserCenter.Registry:UpdatePerformance() end
    self:BuildPerformanceItems()
    local maxOffset = self:GetPerformanceMaxOffset()
    if self.performanceScrollOffset > maxOffset then self.performanceScrollOffset = maxOffset end
    self:LayoutPerformanceColumns()
    self:RefreshPerformanceHeaders()
    self:RefreshPerformanceRows()

    local cpuAvailable = AddonBrowserCenter.Registry:IsCPUProfilingAvailable()
    local cpuEnabled = AddonBrowserCenter.Registry:IsCPUProfilingEnabled()
    local duration = tonumber(AddonBrowserCenter.Registry.cpuDuration) or 0
    local summary = string.format("Loaded: %d  |  Memory: %s", #self.performanceItems, AddonBrowserCenter:FormatMemory(AddonBrowserCenter.Registry.totalMemory))
    if cpuEnabled then summary = summary .. string.format("  |  CPU: %.2f ms/s  |  Sample: %.0fs", AddonBrowserCenter.Registry.totalCPU or 0, duration) end
    self.performanceSummary:SetText(summary)
    self.performanceLiveButton.label:SetText(self.performanceLive and "Live: On" or "Live: Off")
    self.performanceLiveButton.active = self.performanceLive
    self:StyleButton(self.performanceLiveButton)
    self.performanceResetCPUButton.active = cpuEnabled
    self:StyleButton(self.performanceResetCPUButton)
    if not cpuAvailable then
        self.performanceCPUButton.label:SetText("CPU Unsupported")
    elseif cpuEnabled then
        self.performanceCPUButton.label:SetText("CPU Profiling: On")
    else
        self.performanceCPUButton.label:SetText("CPU Profiling: Off")
    end
    self.performanceCPUButton.active = cpuEnabled
    self:StyleButton(self.performanceCPUButton)
end

function UI:StopPerformanceLiveLoop()
    if self.performancePanel then self.performancePanel:SetScript("OnUpdate", nil) end
    self.performanceElapsed = 0
end

function UI:StartPerformanceLiveLoop()
    if not self.performancePanel or not self.performanceLive or self.activeTab ~= "performance" or not self.performancePanel:IsShown() then return end
    self.performanceElapsed = 0
    self.performancePanel:SetScript("OnUpdate", function(_, elapsed)
        UI.performanceElapsed = UI.performanceElapsed + (elapsed or 0)
        if UI.performanceElapsed >= 2 then
            UI.performanceElapsed = 0
            UI:RefreshPerformance()
            UI:RefreshAddonList()
        end
    end)
end

function UI:SetPerformanceLive(enabled)
    self.performanceLive = enabled and true or false
    self:StopPerformanceLiveLoop()
    if self.performanceLive then self:StartPerformanceLiveLoop() end
    self:RefreshPerformance()
end

function UI:GetTroubleshootingSourceDefinitions()
    return {
        { key = "enabled", label = "All Enabled Addons" },
        { key = "selection", label = "Current Selection" },
        { key = "search", label = "Current Search / View" },
        { key = "folder", label = "Selected Folder" },
        { key = "profile", label = "Selected Profile" },
    }
end

function UI:GetTroubleshootingSourceLabel(key)
    for _, def in ipairs(self:GetTroubleshootingSourceDefinitions()) do
        if def.key == key then return def.label end
    end
    return "All Enabled Addons"
end

function UI:GetTroubleshootingCandidateNames(sourceKey)
    sourceKey = sourceKey or "enabled"
    local names, seen = {}, {}
    local function add(name)
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end

    if sourceKey == "selection" then
        for _, name in ipairs(self:GetSelectedAddonNames()) do add(name) end
    elseif sourceKey == "search" then
        for _, entry in ipairs(self.displayItems or {}) do
            if entry.type == "addon" and entry.addon then add(entry.addon.name) end
        end
    elseif sourceKey == "folder" then
        local cfg = AddonBrowserCenter.DB.data.config
        local folderName = cfg.selectedFolder
        if (not folderName or folderName == "") and cfg.folderFilter and cfg.folderFilter ~= "all" and cfg.folderFilter ~= "unfiled" then
            folderName = cfg.folderFilter
        end
        local folder = folderName and AddonBrowserCenter.Folders:Get(folderName)
        if folder then
            for name, included in pairs(folder.addons or {}) do if included then add(name) end end
        end
    elseif sourceKey == "profile" then
        local cfg = AddonBrowserCenter.DB.data.config
        local profile = cfg.selectedProfile and AddonBrowserCenter.Profiles:Get(cfg.selectedProfile, cfg.profileScope or "account")
        if profile then
            for name, included in pairs(profile.addons or {}) do if included then add(name) end end
        end
    else
        for _, item in ipairs(AddonBrowserCenter.Registry.items or {}) do
            if item.enabled then add(item.name) end
        end
    end
    return names
end

function UI:ShowTroubleshootingSourceMenu()
    local cfg = AddonBrowserCenter.DB.data.config
    local current = cfg.troubleshootingSource or "enabled"
    local items = {}
    for _, def in ipairs(self:GetTroubleshootingSourceDefinitions()) do
        local key = def.key
        items[#items + 1] = {
            label = def.label,
            checked = current == key,
            action = function()
                cfg.troubleshootingSource = key
                UI:RefreshTroubleshooting()
            end,
        }
    end
    self:ShowChoiceMenu(self.troubleSourceButton, items, 250)
end

function UI:CreateTroubleshootingPanel(parent)
    local panel = self:CreatePanel(parent)
    self.troubleshootingPanel = panel

    self.troubleTitle = self:CreateLabel(panel, "Troubleshooting Wizard", "GameFontNormalLarge", "LEFT")
    self.troubleTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.troubleStep = self:CreateLabel(panel, "", "GameFontNormal", "LEFT")
    self.troubleStep:SetPoint("TOPLEFT", self.troubleTitle, "BOTTOMLEFT", 0, -8)
    self.troubleStep:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -8)

    self.troubleWarning = self:CreateLabel(panel,
        "Addon Browser Center can temporarily turn groups of addons off and reload the UI to narrow down what is causing a problem. Your current addon setup is saved first and can be restored at any time.",
        "GameFontHighlightSmall", "LEFT")
    self.troubleWarning:SetPoint("TOPLEFT", self.troubleStep, "BOTTOMLEFT", 0, -8)
    self.troubleWarning:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -8)
    self.troubleWarning:SetHeight(44)
    self.troubleWarning:SetJustifyV("TOP")

    self.troubleSourceButton = self:CreateButton(panel, "Test: All currently enabled addons", 286, 28)
    self.troubleSourceButton:SetPoint("TOPLEFT", self.troubleWarning, "BOTTOMLEFT", 0, -12)
    self.troubleSourceButton:SetScript("OnClick", function() UI:ShowTroubleshootingSourceMenu() end)

    self.troubleStartButton = self:CreateButton(panel, "Start Test", 122, 28)
    self.troubleStartButton:SetPoint("LEFT", self.troubleSourceButton, "RIGHT", 10, 0)
    self.troubleStartButton:SetScript("OnClick", function()
        local cfg = AddonBrowserCenter.DB.data.config
        if AddonBrowserCenter.Modules:GetConfiguredState("troubleshooting") ~= "loaded" then
            AddonBrowserCenter:Print("Troubleshooting has a pending non-Loaded module state. Set Troubleshooting to Loaded in Advanced -> Modules before starting a test that reloads the UI.")
            return
        end
        local sourceKey = cfg.troubleshootingSource or "enabled"
        local sourceLabel = UI:GetTroubleshootingSourceLabel(sourceKey)
        local raw = UI:GetTroubleshootingCandidateNames(sourceKey)
        local candidates = AddonBrowserCenter.Troubleshooting:NormalizeCandidates(raw)
        if #candidates < 2 then
            AddonBrowserCenter:Print("Choose a source with at least two enabled, unprotected addons.")
            UI:RefreshTroubleshooting()
            return
        end
        UI:Confirm(
            "Start a troubleshooting test with " .. #candidates .. " addons? Addon Browser Center will save your current setup, temporarily disable part of this group, and reload the UI. You can restore your original setup at any time.",
            function()
                local ok, needsReloadOrError = AddonBrowserCenter.Troubleshooting:Start(raw, sourceLabel, sourceKey)
                if not ok then
                    AddonBrowserCenter:Print(needsReloadOrError or "Could not start troubleshooting.")
                    UI:RefreshTroubleshooting()
                    return
                end
                if needsReloadOrError then ReloadUI() else UI:RefreshTroubleshooting() end
            end,
            "Start + Reload",
            "Start Troubleshooting Test"
        )
    end)

    self.troubleStatus = self:CreateLabel(panel, "", "GameFontHighlight", "LEFT")
    self.troubleStatus:SetPoint("TOPLEFT", self.troubleSourceButton, "BOTTOMLEFT", 0, -18)
    self.troubleStatus:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -18)
    self.troubleStatus:SetPoint("BOTTOM", panel, "BOTTOM", 0, 118)
    self.troubleStatus:SetJustifyV("TOP")

    self.troubleYesButton = self:CreateButton(panel, "YES - Problem happened", 188, 32)
    self.troubleYesButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 66)
    self.troubleYesButton:SetScript("OnClick", function()
        local ok, needsReloadOrError = AddonBrowserCenter.Troubleshooting:Answer(true)
        if not ok then AddonBrowserCenter:Print(needsReloadOrError or "Could not record answer.") return end
        if needsReloadOrError then ReloadUI() else UI:RefreshTroubleshooting() end
    end)

    self.troubleNoButton = self:CreateButton(panel, "NO - Problem disappeared", 202, 32)
    self.troubleNoButton:SetPoint("LEFT", self.troubleYesButton, "RIGHT", 10, 0)
    self.troubleNoButton:SetScript("OnClick", function()
        local ok, needsReloadOrError = AddonBrowserCenter.Troubleshooting:Answer(false)
        if not ok then AddonBrowserCenter:Print(needsReloadOrError or "Could not record answer.") return end
        if needsReloadOrError then ReloadUI() else UI:RefreshTroubleshooting() end
    end)

    self.troubleRepeatButton = self:CreateButton(panel, "Reload & Test Again", 152, 28)
    self.troubleRepeatButton:SetPoint("LEFT", self.troubleNoButton, "RIGHT", 10, 0)
    self.troubleRepeatButton:SetScript("OnClick", function() ReloadUI() end)

    self.troubleRestoreButton = self:CreateButton(panel, "Restore Original Setup", 166, 30)
    self.troubleRestoreButton:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 64)
    self.troubleRestoreButton:SetScript("OnClick", function()
        UI:Confirm("Restore the exact addon enabled/disabled setup saved before this troubleshooting session, then reload?", function()
            local ok, result = AddonBrowserCenter.Troubleshooting:RestoreOriginal(false)
            if not ok then AddonBrowserCenter:Print(result or "Restore failed.") return end
            ReloadUI()
        end, "Restore + Reload", "Restore Original Setup")
    end)

    self.troubleKeepButton = self:CreateButton(panel, "Restore, Keep Suspect Off", 184, 30)
    self.troubleKeepButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 64)
    self.troubleKeepButton:SetScript("OnClick", function()
        UI:Confirm("Restore your original addon setup but keep the isolated suspect disabled, then reload?", function()
            local ok, result = AddonBrowserCenter.Troubleshooting:RestoreOriginal(true)
            if not ok then AddonBrowserCenter:Print(result or "Restore failed.") return end
            ReloadUI()
        end, "Keep Suspect Off", "Finish Troubleshooting")
    end)

    self.troubleHistory = self:CreateLabel(panel, "", "GameFontHighlightSmall", "LEFT")
    self.troubleHistory:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 16)
    self.troubleHistory:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16, 16)
end

function UI:RefreshTroubleshooting()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("troubleshooting") then return end
    if not self.troubleshootingPanel then return end
    local T = AddonBrowserCenter.Troubleshooting
    local session = T:GetSession()
    local cfg = AddonBrowserCenter.DB.data.config
    local sourceKey = cfg.troubleshootingSource or "enabled"
    local sourceLabel = self:GetTroubleshootingSourceLabel(sourceKey)
    local candidatePreview = T:NormalizeCandidates(self:GetTroubleshootingCandidateNames(sourceKey))
    self.troubleSourceButton.label:SetText("Test: " .. sourceLabel)

    local t = AddonBrowserCenter.Themes:GetCurrent()
    setTextColor(self.troubleStep, t.accent)

    local lines = {}
    if not session.active then
        self.troubleStep:SetText("Step 1 - Choose what you want to test")
        lines[#lines + 1] = "Choose the group of addons you want Addon Browser Center to check."
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Ready to test: " .. tostring(#candidatePreview) .. " enabled, unprotected addons"
        if sourceKey == "folder" and #candidatePreview == 0 then
            lines[#lines + 1] = "Select a virtual folder first, then come back here."
        elseif sourceKey == "profile" and #candidatePreview == 0 then
            lines[#lines + 1] = "Select a profile first, then come back here."
        elseif sourceKey == "selection" and #candidatePreview == 0 then
            lines[#lines + 1] = "Select at least two enabled addons in the Addons tab first."
        end
        lines[#lines + 1] = ""
        lines[#lines + 1] = "What happens next: ABC saves your current setup, turns off part of the chosen group, reloads, then asks whether your original problem happened. Each answer narrows the list further."
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Tip: problems caused by two addons interacting may not narrow to one perfect result. In that case, use the final suspect list as your starting point."
        self.troubleSourceButton:Show()
        self.troubleStartButton:Show()
        self.troubleYesButton:Hide()
        self.troubleNoButton:Hide()
        self.troubleRepeatButton:Hide()
        self.troubleRestoreButton:Hide()
        self.troubleKeepButton:Hide()
    else
        self.troubleSourceButton:Hide()
        self.troubleStartButton:Hide()
        local remaining = #(session.candidates or {})
        if session.phase == "result" then
            self.troubleStep:SetText("Step 3 - Review the result")
            local results = session.result or session.candidates or {}
            if #results == 1 then
                local item = AddonBrowserCenter.Registry:Get(results[1])
                lines[#lines + 1] = "Likely problem addon:"
                lines[#lines + 1] = ((item and item.title) or results[1]) .. "  (" .. results[1] .. ")"
                lines[#lines + 1] = ""
                lines[#lines + 1] = "Choose Restore Original Setup to put everything back exactly as it was, or restore everything while keeping this suspect disabled."
            elseif #results > 1 then
                lines[#lines + 1] = "Possible problem addons: " .. tostring(#results)
                lines[#lines + 1] = ""
                for _, name in ipairs(results) do
                    local item = AddonBrowserCenter.Registry:Get(name)
                    lines[#lines + 1] = "- " .. ((item and item.title) or name) .. " (" .. name .. ")"
                end
                lines[#lines + 1] = ""
                lines[#lines + 1] = "The problem may involve an interaction between addons or may not have reproduced consistently."
            else
                lines[#lines + 1] = "No single addon was isolated."
                lines[#lines + 1] = ""
                lines[#lines + 1] = "Restore your original setup. If the issue continues, try a smaller manual selection or test addons that commonly interact with each other."
            end
            self.troubleYesButton:Hide()
            self.troubleNoButton:Hide()
            self.troubleRepeatButton:Hide()
            self.troubleRestoreButton:Show()
            if #results == 1 then self.troubleKeepButton:Show() else self.troubleKeepButton:Hide() end
        elseif session.phase == "error" then
            self.troubleStep:SetText("Troubleshooting paused - a change could not be applied")
            lines[#lines + 1] = "Addon Browser Center could not continue the test safely."
            lines[#lines + 1] = ""
            lines[#lines + 1] = tostring(session.lastError or "Unknown error")
            lines[#lines + 1] = ""
            lines[#lines + 1] = "Restore your original addon setup before trying again."
            self.troubleYesButton:Hide()
            self.troubleNoButton:Hide()
            self.troubleRepeatButton:Hide()
            self.troubleKeepButton:Hide()
            self.troubleRestoreButton:Show()
        elseif session.awaitingAnswer then
            self.troubleStep:SetText("Step 2 - Round " .. tostring(session.round or 1) .. " - " .. tostring(remaining) .. " addons still being checked")
            lines[#lines + 1] = "Did your original problem happen while playing after the last reload?"
            lines[#lines + 1] = ""
            lines[#lines + 1] = "YES - Problem happened"
            lines[#lines + 1] = "ABC will keep testing the addons that were still enabled during this round."
            lines[#lines + 1] = ""
            lines[#lines + 1] = "NO - Problem disappeared"
            lines[#lines + 1] = "ABC will focus on the addons that were temporarily disabled during this round."
            lines[#lines + 1] = ""
            lines[#lines + 1] = "Not sure? Use Reload & Test Again before answering."
            lines[#lines + 1] = "Temporarily disabled this round: " .. tostring(#(session.currentTest or {}))
            self.troubleYesButton:Show()
            self.troubleNoButton:Show()
            self.troubleRepeatButton:Show()
            self.troubleRestoreButton:Show()
            self.troubleKeepButton:Hide()
        else
            self.troubleStep:SetText("Preparing the next test")
            lines[#lines + 1] = "Addon Browser Center is preparing another test round."
            lines[#lines + 1] = "Your original setup remains saved and can be restored at any time."
            self.troubleYesButton:Hide()
            self.troubleNoButton:Hide()
            self.troubleRepeatButton:Hide()
            self.troubleRestoreButton:Show()
            self.troubleKeepButton:Hide()
        end
    end
    self.troubleStatus:SetText(table.concat(lines, "\n"))

    local recent = T:GetRecentHistory()
    local historyText = "Recent tests: "
    if #recent == 0 then
        historyText = historyText .. "none yet"
    else
        local bits = {}
        for i = 1, math.min(#recent, 3) do
            local entry = recent[i]
            local result = entry.result and entry.result[1]
            local item = result and AddonBrowserCenter.Registry:Get(result)
            local label = (item and item.title) or result or entry.status or "finished"
            bits[#bits + 1] = label .. " (" .. tostring(entry.rounds or 0) .. " rounds)"
        end
        historyText = historyText .. table.concat(bits, "  |  ")
    end
    self.troubleHistory:SetText(historyText)
end

function UI:GetWindowsDateExportScrollRange()
    if not self.windowsDateExportScroll then return 0 end
    local child = self.windowsDateExportScrollChild or self.windowsDateExportEdit
    if not child then return 0 end
    return math.max(0, (child:GetHeight() or 1) - (self.windowsDateExportScroll:GetHeight() or 1))
end

function UI:SetWindowsDateExportScroll(value)
    if not self.windowsDateExportScroll then return end
    local range = self:GetWindowsDateExportScrollRange()
    value = tonumber(value) or 0
    if value < 0 then value = 0 elseif value > range then value = range end
    self.windowsDateExportScrollValue = value
    self.windowsDateExportScroll:SetVerticalScroll(value)
end

function UI:RefreshWindowsDateExport()
    if not self.windowsDateExportEdit then return end
    local service = AddonBrowserCenter.WindowsDateExport
    local script,count,sourceLabel,modeLabel
    if service and service.Generate then
        script,count,sourceLabel,modeLabel = service:Generate(self.windowsDateExportMode or "raw", self.windowsDateExportSource or "firstSeen")
    else
        script = "# Addon Browser Center Folder Date Export is unavailable.\n# The built-in export service did not initialize."
        count,sourceLabel,modeLabel = 0,"Unavailable","Unavailable"
    end
    script=tostring(script or ""); count=tonumber(count) or 0
    sourceLabel=tostring(sourceLabel or "First Seen"); modeLabel=tostring(modeLabel or "Raw Data")
    self.windowsDateExportModeButton.label:SetText("Output: "..modeLabel)
    self.windowsDateExportSourceButton.label:SetText("Date: "..sourceLabel)
    self.windowsDateExportCount:SetText(tostring(count).." installed addon folder(s) have a usable "..sourceLabel.." timestamp. Output: "..modeLabel..".")
    local _,nl=string.gsub(script,"\n","\n"); local h=math.max(330,(nl+4)*15)
    self.windowsDateExportScrollChild:SetHeight(h); self.windowsDateExportEdit:SetHeight(h)
    self.windowsDateExportEdit:SetText(script)
    if self.windowsDateExportEdit.SetCursorPosition then self.windowsDateExportEdit:SetCursorPosition(0) end
    self.windowsDateExportEdit:ClearFocus()
    local t=AddonBrowserCenter.Themes:GetCurrent(); self.windowsDateExportEdit:SetTextColor(unpackColor(t.text))
    if self.windowsDateExportScroll.UpdateScrollChildRect then self.windowsDateExportScroll:UpdateScrollChildRect() end
    self:SetWindowsDateExportScroll(0)
end

function UI:ShowWindowsDateExportModeMenu()
    local service=AddonBrowserCenter.WindowsDateExport; if not service then return end
    local items={}
    for _,mode in ipairs(service.modes or {}) do local key,label=mode.key,mode.label; items[#items+1]={label=label,checked=(UI.windowsDateExportMode or "raw")==key,action=function() UI.windowsDateExportMode=key; UI:RefreshWindowsDateExport() end} end
    self:ShowChoiceMenu(self.windowsDateExportModeButton,items,220)
end

function UI:ShowWindowsDateExportSourceMenu()
    local service=AddonBrowserCenter.WindowsDateExport; if not service then return end
    local items={}
    for _,source in ipairs(service.sources or {}) do local key,label=source.key,source.label; items[#items+1]={label=label,checked=(UI.windowsDateExportSource or "firstSeen")==key,action=function() UI.windowsDateExportSource=key; UI:RefreshWindowsDateExport() end} end
    self:ShowChoiceMenu(self.windowsDateExportSourceButton,items,226)
end

function UI:ShowWindowsDateExport()
    if not self.windowsDateExportFrame then return end
    self:HideChoiceMenu(); self.windowsDateExportMode=self.windowsDateExportMode or "raw"; self.windowsDateExportSource=self.windowsDateExportSource or "firstSeen"
    self:RefreshWindowsDateExport(); self.windowsDateExportFrame:Show()
end

function UI:HideWindowsDateExport()
    self:HideChoiceMenu()
    if self.windowsDateExportEdit then self.windowsDateExportEdit:ClearFocus() end
    if self.windowsDateExportFrame then self.windowsDateExportFrame:Hide() end
end

function UI:CreateWindowsDateExportDialog(parent)
    if self.windowsDateExportFrame then return end
    local frame=self:CreatePanel(parent); self.windowsDateExportFrame=frame
    frame:SetWidth(760); frame:SetHeight(520); frame:SetPoint("CENTER",parent,"CENTER",0,0); frame:SetFrameStrata("DIALOG"); frame:SetFrameLevel((parent:GetFrameLevel() or 1)+80); frame:SetClampedToScreen(true); frame:EnableMouse(true); frame:Hide()
    local title=self:CreateLabel(frame,"Folder Date Export","GameFontNormalLarge","LEFT"); title:SetPoint("TOPLEFT",frame,"TOPLEFT",16,-14)
    local subtitle=self:CreateLabel(frame,"Export observed folder dates as raw text, Windows PowerShell, or Linux shell. Raw Data is the safe platform-neutral default; executable modes start in preview-only mode.","GameFontHighlightSmall","LEFT")
    subtitle:SetPoint("TOPLEFT",title,"BOTTOMLEFT",0,-8); subtitle:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-16,-8); subtitle:SetHeight(42); subtitle:SetJustifyV("TOP")
    self.windowsDateExportModeButton=self:CreateButton(frame,"Output: Raw Data",176,26); self.windowsDateExportModeButton:SetPoint("TOPLEFT",subtitle,"BOTTOMLEFT",0,-10); self.windowsDateExportModeButton:SetScript("OnClick",function() UI:ShowWindowsDateExportModeMenu() end)
    self.windowsDateExportSourceButton=self:CreateButton(frame,"Date: First Seen",190,26); self.windowsDateExportSourceButton:SetPoint("LEFT",self.windowsDateExportModeButton,"RIGHT",8,0); self.windowsDateExportSourceButton:SetScript("OnClick",function() UI:ShowWindowsDateExportSourceMenu() end)
    local regen=self:CreateButton(frame,"Regenerate",100,26); regen:SetPoint("LEFT",self.windowsDateExportSourceButton,"RIGHT",8,0); regen:SetScript("OnClick",function() UI:RefreshWindowsDateExport() end)
    local copy=self:CreateButton(frame,"Select for Copy",112,26); copy:SetPoint("LEFT",regen,"RIGHT",8,0); copy:SetScript("OnClick",function() UI.windowsDateExportEdit:SetFocus(); UI.windowsDateExportEdit:HighlightText(); AddonBrowserCenter:Print("Export selected. Press Ctrl+C to copy it.") end)
    local close=self:CreateButton(frame,"Close",72,26); close:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-16,-74); close:SetScript("OnClick",function() UI:HideWindowsDateExport() end)
    self.windowsDateExportCount=self:CreateLabel(frame,"","GameFontHighlightSmall","LEFT"); self.windowsDateExportCount:SetPoint("TOPLEFT",self.windowsDateExportModeButton,"BOTTOMLEFT",0,-9); self.windowsDateExportCount:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-16,-9)
    local scroll=CreateFrame("ScrollFrame",nil,frame); self.windowsDateExportScroll=scroll; scroll:SetPoint("TOPLEFT",self.windowsDateExportCount,"BOTTOMLEFT",0,-8); scroll:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-38,42); scroll:EnableMouseWheel(true); scroll:SetScript("OnMouseWheel",function(_,delta) UI:SetWindowsDateExportScroll((UI.windowsDateExportScrollValue or 0)-(delta or 0)*42) end)
    local child=CreateFrame("Frame",nil,scroll); self.windowsDateExportScrollChild=child; child:SetWidth(696); child:SetHeight(330); child:SetPoint("TOPLEFT",scroll,"TOPLEFT",0,0); scroll:SetScrollChild(child)
    local edit=CreateFrame("EditBox",nil,child); self.windowsDateExportEdit=edit; makeBackdrop(edit,8); edit:SetPoint("TOPLEFT",child,"TOPLEFT",0,0); edit:SetPoint("TOPRIGHT",child,"TOPRIGHT",0,0); edit:SetHeight(330); edit:SetFontObject(ChatFontNormal); edit:SetAutoFocus(false); edit:SetMultiLine(true); edit:SetMaxLetters(65535); edit:SetTextInsets(7,7,7,7); if edit.SetJustifyH then edit:SetJustifyH("LEFT") end; if edit.SetJustifyV then edit:SetJustifyV("TOP") end; edit:SetTextColor(1,1,1,1); edit:SetScript("OnEscapePressed",function(self) self:ClearFocus() end); edit:SetScript("OnTabPressed",function(self) self:Insert("    ") end); self.editBoxes[#self.editBoxes+1]=edit
    local up=self:CreateButton(frame,"^",20,20); up:SetPoint("TOPLEFT",scroll,"TOPRIGHT",6,0); up:SetScript("OnClick",function() UI:SetWindowsDateExportScroll((UI.windowsDateExportScrollValue or 0)-84) end)
    local down=self:CreateButton(frame,"v",20,20); down:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",6,0); down:SetScript("OnClick",function() UI:SetWindowsDateExportScroll((UI.windowsDateExportScrollValue or 0)+84) end)
    local top=self:CreateButton(frame,"Top",30,20); top:SetPoint("TOPLEFT",up,"BOTTOMLEFT",-5,-6); top:SetScript("OnClick",function() UI:SetWindowsDateExportScroll(0) end)
    local bottom=self:CreateButton(frame,"End",30,20); bottom:SetPoint("BOTTOMLEFT",down,"TOPLEFT",-5,6); bottom:SetScript("OnClick",function() UI:SetWindowsDateExportScroll(UI:GetWindowsDateExportScrollRange()) end)
    local foot=self:CreateLabel(frame,"Raw Data is platform-neutral. Windows PowerShell sets CreationTime; Linux Shell sets folder modification time (mtime). Preview executable modes before applying.","GameFontHighlightSmall","LEFT"); foot:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",16,15); foot:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-16,15)
end

function UI:CreateDiagnosticsPanel(parent)
    local panel = self:CreatePanel(parent)
    self.diagnosticsPanel = panel

    self.diagTitle = self:CreateLabel(panel, "Diagnostics", "GameFontNormalLarge", "LEFT")
    self.diagTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.diagSummary = self:CreateLabel(panel, "", "GameFontHighlight", "LEFT")
    self.diagSummary:SetPoint("TOPLEFT", self.diagTitle, "BOTTOMLEFT", 0, -14)
    self.diagSummary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -16)
    self.diagSummary:SetJustifyV("TOP")

    self.diagRefreshMeta = self:CreateButton(panel, "Refresh Metadata", 130, 26)
    self.diagRefreshMeta:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 16, 16)
    self.diagRefreshMeta:SetScript("OnClick", function()
        AddonBrowserCenter.Registry:Refresh(true)
        AddonBrowserCenter.State:SyncRegistryWithoutLosingStaged()
        UI:RefreshAll()
    end)

    self.diagRefreshMemory = self:CreateButton(panel, "Refresh Memory", 130, 26)
    self.diagRefreshMemory:SetPoint("LEFT", self.diagRefreshMeta, "RIGHT", 8, 0)
    self.diagRefreshMemory:SetScript("OnClick", function()
        AddonBrowserCenter.Registry:UpdateMemory()
        UI:RefreshAll()
    end)

    self.diagResetDates = self:CreateButton(panel, "Reset Presence History", 150, 26)
    self.diagResetDates:SetPoint("LEFT", self.diagRefreshMemory, "RIGHT", 8, 0)
    self.diagResetDates:SetScript("OnClick", function()
        UI:Confirm("Reset all Addon Browser Center observed presence/version history? Current installed addons will become a new baseline dated now. Profiles, folders, protection, column settings and other configuration are kept.", function()
            AddonBrowserCenter.DB:ResetFirstSeenHistory(AddonBrowserCenter.Registry.items)
            AddonBrowserCenter.Registry:Refresh(false)
            AddonBrowserCenter.State:SyncRegistryWithoutLosingStaged()
            UI:RefreshAll()
            AddonBrowserCenter:Print("Presence history reset. Current addons are now the new baseline.")
        end, "Reset History", "Reset Presence History")
    end)

    self.diagFolderDates = self:CreateButton(panel, "Folder Date Export", 150, 26)
    self.diagFolderDates:SetPoint("LEFT", self.diagResetDates, "RIGHT", 8, 0)
    self.diagFolderDates:SetScript("OnClick", function() UI:ShowWindowsDateExport() end)

    self.diagResetDatabase = self:CreateButton(panel, "Reset Database", 120, 26)
    self.diagResetDatabase.danger = true
    self.diagResetDatabase:SetPoint("LEFT", self.diagFolderDates, "RIGHT", 8, 0)
    self.diagResetDatabase:SetScript("OnClick", function()
        UI:Confirm("Reset the entire Addon Browser Center database? This deletes profiles, virtual folders, protection choices, First Seen dates, theme/UI settings and all other Addon Browser Center saved data. The UI will reload.", function()
            AddonBrowserCenter.DB:ResetAllData()
            ReloadUI()
        end, "Reset Everything", "Reset Database")
    end)
end

function UI:GetGameMenuPlacementDefinitions()
    return {
        { key = "inside", label = "Inside Menu" },
        { key = "above", label = "Above Menu" },
        { key = "below", label = "Below Menu" },
        { key = "left", label = "Left Side" },
        { key = "right", label = "Right Side" },
    }
end

function UI:GetGameMenuSideLabelDefinitions()
    return {
        { key = "abc", label = "ABC" },
        { key = "browser", label = "Addon Browser" },
        { key = "full", label = "Addon Browser Center" },
    }
end

function UI:GetDefinitionLabel(defs, key, fallback)
    for _, def in ipairs(defs or {}) do if def.key == key then return def.label end end
    return fallback or tostring(key or "")
end

function UI:ShowGameMenuPlacementMenu(anchor)
    local cfg = AddonBrowserCenter.DB.data.config.gameMenu
    local items = {{ label = "ESC MENU PLACEMENT", header = true }}
    for _, def in ipairs(self:GetGameMenuPlacementDefinitions()) do
        local key, label = def.key, def.label
        items[#items + 1] = { label = label, checked = cfg.placement == key, action = function()
            cfg.placement = key
            UI:ApplyGameMenuSettings()
            UI:RefreshSettings()
        end }
    end
    self:ShowChoiceMenu(anchor, items, 210)
end

function UI:ShowGameMenuSideLabelMenu(anchor)
    local cfg = AddonBrowserCenter.DB.data.config.gameMenu
    local items = {{ label = "SIDE BUTTON LABEL", header = true }}
    for _, def in ipairs(self:GetGameMenuSideLabelDefinitions()) do
        local key, label = def.key, def.label
        items[#items + 1] = { label = label, checked = cfg.sideLabel == key, action = function()
            cfg.sideLabel = key
            UI:ApplyGameMenuSettings()
            UI:RefreshSettings()
        end }
    end
    self:ShowChoiceMenu(anchor, items, 220)
end

function UI:ShowSettingsThemeMenu(anchor)
    local _, current = AddonBrowserCenter.Themes:GetCurrent()
    local items = {{ label = "THEME", header = true }}
    for _, name in ipairs(AddonBrowserCenter.Themes.order or {}) do
        local themeName = name
        items[#items + 1] = { label = themeName, checked = current == themeName, action = function()
            AddonBrowserCenter.Themes:Set(themeName)
            UI:ApplyTheme()
            UI:RefreshSettings()
        end }
    end
    self:ShowChoiceMenu(anchor, items, 250)
end

function UI:ShowSettingsFilterMatchMenu(anchor)
    local cfg = AddonBrowserCenter.DB.data.config
    self:ShowChoiceMenu(anchor, {
        { label = "FILTER MATCH MODE", header = true },
        { label = "Match All", checked = cfg.filterMatch ~= "any", action = function() cfg.filterMatch = "all"; UI:RefreshAddonList(); UI:RefreshSettings() end },
        { label = "Match Any", checked = cfg.filterMatch == "any", action = function() cfg.filterMatch = "any"; UI:RefreshAddonList(); UI:RefreshSettings() end },
    }, 210)
end

function UI:ShowSettingsDependencyPolicyMenu(anchor)
    local cfg = AddonBrowserCenter.DB.data.config
    local items = {{ label = "DEPENDENT DISABLE POLICY", header = true }}
    for _, def in ipairs(self:GetDependentDisablePolicyDefinitions()) do
        local key, label = def.key, def.label
        items[#items + 1] = { label = label, checked = self:GetDependentDisablePolicy() == key, action = function()
            cfg.dependentDisablePolicy = key
            UI:RefreshDependencies()
            UI:RefreshSettings()
        end }
    end
    self:ShowChoiceMenu(anchor, items, 230)
end

function UI:CreateSettingsPanel(parent)
    local panel = self:CreatePanel(parent)
    self.settingsPanel = panel

    self.settingsTitle = self:CreateLabel(panel, "Settings", "GameFontNormalLarge", "LEFT")
    self.settingsTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    self.settingsHint = self:CreateLabel(panel, "General startup behavior, ESC-menu launcher placement, appearance/behavior shortcuts, and safe reset controls. Unloaded startup targets fall back to Addons.", "GameFontHighlightSmall", "LEFT")
    self.settingsHint:SetPoint("TOPLEFT", self.settingsTitle, "BOTTOMLEFT", 0, -7)
    self.settingsHint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -7)

    local left = self:CreatePanel(panel)
    self.settingsGeneralPanel = left
    left:SetPoint("TOPLEFT", self.settingsHint, "BOTTOMLEFT", 0, -12)
    left:SetWidth(382)
    left:SetHeight(174)
    local generalTitle = self:CreateLabel(left, "General", "GameFontNormal", "LEFT")
    generalTitle:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -10)
    local basicLabel = self:CreateLabel(left, "Basic mode opens to", "GameFontHighlightSmall", "LEFT")
    basicLabel:SetPoint("TOPLEFT", generalTitle, "BOTTOMLEFT", 0, -12)
    self.settingsBasicStartupButton = self:CreateButton(left, "Last selected tab", 210, 24)
    self.settingsBasicStartupButton:SetPoint("TOPLEFT", basicLabel, "BOTTOMLEFT", 0, -4)
    self.settingsBasicStartupButton:SetScript("OnClick", function(self) UI:ShowStartupChoiceMenu("basic", self) end)
    local advancedLabel = self:CreateLabel(left, "Advanced mode opens to", "GameFontHighlightSmall", "LEFT")
    advancedLabel:SetPoint("TOPLEFT", self.settingsBasicStartupButton, "BOTTOMLEFT", 0, -10)
    self.settingsAdvancedStartupButton = self:CreateButton(left, "Last selected tab", 210, 24)
    self.settingsAdvancedStartupButton:SetPoint("TOPLEFT", advancedLabel, "BOTTOMLEFT", 0, -4)
    self.settingsAdvancedStartupButton:SetScript("OnClick", function(self) UI:ShowStartupChoiceMenu("advanced", self) end)
    self.settingsRememberedText = self:CreateLabel(left, "", "GameFontHighlightSmall", "LEFT")
    self.settingsRememberedText:SetPoint("LEFT", self.settingsBasicStartupButton, "RIGHT", 12, -32)
    self.settingsRememberedText:SetWidth(136)
    self.settingsRememberedText:SetHeight(72)
    self.settingsRememberedText:SetJustifyV("TOP")

    local right = self:CreatePanel(panel)
    self.settingsLauncherPanel = right
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
    right:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    right:SetHeight(174)
    local launcherTitle = self:CreateLabel(right, "ESC Menu Launcher", "GameFontNormal", "LEFT")
    launcherTitle:SetPoint("TOPLEFT", right, "TOPLEFT", 12, -10)
    self.settingsLauncherToggle = self:CreateButton(right, "Launcher: On", 112, 24)
    self.settingsLauncherToggle:SetPoint("TOPLEFT", launcherTitle, "BOTTOMLEFT", 0, -12)
    self.settingsLauncherToggle:SetScript("OnClick", function()
        local gm=AddonBrowserCenter.DB.data.config.gameMenu; gm.enabled=not (gm.enabled~=false); UI:ApplyGameMenuSettings(); UI:RefreshSettings()
    end)
    self.settingsLauncherPlacement = self:CreateButton(right, "Placement: Inside", 154, 24)
    self.settingsLauncherPlacement:SetPoint("LEFT", self.settingsLauncherToggle, "RIGHT", 8, 0)
    self.settingsLauncherPlacement:SetScript("OnClick", function(self) UI:ShowGameMenuPlacementMenu(self) end)
    self.settingsLauncherSideLabel = self:CreateButton(right, "Side label: ABC", 154, 24)
    self.settingsLauncherSideLabel:SetPoint("TOPLEFT", self.settingsLauncherToggle, "BOTTOMLEFT", 0, -8)
    self.settingsLauncherSideLabel:SetScript("OnClick", function(self) UI:ShowGameMenuSideLabelMenu(self) end)
    self.settingsLauncherReset = self:CreateButton(right, "Reset Launcher", 112, 24)
    self.settingsLauncherReset:SetPoint("LEFT", self.settingsLauncherSideLabel, "RIGHT", 8, 0)
    self.settingsLauncherReset:SetScript("OnClick", function()
        local gm=AddonBrowserCenter.DB.data.config.gameMenu; gm.enabled=true; gm.placement="inside"; gm.sideLabel="abc"; gm.offsetX=0; gm.offsetY=-1; UI:ApplyGameMenuSettings(); UI:RefreshSettings()
    end)
    local offsetLabel = self:CreateLabel(right, "Fine offset", "GameFontHighlightSmall", "LEFT")
    offsetLabel:SetPoint("TOPLEFT", self.settingsLauncherSideLabel, "BOTTOMLEFT", 0, -10)
    self.settingsOffsetXMinus = self:CreateButton(right, "X -10", 54, 22); self.settingsOffsetXMinus:SetPoint("TOPLEFT", offsetLabel, "BOTTOMLEFT", 0, -4)
    self.settingsOffsetXPlus = self:CreateButton(right, "X +10", 54, 22); self.settingsOffsetXPlus:SetPoint("LEFT", self.settingsOffsetXMinus, "RIGHT", 4, 0)
    self.settingsOffsetYMinus = self:CreateButton(right, "Y -10", 54, 22); self.settingsOffsetYMinus:SetPoint("LEFT", self.settingsOffsetXPlus, "RIGHT", 8, 0)
    self.settingsOffsetYPlus = self:CreateButton(right, "Y +10", 54, 22); self.settingsOffsetYPlus:SetPoint("LEFT", self.settingsOffsetYMinus, "RIGHT", 4, 0)
    self.settingsOffsetText = self:CreateLabel(right, "X 0 / Y -1", "GameFontHighlightSmall", "LEFT"); self.settingsOffsetText:SetPoint("LEFT", self.settingsOffsetYPlus, "RIGHT", 8, 0); self.settingsOffsetText:SetWidth(94)
    local function adjust(field, delta) local gm=AddonBrowserCenter.DB.data.config.gameMenu; gm[field]=(tonumber(gm[field]) or 0)+delta; UI:ApplyGameMenuSettings(); UI:RefreshSettings() end
    self.settingsOffsetXMinus:SetScript("OnClick",function() adjust("offsetX",-10) end); self.settingsOffsetXPlus:SetScript("OnClick",function() adjust("offsetX",10) end); self.settingsOffsetYMinus:SetScript("OnClick",function() adjust("offsetY",-10) end); self.settingsOffsetYPlus:SetScript("OnClick",function() adjust("offsetY",10) end)

    local behavior = self:CreatePanel(panel)
    self.settingsBehaviorPanel = behavior
    behavior:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -10)
    behavior:SetWidth(382)
    behavior:SetHeight(142)
    local behaviorTitle=self:CreateLabel(behavior,"Appearance & Behavior","GameFontNormal","LEFT"); behaviorTitle:SetPoint("TOPLEFT",behavior,"TOPLEFT",12,-10)
    self.settingsThemeButton=self:CreateButton(behavior,"Theme",210,24); self.settingsThemeButton:SetPoint("TOPLEFT",behaviorTitle,"BOTTOMLEFT",0,-12); self.settingsThemeButton:SetScript("OnClick",function(self) UI:ShowSettingsThemeMenu(self) end)
    self.settingsFilterMatchButton=self:CreateButton(behavior,"Filter: Match All",150,24); self.settingsFilterMatchButton:SetPoint("TOPLEFT",self.settingsThemeButton,"BOTTOMLEFT",0,-8); self.settingsFilterMatchButton:SetScript("OnClick",function(self) UI:ShowSettingsFilterMatchMenu(self) end)
    self.settingsDependencyPolicyButton=self:CreateButton(behavior,"Dependents: Warn + Ask",180,24); self.settingsDependencyPolicyButton:SetPoint("LEFT",self.settingsFilterMatchButton,"RIGHT",8,0); self.settingsDependencyPolicyButton:SetScript("OnClick",function(self) UI:ShowSettingsDependencyPolicyMenu(self) end)

    local maintenance = self:CreatePanel(panel)
    self.settingsMaintenancePanel = maintenance
    maintenance:SetPoint("TOPLEFT", right, "BOTTOMLEFT", 0, -10)
    maintenance:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
    maintenance:SetHeight(142)
    local maintTitle=self:CreateLabel(maintenance,"Maintenance","GameFontNormal","LEFT"); maintTitle:SetPoint("TOPLEFT",maintenance,"TOPLEFT",12,-10)
    self.settingsResetWindow=self:CreateButton(maintenance,"Reset Window",106,24); self.settingsResetWindow:SetPoint("TOPLEFT",maintTitle,"BOTTOMLEFT",0,-12); self.settingsResetWindow:SetScript("OnClick",function() UI:ResetWindow() end)
    self.settingsResetColumns=self:CreateButton(maintenance,"Reset Columns",106,24); self.settingsResetColumns:SetPoint("LEFT",self.settingsResetWindow,"RIGHT",8,0); self.settingsResetColumns:SetScript("OnClick",function() UI:ResetColumnLayout() end)
    self.settingsClearFilters=self:CreateButton(maintenance,"Clear Filters",100,24); self.settingsClearFilters:SetPoint("TOPLEFT",self.settingsResetWindow,"BOTTOMLEFT",0,-8); self.settingsClearFilters:SetScript("OnClick",function() UI:ClearFilters(); UI:RefreshSettings() end)
    self.settingsResetHistory=self:CreateButton(maintenance,"Reset Presence History",154,24); self.settingsResetHistory:SetPoint("LEFT",self.settingsClearFilters,"RIGHT",8,0); self.settingsResetHistory:SetScript("OnClick",function()
        UI:Confirm("Reset all Addon Browser Center observed presence/version history? Profiles, folders, modules, launcher and other settings are kept.",function() AddonBrowserCenter.DB:ResetFirstSeenHistory(AddonBrowserCenter.Registry.items); UI:RefreshAll(); UI:RefreshSettings() end,"Reset History","Reset Presence History")
    end)
    self.settingsOpenModules=self:CreateButton(maintenance,"Open Modules",106,24); self.settingsOpenModules:SetPoint("TOPLEFT",self.settingsClearFilters,"BOTTOMLEFT",0,-8); self.settingsOpenModules:SetScript("OnClick",function() UI:SetTab("modules") end)
end

function UI:RefreshSettings()
    if not self.settingsPanel then return end
    local cfg=AddonBrowserCenter.DB.data.config
    cfg.startupTabs=cfg.startupTabs or {basic="last",advanced="last"}; cfg.lastTabs=cfg.lastTabs or {basic="addons",advanced="addons"}
    local gm=cfg.gameMenu or {}; cfg.gameMenu=gm
    self.settingsBasicStartupButton.label:SetText("Open: "..self:GetStartupLabel("basic",cfg.startupTabs.basic or "last"))
    self.settingsAdvancedStartupButton.label:SetText("Open: "..self:GetStartupLabel("advanced",cfg.startupTabs.advanced or "last"))
    self.settingsRememberedText:SetText("Remembered tabs:\nBasic: "..self:GetStartupLabel("basic",cfg.lastTabs.basic or "addons").."\nAdvanced: "..self:GetStartupLabel("advanced",cfg.lastTabs.advanced or "addons"))
    self.settingsLauncherToggle.label:SetText(gm.enabled~=false and "Launcher: On" or "Launcher: Off")
    self.settingsLauncherPlacement.label:SetText("Placement: "..self:GetDefinitionLabel(self:GetGameMenuPlacementDefinitions(),gm.placement or "inside","Inside Menu"))
    self.settingsLauncherSideLabel.label:SetText("Side label: "..self:GetDefinitionLabel(self:GetGameMenuSideLabelDefinitions(),gm.sideLabel or "abc","ABC"))
    self.settingsOffsetText:SetText("X "..tostring(tonumber(gm.offsetX) or 0).." / Y "..tostring(tonumber(gm.offsetY) or -1))
    local _,themeName=AddonBrowserCenter.Themes:GetCurrent(); self.settingsThemeButton.label:SetText("Theme: "..themeName)
    self.settingsFilterMatchButton.label:SetText(cfg.filterMatch=="any" and "Filter: Match Any" or "Filter: Match All")
    self.settingsDependencyPolicyButton.label:SetText("Dependents: "..self:GetDependentDisablePolicyLabel())
end

function UI:CreateModulesPanel(parent)
    local panel = self:CreatePanel(parent)
    self.modulesPanel = panel

    self.modulesTitle = self:CreateLabel(panel, "Modules", "GameFontNormalLarge", "LEFT")
    self.modulesTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)

    self.modulesHint = self:CreateLabel(panel, "Loaded = active now. Disabled = resident but inactive and can be enabled immediately. Unloaded = not initialized this session; crossing the Unloaded boundary requires /reload.", "GameFontHighlightSmall", "LEFT")
    self.modulesHint:SetPoint("TOPLEFT", self.modulesTitle, "BOTTOMLEFT", 0, -8)
    self.modulesHint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -8)
    self.modulesHint:SetHeight(30)
    self.modulesHint:SetJustifyV("TOP")

    self.modulesSummary = self:CreateLabel(panel, "", "GameFontHighlightSmall", "LEFT")
    self.modulesSummary:SetPoint("TOPLEFT", self.modulesHint, "BOTTOMLEFT", 0, -4)
    self.modulesSummary:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -4)
    self.modulesSummary:SetHeight(20)

    self.modulesRecommendedButton = self:CreateButton(panel, "Recommended Defaults", 148, 26)
    self.modulesRecommendedButton:SetPoint("TOPLEFT", self.modulesSummary, "BOTTOMLEFT", 0, -6)
    self.modulesRecommendedButton:SetScript("OnClick", function()
        UI:Confirm("Apply the recommended lighter module setup? Profiles, Folders and Dependencies stay Loaded; Load Metadata and Diagnostics become Disabled; Import, Performance and Troubleshooting become Unloaded after reload. Your saved feature data is not deleted.", function()
            local ok, reloadNeeded, failures = AddonBrowserCenter.Modules:ApplyRecommendedDefaults()
            for _, text in ipairs(failures or {}) do AddonBrowserCenter:Print(text) end
            UI:RefreshModules(); UI:RefreshTabs(); UI:SetTab("modules", true)
            if reloadNeeded then AddonBrowserCenter:Print("Recommended module states saved. /reload is required to finish Unloaded state changes.")
            elseif ok then AddonBrowserCenter:Print("Recommended module states applied.") end
        end, "Apply Defaults", "Recommended Module Defaults")
    end)

    self.modulesLoadAllButton = self:CreateButton(panel, "Set All Loaded", 112, 26)
    self.modulesLoadAllButton:SetPoint("LEFT", self.modulesRecommendedButton, "RIGHT", 8, 0)
    self.modulesLoadAllButton:SetScript("OnClick", function()
        local _, reloadNeeded, failures = AddonBrowserCenter.Modules:SetAllLoaded()
        for _, text in ipairs(failures or {}) do AddonBrowserCenter:Print(text) end
        UI:RefreshModules(); UI:RefreshTabs()
        if reloadNeeded then AddonBrowserCenter:Print("All modules are configured Loaded. /reload is required for modules that are currently Unloaded.") end
    end)

    self.modulesReloadButton = self:CreateButton(panel, "Reload UI", 88, 26)
    self.modulesReloadButton:SetPoint("LEFT", self.modulesLoadAllButton, "RIGHT", 8, 0)
    self.modulesReloadButton:SetScript("OnClick", function() ReloadUI() end)

    self.modulesDateExportButton = self:CreateButton(panel, "Folder Date Export", 140, 26)
    self.modulesDateExportButton:SetPoint("LEFT", self.modulesReloadButton, "RIGHT", 8, 0)
    self.modulesDateExportButton:SetScript("OnClick", function() UI:ShowWindowsDateExport() end)

    local list = self:CreatePanel(panel)
    self.modulesListPanel = list
    list:SetPoint("TOPLEFT", self.modulesRecommendedButton, "BOTTOMLEFT", 0, -10)
    list:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -10)
    list:SetHeight((self.MODULE_ROW_HEIGHT * 8) + 12)

    self.moduleRows = {}
    for i, key in ipairs(AddonBrowserCenter.Modules.order or {}) do
        local moduleKey = key
        local row = CreateFrame("Frame", nil, list)
        row:SetHeight(self.MODULE_ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -6 - ((i - 1) * self.MODULE_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -6, -6 - ((i - 1) * self.MODULE_ROW_HEIGHT))
        row.bg = row:CreateTexture(nil, "BACKGROUND")
        row.bg:SetAllPoints(row)
        row.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        row.key = moduleKey

        row.name = self:CreateLabel(row, "", "GameFontNormalSmall", "LEFT")
        row.name:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.name:SetWidth(134)
        row.weight = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.weight:SetPoint("LEFT", row, "LEFT", 142, 0)
        row.weight:SetWidth(102)

        row.description = self:CreateLabel(row, "", "GameFontHighlightSmall", "LEFT")
        row.description:SetPoint("LEFT", row, "LEFT", 248, 0)
        row.description:SetPoint("RIGHT", row, "RIGHT", -260, 0)
        row.description:SetHeight(26)
        row.description:SetJustifyV("MIDDLE")

        row.status = self:CreateLabel(row, "", "GameFontHighlightSmall", "RIGHT")
        row.status:SetPoint("RIGHT", row, "RIGHT", -104, 0)
        row.status:SetWidth(152)

        row.stateButton = self:CreateButton(row, "Loaded", 94, 24)
        row.stateButton:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.stateButton:SetScript("OnClick", function(self) UI:ShowModuleStateMenu(moduleKey, self) end)
        self.moduleRows[#self.moduleRows + 1] = row
    end

end

function UI:RefreshModules()
    if not self.modulesPanel or not self.moduleRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local counts = { loaded = 0, disabled = 0, unloaded = 0 }
    local pending = 0

    for i, row in ipairs(self.moduleRows) do
        local key = row.key
        local def = AddonBrowserCenter.Modules:GetDefinition(key)
        local runtime = AddonBrowserCenter.Modules:GetRuntimeState(key)
        local configured = AddonBrowserCenter.Modules:GetConfiguredState(key)
        local isPending = runtime ~= configured
        counts[runtime] = (counts[runtime] or 0) + 1
        if isPending then pending = pending + 1 end

        row.name:SetText(def.label)
        row.weight:SetText(tostring(def.weight or "Unknown"))
        row.description:SetText(def.description or "")
        local stateLabel = runtime == "loaded" and "Loaded" or (runtime == "disabled" and "Disabled" or "Unloaded")
        local configuredLabel = configured == "loaded" and "Loaded" or (configured == "disabled" and "Disabled" or "Unloaded")
        row.status:SetText(isPending and (stateLabel .. " -> " .. configuredLabel .. "*") or stateLabel)
        row.stateButton.label:SetText(configuredLabel)
        row.stateButton.moduleState = configured == "unloaded" and "unloaded" or (configured == "disabled" and "disabled" or nil)
        self:StyleButton(row.stateButton)

        if i % 2 == 0 then row.bg:SetVertexColor(unpackColor(t.rowAlt or t.panel2)) else row.bg:SetVertexColor(unpackColor(t.row or t.panel)) end
        setTextColor(row.name, runtime == "unloaded" and t.disabled or t.text)
        setTextColor(row.weight, t.muted)
        setTextColor(row.description, runtime == "unloaded" and t.disabled or t.muted)
        setTextColor(row.status, isPending and (t.warn or t.accent) or (runtime == "loaded" and t.good or (runtime == "disabled" and t.warn or t.disabled)))
    end

    self.modulesSummary:SetText(string.format("Current session: %d Loaded  |  %d Disabled  |  %d Unloaded%s", counts.loaded or 0, counts.disabled or 0, counts.unloaded or 0, pending > 0 and ("  |  " .. pending .. " reload-pending") or ""))
    if pending > 0 then self.modulesReloadButton:Show() else self.modulesReloadButton:Hide() end
end

function UI:CreateModuleGatePanel(parent)
    local panel = self:CreatePanel(parent)
    self.moduleGatePanel = panel

    self.moduleGateTitle = self:CreateLabel(panel, "Module unavailable", "GameFontNormalLarge", "LEFT")
    self.moduleGateTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -28)

    self.moduleGateText = self:CreateLabel(panel, "", "GameFontHighlight", "LEFT")
    self.moduleGateText:SetPoint("TOPLEFT", self.moduleGateTitle, "BOTTOMLEFT", 0, -16)
    self.moduleGateText:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -24, -16)
    self.moduleGateText:SetHeight(120)
    self.moduleGateText:SetJustifyV("TOP")

    self.moduleGateAction = self:CreateButton(panel, "Enable Now", 154, 30)
    self.moduleGateAction:SetPoint("TOPLEFT", self.moduleGateText, "BOTTOMLEFT", 0, -12)
    self.moduleGateAction:SetScript("OnClick", function()
        local key = UI.moduleGateKey
        if not key then return end
        local runtime = AddonBrowserCenter.Modules:GetRuntimeState(key)
        local configured = AddonBrowserCenter.Modules:GetConfiguredState(key)
        if runtime == "unloaded" and configured == "loaded" then
            ReloadUI()
            return
        end
        local ok, result = AddonBrowserCenter.Modules:SetState(key, "loaded")
        if not ok then AddonBrowserCenter:Print(result); return end
        if result == "reload" then AddonBrowserCenter:Print("Module configured Loaded. Reload the UI to initialize it.") end
        UI:RefreshModules(); UI:RefreshTabs(); UI:SetTab(AddonBrowserCenter.Modules:GetDefinition(key).tab, true)
    end)

    self.moduleGateModulesButton = self:CreateButton(panel, "Open Modules", 118, 30)
    self.moduleGateModulesButton:SetPoint("LEFT", self.moduleGateAction, "RIGHT", 8, 0)
    self.moduleGateModulesButton:SetScript("OnClick", function()
        UI:SetMode("advanced", true)
        UI:SetTab("modules")
    end)
end

function UI:CreateAboutPanel(parent)
    local panel = self:CreatePanel(parent)
    self.aboutPanel = panel

    self.aboutTitle = self:CreateLabel(panel, "Addon Browser Center", "GameFontNormalLarge", "LEFT")
    self.aboutTitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -18)

    self.aboutSubtitle = self:CreateLabel(panel, "", "GameFontHighlight", "LEFT")
    self.aboutSubtitle:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -58)
    self.aboutSubtitle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -58)
    self.aboutSubtitle:SetHeight(142)
    self.aboutSubtitle:SetJustifyV("TOP")

    self.aboutCommands = self:CreateLabel(panel, "", "GameFontHighlightSmall", "LEFT")
    self.aboutCommands:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -220)
    self.aboutCommands:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -220)
    self.aboutCommands:SetJustifyV("TOP")
end

function UI:RefreshAbout()
    if not self.aboutSubtitle then return end
    local titanDetected = (AddonBrowserCenter.Titan and AddonBrowserCenter.Titan.button) and "Yes" or "No"
    local body = {
        "Version: " .. AddonBrowserCenter.VERSION,
        "Target client: " .. AddonBrowserCenter.CLIENT .. " / Interface 30300",
        "Author / maintainer: Sinus_Iridum",
        "",
        "Addon Browser Center is a standalone addon manager with Basic and Advanced interfaces sharing the same backend.",
        "It requires no Ace3, LibStub, SharedMedia, or other third-party library. Titan Panel support is optional.",
        "Titan Panel launcher detected: " .. titanDetected,
        "Migration importer: ACP saved sets (Advanced -> Import)",
        "Settings: startup tabs, ESC launcher placement, themes/behavior and maintenance shortcuts.",
        "Modules: Loaded / Disabled / Unloaded with reload-gated unloading.",
        "Explorer columns, presence/history tracking, combined filters, and Folder Date Export are built in.",
    }
    self.aboutSubtitle:SetText(table.concat(body, "\n"))

    local details = {
        "Commands",
        "/abc - open or close Addon Browser Center",
        "/abc basic - switch to Basic mode",
        "/abc advanced - switch to Advanced mode",
        "/abc settings - open Advanced mode directly on Settings",
        "/abc modules - open Advanced mode directly on Modules",
        "/abc refresh - refresh addon metadata",
        "/abc resetwindow - reset window position and size",
        "/addonbrowsercenter - long command alias",
        "",
        "Reference inspirations: Prat, Addon Control Panel, rMCP, Simple Addon Manager, AddonProfiles, AddonLoader, AddonUsage, BugSack/BugGrabber, Unified Profile Manager, ElvUI and Skinner.",
        "The implementation is maintained as Addon Browser Center's own standalone WotLK 3.3.5a codebase.",
    }
    self.aboutCommands:SetText(table.concat(details, "\n"))
end

function UI:CreateFooter(parent)
    local footer = self:CreatePanel(parent)
    self.footer = footer
    footer:SetHeight(44)

    self.enableAllButton = self:CreateButton(footer, "Enable All", 88, 26)
    self.enableAllButton:SetPoint("LEFT", footer, "LEFT", 8, 0)
    self.enableAllButton:SetScript("OnClick", function()
        AddonBrowserCenter.State:EnableAll()
        UI:RefreshAll()
    end)

    self.disableAllButton = self:CreateButton(footer, "Disable All", 88, 26)
    self.disableAllButton:SetPoint("LEFT", self.enableAllButton, "RIGHT", 6, 0)
    self.disableAllButton:SetScript("OnClick", function()
        UI:Confirm("Disable every unprotected addon after Apply? Protected addons and Addon Browser Center stay enabled.", function()
            AddonBrowserCenter.State:DisableAll()
            UI:RefreshAll()
        end, "Disable All", "Bulk disable")
    end)

    self.revertButton = self:CreateButton(footer, "Revert", 74, 26)
    self.revertButton:SetPoint("LEFT", self.disableAllButton, "RIGHT", 6, 0)
    self.revertButton:SetScript("OnClick", function()
        AddonBrowserCenter.State:Revert()
        UI:RefreshAll()
    end)

    self.loadNowButton = self:CreateButton(footer, "Load Now", 86, 26)
    self.loadNowButton:SetPoint("LEFT", self.revertButton, "RIGHT", 6, 0)
    self.loadNowButton:SetScript("OnClick", function()
        local names = UI:GetSelectedAddonNames()
        local name = (#names == 1) and names[1] or AddonBrowserCenter.DB.data.config.selectedAddon
        if not name or #names > 1 then AddonBrowserCenter:Print("Select exactly one Load-on-Demand addon first.") return end
        local ok, reason = AddonBrowserCenter.State:LoadNow(name)
        if ok then
            AddonBrowserCenter:Print("Loaded '" .. name .. "'.")
        else
            AddonBrowserCenter:Print(reason or "Could not load addon.")
        end
        UI:RefreshAll()
    end)

    self.statusText = self:CreateLabel(footer, "No pending changes", "GameFontHighlightSmall", "CENTER")
    self.statusText:SetPoint("LEFT", self.loadNowButton, "RIGHT", 8, 0)
    self.statusText:SetPoint("RIGHT", footer, "RIGHT", -208, 0)

    self.applyButton = self:CreateButton(footer, "Apply", 82, 26)
    self.applyButton:SetPoint("RIGHT", footer, "RIGHT", -112, 0)
    self.applyButton:SetScript("OnClick", function()
        local changed, failures = AddonBrowserCenter.State:Apply()
        if changed > 0 then AddonBrowserCenter:Print("Applied " .. changed .. " addon state change(s). Reload UI to fully apply them.") end
        if #failures > 0 then AddonBrowserCenter:Print("Some changes failed. See chat output.") end
        for _, text in ipairs(failures) do AddonBrowserCenter:Print(text) end
        UI:RefreshAll()
    end)

    self.applyReloadButton = self:CreateButton(footer, "Apply + Reload", 104, 26)
    self.applyReloadButton:SetPoint("RIGHT", footer, "RIGHT", -4, 0)
    self.applyReloadButton:SetScript("OnClick", function()
        local changed, failures = AddonBrowserCenter.State:Apply()
        if #failures > 0 then
            for _, text in ipairs(failures) do AddonBrowserCenter:Print(text) end
            AddonBrowserCenter:Print("Reload cancelled because one or more changes failed.")
            UI:RefreshAll()
            return
        end
        if changed > 0 or AddonBrowserCenter.State.reloadRequired then
            ReloadUI()
        else
            AddonBrowserCenter:Print("No addon state changes require a reload.")
        end
    end)
end

function UI:GetGameMenuButtonText()
    local gm=AddonBrowserCenter.DB.data.config.gameMenu or {}
    local placement=gm.placement or "inside"
    if placement=="left" or placement=="right" then
        if gm.sideLabel=="browser" then return "Addon Browser",112 end
        if gm.sideLabel=="full" then return "Addon Browser Center",164 end
        return "ABC",70
    end
    return "Addon Browser Center",164
end

function UI:GetGameMenuAnchor()
    if GameMenuButtonAddOns and GameMenuButtonAddOns ~= self.gameMenuButton and GameMenuButtonAddOns:IsShown() then return GameMenuButtonAddOns end
    if GameMenuButtonRatings and GameMenuButtonRatings:IsShown() then return GameMenuButtonRatings end
    return GameMenuButtonMacros
end

function UI:SetGameMenuExpanded(expanded)
    local button=self.gameMenuButton
    if not button or not GameMenuFrame then return end
    if expanded and not button.abcExpanded then
        GameMenuFrame:SetHeight(GameMenuFrame:GetHeight()+25)
        button.abcExpanded=true
    elseif not expanded and button.abcExpanded then
        GameMenuFrame:SetHeight(math.max(1,GameMenuFrame:GetHeight()-25))
        button.abcExpanded=false
    end
end

function UI:LayoutGameMenuButton()
    local button=self.gameMenuButton
    if not button or not GameMenuFrame then return end
    local gm=AddonBrowserCenter.DB.data.config.gameMenu or {}
    local enabled=gm.enabled~=false
    local placement=gm.placement or "inside"
    local ox=tonumber(gm.offsetX) or 0
    local oy=tonumber(gm.offsetY) or -1
    local anchor=self:GetGameMenuAnchor()
    if not anchor then return end

    if not enabled then
        self:SetGameMenuExpanded(false)
        if GameMenuButtonLogout then GameMenuButtonLogout:ClearAllPoints(); GameMenuButtonLogout:SetPoint("TOP",anchor,"BOTTOM",0,-1) end
        button:Hide()
        return
    end

    local text,width=self:GetGameMenuButtonText()
    button:SetText(text)
    button:SetWidth(width)
    if button.SetHeight then button:SetHeight(22) end
    if button.GetFontString then
        local fs=button:GetFontString()
        if fs and fs.SetFontObject then fs:SetFontObject(GameFontNormalSmall) end
    end
    button:ClearAllPoints()

    if placement=="inside" then
        self:SetGameMenuExpanded(true)
        button:SetPoint("TOP",anchor,"BOTTOM",ox,oy)
        if GameMenuButtonLogout then GameMenuButtonLogout:ClearAllPoints(); GameMenuButtonLogout:SetPoint("TOP",button,"BOTTOM",0,-1) end
    else
        self:SetGameMenuExpanded(false)
        if GameMenuButtonLogout then GameMenuButtonLogout:ClearAllPoints(); GameMenuButtonLogout:SetPoint("TOP",anchor,"BOTTOM",0,-1) end
        if placement=="above" then
            button:SetPoint("BOTTOM",GameMenuFrame,"TOP",ox,8+oy)
        elseif placement=="below" then
            button:SetPoint("TOP",GameMenuFrame,"BOTTOM",ox,-8+oy)
        elseif placement=="left" then
            button:SetPoint("RIGHT",GameMenuFrame,"LEFT",-8+ox,oy)
        else
            button:SetPoint("LEFT",GameMenuFrame,"RIGHT",8+ox,oy)
        end
    end
    button:Show()
end

function UI:ApplyGameMenuSettings()
    if not self.gameMenuButton then return end
    self:LayoutGameMenuButton()
end

function UI:CreateGameMenuButton()
    if self.gameMenuButton or not GameMenuFrame then return end
    local button=CreateFrame("Button","AddonBrowserCenter_GameMenuButton",GameMenuFrame,"GameMenuButtonTemplate")
    self.gameMenuButton=button
    button:SetScript("OnShow",function() if not UI.applyingGameMenuLayout then UI.applyingGameMenuLayout=true; UI:LayoutGameMenuButton(); UI.applyingGameMenuLayout=false end end)
    button:SetScript("OnHide",function() if AddonBrowserCenter.DB.data.config.gameMenu and AddonBrowserCenter.DB.data.config.gameMenu.enabled==false then UI:SetGameMenuExpanded(false) end end)
    button:SetScript("OnClick",function()
        if PlaySound then PlaySound("igMainMenuOption") end
        if HideUIPanel then HideUIPanel(GameMenuFrame) else GameMenuFrame:Hide() end
        UI:Show()
    end)
    button:SetScript("OnEnter",function(self)
        local tip=UI:BeginPrivateTooltip(self,"ANCHOR_RIGHT")
        tip:SetText("Addon Browser Center")
        tip:AddLine("Open Addon Browser Center.",1,1,1,true)
        local gm=AddonBrowserCenter.DB.data.config.gameMenu or {}
        tip:AddLine("Placement: "..UI:GetDefinitionLabel(UI:GetGameMenuPlacementDefinitions(),gm.placement or "inside","Inside Menu"),0.72,0.82,1,true)
        tip:Show()
    end)
    button:SetScript("OnLeave",function() UI:HidePrivateTooltip() end)

    if GameMenuButtonAddOns and GameMenuButtonAddOns ~= button and GameMenuButtonAddOns.HookScript then
        GameMenuButtonAddOns:HookScript("OnShow",function() if button:IsShown() then UI:LayoutGameMenuButton() end end)
    end
    if GameMenuFrame.HookScript then
        GameMenuFrame:HookScript("OnShow",function() UI:LayoutGameMenuButton() end)
    end
    self:LayoutGameMenuButton()
end

function UI:ScheduleResizeRefresh()
    if not self.frame then return end
    self.resizeRefreshElapsed = 0
    self.frame:SetScript("OnUpdate", function(_, elapsed)
        UI.resizeRefreshElapsed = (UI.resizeRefreshElapsed or 0) + (elapsed or 0)
        if UI.resizeRefreshElapsed >= 0.12 and not UI.isSizing then
            UI.frame:SetScript("OnUpdate", nil)
            UI.resizeRefreshElapsed = 0
            UI:FinishResizeRefresh()
        end
    end)
end

function UI:FinishResizeRefresh()
    if not self.frame then return end
    self.frame:SetScript("OnUpdate", nil)
    self.resizeRefreshElapsed = 0
    self:Layout()
    self:RefreshAddonList()
    self:RefreshInspector()
    self:RefreshLoadedModules()
    self:RefreshModules()
    self:RefreshFooter()
end

function UI:CreateResizeGrip(parent)
    local grip = CreateFrame("Button", nil, parent)
    self.resizeGrip = grip
    grip:SetWidth(18)
    grip:SetHeight(18)
    grip:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -3, 3)
    grip.tex = grip:CreateTexture(nil, "OVERLAY")
    grip.tex:SetAllPoints(grip)
    grip.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            UI.isSizing = true
            parent:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function()
        parent:StopMovingOrSizing()
        UI.isSizing = false
        UI:SavePosition()
        UI:FinishResizeRefresh()
    end)
end

function UI:SavePosition()
    if not self.frame then return end
    local point, _, relativePoint, x, y = self.frame:GetPoint(1)
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.point = point or "CENTER"
    cfg.relativePoint = relativePoint or "CENTER"
    cfg.x = math.floor((x or 0) + 0.5)
    cfg.y = math.floor((y or 0) + 0.5)
    cfg.width = math.floor(self.frame:GetWidth() + 0.5)
    cfg.height = math.floor(self.frame:GetHeight() + 0.5)
end

function UI:ResetWindow()
    if not self.frame then return end
    local cfg = AddonBrowserCenter.DB.data.config
    cfg.point, cfg.relativePoint, cfg.x, cfg.y = "CENTER", "CENTER", 0, 0
    cfg.width, cfg.height = 920, 620
    self.restoringSize = true
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    self.frame:SetWidth(920)
    self.frame:SetHeight(620)
    self.restoringSize = false
    self:Layout()
    self:RefreshAll()
end

function UI:Layout()
    if not self.frame then return end

    self.tabBar:ClearAllPoints()
    self.tabBar:SetPoint("TOPLEFT", self.titleBar, "BOTTOMLEFT", 0, -6)
    self.tabBar:SetPoint("TOPRIGHT", self.titleBar, "BOTTOMRIGHT", 0, -6)
    self:LayoutTabs()

    local contentTop = -86
    local contentBottom = 58

    local panelFields = {
        "addonsPanel", "profilesPanel", "migrationPanel", "foldersPanel", "dependenciesPanel", "loadMetadataPanel",
        "performancePanel", "troubleshootingPanel", "diagnosticsPanel", "settingsPanel", "modulesPanel", "aboutPanel", "moduleGatePanel",
    }
    for _, field in ipairs(panelFields) do
        local panel = self[field]
        if panel then
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 8, contentTop)
            panel:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -8, contentBottom)
        end
    end

    self.footer:ClearAllPoints()
    self.footer:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 8, 8)
    self.footer:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -8, 8)

    if AddonBrowserCenter.DB.data.config.mode == "advanced" then
        self.inspectorPanel:Show()
        self.addonListPanel:ClearAllPoints()
        self.addonListPanel:SetPoint("TOPLEFT", self.addonsToolbar, "BOTTOMLEFT", 0, -6)
        self.addonListPanel:SetPoint("BOTTOMLEFT", self.addonsPanel, "BOTTOMLEFT", 8, 8)
        self.addonListPanel:SetPoint("RIGHT", self.addonsPanel, "RIGHT", -286, 0)

        self.inspectorPanel:ClearAllPoints()
        self.inspectorPanel:SetPoint("TOPLEFT", self.addonListPanel, "TOPRIGHT", 8, 0)
        self.inspectorPanel:SetPoint("BOTTOMRIGHT", self.addonsPanel, "BOTTOMRIGHT", -8, 8)
    else
        self.inspectorPanel:Hide()
        self.addonListPanel:ClearAllPoints()
        self.addonListPanel:SetPoint("TOPLEFT", self.addonsToolbar, "BOTTOMLEFT", 0, -6)
        self.addonListPanel:SetPoint("BOTTOMRIGHT", self.addonsPanel, "BOTTOMRIGHT", -8, 8)
    end

    self:LayoutAddonRows()
    self:LayoutAddonColumns()
    self:LayoutPerformanceColumns()
end

function UI:LayoutAddonRows()
    if not self.addonViewport then return end
    for i, row in ipairs(self.addonRows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.addonViewport, "TOPLEFT", 0, -(i - 1) * self.ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", self.addonViewport, "TOPRIGHT", 0, -(i - 1) * self.ROW_HEIGHT)
    end
end

function UI:LayoutAddonColumns()
    if not self.listHeader or not self.addonRows then return end
    local paneWidth=(self.addonListPanel and self.addonListPanel:GetWidth()) or 0; local available=paneWidth-28
    if available<=80 then available=self.listHeader:GetWidth() or 0 end
    if available<=80 then local fw=(self.frame and self.frame:GetWidth()) or 920; available=AddonBrowserCenter.DB.data.config.mode=="advanced" and (fw-330) or (fw-60) end
    if available<80 then available=80 end
    local defs=self:GetOrderedColumnDefinitions(); local active={}
    for _,d in ipairs(defs) do if self:IsColumnEnabled(d.key) then active[#active+1]=d end end
    if #active==0 then AddonBrowserCenter.DB.data.config.columns.title=true; for _,d in ipairs(defs) do if d.key=="title" then active[1]=d break end end end
    local function minTotal(list) local n=0; for _,d in ipairs(list) do n=n+(d.minWidth or d.preferredWidth or 80) end; return n end
    while #active>1 and minTotal(active)>available do local ri,rp; for i,d in ipairs(active) do local pr=tonumber(d.priority) or 50; if not rp or pr<rp then ri,rp=i,pr end end; if not ri then break end; table.remove(active,ri) end
    local widths,visible={},{}; local used=0; for _,d in ipairs(active) do local m=math.max(1,tonumber(d.minWidth) or 60); widths[d.key]=m; visible[d.key]=true; used=used+m end
    local remain=math.max(0,available-used); for _,d in ipairs(active) do if remain>0 then local target=math.max(widths[d.key],self:GetColumnPreferredWidth(d)); local ex=math.min(remain,target-widths[d.key]); widths[d.key]=widths[d.key]+ex; remain=remain-ex end end
    if remain>0 then local target; for _,d in ipairs(active) do if d.flexible then target=d.key break end end; if not target and active[#active] then target=active[#active].key end; if target then widths[target]=widths[target]+remain end end
    self.currentColumnWidths=widths; self.columnVisible={}; self.columnAutoHidden={}; for _,d in ipairs(defs) do self.columnVisible[d.key]=visible[d.key]==true; self.columnAutoHidden[d.key]=self:IsColumnEnabled(d.key) and not self.columnVisible[d.key] end
    local headers={state=self.headerState,title=self.headerAddon,internalName=self.headerInternalName,author=self.headerAuthor,version=self.headerVersion,interface=self.headerInterface,lod=self.headerLoD,category=self.headerCategory,folder=self.headerFolder,dependencies=self.headerDependencies,dependents=self.headerDependents,protected=self.headerProtected,firstSeen=self.headerFirstSeen,lastSeen=self.headerLastSeen,lastUpdated=self.headerLastUpdated,seenSessions=self.headerSeenSessions,returns=self.headerReturns,memory=self.headerMemory,cpu=self.headerCPU,status=self.headerInfo}
    local x=0; for _,d in ipairs(defs) do local b=headers[d.key]; if b then b:ClearAllPoints(); if self.columnVisible[d.key] then b:Show(); b:SetPoint("LEFT",self.listHeader,"LEFT",x,0); b:SetWidth(widths[d.key] or d.minWidth or 60); x=x+(widths[d.key] or d.minWidth or 60) else b:Hide() end end end
    local function place(field,row,xPos,width,show) if not field then return end; field:ClearAllPoints(); if not show then field:Hide(); return end; field:Show(); field:SetPoint("LEFT",row,"LEFT",xPos+4,0); field:SetWidth(math.max(1,width-8)) end
    for _,row in ipairs(self.addonRows) do local rx=0; for _,d in ipairs(defs) do local key=d.key; if key=="state" then if self.columnVisible.state then local w=widths.state or 54; row.check:ClearAllPoints(); row.check:SetPoint("LEFT",row,"LEFT",rx+5,0); row.pending:ClearAllPoints(); row.pending:SetPoint("LEFT",row,"LEFT",rx+27,0); row.pending:SetWidth(math.max(18,w-30)); row.check:Show(); row.pending:Show(); rx=rx+w else row.check:Hide(); row.pending:Hide() end else place(row[key],row,rx,widths[key] or 1,self.columnVisible[key]); if self.columnVisible[key] then rx=rx+(widths[key] or 1) end end end end
end

function UI:RefreshColumnHeaders()
    local cfg=AddonBrowserCenter.DB.data.config; local asc=cfg.sortAscending~=false
    local headers={state=self.headerState,title=self.headerAddon,internalName=self.headerInternalName,author=self.headerAuthor,version=self.headerVersion,interface=self.headerInterface,lod=self.headerLoD,category=self.headerCategory,folder=self.headerFolder,dependencies=self.headerDependencies,dependents=self.headerDependents,protected=self.headerProtected,firstSeen=self.headerFirstSeen,lastSeen=self.headerLastSeen,lastUpdated=self.headerLastUpdated,seenSessions=self.headerSeenSessions,returns=self.headerReturns,memory=self.headerMemory,cpu=self.headerCPU,status=self.headerInfo}
    for _,d in ipairs(self:GetColumnDefinitions()) do local b=headers[d.key]; if b and b.label then b.label:SetText(d.label..((cfg.sortKey==d.sortKey) and (asc and " ^" or " v") or "")); b.active=cfg.sortKey==d.sortKey; self:StyleButton(b) end end
end

function UI:GetVisibleAddonRows()
    if not self.addonViewport then return 1 end
    local h = self.addonViewport:GetHeight() or 0
    local count = math.floor(h / self.ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_ROWS then count = self.MAX_ROWS end
    return count
end

function UI:GetAddonMaxOffset()
    return math.max(0, #self.displayItems - self:GetVisibleAddonRows())
end

function UI:SetAddonScrollOffset(offset)
    local maxOffset = self:GetAddonMaxOffset()
    offset = math.floor(tonumber(offset) or 0)
    if offset < 0 then offset = 0 end
    if offset > maxOffset then offset = maxOffset end
    self.addonScrollOffset = offset
    self:RefreshAddonRows()
end

function UI:UpdateAddonScrollBar()
    if not self.addonScrollThumb or not self.addonScrollTrack then return end
    local total = #self.displayItems
    local visible = self:GetVisibleAddonRows()
    local maxOffset = math.max(0, total - visible)
    local trackHeight = self.addonScrollTrack:GetHeight() or 1

    if total <= visible or maxOffset == 0 then
        self.addonScrollThumb:Hide()
        return
    end

    self.addonScrollThumb:Show()
    local thumbHeight = math.max(24, trackHeight * (visible / total))
    if thumbHeight > trackHeight then thumbHeight = trackHeight end
    self.addonScrollThumb:SetHeight(thumbHeight)
    local travel = trackHeight - thumbHeight
    local y = -travel * (self.addonScrollOffset / maxOffset)
    self.addonScrollThumb:ClearAllPoints()
    self.addonScrollThumb:SetPoint("TOP", self.addonScrollTrack, "TOP", 0, y)

    local t = AddonBrowserCenter.Themes:GetCurrent()
    self.addonScrollTrack.bg:SetVertexColor(unpackColor(t.bg))
    self.addonScrollThumb.bg:SetVertexColor(unpackColor(t.accent))
end

function UI:PassesFilter(item, filter)
    local enabled = AddonBrowserCenter.State:IsEnabled(item.name)
    if filter == "enabled" then return enabled end
    if filter == "disabled" then return not enabled end
    if filter == "loaded" then return item.loaded end
    if filter == "lod" then return item.lod end
    if filter == "protected" then return AddonBrowserCenter.DB:IsProtected(item.name) end
    if filter == "newSession" then return item.newThisSession == true end
    if filter == "updatedSession" then return item.updatedThisSession == true end
    if filter == "returnedSession" then return item.returnedThisSession == true end
    if filter == "recentlyUpdated" then return AddonBrowserCenter.DB:IsRecentlyUpdated(item, 30) end
    if filter == "problems" then
        if #item.missingDependencies > 0 then return true end
        if item.reason ~= "" and item.reason ~= "DISABLED" and not item.loadable then return true end
        return false
    end
    return true
end

function UI:PassesFolderFilter(item, folderFilter)
    folderFilter = folderFilter or "all"
    if folderFilter == "all" then return true end
    if folderFilter == "unfiled" then
        return #AddonBrowserCenter.Folders:GetAddonFolders(item.name) == 0
    end
    return AddonBrowserCenter.Folders:IsInFolder(folderFilter, item.name)
end

function UI:PassesSearch(item, query)
    if query == "" then return true end
    local folders = AddonBrowserCenter.Folders and AddonBrowserCenter.Folders:GetAddonFolders(item.name) or {}
    local haystack = table.concat({
        item.title or "", item.name or "", item.author or "", item.category or "",
        item.notes or "", item.version or "", item.previousVersion or "", item.firstSeenVersion or "", item.partOf or "", table.concat(folders, " ")
    }, "\n")
    return string.find(AddonBrowserCenter:Lower(haystack), query, 1, true) ~= nil
end

function UI:GetSortValue(item, key)
    if key == "name" then return AddonBrowserCenter:NaturalKey(item.name) end
    if key == "author" then return AddonBrowserCenter:NaturalKey(item.author ~= "" and item.author or "~") end
    if key == "version" then return AddonBrowserCenter:NaturalKey(item.version ~= "" and item.version or "~") end
    if key == "interface" then return tonumber(item.interface) or 0 end
    if key == "category" then return AddonBrowserCenter:NaturalKey(item.category ~= "" and item.category or "~") end
    if key == "dependencies" then return #(item.dependencies or {}) end
    if key == "dependents" then return #AddonBrowserCenter.Registry:GetDependents(item.name) end
    if key == "protected" then return AddonBrowserCenter.DB:IsProtected(item.name) and 1 or 0 end
    if key == "status" then
        local status = UI:GetAddonStatus(item)
        return AddonBrowserCenter:Lower(status or "")
    end
    if key == "enabled" then return AddonBrowserCenter.State:IsEnabled(item.name) and 1 or 0 end
    if key == "loaded" then return item.loaded and 1 or 0 end
    if key == "lod" then return item.lod and 1 or 0 end
    if key == "memory" then return item.memory or 0 end
    if key == "cpu" then return item.cpu or 0 end
    if key == "folder" then return AddonBrowserCenter:NaturalKey(AddonBrowserCenter.Folders:GetFirstFolder(item.name) or "~") end
    if key == "firstSeen" then return tonumber(item.firstSeen) or 0 end
    if key == "lastSeen" then return tonumber(item.lastSeen) or 0 end
    if key == "lastUpdated" then return tonumber(item.lastVersionChangeAt) or 0 end
    if key == "seenSessions" then return tonumber(item.seenSessions) or 0 end
    if key == "returns" then return tonumber(item.returnCount) or 0 end
    return AddonBrowserCenter:NaturalKey(item.title)
end

function UI:SortAddons(list)
    local key = AddonBrowserCenter.DB.data.config.sortKey or "title"
    local asc = AddonBrowserCenter.DB.data.config.sortAscending ~= false
    table.sort(list, function(a, b)
        local va = UI:GetSortValue(a, key)
        local vb = UI:GetSortValue(b, key)
        if va == vb then
            va, vb = AddonBrowserCenter:Lower(a.title), AddonBrowserCenter:Lower(b.title)
        end
        if asc then return va < vb else return va > vb end
    end)
end

function UI:BuildDisplayItems()
    local query = AddonBrowserCenter:Lower(AddonBrowserCenter:Trim(self.searchBox and self.searchBox:GetText() or ""))
    local folderFilter = AddonBrowserCenter.DB.data.config.folderFilter or "all"
    local list = {}
    local enabledCount = 0

    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        if AddonBrowserCenter.State:IsEnabled(item.name) then enabledCount = enabledCount + 1 end
        if self:PassesCombinedFilters(item) and self:PassesFolderFilter(item, folderFilter) and self:PassesSearch(item, query) then
            list[#list + 1] = item
        end
    end
    self:SortAddons(list)

    local result = {}
    local groupBy = AddonBrowserCenter.DB.data.config.groupBy or "none"
    if groupBy == "none" then
        for _, item in ipairs(list) do
            result[#result + 1] = { type = "addon", addon = item }
        end
    else
        local groups = {}
        for _, item in ipairs(list) do
            local groupName
            if groupBy == "author" then
                groupName = item.author ~= "" and item.author or "Unknown Author"
            elseif groupBy == "folder" then
                local folders = AddonBrowserCenter.Folders:GetAddonFolders(item.name)
                if #folders == 0 then
                    groupName = "No Folder"
                elseif #folders == 1 then
                    groupName = folders[1]
                else
                    groupName = folders[1] .. " (+" .. (#folders - 1) .. ")"
                end
            else
                groupName = item.category ~= "" and item.category or "Uncategorized"
            end
            if not groups[groupName] then groups[groupName] = {} end
            groups[groupName][#groups[groupName] + 1] = item
        end

        local names = {}
        for name in pairs(groups) do names[#names + 1] = name end
        table.sort(names, function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end)

        for _, groupName in ipairs(names) do
            local groupKey = groupBy .. ":" .. groupName
            result[#result + 1] = { type = "group", name = groupName, key = groupKey, count = #groups[groupName] }
            if not AddonBrowserCenter.DB.data.config.collapsedGroups[groupKey] then
                for _, item in ipairs(groups[groupName]) do
                    result[#result + 1] = { type = "addon", addon = item }
                end
            end
        end
    end

    self.displayItems = result
    for name in pairs(self.selectedAddons or {}) do
        if not AddonBrowserCenter.Registry.byName[name] then self.selectedAddons[name] = nil end
    end
    local maxOffset = self:GetAddonMaxOffset()
    if self.addonScrollOffset > maxOffset then self.addonScrollOffset = maxOffset end
    return #list, enabledCount
end

function UI:RefreshAddonList()
    if not self.searchBox then return end
    local shownCount, enabledCount = self:BuildDisplayItems()
    local cfg = AddonBrowserCenter.DB.data.config
    local function definitionLabel(definitions, key, fallback)
        for _, def in ipairs(definitions) do if def.key == key then return def.label end end
        return fallback
    end
    local activeFilters = self:GetActiveFilters()
    local filterLabel
    if #activeFilters == 0 then filterLabel = "All"
    elseif #activeFilters == 1 then filterLabel = definitionLabel(self:GetFilterDefinitions(), activeFilters[1], activeFilters[1])
    else filterLabel = tostring(#activeFilters) .. " / " .. ((cfg.filterMatch == "any") and "Any" or "All") end
    local sortLabel = definitionLabel(self:GetSortDefinitions(), cfg.sortKey, "Title")
    local groupLabel = definitionLabel(self:GetGroupDefinitions(), cfg.groupBy, "None")
    local folderLabel = definitionLabel(self:GetFolderFilterDefinitions(), cfg.folderFilter or "all", "All")
    local direction
    if cfg.sortKey == "firstSeen" or cfg.sortKey == "lastSeen" or cfg.sortKey == "lastUpdated" then
        direction = cfg.sortAscending == false and " NEW" or " OLD"
    else
        direction = cfg.sortAscending == false and " DESC" or " ASC"
    end

    self.filterButton.label:SetText((#activeFilters > 1 and "Filters: " or "Filter: ") .. shortText(filterLabel, 12))
    self.sortButton.label:SetText("Sort: " .. shortText(sortLabel, 9) .. direction)
    self.groupButton.label:SetText("Group: " .. shortText(groupLabel, 8))
    self.folderFilterButton.label:SetText("Folders: " .. shortText(folderLabel, 8))
    self:RefreshColumnHeaders()
    local selectedCount = self:GetSelectionCount()
    local pending = AddonBrowserCenter.State.pendingCount or 0
    self.addonCountText:SetText(string.format("%d/%d | E:%d | Sel:%d | Pend:%d", shownCount, AddonBrowserCenter.Registry:GetCount(), enabledCount, selectedCount, pending))

    self:RefreshAddonRows()
    self:RefreshFooter()
end

function UI:RefreshAddonRows()
    if not self.addonRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local visible = self:GetVisibleAddonRows()
    local selected = AddonBrowserCenter.DB.data.config.selectedAddon
    local cpuProfilingEnabled = AddonBrowserCenter.Registry:IsCPUProfilingEnabled()

    for i, row in ipairs(self.addonRows) do
        if i <= visible then
            local entry = self.displayItems[self.addonScrollOffset + i]
            if entry then
                row:Show()
                row.itemType = entry.type
                row.addonName = nil
                row.groupKey = nil
                row.check:Hide()
                row.pending:SetText("")
                row.groupTitle:Hide()

                local base = ((self.addonScrollOffset + i) % 2 == 0) and t.rowAlt or t.row
                if entry.type == "group" then
                    row.groupKey = entry.key
                    local collapsed = AddonBrowserCenter.DB.data.config.collapsedGroups[entry.key]
                    row.title:Hide()
                    row.internalName:Hide()
                    row.author:Hide()
                    row.version:Hide()
                    row.interface:Hide()
                    row.lod:Hide()
                    row.category:Hide()
                    row.folder:Hide()
                    row.dependencies:Hide()
                    row.dependents:Hide()
                    row.protected:Hide()
                    row.firstSeen:Hide()
                    row.lastSeen:Hide()
                    row.lastUpdated:Hide()
                    row.seenSessions:Hide()
                    row.returns:Hide()
                    row.memory:Hide()
                    row.cpu:Hide()
                    row.status:Hide()
                    row.groupTitle:Show()
                    row.groupTitle:SetText((collapsed and "[+] " or "[-] ") .. entry.name .. "  (" .. entry.count .. ")")
                    row.bg:SetVertexColor(unpackColor(t.panel2))
                    setTextColor(row.groupTitle, t.accent)
                else
                    local item = entry.addon
                    row.addonName = item.name
                    if UI.columnVisible and UI.columnVisible.title then row.title:Show() else row.title:Hide() end
                    if UI.columnVisible and UI.columnVisible.internalName then row.internalName:Show() else row.internalName:Hide() end
                    if UI.columnVisible and UI.columnVisible.status then row.status:Show() else row.status:Hide() end
                    if UI.columnVisible and UI.columnVisible.author then row.author:Show() else row.author:Hide() end
                    if UI.columnVisible and UI.columnVisible.version then row.version:Show() else row.version:Hide() end
                    if UI.columnVisible and UI.columnVisible.interface then row.interface:Show() else row.interface:Hide() end
                    if UI.columnVisible and UI.columnVisible.lod then row.lod:Show() else row.lod:Hide() end
                    if UI.columnVisible and UI.columnVisible.category then row.category:Show() else row.category:Hide() end
                    if UI.columnVisible and UI.columnVisible.folder then row.folder:Show() else row.folder:Hide() end
                    if UI.columnVisible and UI.columnVisible.dependencies then row.dependencies:Show() else row.dependencies:Hide() end
                    if UI.columnVisible and UI.columnVisible.dependents then row.dependents:Show() else row.dependents:Hide() end
                    if UI.columnVisible and UI.columnVisible.protected then row.protected:Show() else row.protected:Hide() end
                    if UI.columnVisible and UI.columnVisible.firstSeen then row.firstSeen:Show() else row.firstSeen:Hide() end
                    if UI.columnVisible and UI.columnVisible.lastSeen then row.lastSeen:Show() else row.lastSeen:Hide() end
                    if UI.columnVisible and UI.columnVisible.lastUpdated then row.lastUpdated:Show() else row.lastUpdated:Hide() end
                    if UI.columnVisible and UI.columnVisible.seenSessions then row.seenSessions:Show() else row.seenSessions:Hide() end
                    if UI.columnVisible and UI.columnVisible.returns then row.returns:Show() else row.returns:Hide() end
                    if UI.columnVisible and UI.columnVisible.memory then row.memory:Show() else row.memory:Hide() end
                    if UI.columnVisible and UI.columnVisible.cpu then row.cpu:Show() else row.cpu:Hide() end
                    local enabled = AddonBrowserCenter.State:IsEnabled(item.name)
                    if UI.columnVisible and UI.columnVisible.state then
                        row.check:Show()
                        row.pending:Show()
                        if enabled then row.check.mark:Show() else row.check.mark:Hide() end
                        row.check:SetBackdropColor(unpackColor(t.bg))
                        row.check:SetBackdropBorderColor(unpackColor(enabled and t.accent or t.border))
                    else
                        row.check:Hide()
                        row.pending:Hide()
                    end

                    if AddonBrowserCenter.State:IsPending(item.name) then
                        row.pending:SetText(AddonBrowserCenter.State:IsEnabled(item.name) and "+" or "-")
                        setTextColor(row.pending, t.warn)
                    elseif AddonBrowserCenter.DB:IsProtected(item.name) then
                        row.pending:SetText("P")
                        setTextColor(row.pending, t.accent)
                    elseif #item.missingDependencies > 0 then
                        row.pending:SetText("!")
                        setTextColor(row.pending, t.bad)
                    else
                        row.pending:SetText("")
                    end

                    local title = item.title
                    if item.partOf ~= "" then title = title .. "  |cff888888[part]|r" end
                    row.title:SetText(title)
                    row.internalName:SetText(item.name or "-")
                    row.author:SetText(item.author ~= "" and item.author or "-")
                    row.version:SetText(item.version ~= "" and item.version or "-")
                    row.interface:SetText(item.interface ~= "" and item.interface or "-")
                    row.lod:SetText(item.lod and "Yes" or "No")
                    row.category:SetText(item.category ~= "" and item.category or "-")
                    row.folder:SetText(AddonBrowserCenter.Folders:GetFirstFolder(item.name) or "-")
                    row.dependencies:SetText(tostring(#(item.dependencies or {})))
                    row.dependents:SetText(tostring(#AddonBrowserCenter.Registry:GetDependents(item.name)))
                    row.protected:SetText(AddonBrowserCenter.DB:IsProtected(item.name) and "Yes" or "No")
                    row.firstSeen:SetText(UI:FormatShortDate(item.firstSeen))
                    row.lastSeen:SetText(UI:FormatShortDate(item.lastSeen))
                    row.lastUpdated:SetText((tonumber(item.lastVersionChangeAt) or 0)>0 and UI:FormatShortDate(item.lastVersionChangeAt) or "-")
                    row.seenSessions:SetText(tostring(tonumber(item.seenSessions) or 0))
                    row.returns:SetText(tostring(tonumber(item.returnCount) or 0))
                    row.memory:SetText(AddonBrowserCenter:FormatMemory(item.memory))
                    row.cpu:SetText(cpuProfilingEnabled and string.format("%.2f", tonumber(item.cpu) or 0) or "Off")

                    local status, statusColorName = UI:GetAddonStatus(item)
                    row.status:SetText(status)

                    if UI:IsAddonSelected(item.name) then
                        row.bg:SetVertexColor(unpackColor(t.select))
                    else
                        row.bg:SetVertexColor(unpackColor(base))
                    end
                    if #item.missingDependencies > 0 then
                        setTextColor(row.title, t.bad)
                    elseif enabled then
                        setTextColor(row.title, t.text)
                    else
                        setTextColor(row.title, t.disabled)
                    end
                    setTextColor(row.internalName, t.muted)
                    setTextColor(row.author, t.muted)
                    setTextColor(row.version, t.muted)
                    setTextColor(row.interface, t.muted)
                    setTextColor(row.lod, item.lod and t.accent or t.disabled)
                    setTextColor(row.category, t.muted)
                    setTextColor(row.folder, t.muted)
                    setTextColor(row.dependencies, (#(item.dependencies or {})>0) and t.muted or t.disabled)
                    setTextColor(row.dependents, (#AddonBrowserCenter.Registry:GetDependents(item.name)>0) and t.muted or t.disabled)
                    setTextColor(row.protected, AddonBrowserCenter.DB:IsProtected(item.name) and t.accent or t.disabled)
                    setTextColor(row.firstSeen, t.muted)
                    setTextColor(row.lastSeen, t.muted)
                    setTextColor(row.lastUpdated, item.updatedThisSession and t.accent or t.muted)
                    setTextColor(row.seenSessions, t.muted)
                    setTextColor(row.returns, item.returnedThisSession and t.accent or t.muted)
                    setTextColor(row.memory, t.muted)
                    setTextColor(row.cpu, cpuProfilingEnabled and t.muted or t.disabled)
                    setTextColor(row.status, t[statusColorName] or t.muted)
                end
            else
                row:Hide()
            end
        else
            row:Hide()
        end
    end
    self:UpdateAddonScrollBar()
end

function UI:RefreshInspector()
    if not self.inspectorBody then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local selectionCount = self:GetSelectionCount()
    local name = AddonBrowserCenter.DB.data.config.selectedAddon
    local item = name and AddonBrowserCenter.Registry:Get(name)
    if not item then
        self.inspectorTitle:SetText("Addon details")
        self.inspectorBody:SetText("Select an addon to inspect metadata, dependencies, load state, and memory usage. Ctrl-click toggles individual selection; Shift-click selects a range.")
        self.protectButton.label:SetText("Protect")
        return
    end

    self.inspectorTitle:SetText(item.title .. (selectionCount > 1 and ("  (" .. selectionCount .. " selected)") or ""))
    local lines = {}
    lines[#lines + 1] = "Folder: " .. item.name
    if item.author ~= "" then lines[#lines + 1] = "Author: " .. item.author end
    if item.version ~= "" then lines[#lines + 1] = "Version: " .. item.version end
    if item.interface ~= "" then lines[#lines + 1] = "Interface: " .. item.interface end
    if item.category ~= "" then lines[#lines + 1] = "Category: " .. item.category end
    if item.partOf ~= "" then lines[#lines + 1] = "Part of: " .. item.partOf end
    local virtualFolders = AddonBrowserCenter.Folders:GetAddonFolders(item.name)
    if #virtualFolders > 0 then lines[#lines + 1] = "Virtual folders: " .. table.concat(virtualFolders, ", ") end
    local presence = AddonBrowserCenter.DB:GetPresence(item.name) or {}
    if (tonumber(item.firstSeen) or 0) > 0 then
        lines[#lines + 1] = "First seen by Addon Browser Center: " .. AddonBrowserCenter:FormatDateTime(item.firstSeen)
        lines[#lines + 1] = "Last seen by Addon Browser Center: " .. AddonBrowserCenter:FormatDateTime(item.lastSeen)
        if item.firstSeenBaseline then lines[#lines + 1] = "First-seen source: initial Addon Browser Center scan" end
        if presence.firstSeenVersion and presence.firstSeenVersion ~= "" then lines[#lines + 1] = "First observed version: " .. presence.firstSeenVersion end
        if item.previousVersion and item.previousVersion ~= "" then lines[#lines + 1] = "Previous observed version: " .. item.previousVersion end
        if (tonumber(item.lastVersionChangeAt) or 0) > 0 then lines[#lines + 1] = "Last observed version change: " .. AddonBrowserCenter:FormatDateTime(item.lastVersionChangeAt) end
        lines[#lines + 1] = "Seen sessions: " .. tostring(item.seenSessions or 0) .. "  |  Returns: " .. tostring(item.returnCount or 0)
        local flags = {}
        if item.newThisSession then flags[#flags+1] = "New" end
        if item.updatedThisSession then flags[#flags+1] = "Updated" end
        if item.returnedThisSession then flags[#flags+1] = "Returned" end
        if #flags > 0 then lines[#lines + 1] = "This session: " .. table.concat(flags, ", ") end
        if #(item.versionChanges or {}) > 0 then
            lines[#lines+1] = "Recent observed version changes:"
            for i=1,math.min(3,#item.versionChanges) do local v=item.versionChanges[i]; lines[#lines+1]="  "..tostring(v.from or "?").." -> "..tostring(v.to or "?").."  ("..AddonBrowserCenter:FormatDateTime(v.at)..")" end
        end
    end
    lines[#lines + 1] = ""
    local status = self:GetAddonStatus(item)
    lines[#lines + 1] = "Status: " .. status
    lines[#lines + 1] = "Enabled after Apply: " .. (AddonBrowserCenter.State:IsEnabled(item.name) and "Yes" or "No")
    lines[#lines + 1] = "Enabled (current): " .. (item.enabled and "Yes" or "No")
    lines[#lines + 1] = "Loaded: " .. (item.loaded and "Yes" or "No")
    lines[#lines + 1] = "Load-on-Demand: " .. (item.lod and "Yes" or "No")
    lines[#lines + 1] = "Loadable now: " .. (item.loadable and "Yes" or "No")
    if item.reason ~= "" then lines[#lines + 1] = "Reason: " .. item.reason end
    lines[#lines + 1] = "Memory: " .. AddonBrowserCenter:FormatMemory(item.memory)
    lines[#lines + 1] = ""
    if #item.dependencies > 0 then
        lines[#lines + 1] = "Dependencies:"
        for _, dep in ipairs(item.dependencies) do lines[#lines + 1] = "  - " .. dep end
    else
        lines[#lines + 1] = "Dependencies: none"
    end
    if #item.missingDependencies > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Missing dependencies:"
        for _, dep in ipairs(item.missingDependencies) do lines[#lines + 1] = "  - " .. dep end
    end
    local dependents = AddonBrowserCenter.Registry:GetDependents(item.name)
    if #dependents > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Required by:"
        for i = 1, math.min(#dependents, 8) do lines[#lines + 1] = "  - " .. dependents[i] end
        if #dependents > 8 then lines[#lines + 1] = "  ... and " .. (#dependents - 8) .. " more" end
    end
    self.inspectorBody:SetText(table.concat(lines, "\n"))
    if selectionCount > 1 then
        local names = self:GetSelectedAddonNames()
        local allProtected = true
        for _, selectedName in ipairs(names) do
            if selectedName ~= AddonBrowserCenter.NAME and not AddonBrowserCenter.DB:IsProtected(selectedName) then allProtected = false break end
        end
        self.protectButton.label:SetText(allProtected and "Unprotect Selected" or "Protect Selected")
        self.protectButton.active = allProtected
    else
        self.protectButton.label:SetText(AddonBrowserCenter.DB:IsProtected(item.name) and "Unprotect" or "Protect")
        self.protectButton.active = AddonBrowserCenter.DB:IsProtected(item.name)
    end
    self:StyleButton(self.protectButton)
    setTextColor(self.inspectorTitle, t.text)
    setTextColor(self.inspectorBody, t.text)
end

function UI:GetVisibleProfileRows()
    if not self.profileListPanel then return 1 end
    local h = (self.profileListPanel:GetHeight() or 0) - 12
    local count = math.floor(h / self.PROFILE_ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_PROFILE_ROWS then count = self.MAX_PROFILE_ROWS end
    return count
end

function UI:SetProfileScrollOffset(offset)
    local visible = self:GetVisibleProfileRows()
    local maxOffset = math.max(0, #self.profileItems - visible)
    offset = math.floor(tonumber(offset) or 0)
    if offset < 0 then offset = 0 end
    if offset > maxOffset then offset = maxOffset end
    self.profileScrollOffset = offset
    self:RefreshProfileRows()
end

function UI:RefreshProfiles()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("profiles") then return end
    if not self.profileScopeButton then return end
    local cfg = AddonBrowserCenter.DB.data.config
    self.profileItems = AddonBrowserCenter.Profiles:List(cfg.profileScope, cfg.profileSearch or "", cfg.profileSortKey or "name", cfg.profileSortAscending ~= false)
    if self.profileSearchBox and not self.profileSearchBox:HasFocus() and self.profileSearchBox:GetText() ~= (cfg.profileSearch or "") then self.profileSearchBox:SetText(cfg.profileSearch or "") end
    local sortLabels={name="Name",count="Count",saved="Saved",used="Used"}; if self.profileSortButton then self.profileSortButton.label:SetText("Sort: "..(sortLabels[cfg.profileSortKey or "name"] or "Name")) end
    self.profileScopeButton.label:SetText(cfg.profileScope == "character" and "Scope: Character" or "Scope: Account")
    local maxOffset = math.max(0, #self.profileItems - self:GetVisibleProfileRows())
    if self.profileScrollOffset > maxOffset then self.profileScrollOffset = maxOffset end
    self:RefreshProfileRows()
    self:RefreshProfileDetails()
end

function UI:RefreshProfileRows()
    if not self.profileRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local visible = self:GetVisibleProfileRows()
    local selected = AddonBrowserCenter.DB.data.config.selectedProfile
    for i, row in ipairs(self.profileRows) do
        if i <= visible then
            local entry = self.profileItems[self.profileScrollOffset + i]
            if entry then
                row:Show()
                row.profileName = entry.name
                row.text:SetText(entry.name)
                row.count:SetText(tostring(entry.profile.count or AddonBrowserCenter:CountTable(entry.profile.addons)))
                if selected == entry.name then
                    row.bg:SetVertexColor(unpackColor(t.select))
                else
                    local color = ((self.profileScrollOffset + i) % 2 == 0) and t.rowAlt or t.row
                    row.bg:SetVertexColor(unpackColor(color))
                end
                setTextColor(row.text, t.text)
                setTextColor(row.count, t.muted)
            else
                row:Hide()
            end
        else
            row:Hide()
        end
    end
end

function UI:RefreshProfileDetails()
    if not self.profileDetails then return end
    local cfg = AddonBrowserCenter.DB.data.config
    local name = cfg.selectedProfile
    local profile = name and AddonBrowserCenter.Profiles:Get(name, cfg.profileScope)
    if not profile then
        self.profileTitle:SetText("Select a profile")
        if self.profileNoteBox then self.profileNoteBox:SetText("") end
        if self.profileDepsButton then self.profileDepsButton.label:SetText("Dependencies: On") end
        self.profileDetails:SetText("Save the current pending addon selection as an account-wide or character-specific profile.\n\nProfile actions create pending changes first; Apply or Apply + Reload performs them.")
        return
    end

    self.profileTitle:SetText(name)
    if self.profileNoteBox and not self.profileNoteBox:HasFocus() then self.profileNoteBox:SetText(profile.note or "") end
    if self.profileDepsButton then self.profileDepsButton.label:SetText(profile.includeDependencies~=false and "Dependencies: On" or "Dependencies: Off") end
    local count = profile.count or AddonBrowserCenter:CountTable(profile.addons)
    local installed = 0
    local missing = {}
    for addonName in pairs(profile.addons or {}) do
        if AddonBrowserCenter.Registry.byName[addonName] then
            installed = installed + 1
        else
            missing[#missing + 1] = addonName
        end
    end
    table.sort(missing)

    local compare = AddonBrowserCenter.Profiles:Compare(name, cfg.profileScope) or {}
    local lines = {
        "Scope: " .. (cfg.profileScope == "character" and ("Character (" .. AddonBrowserCenter:GetCharacterKey() .. ")") or "Account"),
        "Saved addon count: " .. count,
        "Installed from profile: " .. installed,
        "Auto-include dependencies: " .. ((profile.includeDependencies ~= false) and "Yes" or "No"),
        "Saved: " .. AddonBrowserCenter:FormatDateTime(profile.savedAt),
        "Last used: " .. ((tonumber(profile.lastUsedAt) or 0)>0 and AddonBrowserCenter:FormatDateTime(profile.lastUsedAt) or "Never"),
        "Note: " .. ((profile.note and profile.note~="") and profile.note or "(none)"),
    }
    if profile.importedFrom then
        lines[#lines + 1] = "Imported from: " .. tostring(profile.importedFrom)
        if tonumber(profile.importedAt or 0) > 0 then lines[#lines + 1] = "Imported: " .. AddonBrowserCenter:FormatDateTime(profile.importedAt) end
        if profile.importSourceName then lines[#lines + 1] = "Source set: " .. tostring(profile.importSourceName) end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Compared with current pending selection:"
    local compareLines = {
        "  Already matches: " .. tostring(compare.same or 0),
        "  Would enable: " .. tostring(compare.enable or 0),
        "  Would disable on Use Profile: " .. tostring(compare.disable or 0),
        "  Not installed: " .. tostring(compare.missing or 0),
    }
    for _, line in ipairs(compareLines) do lines[#lines + 1] = line end
    if #missing > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Not currently installed:"
        for i = 1, math.min(#missing, 12) do lines[#lines + 1] = "  - " .. missing[i] end
        if #missing > 12 then lines[#lines + 1] = "  ... and " .. (#missing - 12) .. " more" end
    end
    self.profileDetails:SetText(table.concat(lines, "\n"))
end

function UI:StageSelectedProfile(action)
    local cfg = AddonBrowserCenter.DB.data.config
    local name = cfg.selectedProfile
    if not name then AddonBrowserCenter:Print("Select a profile first.") return end

    local ok, err
    if action == "add" then
        ok, err = AddonBrowserCenter.Profiles:StageAdd(name, cfg.profileScope)
    elseif action == "disable" then
        local profile = AddonBrowserCenter.Profiles:Get(name, cfg.profileScope)
        if not profile then AddonBrowserCenter:Print("Profile not found") return end
        local names = {}
        for addonName in pairs(profile.addons or {}) do
            if AddonBrowserCenter.Registry.byName[addonName] and addonName ~= AddonBrowserCenter.NAME then names[#names + 1] = addonName end
        end
        table.sort(names, function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end)
        self:RequestDisableNames(names, function()
            profile.lastUsedAt = (type(time)=="function" and time()) or profile.lastUsedAt or 0
            AddonBrowserCenter:Print("Profile '" .. name .. "' added to pending changes. Review them, then Apply or Apply + Reload.")
            UI:SetTab("addons")
            UI:RefreshAll()
        end)
        return
    else
        ok, err = AddonBrowserCenter.Profiles:StageReplace(name, cfg.profileScope)
    end

    if not ok then
        AddonBrowserCenter:Print(err)
        return
    end
    AddonBrowserCenter:Print("Profile '" .. name .. "' added to pending changes. Review them, then Apply or Apply + Reload.")
    self:SetTab("addons")
    self:RefreshAll()
end

function UI:RefreshDependencies()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("dependencies") then return end
    if not self.depSummary then return end
    local name = AddonBrowserCenter.DB.data.config.selectedAddon
    local item = name and AddonBrowserCenter.Registry:Get(name)
    if not item then
        self.depTitle:SetText("Dependency Inspector")
        self.depSummary:SetText("Select an addon in the Addons tab, then open Dependencies. Expandable required and required-by trees will appear here.")
        self.depTreeItems = {}
        self:RefreshDependencyTreeRows()
        if self.depPolicyButton then self.depPolicyButton.label:SetText("Dependent Disable: " .. self:GetDependentDisablePolicyLabel()) end
        return
    end

    if self.depTreeRoot ~= name then
        self.depTreeRoot = name
        self.depScrollOffset = 0
        self.depExpandedRequired = {}
        self.depExpandedDependents = {}
    end

    self.depTitle:SetText("Dependencies - " .. item.title)
    local directDependents = AddonBrowserCenter.Registry:GetDependents(item.name)
    self.depSummary:SetText(string.format("Folder: %s  |  Required: %d  |  Optional: %d  |  Missing: %d  |  Directly required by: %d", item.name, #item.dependencies, #item.optionalDependencies, #item.missingDependencies, #directDependents))
    if self.depPolicyButton then self.depPolicyButton.label:SetText("Dependent Disable: " .. self:GetDependentDisablePolicyLabel()) end
    self.depTreeItems = self:BuildDependencyTreeItems(name)
    self:RefreshDependencyTreeRows()
end

function UI:GetVisibleFolderRows()
    if not self.folderListPanel then return 1 end
    local h = (self.folderListPanel:GetHeight() or 0) - 12
    local count = math.floor(h / self.PROFILE_ROW_HEIGHT)
    if count < 1 then count = 1 end
    if count > self.MAX_PROFILE_ROWS then count = self.MAX_PROFILE_ROWS end
    return count
end

function UI:SetFolderScrollOffset(offset)
    local visible = self:GetVisibleFolderRows()
    local maxOffset = math.max(0, #self.folderItems - visible)
    offset = math.floor(tonumber(offset) or 0)
    if offset < 0 then offset = 0 end
    if offset > maxOffset then offset = maxOffset end
    self.folderScrollOffset = offset
    self:RefreshFolderRows()
end

function UI:RefreshFolders()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("folders") then return end
    if not self.folderRows then return end
    local cfg=AddonBrowserCenter.DB.data.config
    self.folderItems = AddonBrowserCenter.Folders:List(cfg.folderSearch or "",cfg.folderSortKey or "name",cfg.folderSortAscending~=false)
    if self.folderSearchBox and not self.folderSearchBox:HasFocus() and self.folderSearchBox:GetText()~=(cfg.folderSearch or "") then self.folderSearchBox:SetText(cfg.folderSearch or "") end
    local sortLabels={name="Name",count="Total",installed="Installed",enabled="Enabled"}; if self.folderSortButton then self.folderSortButton.label:SetText("Sort: "..(sortLabels[cfg.folderSortKey or "name"] or "Name")) end
    local selected = AddonBrowserCenter.DB.data.config.selectedFolder
    if selected and not AddonBrowserCenter.Folders:Get(selected) then
        AddonBrowserCenter.DB.data.config.selectedFolder = nil
        selected = nil
    end
    local maxOffset = math.max(0, #self.folderItems - self:GetVisibleFolderRows())
    if self.folderScrollOffset > maxOffset then self.folderScrollOffset = maxOffset end
    self:RefreshFolderRows()
    self:RefreshFolderDetails()
end

function UI:RefreshFolderRows()
    if not self.folderRows then return end
    local t = AddonBrowserCenter.Themes:GetCurrent()
    local visible = self:GetVisibleFolderRows()
    local selected = AddonBrowserCenter.DB.data.config.selectedFolder
    for i, row in ipairs(self.folderRows) do
        if i <= visible then
            local entry = self.folderItems[self.folderScrollOffset + i]
            if entry then
                row:Show()
                row.folderName = entry.name
                row.text:SetText(entry.name)
                row.count:SetText(tostring(entry.count or 0))
                if selected == entry.name then
                    row.bg:SetVertexColor(unpackColor(t.select))
                else
                    local color = ((self.folderScrollOffset + i) % 2 == 0) and t.rowAlt or t.row
                    row.bg:SetVertexColor(unpackColor(color))
                end
                setTextColor(row.text, t.text)
                setTextColor(row.count, t.muted)
            else
                row:Hide()
            end
        else
            row:Hide()
        end
    end
end

function UI:RefreshFolderDetails()
    if not self.folderDetails then return end
    local name = AddonBrowserCenter.DB.data.config.selectedFolder
    local folder = name and AddonBrowserCenter.Folders:Get(name)
    if not folder then
        self.folderTitle:SetText("Select a folder")
        self.folderDetails:SetText("Create virtual folders to organize addons without touching the Interface\\AddOns directory.\n\nSelect addons on the Addons tab, return here, then use Add Selected. Folder names are searchable, selectable from the Folders toolbar button, and available for grouping.")
        return
    end
    self.folderTitle:SetText(name)
    local installed, missing = {}, {}
    for addonName, included in pairs(folder.addons or {}) do
        if included then
            local item = AddonBrowserCenter.Registry:Get(addonName)
            if item then installed[#installed + 1] = item.title .. " (" .. addonName .. ")" else missing[#missing + 1] = addonName end
        end
    end
    table.sort(installed)
    table.sort(missing)
    local lines = {
        "Installed addons in folder: " .. #installed,
        "Missing/removed addons still remembered: " .. #missing,
        "Currently selected addons: " .. self:GetSelectionCount(),
        "",
    }
    for i = 1, math.min(#installed, 20) do lines[#lines + 1] = "- " .. installed[i] end
    if #installed > 20 then lines[#lines + 1] = "... and " .. (#installed - 20) .. " more installed addons" end
    if #missing > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Not currently present:"
        for i = 1, math.min(#missing, 10) do lines[#lines + 1] = "- " .. missing[i] end
        if #missing > 10 then lines[#lines + 1] = "... and " .. (#missing - 10) .. " more" end
    end
    self.folderDetails:SetText(table.concat(lines, "\n"))
end

function UI:RefreshDiagnostics()
    if not AddonBrowserCenter.Modules:IsRuntimeLoaded("diagnostics") then return end
    if not self.diagSummary then return end
    local enabled, loaded, lod, problems = 0,0,0,0
    local sessionNew, sessionUpdated, sessionReturned = 0,0,0
    for _,item in ipairs(AddonBrowserCenter.Registry.items or {}) do
        if AddonBrowserCenter.State:IsEnabled(item.name) then enabled=enabled+1 end
        if item.loaded then loaded=loaded+1 end
        if item.lod then lod=lod+1 end
        if #item.missingDependencies>0 or (item.reason~="" and item.reason~="DISABLED" and not item.loadable) then problems=problems+1 end
        if item.newThisSession then sessionNew=sessionNew+1 end
        if item.updatedThisSession then sessionUpdated=sessionUpdated+1 end
        if item.returnedThisSession then sessionReturned=sessionReturned+1 end
    end
    local missing = AddonBrowserCenter.DB:GetMissingKnownAddonDetails()
    local p=AddonBrowserCenter.DB.data.presence or {}
    local known=AddonBrowserCenter:CountTable(p.addons or {})
    local lines={
        "Installed: "..AddonBrowserCenter.Registry:GetCount().."  |  Enabled: "..enabled.."  |  Loaded: "..loaded.."  |  LoD: "..lod.."  |  Problems: "..problems,
        "Presence known: "..known.."  |  Absent: "..#missing.."  |  This session - New: "..sessionNew.."  Updated: "..sessionUpdated.."  Returned: "..sessionReturned,
        "Presence tracking since: "..AddonBrowserCenter:FormatDateTime(p.initializedAt),
        "Measured addon memory: "..AddonBrowserCenter:FormatMemory(AddonBrowserCenter.Registry.totalMemory).."  |  Pending: "..AddonBrowserCenter.State.pendingCount.."  |  Selected: "..self:GetSelectionCount(),
    }
    local events=AddonBrowserCenter.DB.GetPresenceEvents and AddonBrowserCenter.DB:GetPresenceEvents() or (p.events or {})
    if #events>0 then
        lines[#lines+1]=""; lines[#lines+1]="Recent observed history:"
        for i=1,math.min(4,#events) do
            local e=events[i]; local extra=""
            if e.kind=="version" then extra=" "..tostring(e.from or "?").." -> "..tostring(e.to or "?")
            elseif e.version and e.version~="" then extra=" v"..tostring(e.version) end
            lines[#lines+1]="  "..AddonBrowserCenter:FormatDateTime(e.at).."  "..tostring(e.kind or "event").."  "..tostring(e.addon or e.name or "?")..extra
        end
    end
    if #missing>0 then
        lines[#lines+1]=""; lines[#lines+1]="Known but currently absent:"
        for i=1,math.min(3,#missing) do local m=missing[i]; lines[#lines+1]="  "..m.name.."  since "..AddonBrowserCenter:FormatDateTime(m.absentSince)..((m.version~="" and "  v"..m.version) or "") end
        if #missing>3 then lines[#lines+1]="  ... and "..(#missing-3).." more" end
    end
    local name=AddonBrowserCenter.DB.data.config.selectedAddon; local item=name and AddonBrowserCenter.Registry:Get(name)
    if item then lines[#lines+1]=""; lines[#lines+1]="Selected: "..item.title.." ("..item.name..")  |  First: "..AddonBrowserCenter:FormatDateTime(item.firstSeen).."  |  Last: "..AddonBrowserCenter:FormatDateTime(item.lastSeen) end
    self.diagSummary:SetText(table.concat(lines,"\n"))
end

function UI:RefreshFooter()
    if not self.statusText then return end
    local pending = AddonBrowserCenter.State.pendingCount or 0
    local text
    local selectedCount = self:GetSelectionCount()
    if pending > 0 then
        text = pending .. " pending change" .. (pending == 1 and "" or "s")
    elseif AddonBrowserCenter.State.reloadRequired then
        text = "Applied changes waiting for /reload"
    else
        text = "No pending changes"
    end
    if selectedCount > 0 then text = text .. "  |  " .. selectedCount .. " selected" end
    self.statusText:SetText(text)
    local t = AddonBrowserCenter.Themes:GetCurrent()
    setTextColor(self.statusText, pending > 0 and t.warn or t.muted)

    local names = self:GetSelectedAddonNames()
    local selectedName = (#names == 1) and names[1] or AddonBrowserCenter.DB.data.config.selectedAddon
    local item = selectedName and AddonBrowserCenter.Registry:Get(selectedName)
    local canLoad = (#names <= 1) and item and item.lod and item.enabled and not item.loaded
    self.loadNowButton.active = canLoad and true or false
    self:StyleButton(self.loadNowButton)
end

function UI:RefreshAll()
    if not self.frame then return end
    self:RefreshAddonList()
    self:RefreshInspector()
    self:RefreshLoadedModules()
    self:RefreshModules()
    self:RefreshSettings()
    self:RefreshAbout()
    self:RefreshFooter()
    self:RefreshTabs()
end

function UI:RefreshTabs()
    if not self.addonsTab then return end
    self:UpdateModuleTabStates()
    self.addonsTab.active = self.activeTab == "addons"
    self.profilesTab.active = self.activeTab == "profiles"
    self.migrationTab.active = self.activeTab == "migration"
    self.foldersTab.active = self.activeTab == "folders"
    self.dependenciesTab.active = self.activeTab == "dependencies"
    self.loadMetadataTab.active = self.activeTab == "loadmetadata"
    self.performanceTab.active = self.activeTab == "performance"
    self.troubleshootingTab.active = self.activeTab == "troubleshooting"
    self.diagnosticsTab.active = self.activeTab == "diagnostics"
    self.settingsTab.active = self.activeTab == "settings"
    self.modulesTab.active = self.activeTab == "modules"
    self.aboutTab.active = self.activeTab == "about"
    for _,button in ipairs({self.addonsTab,self.profilesTab,self.migrationTab,self.foldersTab,self.dependenciesTab,self.loadMetadataTab,self.performanceTab,self.troubleshootingTab,self.diagnosticsTab,self.settingsTab,self.modulesTab,self.aboutTab}) do self:StyleButton(button) end

    local mode = AddonBrowserCenter.DB.data.config.mode or "basic"
    self.modeButton.label:SetText(mode == "advanced" and "Advanced" or "Basic")
    self.profilesTab.label:SetText(mode == "advanced" and "Profiles" or "Sets / Profiles")
    self.modeButton.active = mode == "advanced"
    self:StyleButton(self.modeButton)
    self:LayoutTabs()
end

function UI:SetTab(tab, silent, skipRemember)
    self:HideAddonContextMenu()
    self:HideChoiceMenu()
    if self.confirmFrame then self.confirmFrame:Hide() end
    local cfg=AddonBrowserCenter.DB.data.config
    local mode=cfg.mode or "basic"
    local advancedOnly = tab == "migration" or tab == "dependencies" or tab == "loadmetadata" or tab == "folders" or tab == "performance" or tab == "troubleshooting" or tab == "diagnostics" or tab == "settings" or tab == "modules" or tab == "about"
    if advancedOnly and mode ~= "advanced" then tab = "addons" end
    if not self:IsTabValidForMode(tab,mode) then tab="addons" end

    self.activeTab = tab
    if not skipRemember then self:RememberCurrentTab(mode,tab) end
    self:HideContentPanels()

    local moduleKey = AddonBrowserCenter.Modules:GetKeyForTab(tab)
    if tab == "addons" then
        self.addonsPanel:Show()
    elseif tab == "settings" then
        self.settingsPanel:Show(); self:RefreshSettings()
    elseif tab == "modules" then
        self.modulesPanel:Show(); self:RefreshModules()
    elseif tab == "about" then
        self.aboutPanel:Show()
    elseif moduleKey then
        local runtime = AddonBrowserCenter.Modules:GetRuntimeState(moduleKey)
        if runtime == "loaded" then
            local panel = self:EnsureModulePanel(moduleKey)
            if panel then panel:Show() end
            self:RefreshModule(moduleKey)
        else
            self:ShowModuleGate(moduleKey)
        end
    else
        self.addonsPanel:Show(); self.activeTab="addons"
    end

    if tab == "performance" and AddonBrowserCenter.Modules:IsRuntimeLoaded("performance") and self.performanceLive then self:StartPerformanceLiveLoop() else self:StopPerformanceLiveLoop() end
    self:RefreshTabs()
    if not silent then
        self:RefreshAddonList(); self:RefreshInspector()
        if moduleKey and AddonBrowserCenter.Modules:IsRuntimeLoaded(moduleKey) then self:RefreshModule(moduleKey) end
        if tab == "settings" then self:RefreshSettings() end
        if tab == "modules" then self:RefreshModules() end
        if tab == "about" then self:RefreshAbout() end
        self:RefreshFooter()
    end
end

function UI:SetMode(mode, silent)
    if mode ~= "advanced" then mode = "basic" end
    local cfg=AddonBrowserCenter.DB.data.config
    local oldMode=cfg.mode or "basic"
    if self.activeTab and not self.initializingMode then self:RememberCurrentTab(oldMode,self.activeTab) end
    cfg.mode = mode
    if mode == "advanced" then
        self.migrationTab:Show(); self.foldersTab:Show(); self.dependenciesTab:Show(); self.loadMetadataTab:Show(); self.performanceTab:Show(); self.troubleshootingTab:Show(); self.diagnosticsTab:Show(); self.settingsTab:Show(); self.modulesTab:Show(); self.aboutTab:Show()
    else
        self.migrationTab:Hide(); self.foldersTab:Hide(); self.dependenciesTab:Hide(); self.loadMetadataTab:Hide(); self.performanceTab:Hide(); self.troubleshootingTab:Hide(); self.diagnosticsTab:Hide(); self.settingsTab:Hide(); self.modulesTab:Hide(); self.aboutTab:Hide()
    end
    if mode ~= "advanced" then self:StopPerformanceLiveLoop() end
    local target=self:GetRememberedTab(mode)
    self:Layout()
    self:SetTab(target,true,true)
    self:RefreshTabs()
    if not silent then self:RefreshAll() end
end

function UI:Show(tabOverride)
    if not self.frame then return end
    if not self.frame:IsShown() then
        local mode=AddonBrowserCenter.DB.data.config.mode or "basic"
        local target=tabOverride or self:ResolveStartupTab(mode)
        if not self:IsTabUsableForStartup(target,mode) then target="addons" end
        if tabOverride then self:SetTab(target,true,false) else self:SetTab(target,true,true) end
    elseif tabOverride then
        self:SetTab(tabOverride)
    end
    self.frame:Show()
end

function UI:Hide()
    if self.frame then self.frame:Hide() end
end

function UI:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then self.frame:Hide() else self:Show() end
end
