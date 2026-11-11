local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.DB = AddonBrowserCenter.DB or {}
local DB = AddonBrowserCenter.DB

DB.defaults = {
    schema = AddonBrowserCenter.SCHEMA,
    config = {
        mode = "basic",
        theme = "Classic Obsidian",
        startupTabs = { basic = "last", advanced = "last" },
        lastTabs = { basic = "addons", advanced = "addons" },
        point = "CENTER",
        relativePoint = "CENTER",
        x = 0,
        y = 0,
        width = 920,
        height = 620,
        sortKey = "title",
        sortAscending = true,
        filter = "all",
        filters = {},
        filterMatch = "all",
        dependentDisablePolicy = "warn",
        modules = {},
        folderFilter = "all",
        groupBy = "none",
        selectedAddon = nil,
        profileScope = "account",
        selectedProfile = nil,
        selectedFolder = nil,
        folderSearch = "",
        folderSortKey = "name",
        folderSortAscending = true,
        profileSearch = "",
        profileSortKey = "name",
        profileSortAscending = true,
        importScope = "account",
        importConflictPolicy = "keep_both",
        importProtected = true,
        collapsedGroups = {},
        columns = {
            state=true, title=true, author=true, version=true, folder=true, firstSeen=true, status=true,
            memory=false, cpu=false, internalName=false, interface=false, lod=false, category=false,
            dependencies=false, dependents=false, protected=false, lastSeen=false, lastUpdated=false,
            seenSessions=false, returns=false,
        },
        columnOrder = { "state", "title", "author", "version", "folder", "firstSeen", "lastSeen", "lastUpdated", "seenSessions", "returns", "memory", "cpu", "status", "internalName", "interface", "lod", "category", "dependencies", "dependents", "protected" },
        columnWidths = {},
        columnPreset = "classic",
        performance = {
            sortKey = "memory",
            sortAscending = false,
        },
        troubleshootingSource = "enabled",
        gameMenu = {
            enabled = true,
            placement = "inside",
            sideLabel = "abc",
            offsetX = 0,
            offsetY = -1,
        },
    },
    troubleshooting = {
        active = false,
        phase = "idle",
        source = "",
        sourceKey = "enabled",
        candidates = {},
        currentTest = {},
        originalState = {},
        round = 0,
        awaitingAnswer = false,
        startedAt = 0,
        finishedAt = 0,
        history = {},
        result = {},
        lastError = nil,
    },
    troubleshootingHistory = {},
    migration = {
        history = {},
    },
    protected = {
        AddonBrowserCenter = true,
    },
    profiles = {
        account = {},
        characters = {},
    },
    customCategories = {},
    folders = {},
    presence = { initializedAt = 0, addons = {}, events = {} },
}

function DB:Initialize()
    local hadDatabase = type(AddonBrowserCenterDB) == "table" and next(AddonBrowserCenterDB) ~= nil
    local hadModuleConfig = hadDatabase and type(AddonBrowserCenterDB.config) == "table" and type(AddonBrowserCenterDB.config.modules) == "table" and next(AddonBrowserCenterDB.config.modules) ~= nil
    if type(AddonBrowserCenterDB) ~= "table" then AddonBrowserCenterDB = {} end
    AddonBrowserCenterDB = AddonBrowserCenter:MergeDefaults(AddonBrowserCenterDB, self.defaults)

    -- Schema 15 module defaults are conservative for upgrades: existing installs keep every prior tab Loaded.
    -- Fresh installs use the recommended lighter defaults. Users can apply either preset later from Modules.
    if AddonBrowserCenter.Modules then
        if not hadModuleConfig then
            AddonBrowserCenterDB.config.modules = hadDatabase and AddonBrowserCenter.Modules:GetLegacyUpgradeDefaults() or AddonBrowserCenter.Modules:GetRecommendedDefaults()
        else
            AddonBrowserCenterDB.config.modules = AddonBrowserCenter.Modules:NormalizeConfig(AddonBrowserCenterDB.config.modules, false)
        end
    end

    AddonBrowserCenterDB.config.startupTabs = AddonBrowserCenterDB.config.startupTabs or { basic = "last", advanced = "last" }
    AddonBrowserCenterDB.config.lastTabs = AddonBrowserCenterDB.config.lastTabs or { basic = "addons", advanced = "addons" }
    local gm = AddonBrowserCenterDB.config.gameMenu or {}
    AddonBrowserCenterDB.config.gameMenu = gm
    if gm.enabled == nil then gm.enabled = true end
    if gm.placement ~= "inside" and gm.placement ~= "above" and gm.placement ~= "below" and gm.placement ~= "left" and gm.placement ~= "right" then gm.placement = "inside" end
    if gm.sideLabel ~= "browser" and gm.sideLabel ~= "full" then gm.sideLabel = "abc" end
    gm.offsetX = tonumber(gm.offsetX) or 0
    gm.offsetY = tonumber(gm.offsetY) or -1

    -- v1.04 separates folder selection from the general state/problem Filter control.
    -- Migrate v1.03 folder filters non-destructively.
    local oldFilter = AddonBrowserCenterDB.config and AddonBrowserCenterDB.config.filter
    if oldFilter == "unfiled" then
        AddonBrowserCenterDB.config.folderFilter = "unfiled"
        AddonBrowserCenterDB.config.filter = "all"
    elseif type(oldFilter) == "string" and string.sub(oldFilter, 1, 7) == "folder:" then
        AddonBrowserCenterDB.config.folderFilter = string.sub(oldFilter, 8)
        AddonBrowserCenterDB.config.filter = "all"
    end


    -- Schema 13: preserve the old single Filter selection as a one-filter stack.
    AddonBrowserCenterDB.config.filters = AddonBrowserCenterDB.config.filters or {}
    if next(AddonBrowserCenterDB.config.filters) == nil and type(AddonBrowserCenterDB.config.filter) == "string" and AddonBrowserCenterDB.config.filter ~= "all" then
        AddonBrowserCenterDB.config.filters[AddonBrowserCenterDB.config.filter] = true
    end
    AddonBrowserCenterDB.config.filterMatch = AddonBrowserCenterDB.config.filterMatch == "any" and "any" or "all"
    local dependentPolicy = AddonBrowserCenterDB.config.dependentDisablePolicy
    if dependentPolicy ~= "include" and dependentPolicy ~= "block" then dependentPolicy = "warn" end
    AddonBrowserCenterDB.config.dependentDisablePolicy = dependentPolicy

    if tonumber(AddonBrowserCenterDB.schema) ~= AddonBrowserCenter.SCHEMA then
        -- Schema 16 preserves existing state while adding Settings, tab-memory/startup, and launcher placement preferences.
        AddonBrowserCenterDB.schema = AddonBrowserCenter.SCHEMA
    end

    AddonBrowserCenterDB.protected.AddonBrowserCenter = true
    self.data = AddonBrowserCenterDB
