local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Modules = AddonBrowserCenter.Modules or {}
local Modules = AddonBrowserCenter.Modules

Modules.order = {
    "profiles",
    "folders",
    "dependencies",
    "migration",
    "loadmetadata",
    "performance",
    "troubleshooting",
    "diagnostics",
}

Modules.definitions = {
    profiles = {
        key = "profiles", tab = "profiles", label = "Profiles", weight = "Medium",
        recommended = "loaded",
        description = "Saved addon sets, profile search/sort, notes, and profile staging.",
    },
    folders = {
        key = "folders", tab = "folders", label = "Folders", weight = "Medium",
        recommended = "loaded",
        description = "Virtual folders, organization, bulk folder actions, and category import.",
    },
    dependencies = {
        key = "dependencies", tab = "dependencies", label = "Dependencies", weight = "Medium",
        recommended = "loaded",
        description = "Expandable dependency relationship inspector. Dependency safety itself remains Core.",
    },
    migration = {
        key = "migration", tab = "migration", label = "Import", weight = "Medium / High",
        recommended = "unloaded",
        description = "ACP/import discovery and migration tools, normally used only occasionally.",
    },
    loadmetadata = {
        key = "loadmetadata", tab = "loadmetadata", label = "Load Metadata", weight = "Medium",
        recommended = "disabled",
        description = "LoadOnDemand, LoadWith, LoadManagers, and X-LoadOn metadata inspector.",
    },
    performance = {
        key = "performance", tab = "performance", label = "Performance", weight = "Very High",
        recommended = "unloaded",
        description = "Memory/CPU views, profiling controls, sorting, and optional live polling.",
    },
    troubleshooting = {
        key = "troubleshooting", tab = "troubleshooting", label = "Troubleshooting", weight = "High when used",
        recommended = "unloaded",
        description = "Multi-round addon isolation/testing workflow with reload-resume state.",
    },
    diagnostics = {
        key = "diagnostics", tab = "diagnostics", label = "Diagnostics", weight = "Medium / Low",
        recommended = "disabled",
        description = "Registry/history summaries and diagnostic status. Folder Date Export remains Core.",
    },
}

local function normalizeState(value)
    if value == "disabled" or value == "unloaded" then return value end
    return "loaded"
end

function Modules:GetDefinition(key)
    return self.definitions[key]
end

function Modules:GetKeyForTab(tab)
    for _, key in ipairs(self.order) do
        local def = self.definitions[key]
        if def and def.tab == tab then return key end
    end
    return nil
end

function Modules:GetRecommendedDefaults()
    local result = {}
    for _, key in ipairs(self.order) do
        result[key] = self.definitions[key].recommended or "loaded"
    end
    return result
end

function Modules:GetLegacyUpgradeDefaults()
    local result = {}
    for _, key in ipairs(self.order) do result[key] = "loaded" end
    return result
end

function Modules:NormalizeConfig(configTable, useRecommended)
    configTable = type(configTable) == "table" and configTable or {}
    local source = useRecommended and self:GetRecommendedDefaults() or self:GetLegacyUpgradeDefaults()
    for _, key in ipairs(self.order) do
        if configTable[key] == nil then configTable[key] = source[key] end
        configTable[key] = normalizeState(configTable[key])
    end
    return configTable
end

function Modules:Initialize()
    local cfg = AddonBrowserCenter.DB and AddonBrowserCenter.DB.data and AddonBrowserCenter.DB.data.config
    if not cfg then return end
    cfg.modules = self:NormalizeConfig(cfg.modules, false)
    self.runtimeStates = {}
    for _, key in ipairs(self.order) do
        self.runtimeStates[key] = normalizeState(cfg.modules[key])
    end
end

function Modules:GetConfiguredState(key)
    local cfg = AddonBrowserCenter.DB and AddonBrowserCenter.DB.data and AddonBrowserCenter.DB.data.config
    if not cfg or type(cfg.modules) ~= "table" then return "loaded" end
    return normalizeState(cfg.modules[key])
end

function Modules:GetRuntimeState(key)
    if self.runtimeStates and self.runtimeStates[key] then return self.runtimeStates[key] end
    return self:GetConfiguredState(key)
end

function Modules:IsRuntimeLoaded(key)
    return self:GetRuntimeState(key) == "loaded"
end

function Modules:IsRuntimeDisabled(key)
    return self:GetRuntimeState(key) == "disabled"
end

function Modules:IsRuntimeUnloaded(key)
    return self:GetRuntimeState(key) == "unloaded"
end

