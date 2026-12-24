-- Linked friends: when a linked friend is ganked, the killer goes into your
-- DeathNote with a bounty. Messages are addon whispers between the two players,
-- and only friends who accepted a link are listened to.
local _, ns = ...
local Clean = ns.Clean

local PREFIX = "DeathNote1"
local SEP = "\t"
local MAX_AGE = 7 * 86400 -- undelivered news older than this is dropped
local RESEND_GAP = 10

local prompted = {} -- players who already asked this session
local present = {}  -- linked friends heard from this session

-- "First Last-Realm" -> "First Last"; keys are lower case.
local function CleanName(name)
    name = name and name:gsub("%-.*$", ""):match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end

local function GetLink(name)
    return ns.db.links[name:lower()]
end

-- Text from other players: no chat escape codes, limited length.
function ns.Safe(text, max)
    text = (text or ""):gsub("[|%c]", ""):sub(1, max or 40)
    return text ~= "" and text or nil
end

local Safe = ns.Safe

local function Send(name, ...)
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, table.concat({ ... }, SEP), "WHISPER", name)
    return ok and result == 0
end

-- true / false when the friends list knows, nil when it does not.
local function IsOnline(name)
    local ok, info = pcall(C_FriendList.GetFriendInfo, name)
    if ok and info then return Clean(info.connected) end
end

ns.SendTo = Send

-- For news that only matters now: skips friends who are not known to be online.
function ns.SendToPresent(...)
    for id, link in pairs(ns.db.links) do
        local online = IsOnline(link.name)
        if link.status == "linked" and (online or (online == nil and present[id])) then Send(link.name, ...) end
    end
end

---------------------------------------------------------------------------
-- Leaderboard: bounties claimed for friends, per week
---------------------------------------------------------------------------

-- Weeks start on Monday, UTC. The epoch was a Thursday.
function ns.Week()
    return math.floor((time() - 4 * 86400) / (7 * 86400))
end

function ns.WeekScore(claims)
    return claims and claims.week == ns.Week() and claims.count or 0
end

local function ShareScore(name)
    local claims = ns.db.claims
    local send = name and function(...) Send(name, ...) end or ns.SendToPresent
    send("S", claims.week, claims.count, claims.total)
end

local function CountClaim()
    local claims = ns.db.claims
    claims.count = ns.WeekScore(claims) + 1
    claims.week = ns.Week()
    claims.total = claims.total + 1
    ns.Track("claims", claims)
end

local function Score(text)
    local n = tonumber(text)
    return n and n >= 0 and n < 1e6 and math.floor(n) or 0
end

---------------------------------------------------------------------------
-- Outbox: news stays here until the friend's addon confirms it
---------------------------------------------------------------------------

local function Flush(onlyTo)
    for i = #ns.db.outbox, 1, -1 do
        if time() - ns.db.outbox[i].time > MAX_AGE then table.remove(ns.db.outbox, i) end
    end
    for _, item in ipairs(ns.db.outbox) do
        if (not onlyTo or item.to:lower() == onlyTo:lower())
            and (not item.sent or time() - item.sent >= RESEND_GAP)
            and IsOnline(item.to) ~= false then
            if Send(item.to, unpack(item.msg)) then item.sent = time() end
        end
    end
end

local function Queue(db, to, kind, about, ...)
    -- Newer news about the same player replaces what is still waiting.
    for i = #db.outbox, 1, -1 do
        local item = db.outbox[i]
        if item.to == to and item.about == about then table.remove(db.outbox, i) end
    end
    db.seq = db.seq + 1
    local id = time() .. "-" .. db.seq
    table.insert(db.outbox, { to = to, about = about, id = id, time = time(), msg = { kind, id, ... } })
end

---------------------------------------------------------------------------
-- Bounties
---------------------------------------------------------------------------

