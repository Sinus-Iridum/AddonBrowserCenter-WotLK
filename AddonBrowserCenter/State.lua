local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.State = AddonBrowserCenter.State or {}
local State = AddonBrowserCenter.State

State.desired = {}
State.baseline = {}
State.pendingCount = 0
State.reloadRequired = false

function State:ResetFromRegistry()
    self.desired = {}
    self.baseline = {}
    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        self.desired[item.name] = item.enabled
        self.baseline[item.name] = item.enabled
    end
    self.desired.AddonBrowserCenter = true
    self.baseline.AddonBrowserCenter = true
    self.pendingCount = 0
end

function State:SyncRegistryWithoutLosingStaged()
    local oldDesired = self.desired or {}
    local oldBaseline = self.baseline or {}
    local desired = {}
    local baseline = {}

    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        baseline[item.name] = item.enabled
        if oldDesired[item.name] ~= nil and oldBaseline[item.name] ~= nil and oldDesired[item.name] ~= oldBaseline[item.name] then
            desired[item.name] = oldDesired[item.name]
        else
            desired[item.name] = item.enabled
        end
    end
    desired.AddonBrowserCenter = true
    baseline.AddonBrowserCenter = true
    self.desired = desired
    self.baseline = baseline
    self:RecountPending()
end

function State:IsEnabled(name)
    return self.desired[name] == true
end

function State:IsPending(name)
    return self.desired[name] ~= self.baseline[name]
end

function State:RecountPending()
    local count = 0
    for name, value in pairs(self.desired) do
        if value ~= self.baseline[name] then count = count + 1 end
    end
    self.pendingCount = count
    return count
end

function State:Set(addonName, value, includeDependencies, visited)
    if addonName == AddonBrowserCenter.NAME and not value then return false, "AddonBrowserCenter protects itself" end
    if not AddonBrowserCenter.Registry.byName[addonName] then return false, "Addon not found" end
    if not value and AddonBrowserCenter.DB:IsProtected(addonName) then return false, "Addon is protected" end

    self.desired[addonName] = value and true or false

    if value and includeDependencies ~= false then
        visited = visited or {}
        if visited[addonName] then
            self:RecountPending()
            return true
        end
        visited[addonName] = true

        local item = AddonBrowserCenter.Registry.byName[addonName]
        if item then
            for _, depName in ipairs(item.dependencies) do
                if AddonBrowserCenter.Registry.byName[depName] then
                    self:Set(depName, true, true, visited)
                end
            end
        end
    end

    self.desired.AddonBrowserCenter = true
    self:RecountPending()
    return true
end

function State:Toggle(addonName)
    return self:Set(addonName, not self:IsEnabled(addonName), true)
end

function State:EnableAll()
    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        self.desired[item.name] = true
    end
    self.desired.AddonBrowserCenter = true
    self:RecountPending()
end

function State:DisableAll()
    local protectedNames = {}
    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        if AddonBrowserCenter.DB:IsProtected(item.name) then
            self.desired[item.name] = true
            protectedNames[#protectedNames + 1] = item.name
        else
            self.desired[item.name] = false
        end
    end
    -- A protected addon is only useful if its required dependencies remain enabled too.
    for _, name in ipairs(protectedNames) do
        self:Set(name, true, true)
    end
    self.desired.AddonBrowserCenter = true
    self:RecountPending()
end

function State:Revert()
    self.desired = AddonBrowserCenter:CopyTable(self.baseline)
    self.desired.AddonBrowserCenter = true
    self:RecountPending()
end

function State:Apply()
    local changed = 0
    local failures = {}

    self.desired.AddonBrowserCenter = true

    for _, item in ipairs(AddonBrowserCenter.Registry.items) do
        local want = self.desired[item.name] == true
        local have = item.enabled == true
        if want ~= have then
            local ok, err
            if want then
                ok, err = AddonBrowserCenter:SafeCall(EnableAddOn, item.name)
            else
                if AddonBrowserCenter.DB:IsProtected(item.name) then
                    ok = true
                else
                    ok, err = AddonBrowserCenter:SafeCall(DisableAddOn, item.name)
                end
            end

            if ok then
                changed = changed + 1
            else
                failures[#failures + 1] = item.name .. ": " .. tostring(err)
            end
        end
    end

    -- Keep AddonBrowserCenter enabled regardless of bulk/profile operations.
    if type(EnableAddOn) == "function" then pcall(EnableAddOn, AddonBrowserCenter.NAME) end

    if changed > 0 then self.reloadRequired = true end

    AddonBrowserCenter.Registry:Refresh(false)
    self:ResetFromRegistry()

    return changed, failures
end

function State:LoadNow(addonName)
    local item = AddonBrowserCenter.Registry:Get(addonName)
    if not item then return false, "Addon not found" end
    if item.loaded then return true, "Already loaded" end
    if not item.lod then return false, "Addon is not Load-on-Demand" end
    if not item.enabled then return false, "Apply the enabled state first" end
    if type(LoadAddOn) ~= "function" then return false, "LoadAddOn is unavailable" end

    local ok, loaded, reason = pcall(LoadAddOn, addonName)
    if not ok then return false, loaded end
    if loaded then
        AddonBrowserCenter.Registry:Refresh(false)
        self:SyncRegistryWithoutLosingStaged()
        return true
    end
    return false, reason or "Load failed"
end
