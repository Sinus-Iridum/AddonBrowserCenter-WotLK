local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Migration = AddonBrowserCenter.Migration or {}
local Migration = AddonBrowserCenter.Migration

Migration.SOURCE_ACP = "ACP"

local function now()
    return (type(time) == "function" and time()) or 0
end

local function sortedSetKeys(tbl)
    local numeric, text = {}, {}
    for key, value in pairs(tbl or {}) do
        if type(value) == "table" then
            if type(key) == "number" then numeric[#numeric + 1] = key else text[#text + 1] = tostring(key) end
        end
    end
    table.sort(numeric)
    table.sort(text, function(a, b) return AddonBrowserCenter:Lower(a) < AddonBrowserCenter:Lower(b) end)
    local result = {}
    for _, key in ipairs(numeric) do result[#result + 1] = key end
    for _, key in ipairs(text) do result[#result + 1] = key end
    return result
end

function Migration:Initialize()
    local db = AddonBrowserCenter.DB and AddonBrowserCenter.DB.data
    if not db then return end
    db.migration = db.migration or { history = {} }
    db.migration.history = db.migration.history or {}
end

function Migration:IsAddonInstalled(name)
    if AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.byName and AddonBrowserCenter.Registry.byName[name] then
        return true
    end
    if type(GetNumAddOns) == "function" and type(GetAddOnInfo) == "function" then
        for i = 1, GetNumAddOns() do
            local addonName = GetAddOnInfo(i)
            if addonName == name then return true end
        end
    end
    return false
end

function Migration:GetACPData()
    if type(_G) == "table" and type(_G.ACP_Data) == "table" then return _G.ACP_Data end
    return nil
end

function Migration:GetACPStatus()
    local installed = self:IsAddonInstalled("ACP")
    local loaded = type(IsAddOnLoaded) == "function" and IsAddOnLoaded("ACP") or false
    local data = self:GetACPData()
    local sets = self:GetACPSets()
    local protectedCount = 0
    if data and type(data.ProtectedAddons) == "table" then
        for name, enabled in pairs(data.ProtectedAddons) do
            if type(name) == "string" and enabled then protectedCount = protectedCount + 1 end
        end
    end
    return {
        installed = installed,
        loaded = loaded and true or false,
        dataAvailable = data ~= nil,
        setCount = #sets,
        protectedCount = protectedCount,
    }
end

function Migration:GetACPSets()
    local data = self:GetACPData()
    local source = data and data.AddonSet
    if type(source) ~= "table" then return {} end

    local result = {}
    for _, key in ipairs(sortedSetKeys(source)) do
        local set = source[key]
        if type(set) == "table" then
            local addons, seen = {}, {}
            for i = 1, #set do
                local addonName = set[i]
                if type(addonName) == "string" and addonName ~= "" and not seen[addonName] then
                    seen[addonName] = true
                    addons[#addons + 1] = addonName
                end
            end
            table.sort(addons, function(a, b) return AddonBrowserCenter:Lower(a) < AddonBrowserCenter:Lower(b) end)

            local displayName = AddonBrowserCenter:Trim(set.name)
            if displayName == "" then
                if type(key) == "number" then displayName = "Set " .. tostring(key) else displayName = tostring(key) end
            end

            local installedCount, missingCount = 0, 0
            for _, addonName in ipairs(addons) do
                if AddonBrowserCenter.Registry.byName[addonName] then installedCount = installedCount + 1 else missingCount = missingCount + 1 end
            end

            result[#result + 1] = {
                key = key,
                token = type(key) .. ":" .. tostring(key),
                name = displayName,
                addons = addons,
                count = #addons,
                installedCount = installedCount,
                missingCount = missingCount,
            }
        end
    end
    return result
end

function Migration:GetACPProtectedAddons()
    local data = self:GetACPData()
    local result = {}
    if not data or type(data.ProtectedAddons) ~= "table" then return result end
    for addonName, enabled in pairs(data.ProtectedAddons) do
        if type(addonName) == "string" and enabled and addonName ~= "ACP" then
            result[#result + 1] = addonName
        end
    end
    table.sort(result, function(a, b) return AddonBrowserCenter:Lower(a) < AddonBrowserCenter:Lower(b) end)
    return result
end

function Migration:FindSetByToken(token)
    for _, set in ipairs(self:GetACPSets()) do
        if set.token == token then return set end
    end
    return nil
end

function Migration:MakeUniqueProfileName(baseName, scope)
    local profiles = AddonBrowserCenter.Profiles:GetTable(scope, true)
    if not profiles[baseName] then return baseName end
    local candidate = baseName .. " (ACP)"
    if not profiles[candidate] then return candidate end
    local n = 2
    while profiles[baseName .. " (ACP " .. n .. ")"] do n = n + 1 end
    return baseName .. " (ACP " .. n .. ")"
end

function Migration:PreviewACPImport(tokens, scope, conflictPolicy)
    scope = scope == "character" and "character" or "account"
    conflictPolicy = conflictPolicy or "keep_both"
    local profiles = AddonBrowserCenter.Profiles:GetTable(scope, false)
    local preview = { import = 0, skip = 0, replace = 0, renamed = 0, missingAddons = 0, rows = {} }
    local reserved = {}
    local targeted = {}
    for name in pairs(profiles or {}) do reserved[name] = true end

    local function uniquePreviewName(baseName)
        if not reserved[baseName] then return baseName end
        local candidate = baseName .. " (ACP)"
        if not reserved[candidate] then return candidate end
        local n = 2
        while reserved[baseName .. " (ACP " .. n .. ")"] do n = n + 1 end
        return baseName .. " (ACP " .. n .. ")"
    end

    for _, token in ipairs(tokens or {}) do
        local set = self:FindSetByToken(token)
        if set then
            local targetName = set.name
            local action = "import"
            if reserved[targetName] then
                if conflictPolicy == "skip" then
                    action = "skip"
                    preview.skip = preview.skip + 1
                elseif conflictPolicy == "replace" and profiles[targetName] and not targeted[targetName] then
                    action = "replace"
                    preview.replace = preview.replace + 1
                    preview.import = preview.import + 1
                    targeted[targetName] = true
                else
                    local uniqueName = uniquePreviewName(targetName)
                    if uniqueName ~= targetName then preview.renamed = preview.renamed + 1 end
                    targetName = uniqueName
                    preview.import = preview.import + 1
                    reserved[targetName] = true
                end
            else
                preview.import = preview.import + 1
                reserved[targetName] = true
                targeted[targetName] = true
            end
            preview.missingAddons = preview.missingAddons + (set.missingCount or 0)
            preview.rows[#preview.rows + 1] = { source = set, targetName = targetName, action = action }
        end
    end
    return preview
end

function Migration:ImportACP(tokens, scope, conflictPolicy, importProtected)
    if not self:GetACPData() then return false, "ACP SavedVariables are not loaded" end
    scope = scope == "character" and "character" or "account"
    conflictPolicy = conflictPolicy or "keep_both"

    local preview = self:PreviewACPImport(tokens, scope, conflictPolicy)
    local profiles = AddonBrowserCenter.Profiles:GetTable(scope, true)
    local imported, skipped, protectedImported = 0, 0, 0
    local importedNames = {}

    for _, row in ipairs(preview.rows) do
        if row.action == "skip" then
            skipped = skipped + 1
        else
            local set = row.source
            local addons = {}
            for _, addonName in ipairs(set.addons or {}) do addons[addonName] = true end
            addons.AddonBrowserCenter = true
            profiles[row.targetName] = {
                name = row.targetName,
                scope = scope,
                addons = addons,
                count = set.count or 0,
                savedAt = now(),
                includeDependencies = true,
                importedFrom = "ACP",
                importedAt = now(),
                importSourceKey = set.token,
                importSourceName = set.name,
            }
            imported = imported + 1
            importedNames[#importedNames + 1] = row.targetName
        end
    end

    if importProtected then
        for _, addonName in ipairs(self:GetACPProtectedAddons()) do
            if addonName ~= AddonBrowserCenter.NAME then
                AddonBrowserCenter.DB:SetProtected(addonName, true)
                protectedImported = protectedImported + 1
            end
        end
    end

    local history = AddonBrowserCenter.DB.data.migration.history
    history[#history + 1] = {
        source = "ACP",
        importedAt = now(),
        scope = scope,
        imported = imported,
        skipped = skipped,
        protectedImported = protectedImported,
        conflictPolicy = conflictPolicy,
        profileNames = importedNames,
    }
    while #history > 20 do table.remove(history, 1) end

    return true, {
        imported = imported,
        skipped = skipped,
        protectedImported = protectedImported,
        names = importedNames,
        preview = preview,
    }
end

function Migration:GetHistory()
    local db = AddonBrowserCenter.DB and AddonBrowserCenter.DB.data
    if not db or not db.migration or type(db.migration.history) ~= "table" then return {} end
    return db.migration.history
end

function Migration:EnableACPForImport()
    if not self:IsAddonInstalled("ACP") then return false, "ACP is not installed" end
    if type(EnableAddOn) ~= "function" then return false, "EnableAddOn is unavailable" end
    local ok, err = pcall(EnableAddOn, "ACP")
    if not ok then return false, tostring(err) end
    return true
end
