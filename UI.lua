-- DeathNote window (/dn): Death Note, Statistics, Avenged, NPCs and Friends tabs.
local _, ns = ...

local ROWS, ROW_HEIGHT, WIDTH = 16, 20, 900

local function When(t) return t and date("%Y-%m-%d %H:%M", t) or "-" end

local function Sorted(tbl, score, build)
    local list = {}
    for key, rec in pairs(tbl) do list[#list + 1] = { key = key, rec = rec, score = score(rec) } end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    local rows = {}
    for i, item in ipairs(list) do rows[i] = build(item.rec, item.key) end
    return rows
end

-- For rows that open a rivalry card.
local function Person(key, rec)
    return { guid = key and key:find("^Player%-") and key or nil, name = rec.name, class = rec.class, level = rec.level }
end

-- Each tab: columns { title, width }, and Rows() giving one list of texts per row.
-- A row with a person opens that player's rivalry card when clicked.
local TABS = {
    {
        title = "Death Note",
        empty = "The DeathNote is empty. Nobody has killed you in the open world yet.",
        columns = { { "First name", 105 }, { "Last name", 105 }, { "Level", 45 }, { "Kills", 45 },
            { "Last kill", 120 }, { "Ganked you", 140 }, { "Zone", 95 },
            { "Bounty for", 105 }, { "Title", 90 } },
        Rows = function()
            return Sorted(ns.db.note, function(r)
                local latest = r.lastKill or 0
                for _, bounty in pairs(r.bounties or {}) do latest = math.max(latest, bounty.time) end
                return latest
            end, function(r, key)
                local title = key == ns.db.mostWanted and "|cffffd100Most wanted|r" or ns.Title(r) or "-"
                local first, last = ns.SplitName(r.name)
                local gank, bounty = ns.GankText(r), ns.BountyText(r)
                return { first, last, ns.LevelText(r.level), r.kills or 0, When(r.lastKill),
                    gank and ("|cffff4040" .. gank .. "|r") or "No", r.zone or "-",
                    bounty and ("|cffffd100" .. bounty .. "|r") or "-",
                    title, person = Person(key, r) }
            end)
        end,
    },
    {
        title = "Statistics",
        empty = "No player kills or deaths recorded yet.",
        columns = { { "Player", 190 }, { "World kills", 90 }, { "World deaths", 90 },
            { "BG/arena kills", 100 }, { "BG/arena deaths", 105 }, { "Last", 120 } },
        Rows = function()
            local total = { worldKills = 0, worldDeaths = 0,
                pvpKills = ns.db.unidentified.kills, pvpDeaths = ns.db.unidentified.deaths }
            local rows = Sorted(ns.db.stats, function(r)
                return r.worldKills + r.worldDeaths + r.pvpKills + r.pvpDeaths
            end, function(r, key)
                for field in pairs(total) do total[field] = total[field] + r[field] end
                return { ns.Describe(r), r.worldKills, r.worldDeaths, r.pvpKills, r.pvpDeaths, When(r.last),
                    person = Person(key, r) }
            end)
            local hidden = ns.db.unidentified
            if hidden.kills + hidden.deaths > 0 then
                rows[#rows + 1] = { "|cff999999Names hidden by the game|r", 0, 0, hidden.kills, hidden.deaths, "-" }
            end
            if #rows > 0 then
                table.insert(rows, 1, { "|cffffd100Total|r", total.worldKills, total.worldDeaths,
                    total.pvpKills, total.pvpDeaths, "" })
            end
            return rows
        end,
    },
    {
        title = "Avenged",
        empty = "Nobody has been crossed out yet. Go get them.",
        columns = { { "Player", 190 }, { "Level", 50 }, { "Killed you", 70 }, { "Crossed out", 125 },
            { "Revenge took", 95 }, { "Killed by", 110 }, { "Zone", 110 }, { "Bounty for", 100 } },
        Rows = function()
            local rows = {}
            for i, r in ipairs(ns.db.avenged) do -- newest first
                rows[i] = { ns.Describe(r), ns.LevelText(r.level), r.kills, When(r.time),
                    r.since and ns.Duration(r.time - r.since) or "-", r.by, r.zone or "-", r.bounty or "-",
                    person = Person(r.key, r) }
            end
            return rows
        end,
    },
    {
        title = "NPCs",
        empty = "No deaths to creatures or in instances recorded yet.",
        columns = { { "Name", 250 }, { "Deaths", 70 }, { "Last death", 140 }, { "Zone", 180 },
            { "Award", 180 } },
        Rows = function()
            local rows = {}
            local function Section(title, tbl, award)
                if not next(tbl) then return end
                rows[#rows + 1] = { "|cffffd100" .. title .. "|r", "", "", "", "" }
                for _, row in ipairs(Sorted(tbl, function(r) return r.deaths end, function(r, name)
                    return { name, r.deaths, When(r.last), r.zone or "",
                        (award(r.deaths)) or "" }
                end)) do rows[#rows + 1] = row end
            end
            Section("Instances", ns.db.instances, ns.InstanceAward)
            Section("Creatures", ns.db.creatures, ns.CreatureAward)
            return rows
        end,
    },
    {
        title = "Friends",
        empty = "No linked friends. Target a friend and click Link target, or type /dn link First Last.",
        columns = { { "Bounty hunter", 200 }, { "Status", 150 }, { "Open bounties", 100 },
            { "Avenged this week", 130 }, { "Avenged in total", 120 }, { "Title", 150 } },
        Rows = function()
            if not next(ns.db.links) then return {} end
            local hunters = { { name = "You", status = "-", open = "-", week = ns.WeekScore(ns.db.claims),
                total = ns.db.claims.total } }
            for id, link in pairs(ns.db.links) do
                local open = 0
                for _, rec in pairs(ns.db.note) do
                    if rec.bounties and rec.bounties[id] then open = open + 1 end
                end
                hunters[#hunters + 1] = { name = link.name, open = open,
                    status = link.status == "linked" and "|cff40ff40Linked|r" or "Waiting for answer",
                    week = ns.WeekScore(link.claims), total = link.claims and link.claims.total or 0 }
            end
            table.sort(hunters, function(a, b)
                if a.week ~= b.week then return a.week > b.week end
                if a.total ~= b.total then return a.total > b.total end
                return a.name < b.name
            end)
            local rows = {}
            for i, h in ipairs(hunters) do
                local top = h.week > 0 and h.week == hunters[1].week
                rows[i] = { h.name, h.status, h.open, h.week, h.total,
                    top and "|cffffd100Top Bounty Hunter|r" or "" }
            end
            return rows
        end,
    },
}
local FRIENDS_TAB = #TABS

local window
local current = 1

local function MakeCells(parent, font)
    local cells = {}
    for i = 1, 9 do
        local cell = parent:CreateFontString(nil, "ARTWORK", font)
        cell:SetJustifyH("LEFT")
        cell:SetWordWrap(false)
        cell:SetHeight(ROW_HEIGHT)
        cells[i] = cell
    end
    return cells
end

local function LayoutCells(parent, cells, columns)
    local x = 0
    for i, cell in ipairs(cells) do
        local column = columns[i]
        cell:SetShown(column ~= nil)
        if column then
            cell:ClearAllPoints()
            cell:SetPoint("LEFT", parent, "LEFT", x, 0)
            cell:SetWidth(column[2] - 6)
            x = x + column[2]
        end
    end
end

local function Update()
    local tab = TABS[current]
    local data = tab.Rows()
    FauxScrollFrame_Update(window.scroll, #data, ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(window.scroll)
    for i, row in ipairs(window.rows) do
        local values = data[i + offset]
        row:SetShown(values ~= nil)
        row.person = values and values.person
        if values then
            for c = 1, #tab.columns do row.cells[c]:SetText(tostring(values[c])) end
        end
    end
    window.empty:SetShown(#data == 0)
    window.empty:SetText(tab.empty)
    window.linkButton:SetShown(current == FRIENDS_TAB)
end

local function SelectTab(index)
    current = index
    local columns = TABS[index].columns
    for i, button in ipairs(window.tabs) do button:SetEnabled(i ~= index) end
    LayoutCells(window.header, window.header.cells, columns)
    for i, column in ipairs(columns) do window.header.cells[i]:SetText(column[1]) end
    for _, row in ipairs(window.rows) do LayoutCells(row, row.cells, columns) end
    FauxScrollFrame_SetOffset(window.scroll, 0)
    window.scroll:SetVerticalScroll(0)
    Update()
end

function ns.PaintFrame(frame)
    local border = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    border:SetAllPoints()
    border:SetColorTexture(0.45, 0.05, 0.08, 1)
    local background = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetPoint("TOPLEFT", 1, -1)
    background:SetPoint("BOTTOMRIGHT", -1, 1)
    background:SetColorTexture(0.05, 0.05, 0.06, 0.96)
end

local function CreateWindow()
    window = CreateFrame("Frame", "DeathNoteFrame", UIParent)
    window:Hide()
    window:SetSize(WIDTH, 80 + (ROWS + 1) * ROW_HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, "DeathNoteFrame") -- close with Escape

    ns.PaintFrame(window)

    local title = window:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("DeathNote")
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    window.tabs = {}
    for i, tab in ipairs(TABS) do
        local button = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
        button:SetSize(110, 22)
        button:SetPoint("TOPLEFT", 130 + (i - 1) * 116, -9)
        button:SetText(tab.title)
        button:SetScript("OnClick", function() SelectTab(i) end)
        window.tabs[i] = button
    end

    window.linkButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    window.linkButton:SetSize(110, 22)
    window.linkButton:SetPoint("TOPRIGHT", -40, -9)
    window.linkButton:SetText("Link target")
    window.linkButton:SetScript("OnClick", function() ns.LinkFriend("") end)

    window.header = CreateFrame("Frame", nil, window)
    window.header:SetPoint("TOPLEFT", 14, -40)
    window.header:SetSize(WIDTH - 50, ROW_HEIGHT)
    window.header.cells = MakeCells(window.header, "GameFontNormalSmall")

    window.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, window)
        row:SetSize(WIDTH - 50, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 14, -40 - i * ROW_HEIGHT)
        if i % 2 == 1 then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints()
            stripe:SetColorTexture(1, 1, 1, 0.04)
        end
        row.cells = MakeCells(row, "GameFontHighlightSmall")
        local glow = row:CreateTexture(nil, "BORDER")
        glow:SetAllPoints()
        glow:SetColorTexture(0.8, 0.1, 0.15, 0.25)
        glow:Hide()
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self) glow:SetShown(self.person ~= nil) end)
        row:SetScript("OnLeave", function() glow:Hide() end)
        row:SetScript("OnMouseUp", function(self) if self.person then ns.ShowCard(self.person) end end)
        window.rows[i] = row
    end

    window.scroll = CreateFrame("ScrollFrame", "DeathNoteScrollFrame", window, "FauxScrollFrameTemplate")
    window.scroll:SetPoint("TOPLEFT", 14, -40 - ROW_HEIGHT)
    window.scroll:SetSize(WIDTH - 50, ROWS * ROW_HEIGHT)
    window.scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, Update)
    end)

    -- Clicks go to the rows, the mouse wheel to the scroll frame behind them.
    for _, row in ipairs(window.rows) do row:SetFrameLevel(window.scroll:GetFrameLevel() + 2) end

    window.empty = window:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    window.empty:SetPoint("CENTER")

    SelectTab(1)
end

function ns.RefreshUI()
    if window and window:IsShown() then Update() end
    ns.RefreshCard()
end

function DeathNote_Toggle()
    if not window then CreateWindow() end
    window:SetShown(not window:IsShown())
    ns.RefreshUI()
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function SetNumber(field, value, label)
    value = tonumber(value)
    if value and value >= 1 then ns.db[field] = math.floor(value) end
    ns.Print(label:format(ns.db[field]))
end

SLASH_DEATHNOTE1, SLASH_DEATHNOTE2 = "/dn", "/deathnote"
SlashCmdList.DEATHNOTE = function(input)
    local command, rest = input:match("^(%S*)%s*(.-)%s*$")
    command = command:lower()
    if command == "" then
        DeathNote_Toggle()
    elseif command == "add" then
        local who = ns.ReadUnit("target")
        if not who or not (who.guid or who.name) then return ns.Print("Target a player first.") end
        if not ns.FindKey(ns.db.note, who.guid, who.name) then
            local key = who.guid or ("name:" .. who.name)
            ns.db.note[key] = { name = who.name, class = who.class, level = who.level, kills = 0, manual = true }
            ns.WatchAdded(key)
        end
        ns.Print((who.name or "Target") .. " is in the DeathNote.")
        ns.Changed()
    elseif command == "remove" then
        for key, rec in pairs(ns.db.note) do
            if rec.name and rec.name:lower() == rest:lower() then
                ns.db.note[key] = nil
                ns.WatchRemoved(key)
                ns.ShareStruck(rec, key)
                ns.Print(rec.name .. " was removed from the DeathNote.")
                return ns.Changed()
            end
        end
        ns.Print("No such name in the DeathNote. Use: /dn remove First Last")
    elseif command == "note" then
        ns.WordsCommand(rest)
    elseif command == "sound" then
        ns.ToggleSound()
    elseif command == "link" then
        ns.LinkFriend(rest)
    elseif command == "unlink" then
        ns.UnlinkFriend(rest)
    elseif command == "minimap" then
        ns.ToggleMinimap()
    elseif command == "gankkills" then
        SetNumber("gankKills", rest, "Ganker after %d kills in one day.")
    elseif command == "ganklevels" then
        SetNumber("gankLevels", rest, "Ganker when %d or more levels above you.")
    elseif command == "recap" then
        ns.DumpRecap()
    else
        ns.Print("/dn - open window | /dn add - add your target | /dn remove First Last | "
            .. "/dn note Text - last words for your target or last killer | /dn sound | "
            .. "/dn link First Last | /dn unlink First Last | /dn minimap - show or hide the button | "
            .. "/dn gankkills N | /dn ganklevels N | /dn recap - show raw death data")
    end
end
