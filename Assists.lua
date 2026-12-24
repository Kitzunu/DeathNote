-- Kills that PARTY_KILL does not credit to you: assists, and killing blows by
-- your totems and guardians.
local _, ns = ...
local Clean = ns.Clean

local FIGHT_MEMORY = 30 -- seconds after which someone you fought no longer counts
local SAME_DEATH = 10   -- reports about one player within this time are one death
local WAIT = 1          -- the reports about one death arrive in any order

local fought = {}   -- [guid] = GetTime()
local handled = {}  -- [guid or name] = GetTime()
local waiting = {}

local function Within(tbl, key, seconds)
    return key ~= nil and tbl[key] ~= nil and GetTime() - tbl[key] < seconds
end

local function MarkHandled(guid, name)
    if guid then handled[guid] = GetTime() end
    if name then handled[name] = GetTime() end
end
ns.MarkKill = MarkHandled

---------------------------------------------------------------------------
-- Whose totem, guardian or pet is this?
---------------------------------------------------------------------------

-- "%s's Pet" -> "^(.+)'s Pet$", from the game's own (translated) texts.
local function PatternFrom(text, lead, tail)
    local before, after = text:match("^(.-)%%%d?%$?[sd](.*)$")
    if not before then return nil end
    local function Escape(s) return (s:gsub("%p", "%%%0")) end
    return lead .. Escape(before) .. "(.+)" .. Escape(after) .. tail
end

local ownerPatterns
local function OwnerPatterns()
    if ownerPatterns then return ownerPatterns end
    ownerPatterns = {}
    local function Add(text)
        local pattern = type(text) == "string" and PatternFrom(text, "^", "$")
        if pattern and pattern ~= "^(.+)$" then ownerPatterns[#ownerPatterns + 1] = pattern end
    end
    for _, kind in ipairs({ "PET", "MINION", "GUARDIAN", "TOTEM", "CREATION", "CHARM", "COMPANION", "SQUIRE" }) do
        Add(_G["UNITNAME_TITLE_" .. kind])
    end
    for i = 1, 40 do Add(_G["UNITNAME_SUMMON_TITLE" .. i]) end
    return ownerPatterns
end

-- The name of the player a creature belongs to, from its tooltip.
function ns.OwnerName(guid)
    if not guid or not C_TooltipInfo then return nil end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, "unit:" .. guid)
    data = ok and Clean(data)
    local lines = data and Clean(data.lines)
    for i = 2, math.min(4, lines and #lines or 0) do
        local line = Clean(lines[i])
        local text = line and Clean(line.leftText)
        if type(text) == "string" then
            for _, pattern in ipairs(OwnerPatterns()) do
                local owner = text:match(pattern)
                if owner then return owner end
            end
        end
    end
end

-- Did a totem or guardian of yours land this killing blow?
function ns.IsMySummon(guid)
    if not guid or guid:find("^Player%-") then return false end
    local owner = ns.OwnerName(guid)
    if owner then return owner == ns.FullName(UnitName("player")) end
    -- No owner shown: compare with the totems you have out.
    local ok, name = pcall(UnitNameFromGUID, guid)
    name = ok and Clean(name)
    if not name or not GetTotemInfo then return false end
    for slot = 1, 4 do
        local found, have, totem = pcall(GetTotemInfo, slot)
        if found and Clean(have) and Clean(totem) == name then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Assists
---------------------------------------------------------------------------

local function RememberTarget()
    if not Clean(UnitExists("target")) or not Clean(UnitAffectingCombat("player")) then return end
    if not Clean(UnitCanAttack("player", "target")) then return end
    local who = ns.ReadUnit("target")
    if who and who.guid then fought[who.guid] = GetTime() end
    return who and who.guid
end

local function Resolve(death)
    if Within(handled, death.guid, SAME_DEATH) or Within(handled, death.name, SAME_DEATH) then return end
    local who = death.guid and ns.Identify(death.guid) or {}
    who.guid, who.name = death.guid, who.name or death.name
    if not who.guid and not who.name then return end
    if Within(handled, who.name, SAME_DEATH) then return end
    -- A hunter you fought may only be feigning death: wait for the honor message.
    if not death.honor and (who.class == "HUNTER" or not who.name) then return end
    MarkHandled(who.guid, who.name)
    ns.RecordAssist(who)
end

local function Report(guid, name, honor)
    local id = guid or name
    local death = waiting[id]
    if not death then
        death = { guid = guid, name = name }
        waiting[id] = death
        C_Timer.After(WAIT, function()
            waiting[id] = nil
            Resolve(death)
        end)
    end
    death.name = death.name or name
    death.honor = death.honor or honor
end

local honorPatterns
local function VictimFromHonor(text)
    if not honorPatterns then
        honorPatterns = {}
        for _, key in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK", "COMBATLOG_HONORGAIN_EXHAUSTION1",
            "COMBATLOG_HONORGAIN_EXHAUSTION2", "COMBATLOG_HONORGAIN_EXHAUSTION3" }) do
            -- Only the part up to the next placeholder matters.
            local format = _G[key]
            local head = type(format) == "string" and format:match("^(.-%%%d?%$?s[^%%]+)")
            local pattern = head and PatternFrom(head, "^", "")
            if pattern then honorPatterns[#honorPatterns + 1] = (pattern:gsub("%(%.%+%)", "(.-)", 1)) end
        end
        honorPatterns[#honorPatterns + 1] = "^(.-) dies, honorable kill"
    end
    for _, pattern in ipairs(honorPatterns) do
        local name = text:match(pattern)
        if name and name ~= "" then return name end
    end
end

function ns.StartAssists()
    local frame = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_DIED", "CHAT_MSG_COMBAT_HONOR_GAIN", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED" }) do
        frame:RegisterEvent(event)
    end
    local previous -- your target, if you are fighting it
    frame:SetScript("OnEvent", function(_, event, value)
        if event == "UNIT_DIED" then
            local guid = Clean(value)
            if not guid or not guid:find("^Player%-") then return end
            if guid == previous or Within(fought, guid, FIGHT_MEMORY) then Report(guid) end
        elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
            local text = Clean(value)
            local name = text and VictimFromHonor(text)
            if name then Report(ns.seenGUID[name], name, true) end
        else
            -- Whoever you switch away from was fought until now.
            if previous and Clean(UnitAffectingCombat("player")) then
                fought[previous] = GetTime()
            end
            previous = RememberTarget()
        end
    end)
end
