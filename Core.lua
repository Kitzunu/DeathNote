-- DeathNote core: saved data, who killed you, whom you killed.
--
-- WoW Forever blocks the combat log for addons, so this relies on:
--   * PLAYER_DEAD + C_DeathRecap  -> who killed you
--   * PARTY_KILL                  -> killing blows by you or your group
-- Some values can be "secret" (unreadable by addons), mostly in instances and
-- battlegrounds. Every value from the game goes through Clean() before use.
local _, ns = ...

local FLAG_CONTROL_PLAYER, FLAG_TYPE_PLAYER = 0x100, 0x400
local band = bit.band

local function Clean(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "table" and canaccesstable and not canaccesstable(v) then return nil end
    return v
end
ns.Clean = Clean

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc41f3b[DeathNote]|r " .. msg)
end

---------------------------------------------------------------------------
-- Names and identity
---------------------------------------------------------------------------

-- On Forever the "realm" return of the name functions holds the last name.
function ns.FullName(first, last)
    first, last = Clean(first), Clean(last)
    if not first or first == "" or first == UNKNOWNOBJECT then return nil end
    if last and last ~= "" and not first:find(" ", 1, true) then
        return first .. " " .. last
    end
    return first
end

function ns.SplitName(name)
    if not name then return "Unknown", "" end
    local first, last = name:match("^(%S+)%s+(.+)$")
    return first or name, last or ""
end

-- Accepts a secret GUID too. Second return: whether the GUID is a player at all.
function ns.Identify(guid)
    local info = {}
    local ok, _, class, _, _, _, name, last, level = pcall(GetPlayerInfoByGUID, guid)
    if not ok then return info, false end
    -- type() is allowed on secrets, comparing them is not.
    local isPlayer = type(class) ~= "nil"
    info.class = Clean(class)
    info.name = ns.FullName(name, last)
    level = Clean(level)
    if level and level ~= 0 then info.level = level end
    if not info.name and isPlayer and UnitNameFromGUID then
        local ok2, n, l = pcall(UnitNameFromGUID, guid)
        if ok2 then info.name = ns.FullName(n, l) end
    end
    return info, isPlayer
end

-- Records are keyed by GUID; "name:<full name>" is used while only the name is known.
function ns.FindKey(tbl, guid, name)
    if guid and tbl[guid] then return guid end
    if not name then return nil end
    local nameKey = "name:" .. name
    if tbl[nameKey] then
        if not guid then return nameKey end
        tbl[guid], tbl[nameKey] = tbl[nameKey], nil
        return guid
    end
    if not guid then
        for key, rec in pairs(tbl) do
            if rec.name == name then return key end
        end
    end
end

function ns.GetRecord(tbl, who)
    local key = ns.FindKey(tbl, who.guid, who.name)
    if not key then
        key = who.guid or ("name:" .. who.name)
        tbl[key] = {}
    end
    local rec = tbl[key]
    rec.name = who.name or rec.name
    rec.class = who.class or rec.class
    rec.level = who.level or rec.level
    return rec
end

local function GetStats(who)
    local rec = ns.GetRecord(ns.db.stats, who)
    rec.worldKills, rec.worldDeaths = rec.worldKills or 0, rec.worldDeaths or 0
    rec.pvpKills, rec.pvpDeaths = rec.pvpKills or 0, rec.pvpDeaths or 0
    rec.worldAssists, rec.pvpAssists = rec.worldAssists or 0, rec.pvpAssists or 0
    return rec
end

function ns.LevelText(level)
    if not level then return "?" end
    return level < 0 and "??" or tostring(level)
end

function ns.Describe(rec)
    local class = rec.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[rec.class]
    local name = rec.name or "Unknown player"
    return class and class.WrapTextInColorCode and class:WrapTextInColorCode(name) or name
end

function ns.GankText(rec)
    local parts = {}
    if rec.campKills then parts[#parts + 1] = rec.campKills .. "x in a day" end
    if rec.levelGap then
        parts[#parts + 1] = rec.levelGap < 0 and "skull level" or ("+" .. rec.levelGap .. " levels")
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

---------------------------------------------------------------------------
-- Recording
---------------------------------------------------------------------------

function ns.Changed()
    ns.UpdateMostWanted()
    if ns.RefreshMarkers then ns.RefreshMarkers() end
    if ns.RefreshUI then ns.RefreshUI() end
end

-- "world", "pvp" (battleground/arena) or "pve" (dungeon/raid)
function ns.Context()
    local _, kind = IsInInstance()
    if kind == "pvp" or kind == "arena" then return "pvp" end
    if kind == nil or kind == "none" then return "world" end
    return "pve"
end

local function RecordPlayerDeath(who, death)
    local stats = GetStats(who)
    stats.last = death.time
    stats.unanswered = (stats.unanswered or 0) + 1
    stats.zones, stats.spells = stats.zones or {}, stats.spells or {}
    stats.zones[death.zone] = (stats.zones[death.zone] or 0) + 1
    if death.spell then stats.spells[death.spell] = (stats.spells[death.spell] or 0) + 1 end
    if death.ctx == "pvp" then
        stats.pvpDeaths = stats.pvpDeaths + 1
        ns.Track("deaths", stats)
        ns.Say("Deaths", ("%s killed you in %s. BG/arena record: %d kills, %d deaths."):format(
            ns.Describe(stats), death.zone, stats.pvpKills, stats.pvpDeaths))
        return ns.Changed()
    end
    stats.worldDeaths = stats.worldDeaths + 1
    ns.Track("deaths", stats)

    local rec = ns.GetRecord(ns.db.note, who)
    local isNew = not rec.kills
    local day = date("%Y-%m-%d", death.time)
    rec.dayKills = rec.day == day and rec.dayKills + 1 or 1
    rec.day = day
    rec.kills = (rec.kills or 0) + 1
    rec.lastKill = death.time
    rec.firstKill = rec.firstKill or death.time
    rec.zone = death.zone
    if rec.dayKills >= ns.opt.gankKills then
        rec.campKills = math.max(rec.campKills or 0, rec.dayKills)
    end
    -- Level -1 means the game only shows a skull: at least 10 levels above you.
    if who.level and who.level < 0 then
        rec.levelGap = -1
    elseif who.level and death.myLevel and who.level - death.myLevel >= ns.opt.gankLevels then
        rec.levelGap = who.level - death.myLevel
    end

    local gank = ns.GankText(rec)
    ns.Say("Deaths", ("%s (level %s) killed you in %s and %s. Kills: %d.%s"):format(
        ns.Describe(rec), ns.LevelText(rec.level), death.zone,
        isNew and "was written into the DeathNote" or "had their record updated",
        rec.kills, gank and (" |cffff4040GANKER: " .. gank .. "|r") or ""))
    ns.AnnouncePromotion(rec)
    local key = ns.FindKey(ns.db.note, who.guid, rec.name)
    if isNew then ns.WatchAdded(key) end
    -- Friends hear about every open world death; only ganks come with a bounty.
    if gank then ns.ShareGank(rec, key) else ns.ShareDeath(rec) end
    ns.Changed()
end

local function RecordCreatureDeath(name, death)
    local rec = ns.db.creatures[name] or { deaths = 0 }
    ns.db.creatures[name] = rec
    rec.deaths = rec.deaths + 1
    rec.last = death.time
    rec.zone = death.zone
    ns.Say("NPCs", ("%s killed you in %s. Deaths to it: %d."):format(name, death.zone, rec.deaths))
    ns.AnnounceAward(name, rec.deaths, ns.CreatureAward(rec.deaths))
    ns.Track("npcDeaths", rec)
    ns.Changed()
end

local function RecordInstanceDeath(death)
    local rec = ns.db.instances[death.zone] or { deaths = 0 }
    ns.db.instances[death.zone] = rec
    rec.deaths = rec.deaths + 1
    rec.last = death.time
    ns.Say("NPCs", ("Deaths in %s: %d."):format(death.zone, rec.deaths))
    ns.AnnounceAward(death.zone, rec.deaths, ns.InstanceAward(rec.deaths))
    ns.Changed()
end

local MAX_AVENGED = 500

function ns.AddAvenged(db, rec, key, killer)
    table.insert(db.avenged, 1, {
        key = key, name = rec.name, class = rec.class, level = rec.level, kills = rec.kills or 0,
        since = ns.HuntedSince(rec), time = time(), by = killer, zone = Clean(GetRealZoneText()),
        bounty = ns.BountyText(rec),
    })
    db.avenged[MAX_AVENGED + 1] = nil
end

-- Someone was killed: cross them out, here and for your other characters.
-- credit: "me", "group", or nil when a linked friend did it.
function ns.Strike(guid, name, killer, credit)
    local key = ns.FindKey(ns.db.note, guid, name)
    local rec = key and ns.db.note[key]
    if rec then
        ns.db.note[key] = nil
        ns.Say("Kills", ("|cff40ff40%s was killed by %s and is struck from the DeathNote.|r"):format(
            rec.name or "Unknown player", killer))
        ns.AddAvenged(ns.db, rec, key, killer)
        ns.WatchRemoved(key)
        ns.ShareStruck(rec, key, credit, killer)
    end
    local forAlt = ns.StrikeForAlts(guid, name)
    rec = rec or forAlt
    if not rec then return end
    ns.ShowRevenge(rec.name or "Unknown player")
    if key then ns.Track("crossed", ns.db.avenged[1]) end
    ns.Changed()
end

-- When the hunt began: their first kill on you, or the oldest bounty.
function ns.HuntedSince(rec)
    local since = rec.firstKill or rec.lastKill
    for _, bounty in pairs(rec.bounties or {}) do
        since = math.min(since or bounty.time, bounty.time)
    end
    return since
end

---------------------------------------------------------------------------
-- Who killed you: reading the death recap
---------------------------------------------------------------------------

local function ReadRecap(recapID)
    if not C_DeathRecap then return nil end
    local ok, events = pcall(C_DeathRecap.GetRecapEvents, recapID)
    events = ok and Clean(events)
    if not events or not Clean(events[1]) then return nil end
    return events
end

local function SourceKind(e)
    if Clean(e.event) == "ENVIRONMENTAL_DAMAGE" then return "environment" end
    local guid, name = Clean(e.sourceGUID), Clean(e.sourceName)
    if not guid and not name then
        local hidden = type(e.sourceGUID) ~= "nil" or type(e.sourceName) ~= "nil"
        return hidden and "hidden" or "environment"
    end
    if guid and guid == UnitGUID("player") then return "self" end
    local flags = Clean(e.sourceFlags)
    if guid and guid:find("^Player%-") then return "player" end
    if flags then
        if band(flags, FLAG_TYPE_PLAYER) ~= 0 then return "player" end
        if band(flags, FLAG_CONTROL_PLAYER) ~= 0 then return "pet" end
    elseif guid and guid:find("^Pet%-") then
        return "pet"
    end
    return "npc"
end

local function PlayerFromEvent(e)
    local guid = Clean(e.sourceGUID)
    local who = guid and ns.Identify(guid) or {}
    who.guid = guid
    who.name = ns.FullName(e.sourceName) or who.name
    who.level = who.level or (guid and ns.seenLevel[guid])
    return who
end

local function TopDamagePlayer(events)
    local totals, best = {}, nil
    for _, e in ipairs(events) do
        e = Clean(e)
        if e and SourceKind(e) == "player" then
            local id = Clean(e.sourceGUID) or Clean(e.sourceName)
            local t = totals[id] or { event = e, amount = 0 }
            totals[id] = t
            t.amount = t.amount + (Clean(e.amount) or 0)
            if not best or t.amount > best.amount then best = t end
        end
    end
    return best and best.event
end

-- The game lists the killing hit first. Returns kind, a player or creature name, and the hit.
local function FindKiller(events, ctx)
    local hit = events[1]
    local kind = SourceKind(hit)
    if ctx == "pve" and kind ~= "npc" and kind ~= "hidden" then
        -- Players only hurt you in dungeons when mind controlled: blame a creature.
        for _, e in ipairs(events) do
            e = Clean(e)
            if e and SourceKind(e) == "npc" and Clean(e.sourceName) then
                return "npc", Clean(e.sourceName)
            end
        end
        return "environment"
    end
    if kind == "player" then return "player", PlayerFromEvent(hit), hit end
    if kind == "npc" then
        local name = Clean(hit.sourceName)
        if name then return "npc", name end
        return "hidden"
    end
    if kind == "hidden" then return "hidden" end
    if kind == "pet" then
        local owner = ns.FindPetOwner(Clean(hit.sourceGUID))
        if not owner then
            local name = ns.OwnerName(Clean(hit.sourceGUID))
            if name then
                local guid = ns.seenGUID[name]
                owner = guid and ns.Identify(guid) or {}
                owner.guid, owner.name = guid, name
                owner.level = owner.level or (guid and ns.seenLevel[guid])
            end
        end
        if owner then return "player", owner, hit end
    end
    -- A pet, a fall or your own spell finished you: blame the player who hurt you most.
    local top = TopDamagePlayer(events)
    if top then return "player", PlayerFromEvent(top), top end
    return kind, kind == "pet" and Clean(hit.sourceName) or nil
end

local function SpellName(e)
    if not e then return nil end
    if Clean(e.event) == "SWING_DAMAGE" then return "Melee" end
    return Clean(e.spellName)
end

local pending = {} -- deaths whose killer the game is hiding for now

local function CountUnidentified(field)
    ns.db.unidentified[field] = ns.db.unidentified[field] + 1
    ns.Changed()
end

local function Apply(kind, killer, death)
    if kind == "player" and (killer.guid or killer.name) then
        RecordPlayerDeath(killer, death)
    elseif kind == "npc" then
        RecordCreatureDeath(killer, death)
    elseif death.ctx == "pvp" then
        CountUnidentified("deaths")
        ns.Say("Deaths", "You died, but the game did not say who killed you.")
    elseif death.ctx == "world" and kind ~= "environment" and kind ~= "self" then
        ns.Say("Deaths", killer and ("You were killed by %s, but its owner is unknown."):format(killer)
            or "You died, but the game did not say who killed you.")
    end
end

local function HandleRecap(events, death)
    if not events then return Apply("hidden", nil, death) end
    local kind, killer, hit = FindKiller(events, death.ctx)
    death.spell = SpellName(hit)
    if kind == "hidden" then
        local ok, link = pcall(C_DeathRecap.GetRecapLink)
        link = ok and Clean(link)
        death.recapID = link and tonumber(link:match("death:(%d+)"))
        if death.recapID then
            pending[#pending + 1] = death
            return
        end
    end
    Apply(kind, killer, death)
end

-- Once a match or instance is over the hidden names may be readable again.
local function ResolvePending(final)
    for i = #pending, 1, -1 do
        local death = pending[i]
        local events = ReadRecap(death.recapID)
        local kind, killer, hit = "hidden", nil, nil
        if events then kind, killer, hit = FindKiller(events, death.ctx) end
        death.spell = SpellName(hit)
        if kind ~= "hidden" or final then
            table.remove(pending, i)
            Apply(kind, killer, death)
        end
    end
    for guid, rec in pairs(ns.db.stats) do
        if not rec.name then
            local info = ns.Identify(guid)
            rec.name, rec.class = info.name, info.class or rec.class
        end
    end
    ns.Changed()
end

local polling
local function OnPlayerDead()
    if polling then return end
    polling = true
    ns.OnDeath()
    local ctx = ns.Context()
    local zone = Clean(ctx == "world" and GetRealZoneText() or (GetInstanceInfo())) or "Unknown"
    local death = { ctx = ctx, zone = zone, time = time(), myLevel = Clean(UnitLevel("player")) }
    if ctx == "pve" then RecordInstanceDeath(death) end

    -- The recap can arrive a moment after the death event.
    local tries = 0
    local function Poll()
        tries = tries + 1
        local events = ReadRecap()
        local stamp = events and Clean(events[1].timestamp)
        local stale = stamp and stamp == ns.db.lastRecap
        if events and not stale then
            ns.db.lastRecap = stamp or ns.db.lastRecap
            polling = nil
            HandleRecap(events, death)
        elseif tries >= 6 then
            polling = nil
            HandleRecap(nil, death)
        else
            C_Timer.After(1, Poll)
        end
    end
    C_Timer.After(0.3, Poll)
end

---------------------------------------------------------------------------
-- Whom you killed
---------------------------------------------------------------------------

local function OnPartyKill(attacker, target)
    local guid, ctx = Clean(target), ns.Context()
    if guid and not guid:find("^Player%-") then return end
    if not guid and ctx ~= "pvp" then return end

    local who, isPlayer = ns.Identify(target)
    if not guid and not isPlayer then return end
    who.guid = guid
    who.level = who.level or (guid and ns.seenLevel[guid])

    attacker = Clean(attacker)
    local mine = not IsInGroup()
        or (attacker and (attacker == UnitGUID("player") or attacker == Clean(UnitGUID("pet"))
            or ns.IsMySummon(attacker)))
    if not mine then
        -- Out in the world, revenge by your group counts. It is not your kill in the stats.
        if ctx == "world" then ns.Strike(guid, who.name, "your group", "group") end
        return
    end
    if not guid and not who.name then return CountUnidentified("kills") end

    local stats = GetStats(who)
    stats.last = time()
    local field = ctx == "pvp" and "pvpKills" or "worldKills"
    stats[field] = stats[field] + 1
    ns.MarkKill(guid, stats.name)
    ns.Say("Kills", ("You killed %s. %s record: %d kills, %d deaths."):format(ns.Describe(stats),
        ctx == "pvp" and "BG/arena" or "World", stats[field],
        ctx == "pvp" and stats.pvpDeaths or stats.worldDeaths))
    ns.Strike(guid, stats.name, "you", "me")
    ns.OnKill(stats)
    ns.Track("kills", stats)
    ns.Changed()
end

-- You helped, but the killing blow was not yours.
function ns.RecordAssist(who)
    local ctx = ns.Context()
    who.level = who.level or (who.guid and ns.seenLevel[who.guid])
    local stats = GetStats(who)
    stats.last = time()
    stats.unanswered = 0
    local field = ctx == "pvp" and "pvpAssists" or "worldAssists"
    stats[field] = stats[field] + 1
    ns.Track("assists", stats)
    ns.Say("Kills", ("You helped kill %s. Assists: %d."):format(ns.Describe(stats), stats[field]))
    if ns.opt.crossOutOnAssist then
        ns.Strike(who.guid, stats.name, "you and others", "group")
    end
    ns.Changed()
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
-- Your name and ID are only certain to be known from here on.
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        ns.InitCharacters()
        self:RegisterEvent("PLAYER_DEAD")
        self:RegisterEvent("PARTY_KILL")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PVP_MATCH_COMPLETE")
        ns.StartNearby()
        ns.StartFriends()
        ns.StartMinimap()
        ns.StartAssists()
        ns.StartOptions()
        ns.StartTooltip()
        ns.StartTrophies()
        ns.StartVersion()
    elseif event == "PLAYER_DEAD" then
        OnPlayerDead()
    elseif event == "PARTY_KILL" then
        OnPartyKill(...)
    elseif event == "PVP_MATCH_COMPLETE" then
        C_Timer.After(1, function() ResolvePending(false) end)
    elseif event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(2, function() ResolvePending(ns.Context() == "world") end)
    end
end)

function ns.DumpRecap()
    local events = ReadRecap()
    if not events then return ns.Print("No readable death recap.") end
    for i, e in ipairs(events) do
        ns.Print(("%d: %s, source %s, %s, flags %s, amount %s"):format(i, SourceKind(e),
            tostring(Clean(e.sourceName)), tostring(Clean(e.sourceGUID)),
            tostring(Clean(e.sourceFlags)), tostring(Clean(e.amount))))
    end
end