end

function DB:GetCharacterProfiles(create)
    local key = AddonBrowserCenter:GetCharacterKey()
    local chars = self.data.profiles.characters
    if create and type(chars[key]) ~= "table" then
        chars[key] = {}
    end
    return chars[key] or {}, key
end

function DB:GetProfiles(scope, create)
    if scope == "character" then
        return self:GetCharacterProfiles(create)
    end
    return self.data.profiles.account
end

function DB:IsProtected(addonName)
    if addonName == AddonBrowserCenter.NAME then return true end
    return self.data.protected[addonName] == true
end

function DB:SetProtected(addonName, value)
    if addonName == AddonBrowserCenter.NAME then
        self.data.protected.AddonBrowserCenter = true
        return
    end
    if value then
        self.data.protected[addonName] = true
    else
        self.data.protected[addonName] = nil
    end
end


function DB:GetPresence(addonName)
    local presence=self.data and self.data.presence
    return presence and presence.addons and presence.addons[addonName] or nil
end
function DB:AddPresenceEvent(kind, addonName, data)
    if not self.data then return end
    self.data.presence=self.data.presence or {initializedAt=0,addons={},events={}}
    local events=self.data.presence.events or {}; self.data.presence.events=events
    local event={at=(type(time)=="function" and time()) or 0,kind=kind,addon=addonName}
    for k,v in pairs(data or {}) do event[k]=v end
    table.insert(events,1,event); while #events>100 do table.remove(events) end
