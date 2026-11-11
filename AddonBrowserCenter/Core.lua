-- Addon Browser Center
-- Standalone addon management for WoW 3.3.5a (Interface 30300)
-- No external libraries are required.

AddonBrowserCenter = AddonBrowserCenter or {}
local AddonBrowserCenter = AddonBrowserCenter

AddonBrowserCenter.NAME = "AddonBrowserCenter"
AddonBrowserCenter.TITLE = "Addon Browser Center"
AddonBrowserCenter.VERSION = "1.16.001"
AddonBrowserCenter.CLIENT = "WotLK 3.3.5a"
AddonBrowserCenter.SCHEMA = 16
AddonBrowserCenter.initialized = false

function AddonBrowserCenter:Print(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffAddon Browser Center:|r " .. tostring(message))
    end
end

function AddonBrowserCenter:Trim(value)
    if value == nil then return "" end
    return (tostring(value):gsub("^%s+", ""):gsub("%s+$", ""))
end

function AddonBrowserCenter:Lower(value)
    return string.lower(tostring(value or ""))
end

function AddonBrowserCenter:NaturalKey(value)
    local text = self:Lower(value)
    return (text:gsub("(%d+)", function(number)
        local n = tonumber(number) or 0
        return string.format("%012d", n)
    end))
end

function AddonBrowserCenter:NaturalLess(a, b)
    local ak, bk = self:NaturalKey(a), self:NaturalKey(b)
    if ak == bk then return self:Lower(a) < self:Lower(b) end
    return ak < bk
end

function AddonBrowserCenter:CopyTable(source)
    if type(source) ~= "table" then return source end
    local result = {}
    for k, v in pairs(source) do
        if type(v) == "table" then
            result[k] = self:CopyTable(v)
        else
            result[k] = v
        end
    end
    return result
end

function AddonBrowserCenter:MergeDefaults(target, defaults)
    if type(target) ~= "table" then target = {} end
    for key, value in pairs(defaults) do
        if target[key] == nil then
            target[key] = self:CopyTable(value)
        elseif type(value) == "table" and type(target[key]) == "table" then
            self:MergeDefaults(target[key], value)
        end
    end
    return target
end

function AddonBrowserCenter:FormatMemory(kb)
    kb = tonumber(kb) or 0
    if kb >= 1024 then
        return string.format("%.1f MB", kb / 1024)
    end
    return string.format("%.0f KB", kb)
end

function AddonBrowserCenter:FormatDateTime(timestamp)
    timestamp = tonumber(timestamp) or 0
    if timestamp <= 0 then return "Unknown" end
    if type(date) == "function" then
        local ok, value = pcall(date, "%Y-%m-%d %H:%M", timestamp)
        if ok and value then return value end
    end
    return tostring(timestamp)
end

function AddonBrowserCenter:GetCharacterKey()
    local name = UnitName("player") or "Unknown"
    local realm = GetRealmName() or "Unknown"
    return name .. " - " .. realm
end

function AddonBrowserCenter:CountTable(tbl)
    local count = 0
    if type(tbl) == "table" then
        for _ in pairs(tbl) do count = count + 1 end
    end
    return count
end

function AddonBrowserCenter:SafeCall(func, ...)
    if type(func) ~= "function" then return false, "unsupported" end
    local ok, a, b, c = pcall(func, ...)
    if not ok then return false, a end
    return true, a, b, c
end

-- Folder Date Export is built into Core so the feature has no secondary load dependency.
AddonBrowserCenter.WindowsDateExport = AddonBrowserCenter.WindowsDateExport or {}
local WindowsDateExport = AddonBrowserCenter.WindowsDateExport

WindowsDateExport.sources = {
    { key = "firstSeen", label = "First Seen" },
    { key = "lastSeen", label = "Last Seen" },
    { key = "lastVersionChangeAt", label = "Last Version Change" },
    { key = "returnedAt", label = "Last Returned" },
}
WindowsDateExport.modes = {
    { key = "raw", label = "Raw Data" },
    { key = "powershell", label = "Windows PowerShell" },
    { key = "linux", label = "Linux Shell" },
}
local function psQuote(value) value=tostring(value or ""); return "'"..string.gsub(value,"'","''").."'" end
local function shQuote(value) value=tostring(value or ""); return "'"..string.gsub(value,"'","'\\''").."'" end
function WindowsDateExport:GetSourceLabel(key) for _,v in ipairs(self.sources) do if v.key==key then return v.label end end return "First Seen" end
function WindowsDateExport:GetModeLabel(key) for _,v in ipairs(self.modes) do if v.key==key then return v.label end end return "Raw Data" end
function WindowsDateExport:GetTimestamp(record,key)
    if type(record)~="table" then return 0 end; key=key or "firstSeen"
    if key=="lastSeen" then return tonumber(record.lastSeen) or 0 end
    if key=="lastVersionChangeAt" then return tonumber(record.lastVersionChangeAt) or 0 end
    if key=="returnedAt" then return tonumber(record.returnedAt) or 0 end
    return tonumber(record.firstSeen) or 0
end
function WindowsDateExport:FormatDate(timestamp)
    timestamp=tonumber(timestamp) or 0; if timestamp<=0 or type(date)~="function" then return nil end
    local ok,value=pcall(date,"%Y-%m-%dT%H:%M:%S",timestamp); if ok and value and value~="" then return value end
end
function WindowsDateExport:GetEntries(sourceKey)
    local entries={}
    for _,item in ipairs((AddonBrowserCenter.Registry and AddonBrowserCenter.Registry.items) or {}) do
        local record=AddonBrowserCenter.DB and AddonBrowserCenter.DB:GetPresence(item.name)
        local timestamp=self:GetTimestamp(record,sourceKey); local dateText=self:FormatDate(timestamp)
        if dateText then entries[#entries+1]={name=item.name,title=item.title or item.name,timestamp=timestamp,dateText=dateText} end
    end
    table.sort(entries,function(a,b) return AddonBrowserCenter:NaturalLess(a.name,b.name) end); return entries
end
function WindowsDateExport:GenerateRaw(sourceKey)
    sourceKey=sourceKey or "firstSeen"; local label=self:GetSourceLabel(sourceKey); local entries=self:GetEntries(sourceKey)
    local lines={"# Addon Browser Center - raw folder date export","# Date source: "..label,"# ABC-observed timestamps are not filesystem install/update dates.","# Format: addon folder name<TAB>ISO local date/time<TAB>Unix timestamp","Folder\\tDate\\tTimestamp"}
    lines[#lines]="Folder\tDate\tTimestamp"
    for _,e in ipairs(entries) do lines[#lines+1]=e.name.."\t"..e.dateText.."\t"..tostring(e.timestamp) end
    return table.concat(lines,"\n"),#entries,label,"Raw Data"
end
function WindowsDateExport:GeneratePowerShell(sourceKey)
    sourceKey=sourceKey or "firstSeen"; local label=self:GetSourceLabel(sourceKey); local entries=self:GetEntries(sourceKey)
    local lines={"# Addon Browser Center - Windows folder date export","# Generated from ABC-observed history. Date source: "..label,"# IMPORTANT: ABC observations are not filesystem install/update dates.","# PREVIEW ONLY by default. Change the path, run once, review, then set $Apply = $true.","","$AddOns = 'C:\\CHANGE\\THIS\\PATH\\Interface\\AddOns'","$Apply = $false","$BackupPath = Join-Path ([Environment]::GetFolderPath('Desktop')) ('AddonBrowserCenter-CreationTimeBackup-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv')","","$Dates = @("}
    for _,e in ipairs(entries) do lines[#lines+1]="    [pscustomobject]@{ Name = "..psQuote(e.name).."; DateText = "..psQuote(e.dateText).." }" end
    local tail={")","","$Plan = @()","foreach ($Entry in $Dates) {","    $Path = Join-Path $AddOns $Entry.Name","    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { Write-Warning ('Missing exact addon folder: ' + $Entry.Name); continue }","    $Folder = Get-Item -LiteralPath $Path -Force","    $NewDate = [datetime]::ParseExact($Entry.DateText, 'yyyy-MM-ddTHH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)","    $Plan += [pscustomobject]@{ Name=$Entry.Name; Path=$Folder.FullName; OldCreationTime=$Folder.CreationTime.ToString('o'); NewCreationTime=$NewDate.ToString('o') }","}","","Write-Host ('Addon Browser Center plan: {0} exact folder match(es)' -f $Plan.Count)","$Plan | Format-Table Name, OldCreationTime, NewCreationTime -AutoSize","if (-not $Apply) { Write-Host 'PREVIEW ONLY - no folder timestamps were changed.' -ForegroundColor Yellow; return }","if ($Plan.Count -eq 0) { Write-Warning 'Nothing to apply.'; return }","try { $Plan | Select-Object Name,Path,OldCreationTime,NewCreationTime | Export-Csv -LiteralPath $BackupPath -NoTypeInformation -Encoding UTF8 -ErrorAction Stop } catch { Write-Error ('Backup failed. No folder timestamps were changed. ' + $_.Exception.Message); return }","Write-Host ('Backup written: ' + $BackupPath) -ForegroundColor Cyan","foreach ($Entry in $Plan) { $Folder=Get-Item -LiteralPath $Entry.Path -Force; $Folder.CreationTime=[datetime]::Parse($Entry.NewCreationTime,$null,[System.Globalization.DateTimeStyles]::RoundtripKind); Write-Host ('Updated: ' + $Entry.Name) }","Write-Host ('Done. Updated {0} addon folder(s).' -f $Plan.Count) -ForegroundColor Green"}
    for _,v in ipairs(tail) do lines[#lines+1]=v end
    return table.concat(lines,"\n"),#entries,label,"Windows PowerShell"
end
function WindowsDateExport:GenerateLinux(sourceKey)
    sourceKey=sourceKey or "firstSeen"; local label=self:GetSourceLabel(sourceKey); local entries=self:GetEntries(sourceKey)
    local lines={"#!/usr/bin/env bash","# Addon Browser Center - Linux folder date export","# Date source: "..label,"# Linux creation/birth time is not portably writable; this sets directory mtime.","# PREVIEW ONLY by default. Change ADDONS, review, then set APPLY=true.","","set -u","ADDONS='/CHANGE/THIS/PATH/Interface/AddOns'","APPLY=false","BACKUP=\"$HOME/AddonBrowserCenter-mtime-backup-$(date +%Y%m%d-%H%M%S).tsv\"","","DATES=("}
    for _,e in ipairs(entries) do lines[#lines+1]="    "..shQuote(e.name.."\t"..e.dateText) end
    local tail={")","","PLAN_NAMES=(); PLAN_PATHS=(); PLAN_OLD=(); PLAN_NEW=()","for ROW in \"${DATES[@]}\"; do","    NAME=${ROW%%$'\\t'*}; NEWDATE=${ROW#*$'\\t'}; PATHNAME=\"$ADDONS/$NAME\"","    if [[ ! -d \"$PATHNAME\" ]]; then printf 'WARNING: Missing exact addon folder: %s\\n' \"$NAME\" >&2; continue; fi","    OLDMTIME=$(stat -c '%y' -- \"$PATHNAME\") || exit 1","    PLAN_NAMES+=(\"$NAME\"); PLAN_PATHS+=(\"$PATHNAME\"); PLAN_OLD+=(\"$OLDMTIME\"); PLAN_NEW+=(\"$NEWDATE\")","done","printf 'Addon Browser Center plan: %d exact folder match(es)\\n' \"${#PLAN_NAMES[@]}\"","for ((I=0; I<${#PLAN_NAMES[@]}; I++)); do printf '%s\\n  OLD: %s\\n  NEW: %s\\n' \"${PLAN_NAMES[$I]}\" \"${PLAN_OLD[$I]}\" \"${PLAN_NEW[$I]}\"; done","if [[ \"$APPLY\" != true ]]; then printf '\\nPREVIEW ONLY - no folder timestamps were changed.\\n'; exit 0; fi","if (( ${#PLAN_NAMES[@]} == 0 )); then printf 'Nothing to apply.\\n' >&2; exit 0; fi","{ printf 'Folder\\tPath\\tOldMTime\\tNewMTime\\n'; for ((I=0; I<${#PLAN_NAMES[@]}; I++)); do printf '%s\\t%s\\t%s\\t%s\\n' \"${PLAN_NAMES[$I]}\" \"${PLAN_PATHS[$I]}\" \"${PLAN_OLD[$I]}\" \"${PLAN_NEW[$I]}\"; done; } > \"$BACKUP\" || { printf 'ERROR: Backup failed. No folder timestamps were changed.\\n' >&2; exit 1; }","printf 'Backup written: %s\\n' \"$BACKUP\"","for ((I=0; I<${#PLAN_NAMES[@]}; I++)); do touch -m -d \"${PLAN_NEW[$I]}\" -- \"${PLAN_PATHS[$I]}\" || exit 1; printf 'Updated: %s\\n' \"${PLAN_NAMES[$I]}\"; done","printf '\\nDone. Updated %d addon folder(s).\\n' \"${#PLAN_NAMES[@]}\""}
    for _,v in ipairs(tail) do lines[#lines+1]=v end
    return table.concat(lines,"\n"),#entries,label,"Linux Shell"
end
function WindowsDateExport:Generate(modeKey,sourceKey)
    if modeKey=="powershell" then return self:GeneratePowerShell(sourceKey) end
    if modeKey=="linux" then return self:GenerateLinux(sourceKey) end
    return self:GenerateRaw(sourceKey)
end



AddonBrowserCenter.LoadMetadata = AddonBrowserCenter.LoadMetadata or {}
if type(AddonBrowserCenter.LoadMetadata.Get) ~= "function" then
    function AddonBrowserCenter.LoadMetadata:Get(item)
        if not item then return {} end
        return {
            name = item.name or "", title = item.title or item.name or "",
            interface = item.interface or "", version = item.version or "", author = item.author or "",
            category = item.category or "", partOf = item.partOf or "", loadOnDemand = item.lod and true or false,
            loadWith = "", loadManagers = {}, xLoadOn = {}, raw = {},
        }
    end
    function AddonBrowserCenter.LoadMetadata:RefreshItem(item)
        if item then item.loadMetadata = self:Get(item) end
        return item and item.loadMetadata or {}
    end
end

function AddonBrowserCenter:Initialize()
    if self.initialized then return end
    self.initialized = true

    self.DB:Initialize()
    self.Modules:Initialize()
    self.Registry:Refresh()
    self.State:ResetFromRegistry()
    self.Modules:InitializeLoadedServices()
    self.UI:Initialize()
    if self.Titan then self.Titan:TryRegister() end

    SLASH_ADDONBROWSERCENTER1 = "/addonbrowsercenter"
    SLASH_ADDONBROWSERCENTER2 = "/abc"
    SlashCmdList.ADDONBROWSERCENTER = function(msg)
        AddonBrowserCenter:HandleSlash(msg)
    end

    if self.Modules:IsRuntimeLoaded("troubleshooting") and self.Troubleshooting:IsActive() then
        self.DB.data.config.mode = "advanced"
        self.UI:SetMode("advanced", true)
        self.UI:SetTab("troubleshooting", true)
        self.UI:Show()
        self:Print("Troubleshooting session resumed. Answer the current test in the Troubleshooting tab.")
    end

    self:Print("v" .. self.VERSION .. " loaded. Type /abc to open.")
end

function AddonBrowserCenter:HandleSlash(msg)
    msg = self:Trim(msg)
    local lower = self:Lower(msg)

    if lower == "" or lower == "open" or lower == "show" then
        self.UI:Toggle()
        return
    end

    if lower == "basic" then
        self.DB.data.config.mode = "basic"
        self.UI:SetMode("basic")
        self.UI:Show()
        return
    elseif lower == "advanced" then
        self.DB.data.config.mode = "advanced"
        self.UI:SetMode("advanced")
        self.UI:Show()
        return
    elseif lower == "settings" then
        self.DB.data.config.mode = "advanced"
        self.UI:SetMode("advanced", true)
        self.UI:Show("settings")
        return
    elseif lower == "modules" then
        self.DB.data.config.mode = "advanced"
        self.UI:SetMode("advanced", true)
        self.UI:Show("modules")
        return
    elseif lower == "refresh" then
        self.Registry:Refresh(true)
        self.State:SyncRegistryWithoutLosingStaged()
        self.UI:RefreshAll()
        self:Print("Addon metadata refreshed.")
        return
    elseif lower == "resetwindow" then
        self.UI:ResetWindow()
        self:Print("Window position and size reset.")
        return
    elseif lower == "help" then
        self:Print("Commands: /abc, /abc basic, /abc advanced, /abc settings, /abc modules, /abc refresh, /abc resetwindow (long alias: /addonbrowsercenter)")
        return
    end

    self:Print("Unknown command. Use /abc help")
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == AddonBrowserCenter.NAME then
            AddonBrowserCenter.addonLoaded = true
        elseif AddonBrowserCenter.initialized and arg1 == "Titan" and AddonBrowserCenter.Titan then
            AddonBrowserCenter.Titan:TryRegister()
        elseif AddonBrowserCenter.initialized and AddonBrowserCenter.UI and AddonBrowserCenter.UI:IsShown() then
            AddonBrowserCenter.Registry:Refresh(false)
            AddonBrowserCenter.State:SyncRegistryWithoutLosingStaged()
            AddonBrowserCenter.UI:RefreshAll()
        end
    elseif event == "PLAYER_LOGIN" then
        if AddonBrowserCenter.addonLoaded then
            AddonBrowserCenter:Initialize()
        end
    end
end)
