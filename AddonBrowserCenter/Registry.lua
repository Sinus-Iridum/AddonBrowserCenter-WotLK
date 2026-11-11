local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Registry = AddonBrowserCenter.Registry or {}
local Registry = AddonBrowserCenter.Registry

Registry.items = {}
Registry.byName = {}
Registry.totalMemory = 0
Registry.totalCPU = 0
Registry.cpuSampleStart = nil
Registry.cpuBaseline = {}
Registry.cpuDuration = 0

local function enabledValue(value)
    return value ~= nil and value ~= false and value ~= 0
end

local function collectVarargs(...)
    local result = {}
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if value and value ~= "" then
            result[#result + 1] = value
        end
    end
    return result
end

function Registry:Refresh(updateMemory)
    self.items = {}
    self.byName = {}
    self.totalMemory = 0
    self.totalCPU = 0

    local shouldUpdateMemory = updateMemory ~= false
    if shouldUpdateMemory and AddonBrowserCenter.Modules and AddonBrowserCenter.DB and AddonBrowserCenter.DB.data then
        local cfg = AddonBrowserCenter.DB.data.config or {}
        local columns = cfg.columns or {}
        shouldUpdateMemory = AddonBrowserCenter.Modules:IsRuntimeLoaded("performance") or AddonBrowserCenter.Modules:IsRuntimeLoaded("diagnostics") or columns.memory == true
    end
    if shouldUpdateMemory and type(UpdateAddOnMemoryUsage) == "function" then
        pcall(UpdateAddOnMemoryUsage)
    end

    local count = GetNumAddOns and GetNumAddOns() or 0
    for i = 1, count do
        local name, title, notes, enabled, loadable, reason, security = GetAddOnInfo(i)
        if name then
            local deps = collectVarargs(GetAddOnDependencies(i))
            local optionalDeps = {}
            if type(GetAddOnOptionalDependencies) == "function" then
                optionalDeps = collectVarargs(GetAddOnOptionalDependencies(i))
            end

            local memory = 0
            if type(GetAddOnMemoryUsage) == "function" then
                local ok, value = pcall(GetAddOnMemoryUsage, i)
                if ok and type(value) == "number" then memory = value end
            end

            local lod = false
            if type(IsAddOnLoadOnDemand) == "function" then
                local ok, value = pcall(IsAddOnLoadOnDemand, i)
                if ok then lod = value and true or false end
            end

            local item = {
                index = i,
                name = name,
                title = (title and title ~= "") and title or name,
                notes = notes or "",
                author = GetAddOnMetadata(name, "Author") or "",
                version = GetAddOnMetadata(name, "Version") or "",
                interface = GetAddOnMetadata(name, "Interface") or "",
                category = GetAddOnMetadata(name, "X-Category") or "",
                partOf = GetAddOnMetadata(name, "X-Part-Of") or "",
                enabled = enabledValue(enabled),
                loaded = IsAddOnLoaded(name) and true or false,
                loadable = loadable and true or false,
                reason = reason or "",
                security = security or "",
                lod = lod,
                dependencies = deps,
                optionalDependencies = optionalDeps,
                memory = memory,
                memoryPercent = 0,
                cpu = 0,
                cpuPercent = 0,
                cpuRaw = 0,
                missingDependencies = {},
            }

            if AddonBrowserCenter.Modules and AddonBrowserCenter.Modules:IsRuntimeLoaded("loadmetadata") and AddonBrowserCenter.LoadMetadata and AddonBrowserCenter.LoadMetadata.RefreshItem then
                AddonBrowserCenter.LoadMetadata:RefreshItem(item)
            end
            self.items[#self.items + 1] = item
            self.byName[name] = item
            self.totalMemory = self.totalMemory + memory
        end
    end

    if AddonBrowserCenter.DB and AddonBrowserCenter.DB.UpdatePresence then
        AddonBrowserCenter.DB:UpdatePresence(self.items)
    end

    -- Resolve missing required dependencies after the index exists.
    for _, item in ipairs(self.items) do
        for _, depName in ipairs(item.dependencies) do
            if not self.byName[depName] then
                item.missingDependencies[#item.missingDependencies + 1] = depName
            end
        end
    end
end

function Registry:Get(name)
    return self.byName[name]
end

function Registry:GetCount()
    return #self.items
end

function Registry:UpdateMemory()
    if type(UpdateAddOnMemoryUsage) == "function" then pcall(UpdateAddOnMemoryUsage) end
    local total = 0
    for _, item in ipairs(self.items) do
        local memory = 0
        if type(GetAddOnMemoryUsage) == "function" then
            local ok, value = pcall(GetAddOnMemoryUsage, item.index)
            if ok and type(value) == "number" then memory = value end
        end
        item.memory = memory
        total = total + memory
    end
    self.totalMemory = total
end

function Registry:IsCPUProfilingAvailable()
    return type(GetAddOnCPUUsage) == "function" and type(UpdateAddOnCPUUsage) == "function"
end

function Registry:IsCPUProfilingEnabled()
    if not self:IsCPUProfilingAvailable() then return false end
    if type(GetCVarBool) == "function" then
        local ok, value = pcall(GetCVarBool, "scriptProfile")
        if ok then return value and true or false end
    end
    if type(GetCVar) == "function" then
        local ok, value = pcall(GetCVar, "scriptProfile")
        if ok then return tostring(value) == "1" end
    end
    return false
end

function Registry:ReadRawCPU()
    local values = {}
    if not self:IsCPUProfilingEnabled() then return values end
    pcall(UpdateAddOnCPUUsage)
    for _, item in ipairs(self.items) do
        local value = 0
        local ok, raw = pcall(GetAddOnCPUUsage, item.index)
        if ok and type(raw) == "number" then value = raw end
        values[item.name] = value
    end
    return values
end

function Registry:ResetCPUSample()
    self.cpuBaseline = self:ReadRawCPU()
    self.cpuSampleStart = (type(GetTime) == "function" and GetTime()) or 0
    self.cpuDuration = 0
    self.totalCPU = 0
    for _, item in ipairs(self.items) do
        item.cpu = 0
        item.cpuPercent = 0
        item.cpuRaw = 0
    end
end

function Registry:UpdatePerformance()
    self:UpdateMemory()

    for _, item in ipairs(self.items) do
        item.memoryPercent = self.totalMemory > 0 and ((item.memory or 0) * 100 / self.totalMemory) or 0
    end

    if not self:IsCPUProfilingEnabled() then
        self.totalCPU = 0
        self.cpuDuration = 0
        for _, item in ipairs(self.items) do
            item.cpu, item.cpuPercent, item.cpuRaw = 0, 0, 0
        end
        return
    end

    local now = (type(GetTime) == "function" and GetTime()) or 0
    if not self.cpuSampleStart then self:ResetCPUSample() end
    local rawValues = self:ReadRawCPU()
    local duration = math.max(0.01, now - (tonumber(self.cpuSampleStart) or now))
    self.cpuDuration = duration
    local total = 0

    for _, item in ipairs(self.items) do
        local raw = tonumber(rawValues[item.name]) or 0
        if self.cpuBaseline[item.name] == nil then self.cpuBaseline[item.name] = raw end
        local delta = math.max(0, raw - (tonumber(self.cpuBaseline[item.name]) or 0))
        item.cpuRaw = delta
        item.cpu = delta / duration
        total = total + item.cpu
    end
    self.totalCPU = total
    for _, item in ipairs(self.items) do
        item.cpuPercent = total > 0 and ((item.cpu or 0) * 100 / total) or 0
    end
end

function Registry:GetDependents(addonName)
    local result = {}
    for _, item in ipairs(self.items) do
        for _, dep in ipairs(item.dependencies) do
            if dep == addonName then
                result[#result + 1] = item.name
                break
            end
        end
    end
    table.sort(result, function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end)
    return result
end


function Registry:GetRecursiveDependencies(addonName)
    local result, seen = {}, {}
    local function walk(name)
        if seen[name] then return end
        seen[name] = true
        local item = self.byName[name]
        if not item then return end
        for _, depName in ipairs(item.dependencies or {}) do
            if not seen[depName] then
                result[#result + 1] = depName
                walk(depName)
            end
        end
    end
    walk(addonName)
    return result
end

function Registry:GetRecursiveDependents(addonName)
    local result, seen = {}, {}
    local function walk(name)
        for _, dependent in ipairs(self:GetDependents(name)) do
            if not seen[dependent] then
                seen[dependent] = true
                result[#result + 1] = dependent
                walk(dependent)
            end
        end
    end
    walk(addonName)
    return result
end

function Registry:GetDependencyTreeLines(addonName)
    local lines = {}
    local path = {}
    local function walk(name, depth)
        local item = self.byName[name]
        if not item then
            lines[#lines + 1] = string.rep("  ", depth) .. "- " .. name .. " [missing]"
            return
        end
        if path[name] then
            lines[#lines + 1] = string.rep("  ", depth) .. "- " .. item.title .. " [cycle]"
            return
        end
        path[name] = true
        for _, depName in ipairs(item.dependencies or {}) do
            local dep = self.byName[depName]
            local label = dep and dep.title or depName
            local suffix = dep and "" or " [missing]"
            lines[#lines + 1] = string.rep("  ", depth) .. "- " .. label .. " (" .. depName .. ")" .. suffix
            if dep then walk(depName, depth + 1) end
        end
        path[name] = nil
    end
    walk(addonName, 0)
    return lines
end
