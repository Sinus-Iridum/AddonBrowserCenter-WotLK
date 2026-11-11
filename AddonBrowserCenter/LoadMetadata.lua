local AddonBrowserCenter=AddonBrowserCenter
AddonBrowserCenter.LoadMetadata=AddonBrowserCenter.LoadMetadata or {}
local M=AddonBrowserCenter.LoadMetadata
local KEYS={"LoadOnDemand","LoadWith","LoadManagers","X-LoadOn-Events","X-LoadOn-Slash","X-LoadOn-Guild","X-LoadOn-LDB-Launcher","X-LoadOn-InterfaceOptions","X-LoadOn-Always","X-Part-Of","X-Category","X-Website","X-Credits"}
local function meta(name,key) if type(GetAddOnMetadata)~="function" then return "" end; local ok,v=pcall(GetAddOnMetadata,name,key); return ok and tostring(v or "") or "" end
function M:Get(item)
    if not item then return {} end
    local raw={}; local xLoadOn={}
    for _,key in ipairs(KEYS) do local v=meta(item.name,key); if v~="" then raw[key]=v; if string.sub(key,1,9)=="X-LoadOn-" then xLoadOn[#xLoadOn+1]={key=key,value=v} end end end
    table.sort(xLoadOn,function(a,b) return AddonBrowserCenter:NaturalLess(a.key,b.key) end)
    local managers={}; for word in string.gmatch(raw.LoadManagers or "","[^,%s]+") do managers[#managers+1]=word end
    return {name=item.name,title=item.title,version=item.version,author=item.author,interface=item.interface,category=item.category,partOf=item.partOf,loadOnDemand=item.lod and true or (raw.LoadOnDemand=="1"),loadWith=raw.LoadWith or "",loadManagers=managers,xLoadOn=xLoadOn,raw=raw}
end
function M:RefreshItem(item) if item then item.loadMetadata=self:Get(item) end; return item and item.loadMetadata or {} end
function M:RefreshAll(items) for _,item in ipairs(items or {}) do self:RefreshItem(item) end end