function ns.BountyText(rec)
    if not rec.bounties then return nil end
    local names = {}
    for _, bounty in pairs(rec.bounties) do names[#names + 1] = bounty.name end
    table.sort(names)
    return #names > 0 and table.concat(names, ", ") or nil
end

local function RealGUID(key)
    return key:find("^Player%-") and key or ""
end

-- Drops one friend's bounty, and the entry itself if nothing else keeps it.
local function ClearBounty(key, friend)
    local rec = ns.db.note[key]
    if not rec or not rec.bounties or not rec.bounties[friend:lower()] then return false end
    rec.bounties[friend:lower()] = nil
    if not next(rec.bounties) then rec.bounties = nil end
    if not rec.bounties and (rec.kills or 0) == 0 and not rec.manual then
        ns.db.note[key] = nil
        ns.WatchRemoved(key)
    end
    return true
end

-- You were ganked: tell your friends.
function ns.ShareGank(rec, key)
    if not rec.name then return end
    for _, link in pairs(ns.db.links) do
        if link.status == "linked" then
            rec.shared = true
            Queue(ns.db, link.name, "G", rec.name, RealGUID(key), rec.name, rec.class or "", rec.level or 0,
                rec.kills, ns.GankText(rec) or "", Safe(rec.zone, 40) or "", rec.lastKill)
        end
    end
    Flush()
end

-- An entry left a character's note: queue the news for that character's friends.
-- killer: who did it, or nil when removed by hand. Returns the friends whose bounty was claimed.
function ns.QueueStruck(db, rec, key, killer)
    local claimed = {}
    if not rec.name then return claimed end
    for id, link in pairs(db.links) do
        local bounty = rec.bounties and rec.bounties[id]
        if link.status == "linked" and (bounty or rec.shared) then
            if bounty and killer then claimed[#claimed + 1] = link.name end
            Queue(db, link.name, "D", rec.name, RealGUID(key), rec.name, bounty and killer and 1 or 0, killer or "")
        end
    end
    return claimed
end

-- credit: "me" or "group" when the kill was yours or your group's.
function ns.ShareStruck(rec, key, credit, killer)
    -- "you" means the sender to the friend who reads it, so it is left out.
    local claimed = ns.QueueStruck(ns.db, rec, key, killer and (credit and "" or killer))
    if credit then
        for _, name in ipairs(claimed) do
            if credit == "me" then CountClaim() end
            ns.Say("Friends", ("|cffffd100Bounty claimed!|r You avenged %s."):format(name))
        end
    end
    Flush()
    if credit == "me" then ShareScore() end
end

-- You were killed, but not ganked: friends who are online are told, without a bounty.
function ns.ShareDeath(rec)
    if not ns.opt.shareDeaths or not rec.name then return end
    ns.SendToPresent("N", rec.name, rec.class or "", rec.level or 0, Safe(rec.zone) or "")
end

local function OnFriendKilled(link, name, class, level, zone)
    name, level = Safe(name), tonumber(level)
    if not name then return end
    local killer = ns.Describe({ name = name, class = RAID_CLASS_COLORS[class] and class or nil })
    ns.Say("FriendDeaths", ("%s was killed by %s (level %s) in %s."):format(link.name, killer,
        ns.LevelText(level ~= 0 and level or nil), Safe(zone) or "an unknown place"))
end

local function OnFriendGanked(link, guid, name, class, level, kills, gank, zone, when)
    guid = guid and guid:match("^Player%-[%w%-]+$")
    name = Safe(name)
    if not name or guid == UnitGUID("player") or GetLink(name) then return end
    level, kills, when = tonumber(level), tonumber(kills), tonumber(when)
    zone = Safe(zone) or "Unknown"

    local rec = ns.GetRecord(ns.db.note, {
        guid = guid, name = name,
        class = RAID_CLASS_COLORS[class] and class or nil,
        level = level and level ~= 0 and level or nil,
    })
    if not rec.kills then
        rec.kills = 0
        ns.WatchAdded(guid)
    end
    rec.zone = rec.zone or zone
    rec.bounties = rec.bounties or {}
    rec.bounties[link.name:lower()] = { name = link.name, kills = kills or 1, time = when or time() }

    gank = Safe(gank, 60)
    ns.Say("Friends", ("|cffff4040%s was ganked|r by %s (level %s) in %s%s. |cffffd100A bounty was placed in your DeathNote: avenge %s!|r")
        :format(link.name, ns.Describe(rec), ns.LevelText(rec.level), zone,
            gank and (" (" .. gank .. ")") or "", link.name))
    ns.Changed()
end

local function OnFriendStruck(link, guid, name, claimed, killer)
    guid = guid and guid:match("^Player%-[%w%-]+$")
    local key = ns.FindKey(ns.db.note, guid, Safe(name))
    if not key then return end
    local rec = ns.db.note[key]
    if ClearBounty(key, link.name) then
        ns.Say("Friends", ("The bounty on %s for %s is closed."):format(ns.Describe(rec), link.name))
    end
    -- Only counts as revenge for you if you asked for it by sharing the gank.
    if claimed == "1" and rec.shared and ns.db.note[key] then
        ns.Strike(guid, rec.name, Safe(killer) or link.name)
    end
    ns.Changed()
end

---------------------------------------------------------------------------
-- Linking
---------------------------------------------------------------------------

-- What a friend needs from you when you are both online.
local function Greet(name)
    ShareScore(name)
    ns.TellVersion(name)
    ns.SendWatchList(name)
    Flush(name)
end

local function SetLinked(name)
    ns.db.links[name:lower()] = { name = name, status = "linked", seen = {} }
    ns.Print(("|cff40ff40You and %s are linked.|r You will hear about each other's gankers."):format(name))
    ns.Changed()
end

StaticPopupDialogs["DEATHNOTE_LINK"] = {
    text = "%s wants to link DeathNotes with you.\n\nWhen one of you is ganked, the killer is put in the other's DeathNote with a bounty.",
    button1 = ACCEPT,
    button2 = DECLINE,
    OnAccept = function(_, name)
        SetLinked(name)
        Send(name, "A")
        Greet(name)
    end,
    timeout = 60,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function ns.LinkFriend(name)
    name = CleanName(name)
    if not name then
        local who = ns.ReadUnit("target")
        name = who and who.name
    end
    if not name then
        return ns.Print("Target your friend, or type: /dn link First Last")
    end
    if name:lower() == (ns.FullName(UnitName("player")) or ""):lower() then
        return ns.Print("You cannot link with yourself.")
    end
    local link = GetLink(name)
    if link and link.status == "linked" then
        return ns.Print("You are already linked with " .. link.name .. ".")
    end
    if IsOnline(name) == false then return ns.Print(name .. " is offline. Try again when they are online.") end
    if not Send(name, "L") then
        return ns.Print("The request could not be sent. Try again out in the open world.")
    end
    ns.db.links[name:lower()] = { name = name, status = "asked", seen = {} }
    ns.Print(("Link request sent to %s. They need DeathNote too, and have to accept."):format(name))
    ns.Changed()
end

local function DropLink(name)
    for i = #ns.db.outbox, 1, -1 do
        if ns.db.outbox[i].to:lower() == name:lower() then table.remove(ns.db.outbox, i) end
    end
    local keys = {}
    for key in pairs(ns.db.note) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do ClearBounty(key, name) end
    ns.db.links[name:lower()] = nil
    ns.ForgetWatch(name:lower())
    ns.Changed()
end

function ns.UnlinkFriend(name)
    local link = name ~= "" and GetLink(name)
    if not link then return ns.Print("Not linked with that player. Use: /dn unlink First Last") end
    if IsOnline(link.name) ~= false then Send(link.name, "U") end
    DropLink(link.name)
    ns.Print("Unlinked from " .. link.name .. ". Their bounties were removed.")
end

local function OnMessage(sender, text)
    local fields = { strsplit(SEP, text) }
    local kind, a, b, c, d, e, f, g, h, i = unpack(fields, 1, 10)
    local link = GetLink(sender)
    if link then present[sender:lower()] = true end

    if kind == "L" then
        if link then
            -- Already linked, or both asked each other.
            if link.status == "asked" then SetLinked(sender) end
            Send(sender, "A")
            Greet(sender)
        elseif not prompted[sender:lower()] then
            prompted[sender:lower()] = true
            ns.Print(sender .. " wants to link DeathNotes with you.")
            StaticPopup_Show("DEATHNOTE_LINK", sender, nil, sender)
        end
        return
    end
    if not link then return end
    if kind == "A" then
        if link.status == "asked" then
            SetLinked(sender)
            Greet(sender)
        end
        return
    end
    if link.status ~= "linked" then return end

    if kind == "U" then
        DropLink(sender)
        ns.Print(sender .. " unlinked from you.")
    elseif kind == "H" then -- friend logged in
        Send(sender, "R")
        Greet(sender)
    elseif kind == "R" then
        Greet(sender)
    elseif kind == "S" then
        link.claims = { week = Score(a), count = Score(b), total = Score(c) }
        ns.Changed()
    elseif kind == "W" then
        ns.OnWatchList(sender:lower(), fields)
    elseif kind == "X" then
        ns.OnWatchRemoved(sender:lower(), a)
    elseif kind == "Y" then
        ns.HeardVersion(a)
    elseif kind == "N" then
        OnFriendKilled(link, a, b, c, d)
    elseif kind == "V" then
        ns.OnSighting(link, a, b, c, d)
    elseif kind == "K" then
        for n = #ns.db.outbox, 1, -1 do
            local item = ns.db.outbox[n]
            if item.id == a and item.to:lower() == sender:lower() then table.remove(ns.db.outbox, n) end
        end
    elseif (kind == "G" or kind == "D") and a then
        Send(sender, "K", a)
        if link.seen[a] then return end
        link.seen[a] = time()
        if kind == "G" then
            OnFriendGanked(link, b, c, d, e, f, g, h, i)
        else
            OnFriendStruck(link, b, c, d, e)
        end
    end
end

function ns.StartFriends()
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    -- Delivered news is only remembered as long as it could be sent again.
    for _, link in pairs(ns.db.links) do
        for id, when in pairs(link.seen) do
            if time() - when > 2 * MAX_AGE then link.seen[id] = nil end
        end
    end
    local greeted
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("FRIENDLIST_UPDATE")
    frame:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
        if event == "CHAT_MSG_ADDON" then
            if Clean(prefix) ~= PREFIX or Clean(channel) ~= "WHISPER" then return end
            text, sender = Clean(text), CleanName(Clean(sender))
            if text and sender then OnMessage(sender, text) end
        elseif event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(3, function()
                if not greeted then
                    greeted = true
                    for _, link in pairs(ns.db.links) do
                        if link.status == "linked" and IsOnline(link.name) ~= false then Send(link.name, "H") end
                    end
                end
                Flush()
            end)
        else
            -- Only friends the list shows as online, to avoid "player not found" lines.
            for _, item in ipairs(ns.db.outbox) do
                if IsOnline(item.to) then Flush(item.to) end
            end
        end
    end)
end
