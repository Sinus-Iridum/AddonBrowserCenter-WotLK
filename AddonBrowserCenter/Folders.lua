local AddonBrowserCenter=AddonBrowserCenter
AddonBrowserCenter.Folders=AddonBrowserCenter.Folders or {}
local Folders=AddonBrowserCenter.Folders
function Folders:GetTable() AddonBrowserCenter.DB.data.folders=AddonBrowserCenter.DB.data.folders or {}; return AddonBrowserCenter.DB.data.folders end
function Folders:Get(name) local f=name and self:GetTable()[name] or nil; if type(f)~="table" then return nil end; return f end
function Folders:List(search,sortKey,ascending)
    local result={}; local needle=AddonBrowserCenter:Lower(AddonBrowserCenter:Trim(search or "")); sortKey=sortKey or "name"; ascending=ascending~=false
    for name,folder in pairs(self:GetTable()) do
        if type(folder) == "table" then
            local displayName = tostring(name)
            local count,installed,enabled,missing=0,0,0,0
            for addonName,present in pairs(folder.addons or {}) do if present then count=count+1; if AddonBrowserCenter.Registry.byName[addonName] then installed=installed+1; if AddonBrowserCenter.State:IsEnabled(addonName) then enabled=enabled+1 end else missing=missing+1 end end end
            if needle=="" or string.find(AddonBrowserCenter:Lower(displayName),needle,1,true) then result[#result+1]={name=displayName,folder=folder,count=count,installed=installed,enabled=enabled,missing=missing} end
        end
    end
    local function value(e)
        if sortKey == "count" then return e.count end
        if sortKey == "installed" then return e.installed end
        if sortKey == "enabled" then return e.enabled end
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
function Folders:Create(name) name=AddonBrowserCenter:Trim(name); if name=="" then return false,"Enter a folder name" end; local t=self:GetTable(); for n in pairs(t) do if AddonBrowserCenter:Lower(n)==AddonBrowserCenter:Lower(name) then return false,"A folder with that name already exists" end end; t[name]={name=name,addons={},createdAt=(type(time)=="function" and time()) or 0}; return true,t[name] end
function Folders:Delete(name) local t=self:GetTable(); if not t[name] then return false,"Folder not found" end; t[name]=nil; local c=AddonBrowserCenter.DB.data.config; if c.selectedFolder==name then c.selectedFolder=nil end; if c.folderFilter==name then c.folderFilter="all" end; return true end
function Folders:Rename(oldName,newName) newName=AddonBrowserCenter:Trim(newName); if newName=="" then return false,"Enter a new folder name" end; local t=self:GetTable(); if not t[oldName] then return false,"Folder not found" end; for n in pairs(t) do if n~=oldName and AddonBrowserCenter:Lower(n)==AddonBrowserCenter:Lower(newName) then return false,"A folder with that name already exists" end end; local f=t[oldName]; t[oldName]=nil; f.name=newName; t[newName]=f; local c=AddonBrowserCenter.DB.data.config; if c.selectedFolder==oldName then c.selectedFolder=newName end; if c.folderFilter==oldName then c.folderFilter=newName end; return true end
function Folders:AddAddons(name,names) local f=self:Get(name); if not f then return false,"Folder not found" end; f.addons=f.addons or {}; local c=0; for _,n in ipairs(names or {}) do if AddonBrowserCenter.Registry.byName[n] and not f.addons[n] then f.addons[n]=true; c=c+1 end end; return true,c end
function Folders:RemoveAddons(name,names) local f=self:Get(name); if not f then return false,"Folder not found" end; local c=0; for _,n in ipairs(names or {}) do if f.addons and f.addons[n] then f.addons[n]=nil; c=c+1 end end; return true,c end
function Folders:GetAddonFolders(addonName) local r={}; for name,f in pairs(self:GetTable()) do if f.addons and f.addons[addonName] then r[#r+1]=name end end; table.sort(r,function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end); return r end
function Folders:GetFirstFolder(addonName) return self:GetAddonFolders(addonName)[1] end
function Folders:IsInFolder(folderName,addonName) local f=self:Get(folderName); return f and f.addons and f.addons[addonName]==true or false end
function Folders:GetAddonNames(name,installedOnly) local r={}; local f=self:Get(name); if not f then return r end; for n,v in pairs(f.addons or {}) do if v and (not installedOnly or AddonBrowserCenter.Registry.byName[n]) then r[#r+1]=n end end; table.sort(r,function(a,b) return AddonBrowserCenter:NaturalLess(a,b) end); return r end
function Folders:Stage(name,enabled) local f=self:Get(name); if not f then return false,"Folder not found" end; local changed,skipped=0,0; for _,n in ipairs(self:GetAddonNames(name,true)) do if n~=AddonBrowserCenter.NAME then local before=AddonBrowserCenter.State:IsEnabled(n); local ok=AddonBrowserCenter.State:Set(n,enabled,enabled and true or false); if ok then if before~=AddonBrowserCenter.State:IsEnabled(n) then changed=changed+1 end else skipped=skipped+1 end end end; AddonBrowserCenter.State:RecountPending(); return true,changed,skipped end
function Folders:ImportMetadataCategories() local created,added,seen=0,0,{}; for _,item in ipairs(AddonBrowserCenter.Registry.items or {}) do local category=AddonBrowserCenter:Trim(item.category or ""); if category~="" then seen[category]=true; local f=self:Get(category); if not f then local ok,res=self:Create(category); if ok then f=res; created=created+1 end end; if f then f.addons=f.addons or {}; if not f.addons[item.name] then f.addons[item.name]=true; added=added+1 end; f.metadataCategory=true end end end; return created,added,AddonBrowserCenter:CountTable(seen) end
