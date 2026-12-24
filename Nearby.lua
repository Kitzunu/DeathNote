-- Spots DeathNote players near you and puts a skull over their nameplate.
-- The game's own raid markers are off limits to addons, so the skull is ours
-- and only you can see it.
local _, ns = ...
local Clean = ns.Clean

local ALERT_GAP = 60 -- seconds out of sight before a player is announced again

ns.seenLevel = {}      -- [guid] = last level seen on a player
ns.seenGUID = {}       -- [full name] = guid of a player seen this session
local lastSeen = {}    -- [note key] = GetTime()
local plateUnits = {}  -- [nameplate unit] = true
local markers = {}     -- [nameplate unit] = marker frame
local pool = {}

-- Reads a unit into { guid, name, class, level }, or nil if it is not another player.
function ns.ReadUnit(unit)
    if not Clean(UnitExists(unit)) or not Clean(UnitIsPlayer(unit)) then return nil end
    if Clean(UnitIsUnit(unit, "player")) then return nil end
    -- UnitGUID refuses some units during PvP matches, hence the pcall.
    local ok, guid = pcall(UnitGUID, unit)
    local who = { guid = ok and Clean(guid) or nil, name = ns.FullName(UnitName(unit)) }
    local _, class = UnitClass(unit)
    who.class = Clean(class)
    local level = Clean(UnitLevel(unit))
    if level and level ~= 0 then who.level = level end
    if who.guid and who.name then ns.seenGUID[who.name] = who.guid end
    if who.guid and who.level then ns.seenLevel[who.guid] = who.level end
    return who
end

function ns.FindPetOwner(petGUID)
    if not petGUID then return nil end
    local units = { "target", "focus", "mouseover" }
    for unit in pairs(plateUnits) do units[#units + 1] = unit end
    for _, unit in ipairs(units) do
        local ok, guid = pcall(UnitGUID, unit .. "pet")
        if ok and Clean(guid) == petGUID then
            local who = ns.ReadUnit(unit)
            if who and (who.guid or who.name) then return who end
        end
    end
end

local function CreateMarker()
    local marker = CreateFrame("Frame", nil, UIParent)
    marker:SetSize(40, 40)
    marker.icon = marker:CreateTexture(nil, "OVERLAY")
    marker.icon:SetAllPoints()
    marker.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    marker.text = marker:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    marker.text:SetPoint("BOTTOM", marker, "TOP", 0, 1)
    marker.text:SetTextColor(1, 0.2, 0.2)
    return marker
end

local function HideMarker(unit)
    local marker = markers[unit]
    if not marker then return end
    markers[unit] = nil
    marker:Hide()
    marker:ClearAllPoints()
    marker:SetParent(UIParent)
    pool[#pool + 1] = marker
end

-- The most wanted player gets a bigger, golden skull.
local function Style(marker, label, wanted)
    marker.text:SetText(label)
    local size = ns.opt.markerSize * (wanted and 1.35 or 1)
    marker:SetSize(size, size)
    marker.icon:SetVertexColor(1, wanted and 0.75 or 1, wanted and 0.2 or 1)
end

local function ShowMarker(unit, rec)
    if not ns.opt.markers then return HideMarker(unit) end
    local wanted = ns.db.note[ns.db.mostWanted] == rec
    local title = ns.Title(rec)
    local label = wanted and "MOST WANTED" or rec.bounties and "BOUNTY"
    if title then label = title:upper() .. (label and (" - " .. label) or "") end
    label = label or "DEATH NOTE"
    if markers[unit] then return Style(markers[unit], label, wanted) end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then return end
    local marker = table.remove(pool) or CreateMarker()
    markers[unit] = marker
    Style(marker, label, wanted)
    marker:SetParent(plate)
    marker:ClearAllPoints()
    marker:SetPoint("BOTTOM", plate, "TOP", 0, 12)
    marker:Show()
end

local function Check(unit)
    local who = ns.ReadUnit(unit)
    if who then ns.ReportSighting(who) end
    local rec, key, alt
    if who then rec, key, alt = ns.FindHunted(who.guid, who.name) end
    if plateUnits[unit] then
        if key then ShowMarker(unit, rec) else HideMarker(unit) end
    end
    if not key then return end

    rec.name, rec.class = who.name or rec.name, who.class or rec.class
    rec.level = who.level or rec.level

    local now, seen = GetTime(), lastSeen[key]
    lastSeen[key] = now
    if seen and now - seen < ALERT_GAP then return end
    local title = ns.Title(rec)
    local gank, bounty = ns.GankText(rec), ns.BountyText(rec)
    ns.Say("Nearby", ("|cffff4040WARNING:|r %s%s (level %s) from %s DeathNote is nearby! Killed %s %d time(s).%s%s%s"):format(
        ns.Describe(rec), title and (" the " .. title) or "", ns.LevelText(rec.level),
        alt and ((alt.character or "your alt") .. "'s") or "your", alt and "them" or "you", rec.kills or 0,
        gank and (" |cffff4040GANKER: " .. gank .. "|r") or "",
        bounty and (" |cffffd100BOUNTY: avenge " .. bounty .. "!|r") or "",
        rec.words and (" Last words: \"" .. rec.words .. "\"") or ""))
end

function ns.RefreshMarkers()
    for unit in pairs(plateUnits) do
        local who = ns.ReadUnit(unit)
        local rec = who and ns.FindHunted(who.guid, who.name)
        if rec then
            ShowMarker(unit, rec)
        else
            HideMarker(unit)
        end
    end
end

local UNIT_EVENTS = {
    PLAYER_TARGET_CHANGED = "target",
    PLAYER_FOCUS_CHANGED = "focus",
    UPDATE_MOUSEOVER_UNIT = "mouseover",
}

function ns.StartNearby()
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    for event in pairs(UNIT_EVENTS) do frame:RegisterEvent(event) end
    frame:SetScript("OnEvent", function(_, event, unit)
        if event == "NAME_PLATE_UNIT_ADDED" then
            plateUnits[unit] = true
            Check(unit)
        elseif event == "NAME_PLATE_UNIT_REMOVED" then
            -- Being in view until now counts as seen, so a flickering plate stays quiet.
            local who = markers[unit] and ns.ReadUnit(unit)
            local _, key
            if who then _, key = ns.FindHunted(who.guid, who.name) end
            if key then lastSeen[key] = GetTime() end
            plateUnits[unit] = nil
            HideMarker(unit)
        else
            Check(UNIT_EVENTS[event])
        end
    end)
    if not C_CVar.GetCVarBool("nameplateShowEnemies") then
        ns.Print("Enemy nameplates are off. Turn them on (default key: V) to get nearby warnings and markers.")
    end
end
