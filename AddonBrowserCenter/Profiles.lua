local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Profiles = AddonBrowserCenter.Profiles or {}
local Profiles = AddonBrowserCenter.Profiles

local function now() return (type(time)=="function" and time()) or 0 end

function Profiles:GetTable(scope, create)
    return AddonBrowserCenter.DB:GetProfiles(scope, create)
end

function Profiles:NormalizeProfile(profile, name, scope)
    if type(profile) ~= "table" then return end
    profile.name = profile.name or name
    profile.scope = profile.scope or scope or "account"
    profile.addons = type(profile.addons)=="table" and profile.addons or {}
    profile.addons.AddonBrowserCenter = true
    profile.count = AddonBrowserCenter:CountTable(profile.addons)
    profile.savedAt = tonumber(profile.savedAt) or tonumber(profile.createdAt) or 0
    profile.createdAt = tonumber(profile.createdAt) or profile.savedAt
    profile.lastUsedAt = tonumber(profile.lastUsedAt) or 0
    profile.note = tostring(profile.note or "")
    if profile.includeDependencies == nil then profile.includeDependencies = true end
end

function Profiles:Initialize()
    for _, scope in ipairs({"account", "character"}) do
        local tableRef = self:GetTable(scope, false) or {}
        for name, profile in pairs(tableRef) do
            if type(profile) == "table" then
                self:NormalizeProfile(profile, tostring(name), scope)
            end
        end
    end
end

