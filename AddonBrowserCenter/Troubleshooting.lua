local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Troubleshooting = AddonBrowserCenter.Troubleshooting or {}
local Troubleshooting = AddonBrowserCenter.Troubleshooting

local function now()
    return (type(time) == "function" and time()) or 0
end

local function copyArray(source)
    local result = {}
    for _, value in ipairs(source or {}) do result[#result + 1] = value end
    return result
end

local function arraySet(source)
    local result = {}
    for _, value in ipairs(source or {}) do result[value] = true end
    return result
end

function Troubleshooting:Initialize()
    local db = AddonBrowserCenter.DB.data
    db.troubleshooting = db.troubleshooting or {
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
    }
    db.troubleshootingHistory = db.troubleshootingHistory or {}
end

function Troubleshooting:GetSession()
    self:Initialize()
    return AddonBrowserCenter.DB.data.troubleshooting
end

function Troubleshooting:IsActive()
    local session = self:GetSession()
    return session.active == true
end

function Troubleshooting:IsAwaitingAnswer()
    local session = self:GetSession()
    return session.active and session.awaitingAnswer == true
end

function Troubleshooting:NormalizeCandidates(names)
    local result, seen = {}, {}
    for _, name in ipairs(names or {}) do
        local item = AddonBrowserCenter.Registry:Get(name)
        if item and item.enabled and name ~= AddonBrowserCenter.NAME and not AddonBrowserCenter.DB:IsProtected(name) and not seen[name] then
            seen[name] = true
            result[#result + 1] = name
        end
    end
    table.sort(result, function(a, b)
        local ia, ib = AddonBrowserCenter.Registry:Get(a), AddonBrowserCenter.Registry:Get(b)
        local ta = ia and ia.title or a
        local tb = ib and ib.title or b
        local la, lb = AddonBrowserCenter:Lower(ta), AddonBrowserCenter:Lower(tb)
        if la == lb then return AddonBrowserCenter:Lower(a) < AddonBrowserCenter:Lower(b) end
        return la < lb
    end)
    return result
end

function Troubleshooting:CaptureOriginalState()
    local state = {}
    for _, item in ipairs(AddonBrowserCenter.Registry.items or {}) do
        state[item.name] = item.enabled and true or false
    end
    state[AddonBrowserCenter.NAME] = true
    return state
end

function Troubleshooting:SetDesiredFromOriginal(session)
    for _, item in ipairs(AddonBrowserCenter.Registry.items or {}) do
        local want = session.originalState[item.name] == true
        if item.name == AddonBrowserCenter.NAME or AddonBrowserCenter.DB:IsProtected(item.name) then want = true end
        AddonBrowserCenter.State.desired[item.name] = want
    end
    AddonBrowserCenter.State.desired[AddonBrowserCenter.NAME] = true
end

function Troubleshooting:ApplyTestState(session, disabledNames)
    self:SetDesiredFromOriginal(session)
    for _, name in ipairs(disabledNames or {}) do
        if AddonBrowserCenter.Registry:Get(name) and not AddonBrowserCenter.DB:IsProtected(name) and name ~= AddonBrowserCenter.NAME then
            AddonBrowserCenter.State.desired[name] = false
        end
    end
    AddonBrowserCenter.State:RecountPending()
    local changed, failures = AddonBrowserCenter.State:Apply()
    if #failures > 0 then
        session.lastError = table.concat(failures, "; ")
        session.phase = "error"
        session.awaitingAnswer = false
        return false, session.lastError
    end
    return true, changed
end

function Troubleshooting:Start(names, sourceLabel, sourceKey)
    if AddonBrowserCenter.State.pendingCount and AddonBrowserCenter.State.pendingCount > 0 then
        return false, "Apply or Revert pending addon changes before starting troubleshooting."
    end

    local candidates = self:NormalizeCandidates(names)
    if #candidates < 2 then
        return false, "Troubleshooting needs at least two enabled, unprotected candidate addons."
    end

    local session = {
        active = true,
        phase = "preparing",
        source = sourceLabel or "Enabled addons",
        sourceKey = sourceKey or "enabled",
        candidates = candidates,
        currentTest = {},
        originalState = self:CaptureOriginalState(),
        round = 0,
        awaitingAnswer = false,
        startedAt = now(),
        finishedAt = 0,
        history = {},
        result = {},
        lastError = nil,
    }
    AddonBrowserCenter.DB.data.troubleshooting = session
    return self:PrepareNextRound()
end

function Troubleshooting:PrepareNextRound()
    local session = self:GetSession()
    if not session.active then return false, "No troubleshooting session is active." end

    local count = #session.candidates
    if count <= 1 then
        session.phase = "result"
        session.awaitingAnswer = false
        session.finishedAt = now()
        session.result = copyArray(session.candidates)
        return true, false
    end

    local disableCount = math.floor(count / 2)
    if disableCount < 1 then disableCount = 1 end
    local test = {}
    for i = 1, disableCount do test[#test + 1] = session.candidates[i] end

    session.round = (tonumber(session.round) or 0) + 1
    session.currentTest = test
    session.phase = "testing"
    session.awaitingAnswer = true
    session.lastError = nil

    local ok, value = self:ApplyTestState(session, test)
    if not ok then return false, value end
    return true, true
end

function Troubleshooting:Answer(problemStillHappens)
    local session = self:GetSession()
    if not session.active or not session.awaitingAnswer then
        return false, "No troubleshooting question is waiting for an answer."
    end

    local tested = arraySet(session.currentTest)
    local nextCandidates = {}
    if problemStillHappens then
        -- The problem survived with the test half disabled, so keep the addons that remained enabled.
        for _, name in ipairs(session.candidates) do
            if not tested[name] then nextCandidates[#nextCandidates + 1] = name end
        end
    else
        -- The problem disappeared, so keep the half that was disabled for this test.
        for _, name in ipairs(session.currentTest) do nextCandidates[#nextCandidates + 1] = name end
    end

    session.history[#session.history + 1] = {
        round = session.round,
        candidateCount = #session.candidates,
        disabled = copyArray(session.currentTest),
        answer = problemStillHappens and "still_happens" or "stopped",
        answeredAt = now(),
    }
    session.candidates = nextCandidates
    session.currentTest = {}
    session.awaitingAnswer = false

    if #nextCandidates <= 1 then
        session.phase = "result"
        session.finishedAt = now()
        session.result = copyArray(nextCandidates)
        return true, false
    end

    return self:PrepareNextRound()
end

function Troubleshooting:Archive(status)
    local session = self:GetSession()
    local history = AddonBrowserCenter.DB.data.troubleshootingHistory or {}
    AddonBrowserCenter.DB.data.troubleshootingHistory = history
    table.insert(history, 1, {
        status = status or session.phase or "finished",
        source = session.source,
        startedAt = session.startedAt,
        finishedAt = now(),
        rounds = session.round or 0,
        result = copyArray(session.result or session.candidates),
    })
    while #history > 10 do table.remove(history) end
end

function Troubleshooting:RestoreOriginal(keepSuspectDisabled)
    local session = self:GetSession()
    if not session.active then return false, "No troubleshooting session is active." end

    self:SetDesiredFromOriginal(session)
    local suspect = session.result and session.result[1]
    if keepSuspectDisabled and suspect and AddonBrowserCenter.Registry:Get(suspect) and not AddonBrowserCenter.DB:IsProtected(suspect) then
        AddonBrowserCenter.State.desired[suspect] = false
    end
    AddonBrowserCenter.State:RecountPending()
    local changed, failures = AddonBrowserCenter.State:Apply()
    if #failures > 0 then return false, table.concat(failures, "; ") end

    self:Archive(keepSuspectDisabled and "finished_suspect_disabled" or "restored")
    AddonBrowserCenter.DB.data.troubleshooting = {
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
    }
    return true, changed
end

function Troubleshooting:GetResultNames()
    local session = self:GetSession()
    return copyArray(session.result or {})
end

function Troubleshooting:GetRecentHistory()
    self:Initialize()
    return AddonBrowserCenter.DB.data.troubleshootingHistory or {}
end
