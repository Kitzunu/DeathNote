-- Export all characters as text, and import such a text again.
-- An import may come from anywhere: it is only read as data, and every field is
-- checked against SHAPE. Anything unknown or of the wrong type is dropped.
local _, ns = ...

local HEADER = "DEATHNOTE1:"

---------------------------------------------------------------------------
-- What records look like
---------------------------------------------------------------------------

local function Number(v)
    if type(v) == "number" and v == v and math.abs(v) < 1e12 then return v end
end

local function Text(v)
    if type(v) ~= "string" then return nil end
    v = v:gsub("[|%c]", ""):sub(1, 200)
    return v ~= "" and v or nil
end

local function Flag(v)
    if type(v) == "boolean" then return v end
end

local function Class(v)
    return type(v) == "string" and v:match("^%u+$") or nil
end

local function Map(key, value)
    return function(v)
        if type(v) ~= "table" then return nil end
        local out = {}
        for k, item in pairs(v) do
            k, item = key(k), value(item)
            if k ~= nil and item ~= nil then out[k] = item end
        end
        return out
    end
end

local function List(value)
    return function(v)
        if type(v) ~= "table" then return nil end
        local out = {}
        for _, item in ipairs(v) do out[#out + 1] = value(item) end
        return out
    end
end

-- required: fields without which the record is useless and dropped.
local function Record(fields, required)
    return function(v)
        if type(v) ~= "table" then return nil end
        local out = {}
        for name, check in pairs(fields) do out[name] = check(v[name]) end
        for _, name in ipairs(required or {}) do
            if out[name] == nil then return nil end
        end
        return out
    end
end

local Counts = Map(Text, Number)
local Deaths = Map(Text, Record({ deaths = Number, last = Number, zone = Text }, { "deaths" }))
local Bounties = Map(Text, Record({ name = Text, kills = Number, time = Number }, { "name", "kills", "time" }))
local Claims = Record({ week = Number, count = Number, total = Number }, { "week", "count", "total" })

local CHARACTER = Record({
    character = Text,
    note = Map(Text, Record({
        name = Text, class = Class, level = Number, kills = Number, dayKills = Number, day = Text,
        lastKill = Number, firstKill = Number, zone = Text, campKills = Number, levelGap = Number,
        bounties = Bounties, shared = Flag, manual = Flag, words = Text,
    })),
    stats = Map(Text, Record({
        name = Text, class = Class, level = Number, last = Number, unanswered = Number,
        worldKills = Number, worldAssists = Number, worldDeaths = Number,
        pvpKills = Number, pvpAssists = Number, pvpDeaths = Number, zones = Counts, spells = Counts,
    })),
    creatures = Deaths, instances = Deaths,
    unidentified = Record({ kills = Number, deaths = Number }, { "kills", "deaths" }),
    links = Map(Text, Record({
        name = Text, claims = Claims, seen = Counts,
        status = function(v) return (v == "linked" or v == "asked") and v or nil end,
    }, { "name", "status", "seen" })),
    avenged = List(Record({
        key = Text, name = Text, class = Class, level = Number, kills = Number, since = Number,
        time = Number, by = Text, zone = Text, bounty = Text,
    }, { "time", "kills", "by" })),
    weeks = Map(Number, Record({
        kills = Number, assists = Number, deaths = Number, npcDeaths = Number, crossed = Number, claims = Number,
        killers = Counts, victims = Counts,
    }, { "killers", "victims" })),
    trophies = Counts,
    claims = Claims, streak = Number, bestStreak = Number, seq = Number, lastRecap = Number,
    mostWanted = Text, recapSeen = Number,
})

---------------------------------------------------------------------------
-- Text in and out
---------------------------------------------------------------------------

-- Running it through CHARACTER also makes the copy, and leaves out unsent news.
function ns.ExportText()
    local data = { characters = {}, options = ns.opt }
    for id, db in pairs(ns.characters) do data.characters[id] = CHARACTER(db) end
    local util = C_EncodingUtil
    return HEADER .. util.EncodeBase64(util.CompressString(util.SerializeCBOR(data)))
end

-- Returns { characters, options }, or nil when the text is not a backup.
function ns.ReadBackup(text)
    text = text:gsub("%s", "")
    if text:sub(1, #HEADER) ~= HEADER then return nil end
    local util = C_EncodingUtil
    local ok, data = pcall(function()
        return util.DeserializeCBOR(util.DecompressString(util.DecodeBase64(text:sub(#HEADER + 1))))
    end)
    if not ok or type(data) ~= "table" then return nil end
    local characters = Map(Text, CHARACTER)(data.characters)
    if not characters or not next(characters) then return nil end
    return { characters = characters, options = type(data.options) == "table" and data.options or {} }
end

function ns.ApplyBackup(backup)
    for id, db in pairs(backup.characters) do ns.characters[id] = db end
    for key, value in pairs(ns.opt) do
        local new = backup.options[key]
        if type(new) == type(value) and (type(new) ~= "number" or Number(new)) then ns.opt[key] = new end
    end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

StaticPopupDialogs["DEATHNOTE_IMPORT"] = {
    text = "Import DeathNote records for:\n%s\n\nThis replaces the records of these characters and your options. It cannot be undone.",
    button1 = ACCEPT,
    button2 = CANCEL,
    OnAccept = function(_, backup)
        ns.ApplyBackup(backup)
        ReloadUI()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local panel

local function Import()
    local backup = ns.ReadBackup(panel.text:GetText() or "")
    if not backup then return ns.Print("That is not a DeathNote backup, or part of it is missing.") end
    local names = {}
    for _, db in pairs(backup.characters) do names[#names + 1] = db.character or "Unknown character" end
    table.sort(names)
    StaticPopup_Show("DEATHNOTE_IMPORT", table.concat(names, ", "), nil, backup)
end

local function CreateBackupPanel()
    panel = ns.CreatePanel("DeathNoteBackup", 520, 360)
    ns.PaintFrame(panel)
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("Backup")
    local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 16, -38)
    help:SetWidth(480)
    help:SetJustifyH("LEFT")
    help:SetText("Export: press Export, then Ctrl+C, and keep the text in a file.\n"
        .. "Import: paste a saved text here with Ctrl+V and press Import.")

    local scroll = CreateFrame("ScrollFrame", "DeathNoteBackupScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -74)
    scroll:SetPoint("BOTTOMRIGHT", -36, 46)
    panel.text = CreateFrame("EditBox", nil, scroll)
    panel.text:SetMultiLine(true)
    panel.text:SetAutoFocus(false)
    panel.text:SetMaxLetters(0)
    panel.text:SetFontObject("GameFontHighlightSmall")
    panel.text:SetWidth(460)
    panel.text:SetScript("OnEscapePressed", panel.text.ClearFocus)
    scroll:SetScrollChild(panel.text)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseUp", function() panel.text:SetFocus() end)

    local function Button(label, x, onClick)
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(100, 22)
        button:SetPoint("BOTTOMLEFT", x, 14)
        button:SetText(label)
        button:SetScript("OnClick", onClick)
    end
    Button("Export", 16, function()
        panel.text:SetText(ns.ExportText())
        panel.text:SetFocus()
        panel.text:HighlightText()
    end)
    Button("Import", 122, Import)
    Button("Clear", 228, function() panel.text:SetText("") end)
end

function ns.ShowBackup()
    if not C_EncodingUtil then return ns.Print("This version of the game cannot make backups.") end
    if not panel then CreateBackupPanel() end
    panel:Show()
end