end
function DB:GetPresenceEvents(limit)
    local events=self.data and self.data.presence and self.data.presence.events or {}; local result={}
    for i=1,math.min(#events,tonumber(limit) or #events) do result[#result+1]=events[i] end; return result
end
function DB:UpdatePresence(items)
    if not self.data then return end
    self.data.presence=self.data.presence or {initializedAt=0,addons={},events={}}
    local p=self.data.presence; p.addons=p.addons or {}; p.events=p.events or {}
    self.sessionPresenceSeen=self.sessionPresenceSeen or {}; self.sessionNewlyDetected=self.sessionNewlyDetected or {}; self.sessionVersionChanged=self.sessionVersionChanged or {}; self.sessionReturned=self.sessionReturned or {}
    local now=(type(time)=="function" and time()) or 0; local baseline=tonumber(p.initializedAt or 0)==0; if baseline then p.initializedAt=now end
    local installed={}; for _,item in ipairs(items or {}) do installed[item.name]=true end
    for _,item in ipairs(items or {}) do
        local r=p.addons[item.name]; local new=type(r)~="table"; local wasPresent=not new and r.present~=false
        if new then
            r={firstSeen=now,lastSeen=now,firstSeenBaseline=baseline and true or false,seenSessions=0,present=true,firstSeenVersion=item.version or "",lastSeenVersion=item.version or "",previousVersion="",lastVersionChangeAt=0,versionChanges={},absentSince=0,returnedAt=0,returnCount=0}; p.addons[item.name]=r
            if not baseline then self.sessionNewlyDetected[item.name]=true; self:AddPresenceEvent("new",item.name,{version=item.version or ""}) end
        else
            r.versionChanges=type(r.versionChanges)=="table" and r.versionChanges or {}; r.firstSeenVersion=r.firstSeenVersion==nil and (r.lastSeenVersion or item.version or "") or r.firstSeenVersion; r.lastSeenVersion=r.lastSeenVersion==nil and (item.version or "") or r.lastSeenVersion; r.previousVersion=r.previousVersion or ""; r.returnCount=tonumber(r.returnCount) or 0; r.returnedAt=tonumber(r.returnedAt) or 0; r.absentSince=tonumber(r.absentSince) or 0; r.lastVersionChangeAt=tonumber(r.lastVersionChangeAt) or 0
            if not wasPresent then r.returnedAt=now; r.returnCount=r.returnCount+1; r.absentSince=0; self.sessionReturned[item.name]=true; self:AddPresenceEvent("returned",item.name,{version=item.version or "",returnCount=r.returnCount}) end
            local current=item.version or ""; local previous=r.lastSeenVersion or ""
            if previous~="" and current~="" and previous~=current then r.previousVersion=previous; r.lastSeenVersion=current; r.lastVersionChangeAt=now; table.insert(r.versionChanges,1,{at=now,from=previous,to=current}); while #r.versionChanges>10 do table.remove(r.versionChanges) end; self.sessionVersionChanged[item.name]=true; self:AddPresenceEvent("version",item.name,{from=previous,to=current}) elseif r.lastSeenVersion==nil or r.lastSeenVersion=="" then r.lastSeenVersion=current end
        end
        r.present=true; r.lastSeen=now; if not self.sessionPresenceSeen[item.name] then self.sessionPresenceSeen[item.name]=true; r.seenSessions=(tonumber(r.seenSessions) or 0)+1 end
        item.firstSeen=tonumber(r.firstSeen) or 0; item.lastSeen=tonumber(r.lastSeen) or 0; item.seenSessions=tonumber(r.seenSessions) or 0; item.firstSeenBaseline=r.firstSeenBaseline and true or false; item.firstSeenVersion=r.firstSeenVersion or ""; item.previousVersion=r.previousVersion or ""; item.lastVersionChangeAt=tonumber(r.lastVersionChangeAt) or 0; item.versionChanges=r.versionChanges; item.returnCount=tonumber(r.returnCount) or 0; item.returnedAt=tonumber(r.returnedAt) or 0; item.absentSince=tonumber(r.absentSince) or 0; item.newThisSession=self.sessionNewlyDetected[item.name] and true or false; item.updatedThisSession=self.sessionVersionChanged[item.name] and true or false; item.returnedThisSession=self.sessionReturned[item.name] and true or false
    end
    for name,r in pairs(p.addons) do if type(r)=="table" and not installed[name] and r.present~=false then r.present=false; if tonumber(r.absentSince or 0)==0 then r.absentSince=now end; self:AddPresenceEvent("missing",name,{version=r.lastSeenVersion or ""}) end end
end
function DB:IsRecentlyUpdated(item,days)
    local changed=tonumber(item and item.lastVersionChangeAt) or 0; if changed<=0 then return false end; local now=(type(time)=="function" and time()) or 0; return now>0 and (now-changed)<=math.max(1,tonumber(days) or 30)*86400
end
function DB:ResetFirstSeenHistory(items)
    if not self.data then return end; self.data.presence={initializedAt=0,addons={},events={}}; self.sessionPresenceSeen={}; self.sessionNewlyDetected={}; self.sessionVersionChanged={}; self.sessionReturned={}; self:UpdatePresence(items or (AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.items) or {})
end
function DB:GetMissingKnownAddons()
    local out={}; local p=self.data and self.data.presence; for name,r in pairs(p and p.addons or {}) do if type(r)=="table" and r.present==false then out[#out+1]=name end end; table.sort(out,function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end); return out
end
function DB:GetMissingKnownAddonDetails()
    local out={}; local p=self.data and self.data.presence; for name,r in pairs(p and p.addons or {}) do if type(r)=="table" and r.present==false then out[#out+1]={name=name,firstSeen=tonumber(r.firstSeen) or 0,lastSeen=tonumber(r.lastSeen) or 0,absentSince=tonumber(r.absentSince) or 0,version=r.lastSeenVersion or ""} end end
    table.sort(out,function(a,b) if a.absentSince==b.absentSince then return AddonBrowserCenter:NaturalLess(a.name,b.name) end return a.absentSince>b.absentSince end); return out
end

function DB:ResetAllData()
    AddonBrowserCenterDB = nil
    self.data = nil
end