function Profiles:List(scope, search, sortKey, ascending)
    local source = self:GetTable(scope, false) or {}
    local result = {}
    local q = AddonBrowserCenter:Lower(AddonBrowserCenter:Trim(search or ""))
    sortKey = sortKey or "name"
    ascending = ascending ~= false

    -- Legacy/corrupt SavedVariables should never make the profile page (or the whole addon) fail to open.
    -- Ignore non-table profile records and keep the source data untouched for manual recovery if needed.
    for name, profile in pairs(source) do
        if type(profile) == "table" then
            local displayName = tostring(name)
            self:NormalizeProfile(profile, displayName, scope)
            local hay = AddonBrowserCenter:Lower(displayName .. "\n" .. tostring(profile.note or ""))
            if q == "" or string.find(hay, q, 1, true) then
                result[#result + 1] = { name = displayName, profile = profile }
            end
        end
    end

    local function value(e)
        if sortKey == "count" then return tonumber(e.profile.count) or 0 end
        if sortKey == "saved" then return tonumber(e.profile.savedAt) or 0 end
        if sortKey == "used" then return tonumber(e.profile.lastUsedAt) or 0 end
        return AddonBrowserCenter:NaturalKey(e.name)
    end

    table.sort(result, function(a, b)
        local av, bv = value(a), value(b)
        if av == bv then
            if ascending then
                return AddonBrowserCenter:NaturalLess(a.name, b.name)
            end
            return AddonBrowserCenter:NaturalLess(b.name, a.name)
        end
        if ascending then return av < bv end
        return av > bv
    end)
    return result
end

function Profiles:Save(name,scope)
    name=AddonBrowserCenter:Trim(name); if name=="" then return false,"Enter a profile name" end
    local profiles=self:GetTable(scope,true); local previous=profiles[name]; if type(previous) ~= "table" then previous = nil end; local addons={}
    for _,item in ipairs(AddonBrowserCenter.Registry.items) do if AddonBrowserCenter.State:IsEnabled(item.name) then addons[item.name]=true end end
    addons.AddonBrowserCenter=true; local stamp=now()
    profiles[name]={name=name,scope=scope,addons=addons,count=AddonBrowserCenter:CountTable(addons),createdAt=previous and previous.createdAt or stamp,savedAt=stamp,lastUsedAt=previous and previous.lastUsedAt or 0,note=previous and previous.note or "",includeDependencies=previous and previous.includeDependencies~=false or true}
    self:NormalizeProfile(profiles[name],name,scope); return true,profiles[name]
end

function Profiles:SaveFromAddonNames(name,scope,addonNames,note)
    name=AddonBrowserCenter:Trim(name); if name=="" then return false,"Enter a profile name" end
    local profiles=self:GetTable(scope,true); if profiles[name] then return false,"A profile with that name already exists" end
    local addons={AddonBrowserCenter=true}; for _,addonName in ipairs(addonNames or {}) do addons[addonName]=true end
    local stamp=now(); profiles[name]={name=name,scope=scope,addons=addons,count=AddonBrowserCenter:CountTable(addons),createdAt=stamp,savedAt=stamp,lastUsedAt=0,note=tostring(note or ""),includeDependencies=true}; self:NormalizeProfile(profiles[name],name,scope); return true,profiles[name]
end
function Profiles:Delete(name,scope) local t=self:GetTable(scope,true); if not t[name] then return false,"Profile not found" end; t[name]=nil; return true end
function Profiles:Rename(oldName,newName,scope) newName=AddonBrowserCenter:Trim(newName); if newName=="" then return false,"Enter a new profile name" end; local t=self:GetTable(scope,true); local p=t[oldName]; if type(p)~="table" then return false,"Profile not found or invalid" end; if t[newName] and newName~=oldName then return false,"A profile with that name already exists" end; t[oldName]=nil; p.name=newName; t[newName]=p; return true end
function Profiles:Get(name,scope) local t=self:GetTable(scope,false) or {}; local p=t[name]; if type(p)~="table" then return nil end; self:NormalizeProfile(p,tostring(name),scope); return p end
function Profiles:SetNote(name,scope,note) local p=self:Get(name,scope); if not p then return false,"Profile not found" end; p.note=tostring(note or ""); return true end
function Profiles:SetIncludeDependencies(name,scope,value) local p=self:Get(name,scope); if not p then return false,"Profile not found" end; p.includeDependencies=value and true or false; return true end

function Profiles:StageReplace(name,scope)
    local p=self:Get(name,scope); if not p then return false,"Profile not found" end
    for _,item in ipairs(AddonBrowserCenter.Registry.items) do if AddonBrowserCenter.DB:IsProtected(item.name) then AddonBrowserCenter.State.desired[item.name]=true else AddonBrowserCenter.State.desired[item.name]=p.addons[item.name]==true end end
    if p.includeDependencies~=false then for addonName in pairs(p.addons) do if AddonBrowserCenter.Registry.byName[addonName] then AddonBrowserCenter.State:Set(addonName,true,true) end end end
    AddonBrowserCenter.State.desired.AddonBrowserCenter=true; AddonBrowserCenter.State:RecountPending(); p.lastUsedAt=now(); return true
end
function Profiles:StageAdd(name,scope) local p=self:Get(name,scope); if not p then return false,"Profile not found" end; for addonName in pairs(p.addons) do if AddonBrowserCenter.Registry.byName[addonName] then AddonBrowserCenter.State:Set(addonName,true,p.includeDependencies~=false) end end; AddonBrowserCenter.State:RecountPending(); p.lastUsedAt=now(); return true end
function Profiles:StageDisable(name,scope) local p=self:Get(name,scope); if not p then return false,"Profile not found" end; for addonName in pairs(p.addons) do if AddonBrowserCenter.Registry.byName[addonName] and not AddonBrowserCenter.DB:IsProtected(addonName) then AddonBrowserCenter.State:Set(addonName,false,false) end end; AddonBrowserCenter.State:RecountPending(); p.lastUsedAt=now(); return true end
function Profiles:Duplicate(name,newName,scope) local p=self:Get(name,scope); if not p then return false,"Profile not found" end; newName=AddonBrowserCenter:Trim(newName); if newName=="" then return false,"Enter a new profile name" end; local t=self:GetTable(scope,true); if t[newName] then return false,"A profile with that name already exists" end; local c=AddonBrowserCenter:CopyTable(p); c.name=newName; c.createdAt=now(); c.savedAt=now(); c.lastUsedAt=0; t[newName]=c; return true,c end
function Profiles:CopyToScope(name,fromScope,toScope,newName) local p=self:Get(name,fromScope); if not p then return false,"Profile not found" end; newName=AddonBrowserCenter:Trim(newName or name); if newName=="" then newName=name end; local t=self:GetTable(toScope,true); if t[newName] then return false,"A profile with that name already exists in the destination scope" end; local c=AddonBrowserCenter:CopyTable(p); c.name=newName; c.scope=toScope; c.savedAt=now(); t[newName]=c; return true,c end
function Profiles:Compare(name,scope)
    local p=self:Get(name,scope); if not p then return nil,"Profile not found" end; local r={same=0,enable=0,disable=0,missing=0}
    for addonName in pairs(p.addons or {}) do local item=AddonBrowserCenter.Registry.byName[addonName]; if not item then r.missing=r.missing+1 elseif AddonBrowserCenter.State:IsEnabled(addonName) then r.same=r.same+1 else r.enable=r.enable+1 end end
    for _,item in ipairs(AddonBrowserCenter.Registry.items or {}) do if AddonBrowserCenter.State:IsEnabled(item.name) and not p.addons[item.name] and not AddonBrowserCenter.DB:IsProtected(item.name) then r.disable=r.disable+1 end end; return r
end
