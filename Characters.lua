-- Records of all your characters. Each character keeps its own records inside
-- the account-wide save; "all characters" is only a combined view of them.
local _, ns = ...

local function NewRecords(db)
    db.note = db.note or {}
    db.stats = db.stats or {}
    db.creatures = db.creatures or {}
    db.instances = db.instances or {}
    db.unidentified = db.unidentified or { kills = 0, deaths = 0 }
    db.links = db.links or {}
    db.outbox = db.outbox or {}
    db.seq = db.seq or 0
    db.avenged = db.avenged or {}
    db.streak, db.bestStreak = db.streak or 0, db.bestStreak or 0
    db.weeks = db.weeks or {}
    db.trophies = db.trophies or {}
    db.claims = db.claims or { week = 0, count = 0, total = 0 }
    return db
end

function ns.InitCharacters()
    DeathNoteAccountDB = DeathNoteAccountDB or {}
    local account = DeathNoteAccountDB
    account.characters = account.characters or {}
    -- Versions up to 1.2 saved per character in DeathNoteDB. It is taken over once.
    local old = DeathNoteDB or {}
    ns.InitOptions(account, old)

    local name = ns.FullName(UnitName("player"))
    local id = UnitGUID("player") or name
    account.characters[id] = NewRecords(account.characters[id] or old)
    ns.db = account.characters[id]
    ns.db.character = name or ns.db.character
    ns.characters = account.characters
end

local function Alts()
    local list = {}
    for _, db in pairs(ns.characters) do
        if db ~= ns.db then list[#list + 1] = NewRecords(db) end
    end
    return list
end

-- Looks in your own note first, then in those of your other characters.
-- Returns record, key and the character's records if it is not yours.
function ns.FindHunted(guid, name)
    local key = ns.FindKey(ns.db.note, guid, name)
    if key then return ns.db.note[key], key end
    if not ns.opt.huntForAlts then return nil end
    for _, alt in ipairs(Alts()) do
        key = ns.FindKey(alt.note, guid, name)
        if key then return alt.note[key], key, alt end
    end
end

-- Crosses a killed player out of the notes of your other characters.
function ns.StrikeForAlts(guid, name)
    local struck
    if not ns.opt.huntForAlts then return nil end
    for _, alt in ipairs(Alts()) do
        local key = ns.FindKey(alt.note, guid, name)
        if key then
            local rec = alt.note[key]
            alt.note[key] = nil
            struck = struck or rec
            ns.AddAvenged(alt, rec, key, ns.db.character or "Your character")
            -- That character's friends hear about it the next time it logs in.
            ns.QueueStruck(alt, rec, key, ns.db.character or alt.character or "")
            ns.Say("Kills", ("|cff40ff40%s was also crossed out for %s.|r"):format(
                ns.Describe(rec), alt.character or "another character"))
        end
    end
    return struck
end

---------------------------------------------------------------------------
-- Combined view
---------------------------------------------------------------------------

local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = Copy(v) end
    return copy
end

local function AddCounts(into, from)
    for name, count in pairs(from or {}) do into[name] = (into[name] or 0) + count end
    return into
end

local function Latest(a, b) return math.max(a or 0, b or 0) end

local function MergeNote(into, from)
    if (from.lastKill or 0) > (into.lastKill or 0) then
        into.lastKill, into.zone, into.level = from.lastKill, from.zone, from.level or into.level
    end
    into.kills = (into.kills or 0) + (from.kills or 0)
    into.firstKill = into.firstKill and from.firstKill and math.min(into.firstKill, from.firstKill)
        or into.firstKill or from.firstKill
    into.campKills = from.campKills and math.max(from.campKills, into.campKills or 0) or into.campKills
    if from.levelGap and (from.levelGap < 0 or not into.levelGap
        or (into.levelGap >= 0 and from.levelGap > into.levelGap)) then
        into.levelGap = from.levelGap
    end
    for id, bounty in pairs(from.bounties or {}) do
        into.bounties = into.bounties or {}
        into.bounties[id] = into.bounties[id] or Copy(bounty)
    end
end

local STAT_FIELDS = { "worldKills", "worldAssists", "worldDeaths", "pvpKills", "pvpAssists", "pvpDeaths" }
ns.STAT_FIELDS = STAT_FIELDS

local function MergeStats(into, from)
    for _, field in ipairs(STAT_FIELDS) do into[field] = (into[field] or 0) + (from[field] or 0) end
    into.zones = AddCounts(into.zones or {}, from.zones)
    into.spells = AddCounts(into.spells or {}, from.spells)
    into.last = Latest(into.last, from.last)
end

local function MergeDeaths(into, from)
    if (from.last or 0) > (into.last or 0) then into.last, into.zone = from.last, from.zone end
    into.deaths = into.deaths + from.deaths
end

local function MergeAll(into, from, merge)
    for key, rec in pairs(from) do
        if into[key] then merge(into[key], rec) else into[key] = Copy(rec) end
    end
end

-- The records the window shows: this character, or all of them added up.
function ns.View()
    if not ns.viewAll then return ns.db end
    local view = NewRecords({})
    local alts = Alts()
    table.insert(alts, 1, ns.db)
    for _, db in ipairs(alts) do
        MergeAll(view.note, db.note, MergeNote)
        MergeAll(view.stats, db.stats, MergeStats)
        MergeAll(view.creatures, db.creatures, MergeDeaths)
        MergeAll(view.instances, db.instances, MergeDeaths)
        AddCounts(view.unidentified, db.unidentified)
        for _, entry in ipairs(db.avenged) do view.avenged[#view.avenged + 1] = entry end
    end
    table.sort(view.avenged, function(a, b) return a.time > b.time end)
    return view
end