function Modules:RequiresReload(key)
    return self:GetConfiguredState(key) ~= self:GetRuntimeState(key)
end

function Modules:GetDisplayState(key)
    local runtime = self:GetRuntimeState(key)
    local configured = self:GetConfiguredState(key)
    if runtime ~= configured then
        return runtime .. " -> " .. configured, true
    end
    return runtime, false
end

function Modules:ActivateService(key, initializing)
    if key == "profiles" then
        if AddonBrowserCenter.Profiles and AddonBrowserCenter.Profiles.Initialize then AddonBrowserCenter.Profiles:Initialize() end
    elseif key == "migration" then
        if AddonBrowserCenter.Migration and AddonBrowserCenter.Migration.Initialize then AddonBrowserCenter.Migration:Initialize() end
    elseif key == "loadmetadata" then
        if not initializing and AddonBrowserCenter.LoadMetadata and AddonBrowserCenter.LoadMetadata.RefreshAll and AddonBrowserCenter.Registry then
            AddonBrowserCenter.LoadMetadata:RefreshAll(AddonBrowserCenter.Registry.items or {})
        end
    elseif key == "performance" then
        if not initializing and AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.UpdateMemory then AddonBrowserCenter.Registry:UpdateMemory() end
        if AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.IsCPUProfilingEnabled and AddonBrowserCenter.Registry:IsCPUProfilingEnabled() then
            AddonBrowserCenter.Registry:ResetCPUSample()
        end
    elseif key == "diagnostics" then
        if not initializing and AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.UpdateMemory then AddonBrowserCenter.Registry:UpdateMemory() end
    elseif key == "troubleshooting" then
        if AddonBrowserCenter.Troubleshooting and AddonBrowserCenter.Troubleshooting.Initialize then AddonBrowserCenter.Troubleshooting:Initialize() end
    end
end

function Modules:DeactivateService(key)
    if key == "performance" and AddonBrowserCenter.UI and AddonBrowserCenter.UI.StopPerformanceLiveLoop then
        AddonBrowserCenter.UI:StopPerformanceLiveLoop()
    end
end

function Modules:InitializeLoadedServices()
    for _, key in ipairs(self.order) do
        if self:IsRuntimeLoaded(key) then self:ActivateService(key, true) end
    end
end

function Modules:SetState(key, state)
    local def = self:GetDefinition(key)
    if not def then return false, "Unknown module" end
    state = normalizeState(state)

    if key == "troubleshooting" and state ~= "loaded" and AddonBrowserCenter.Troubleshooting and AddonBrowserCenter.Troubleshooting.IsActive and AddonBrowserCenter.Troubleshooting:IsActive() then
        return false, "Troubleshooting cannot be disabled or unloaded while a troubleshooting session is active. Finish or cancel it first."
    end

    local cfg = AddonBrowserCenter.DB.data.config
    cfg.modules = cfg.modules or {}
    local runtime = self:GetRuntimeState(key)
    cfg.modules[key] = state

    if runtime == "unloaded" or state == "unloaded" then
        -- Crossing the unloaded boundary is intentionally deferred until /reload.
        return true, runtime ~= state and "reload" or "unchanged"
    end

    if runtime ~= state then
        self.runtimeStates[key] = state
        if state == "loaded" then self:ActivateService(key) else self:DeactivateService(key) end
        if AddonBrowserCenter.UI and AddonBrowserCenter.UI.OnModuleRuntimeStateChanged then
            AddonBrowserCenter.UI:OnModuleRuntimeStateChanged(key, runtime, state)
        end
        return true, "immediate"
    end
    return true, "unchanged"
end

function Modules:ApplyRecommendedDefaults()
    local recommended = self:GetRecommendedDefaults()
    local reloadNeeded = false
    local failures = {}
    for _, key in ipairs(self.order) do
        local ok, modeOrError = self:SetState(key, recommended[key])
        if not ok then
            failures[#failures + 1] = self.definitions[key].label .. ": " .. tostring(modeOrError)
        elseif modeOrError == "reload" then
            reloadNeeded = true
        end
    end
    return #failures == 0, reloadNeeded, failures
end

function Modules:SetAllLoaded()
    local reloadNeeded = false
    local failures = {}
    for _, key in ipairs(self.order) do
        local ok, modeOrError = self:SetState(key, "loaded")
        if not ok then failures[#failures + 1] = self.definitions[key].label .. ": " .. tostring(modeOrError)
        elseif modeOrError == "reload" then reloadNeeded = true end
    end
    return #failures == 0, reloadNeeded, failures
end
