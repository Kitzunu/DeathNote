-- Shared sightings: linked friends swap the player IDs in their DeathNotes, and
-- whoever sees one of them nearby tells the friend who is hunting that player.
local _, ns = ...

local MAX_WATCH = 100    -- names shared with each friend
local TELL_GAP = 120     -- seconds before the same sighting is sent or shown again
local MAX_TEXT = 220     -- addon messages hold 255 characters

local watch = {}         -- [friend key][guid] = true
local told, heard = {}, {}

local function IsGUID(text)
    return type(text) == "string" and text:find("^Player%-[%w%-]+$") ~= nil and #text <= 40
end

local function Recently(tbl, key)
    local now = GetTime()
    if tbl[key] and now - tbl[key] < TELL_GAP then return true end
    tbl[key] = now
    return false
end

-- Sends everything you hunt to a friend who just came online.
function ns.SendWatchList(name)
    local list = {}
    for key, rec in pairs(ns.db.note) do
        if IsGUID(key) then list[#list + 1] = { key = key, last = rec.lastKill or 0 } end
    end
    table.sort(list, function(a, b)
        if a.last ~= b.last then return a.last > b.last end
        return a.key < b.key
    end)
    local reset, chunk, size = 1, {}, 0
    for i = 1, math.min(#list, MAX_WATCH) do
        local guid = list[i].key
        if size + #guid + 1 > MAX_TEXT then
            ns.SendTo(name, "W", reset, unpack(chunk))
            reset, chunk, size = 0, {}, 0
        end
        chunk[#chunk + 1] = guid
        size = size + #guid + 1
    end
    if reset == 1 or #chunk > 0 then ns.SendTo(name, "W", reset, unpack(chunk)) end
end

function ns.WatchAdded(key)
    if IsGUID(key) then ns.SendToPresent("W", 0, key) end
end

function ns.WatchRemoved(key)
    if IsGUID(key) then ns.SendToPresent("X", key) end
end

function ns.OnWatchList(friend, fields)
    if fields[2] == "1" or not watch[friend] then watch[friend] = {} end
    local count = 0
    for _ in pairs(watch[friend]) do count = count + 1 end
    for i = 3, #fields do
        if IsGUID(fields[i]) and count < 2 * MAX_WATCH then
            watch[friend][fields[i]] = true
            count = count + 1
        end
    end
end

function ns.OnWatchRemoved(friend, guid)
    if watch[friend] and guid then watch[friend][guid] = nil end
end

function ns.ForgetWatch(friend)
    watch[friend] = nil
end

local function MyCoordinates()
    local map = ns.Clean(C_Map.GetBestMapForUnit("player"))
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    if not position then return "" end
    local x, y = position:GetXY()
    x, y = ns.Clean(x), ns.Clean(y)
    return x and y and ("%d, %d"):format(x * 100, y * 100) or ""
end

-- You see a player: does a friend hunt them?
function ns.ReportSighting(who)
    if not who.guid or not who.name or ns.Context() ~= "world" then return end
    for friend, guids in pairs(watch) do
        local link = ns.db.links[friend]
        if guids[who.guid] and link and link.status == "linked" and not Recently(told, friend .. who.guid) then
            ns.SendTo(link.name, "V", who.guid, who.level or 0, ns.Clean(GetRealZoneText()) or "", MyCoordinates())
        end
    end
end

-- A friend sees someone from your note.
function ns.OnSighting(link, guid, level, zone, coordinates)
    local rec = IsGUID(guid) and ns.db.note[guid]
    if not rec or Recently(heard, link.name .. guid) then return end
    level = tonumber(level)
    if level and level ~= 0 then rec.level = level end
    coordinates = coordinates and coordinates:match("^%d+, %d+$")
    ns.Say("Sightings", ("|cffff8000SIGHTING:|r %s sees %s (level %s) in %s%s!"):format(link.name, ns.Describe(rec),
        ns.LevelText(rec.level), ns.Safe(zone) or "an unknown place",
        coordinates and (" near " .. coordinates) or ""))
end
