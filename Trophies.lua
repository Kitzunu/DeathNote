-- Weekly counts, the weekly recap, and achievements.
local _, ns = ...

local KEEP_WEEKS = 8
local COUNTED = { kills = true, assists = true, deaths = true, npcDeaths = true, crossed = true, claims = true }

local function WeekRecord(week)
    local rec = ns.db.weeks[week]
    if not rec then
        rec = { killers = {}, victims = {} }
        ns.db.weeks[week] = rec
        for old in pairs(ns.db.weeks) do
            if old <= week - KEEP_WEEKS then ns.db.weeks[old] = nil end
        end
    end
    return rec
end

-- Everything that happens to you passes through here.
-- kinds: kills, assists, deaths, npcDeaths, crossed, claims, shutdown
function ns.Track(kind, data)
    if COUNTED[kind] then
        local week = WeekRecord(ns.Week())
        week[kind] = (week[kind] or 0) + 1
        local list = kind == "deaths" and week.killers or kind == "kills" and week.victims
        if list and data.name then list[data.name] = (list[data.name] or 0) + 1 end
    end
    ns.CheckTrophies(kind, data)
end

---------------------------------------------------------------------------
-- Weekly recap
---------------------------------------------------------------------------

local function Top(counts)
    local best
    for name, count in pairs(counts) do
        if not best or count > counts[best] or (count == counts[best] and name < best) then best = name end
    end
    return best, best and counts[best]
end

local function RecapLines(week)
    local rec = ns.db.weeks[week]
    if not rec then return { "Nothing happened." } end
    local lines = {
        ("Kills: |cff40ff40%d|r     Assists: %d     Deaths to players: |cffff4040%d|r"):format(
            rec.kills or 0, rec.assists or 0, rec.deaths or 0),
        ("Names crossed out: %d     Bounties claimed: %d"):format(rec.crossed or 0, rec.claims or 0),
        ("Deaths to creatures: %d"):format(rec.npcDeaths or 0),
    }
    local killer, times = Top(rec.killers)
    if killer then lines[#lines + 1] = ("Your nemesis: |cffff8000%s|r (killed you %d times)"):format(killer, times) end
    local victim, count = Top(rec.victims)
    if victim then lines[#lines + 1] = ("Your favourite victim: |cff40ff40%s|r (%d kills)"):format(victim, count) end
    return lines
end

local panel

function ns.ShowRecap()
    if not panel then
        panel = ns.CreatePanel("DeathNoteRecap", 400, 270)
        ns.PaintFrame(panel)
        local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -14)
        title:SetText("Weekly recap")
        panel.body = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        panel.body:SetPoint("TOPLEFT", 16, -42)
        panel.body:SetWidth(368)
        panel.body:SetJustifyH("LEFT")
        panel.body:SetSpacing(5)
    end
    local week = ns.Week()
    panel.body:SetText("|cffffd100This week|r\n" .. table.concat(RecapLines(week), "\n")
        .. "\n\n|cffffd100Last week|r\n" .. table.concat(RecapLines(week - 1), "\n"))
    panel:Show()
end

local function AnnounceLastWeek()
    local week = ns.Week()
    if ns.db.recapSeen == week then return end
    ns.db.recapSeen = week
    local rec = ns.db.weeks[week - 1]
    if not rec then return end
    local killer = Top(rec.killers)
    ns.Say("Fun", ("|cffffd100Last week:|r %d kills, %d deaths, %d names crossed out.%s Type /dn week for more."):format(
        rec.kills or 0, rec.deaths or 0, rec.crossed or 0, killer and (" Your nemesis: " .. killer .. ".") or ""))
end

---------------------------------------------------------------------------
-- Achievements
---------------------------------------------------------------------------

local function Sum(db, ...)
    local total = 0
    for _, rec in pairs(db.stats) do
        for i = 1, select("#", ...) do total = total + (rec[select(i, ...)] or 0) end
    end
    return total
end

local function Kills(db) return Sum(db, "worldKills", "pvpKills") end
local function Assists(db) return Sum(db, "worldAssists", "pvpAssists") end
local function Deaths(db) return Sum(db, "worldDeaths", "pvpDeaths") end
local function Crossed(db) return #db.avenged end
local function Claims(db) return db.claims.total end
local function Streak(db) return db.bestStreak end
local function WorstCreature(db)
    local worst = 0
    for _, rec in pairs(db.creatures) do worst = math.max(worst, rec.deaths) end
    return worst
end

-- Either progress towards a goal, or a test when something of that kind happens.
local TROPHIES = {
    { id = "revenge1", name = "Sweet Revenge", text = "Cross out your first name", goal = 1, progress = Crossed },
    { id = "revenge25", name = "Closing the Book", text = "Cross out 25 names", goal = 25, progress = Crossed },
    { id = "swift", name = "Swift Justice", text = "Cross out a name within 5 minutes", kind = "crossed",
        test = function(entry) return entry.since and entry.time - entry.since <= 300 end },
    { id = "cold", name = "Cold Revenge", text = "Cross out a name after 30 days", kind = "crossed",
        test = function(entry) return entry.since and entry.time - entry.since >= 30 * 86400 end },
    { id = "nemesis", name = "Nemesis No More", text = "Cross out someone who killed you 6 times", kind = "crossed",
        test = function(entry) return entry.kills >= 6 end },
    { id = "clean", name = "Clean Slate", text = "Empty your DeathNote after crossing out 5 names", kind = "crossed",
        test = function() return next(ns.db.note) == nil and #ns.db.avenged >= 5 end },
    { id = "giant", name = "Giant Slayer", text = "Kill a player 5 or more levels above you", kind = "kills",
        test = function(data)
            local mine = ns.Clean(UnitLevel("player"))
            return data.level and (data.level < 0 or (mine and data.level - mine >= 5))
        end },
    { id = "shutdown", name = "Not Today", text = "Shut down someone who killed you 3 times in a row", kind = "shutdown",
        test = function() return true end },
    { id = "streak5", name = "Rampage", text = "Kill 5 players without dying", goal = 5, progress = Streak },
    { id = "streak10", name = "Godlike", text = "Kill 10 players without dying", goal = 10, progress = Streak },
    { id = "kills100", name = "Centurion", text = "Kill 100 players", goal = 100, progress = Kills },
    { id = "assists50", name = "Team Player", text = "Help kill 50 players", goal = 50, progress = Assists },
    { id = "claims1", name = "Bounty Hunter", text = "Claim a friend's bounty", goal = 1, progress = Claims },
    { id = "claims10", name = "Guardian Angel", text = "Claim 10 bounties for friends", goal = 10, progress = Claims },
    { id = "deaths100", name = "Professional Victim", text = "Die to players 100 times", goal = 100, progress = Deaths },
    { id = "creature10", name = "Slow Learner", text = "Die 10 times to the same creature", goal = 10,
        progress = WorstCreature },
}
ns.TROPHIES = TROPHIES

function ns.CheckTrophies(kind, data)
    for _, trophy in ipairs(TROPHIES) do
        if not ns.db.trophies[trophy.id] then
            local earned
            if trophy.goal then
                earned = trophy.progress(ns.db) >= trophy.goal
            else
                earned = trophy.kind == kind and trophy.test(data)
            end
            if earned then
                ns.db.trophies[trophy.id] = time()
                ns.Say("Fun", ("|cffffd100Achievement earned: %s!|r %s."):format(trophy.name, trophy.text))
                ns.ShowBanner(trophy.name, "ACHIEVEMENT EARNED")
            end
        end
    end
end

function ns.StartTrophies()
    AnnounceLastWeek()
    ns.CheckTrophies("login")
end
