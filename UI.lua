-- DeathNote window (/dn): one tab per list.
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
-- Rows are sorted by the text shown, unless row.sort holds a better value for that column.
-- row.pinned rows stay on top of their row.group; a pinned total is hidden while searching.
local TABS = {
    {
        title = "Death Note",
        empty = "The DeathNote is empty. Nobody has killed you in the open world yet.",
        columns = { { "First name", 105 }, { "Last name", 105 }, { "Level", 45 }, { "Kills", 45 },
            { "Last kill", 120 }, { "Ganked you", 140 }, { "Zone", 95 },
            { "Bounty for", 105 }, { "Title", 90 } },
        Rows = function()
            local view = ns.View()
            return Sorted(view.note, function(r)
                local latest = r.lastKill or 0
                for _, bounty in pairs(r.bounties or {}) do latest = math.max(latest, bounty.time) end
                return latest
            end, function(r, key)
                local title = key == ns.db.mostWanted and "|cffffd100Most wanted|r" or ns.Title(r) or "-"
                local first, last = ns.SplitName(r.name)
                local level = r.level and (r.level < 0 and 999 or r.level) or 0
                local gank, bounty = ns.GankText(r), ns.BountyText(r)
                return { first, last, ns.LevelText(r.level), r.kills or 0, When(r.lastKill),
                    gank and ("|cffff4040" .. gank .. "|r") or "No", r.zone or "-",
                    bounty and ("|cffffd100" .. bounty .. "|r") or "-",
                    title, person = Person(key, r),
                    sort = { [3] = level, [6] = (r.campKills or 0) + (r.levelGap and math.abs(r.levelGap) or 0),
                        [9] = key == ns.db.mostWanted and 1e6 or r.kills or 0 } }
            end)
        end,
    },
    {
        title = "Statistics",
        empty = "No player kills or deaths recorded yet.",
        columns = { { "Player", 190 }, { "World kills", 85 }, { "World assists", 90 }, { "World deaths", 90 },
            { "BG kills", 75 }, { "BG assists", 80 }, { "BG deaths", 80 }, { "Last", 130 } },
        Rows = function()
            local view = ns.View()
            local hidden = view.unidentified
            local total = { worldKills = 0, worldAssists = 0, worldDeaths = 0,
                pvpKills = hidden.kills, pvpAssists = 0, pvpDeaths = hidden.deaths }
            local rows = Sorted(view.stats, function(r)
                local sum = 0
                for _, field in ipairs(ns.STAT_FIELDS) do sum = sum + (r[field] or 0) end
                return sum
            end, function(r, key)
                local row = { ns.Describe(r), person = Person(key, r) }
                for i, field in ipairs(ns.STAT_FIELDS) do
                    row[i + 1] = r[field] or 0
                    total[field] = total[field] + row[i + 1]
                end
                row[8] = When(r.last)
                return row
            end)
            if hidden.kills + hidden.deaths > 0 then
                rows[#rows + 1] = { "|cff999999Names hidden by the game|r", 0, 0, 0,
                    hidden.kills, 0, hidden.deaths, "-" }
            end
            if #rows > 0 then
                table.insert(rows, 1, { "|cffffd100Total|r", total.worldKills, total.worldAssists,
                    total.worldDeaths, total.pvpKills, total.pvpAssists, total.pvpDeaths, "",
                    pinned = true, total = true })
            end
            return rows
        end,
    },
    {
        title = "Classes",
        empty = "No player kills or deaths recorded yet.",
        columns = { { "Class", 150 }, { "Players", 80 }, { "Your kills", 100 }, { "Assists", 90 },
            { "Deaths to them", 120 }, { "Win rate", 90 }, { "Verdict", 200 } },
        Rows = function()
            local classes = {}
            for _, r in pairs(ns.View().stats) do
                local id = r.class or "?"
                local c = classes[id] or { players = 0, kills = 0, assists = 0, deaths = 0 }
                classes[id] = c
                c.players = c.players + 1
                c.kills = c.kills + (r.worldKills or 0) + (r.pvpKills or 0)
                c.assists = c.assists + (r.worldAssists or 0) + (r.pvpAssists or 0)
                c.deaths = c.deaths + (r.worldDeaths or 0) + (r.pvpDeaths or 0)
            end
            local mostKills, mostDeaths = 0, 0
            for _, c in pairs(classes) do
                mostKills, mostDeaths = math.max(mostKills, c.kills), math.max(mostDeaths, c.deaths)
            end
            return Sorted(classes, function(c) return c.kills + c.deaths end, function(c, id)
                local class = id ~= "?" and id or nil
                local fights = c.kills + c.deaths
                local rate = fights > 0 and math.floor(100 * c.kills / fights + 0.5) or -1
                local verdict = {}
                if c.deaths > 0 and c.deaths == mostDeaths then verdict[#verdict + 1] = "|cffff4040Kills you most|r" end
                if c.kills > 0 and c.kills == mostKills then verdict[#verdict + 1] = "|cff40ff40Favourite prey|r" end
                return { ns.Describe({ name = ns.ClassName(class) or "Unknown", class = class }), c.players,
                    c.kills, c.assists, c.deaths, rate >= 0 and (rate .. "%") or "-", table.concat(verdict, ", "),
                    sort = { [6] = rate } }
            end)
        end,
    },
    {
        title = "Avenged",
        empty = "Nobody has been crossed out yet. Go get them.",
        columns = { { "Player", 190 }, { "Level", 50 }, { "Killed you", 70 }, { "Crossed out", 125 },
            { "Revenge took", 95 }, { "Killed by", 110 }, { "Zone", 110 }, { "Bounty for", 100 } },
        Rows = function()
            local rows = {}
            for i, r in ipairs(ns.View().avenged) do -- newest first
                rows[i] = { ns.Describe(r), ns.LevelText(r.level), r.kills, When(r.time),
                    r.since and ns.Duration(r.time - r.since) or "-", r.by, r.zone or "-", r.bounty or "-",
                    person = Person(r.key, r),
                    sort = { [2] = r.level and (r.level < 0 and 999 or r.level) or 0,
                        [5] = r.since and r.time - r.since or -1 } }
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
            local rows, group, view = {}, 0, ns.View()
            local function Section(title, tbl, award)
                group = group + 1
                if not next(tbl) then return end
                rows[#rows + 1] = { "|cffffd100" .. title .. "|r", "", "", "", "", pinned = true, group = group }
                for _, row in ipairs(Sorted(tbl, function(r) return r.deaths end, function(r, name)
                    return { name, r.deaths, When(r.last), r.zone or "",
                        (award(r.deaths)) or "", group = group }
                end)) do rows[#rows + 1] = row end
            end
            Section("Instances", view.instances, ns.InstanceAward)
            Section("Creatures", view.creatures, ns.CreatureAward)
            return rows
        end,
    },
    {
        title = "Trophies",
        own = true, -- always about this character
        empty = "",
        columns = { { "Achievement", 190 }, { "How", 340 }, { "Progress", 100 }, { "Earned", 150 } },
        Rows = function()
            local rows = {}
            for i, trophy in ipairs(ns.TROPHIES) do
                local earned = ns.db.trophies[trophy.id]
                local count = trophy.goal and math.min(trophy.goal, trophy.progress(ns.db)) or earned and 1 or 0
                local goal = trophy.goal or 1
                rows[i] = { (earned and "|cffffd100" or "|cff999999") .. trophy.name .. "|r", trophy.text,
                    earned and "Done" or (count .. " / " .. goal), When(earned),
                    sort = { [3] = earned and 1 or count / goal } }
            end
            return rows
        end,
    },
    {
        title = "Friends",
        own = true,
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

---------------------------------------------------------------------------
-- Search and sorting
---------------------------------------------------------------------------

local search = ""
local sorting = {} -- [tab index] = { column, descending }

local function Plain(value)
    return (tostring(value):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower())
end

local function SortValue(row, column)
    local value = row.sort and row.sort[column]
    if value == nil then value = row[column] end
    return type(value) == "number" and value or Plain(value)
end

local function Matches(row)
    for _, value in ipairs(row) do
        if Plain(value):find(search, 1, true) then return true end
    end
    -- First and last name are separate columns, but are typed as one.
    return row.person ~= nil and row.person.name ~= nil and Plain(row.person.name):find(search, 1, true) ~= nil
end

local function Filter(rows)
    if search == "" then return rows end
    local found, groups = {}, {}
    for _, row in ipairs(rows) do
        if not row.pinned and Matches(row) then groups[row.group or 1] = true end
    end
    for _, row in ipairs(rows) do
        if row.pinned then
            if not row.total and groups[row.group or 1] then found[#found + 1] = row end
        elseif Matches(row) then
            found[#found + 1] = row
        end
    end
    return found
end

local function SortRows(rows, order)
    if not order then return rows end
    local place = {}
    for i, row in ipairs(rows) do place[row] = i end
    table.sort(rows, function(a, b)
        local groupA, groupB = a.group or 1, b.group or 1
        if groupA ~= groupB then return groupA < groupB end
        if a.pinned ~= b.pinned then return a.pinned == true end
        local x, y = SortValue(a, order.column), SortValue(b, order.column)
        if type(x) ~= type(y) then -- a "-" among numbers counts as the lowest
            x, y = type(x) == "number" and 1 or 0, type(y) == "number" and 1 or 0
        end
        if x ~= y then
            if order.descending then return x > y end
            return x < y
        end
        return place[a] < place[b]
    end)
    return rows
end

local ARROW_DOWN = " |TInterface\\Buttons\\UI-SortArrow:8:8:0:0:16:16:0:9:0:16|t"
local ARROW_UP = " |TInterface\\Buttons\\UI-SortArrow:8:8:0:0:16:16:0:9:16:0|t"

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
    local data = SortRows(Filter(tab.Rows()), sorting[current])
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
    window.empty:SetText(search ~= "" and "Nothing found." or tab.empty)
    for i, column in ipairs(tab.columns) do
        local order = sorting[current]
        window.header.cells[i]:SetText(column[1]
            .. (order and order.column == i and (order.descending and ARROW_DOWN or ARROW_UP) or ""))
    end
    window.characters:SetText(ns.viewAll and "Show this character" or "Show all characters")
    window.characters:SetShown(not tab.own)
    window.update:SetShown(ns.UpdateAvailable() ~= nil)
    window.linkButton:SetShown(current == FRIENDS_TAB)
end

local function ScrollToTop()
    FauxScrollFrame_SetOffset(window.scroll, 0)
    window.scroll:SetVerticalScroll(0)
end

-- First click: names from A to Z, numbers and dates from the highest. Second click: reversed.
local function SortBy(column)
    local order = sorting[current]
    if order and order.column == column then
        order.descending = not order.descending
    else
        local descending = false
        for _, row in ipairs(TABS[current].Rows()) do
            local value = SortValue(row, column)
            if not row.pinned and value ~= "-" then
                descending = type(value) == "number" or value:find("^%d%d%d%d%-") ~= nil
                break
            end
        end
        sorting[current] = { column = column, descending = descending }
    end
    ScrollToTop()
    Update()
end

local function SelectTab(index)
    current = index
    local columns = TABS[index].columns
    for i, button in ipairs(window.tabs) do button:SetEnabled(i ~= index) end
    LayoutCells(window.header, window.header.cells, columns)
    for i, button in ipairs(window.header.buttons) do
        button:SetShown(columns[i] ~= nil)
        if columns[i] then button:SetAllPoints(window.header.cells[i]) end
    end
    for _, row in ipairs(window.rows) do LayoutCells(row, row.cells, columns) end
    ScrollToTop()
    Update()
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
        button:SetSize(96, 22)
        button:SetPoint("TOPLEFT", 126 + (i - 1) * 100, -9)
        button:SetText(tab.title)
        button:SetScript("OnClick", function() SelectTab(i) end)
        window.tabs[i] = button
    end

    window.linkButton = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    window.linkButton:SetSize(110, 22)
    window.linkButton:SetPoint("BOTTOM", 0, 8)
    window.linkButton:SetText("Link target")
    window.linkButton:SetScript("OnClick", function() ns.LinkFriend("") end)

    window.header = CreateFrame("Frame", nil, window)
    window.header:SetPoint("TOPLEFT", 14, -40)
    window.header:SetSize(WIDTH - 50, ROW_HEIGHT)
    window.header.cells = MakeCells(window.header, "GameFontNormalSmall")
    window.header.buttons = {}
    for i = 1, #window.header.cells do
        local button = CreateFrame("Button", nil, window.header)
        button:SetScript("OnClick", function() SortBy(i) end)
        window.header.buttons[i] = button
    end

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

    local label = window:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("BOTTOMLEFT", 14, 14)
    label:SetText("Search")
    window.search = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
    window.search:SetSize(200, 22)
    window.search:SetPoint("BOTTOMLEFT", 66, 8)
    window.search:SetAutoFocus(false)
    window.search:SetMaxLetters(40)
    window.search:SetScript("OnTextChanged", function(self)
        search = (self:GetText() or ""):lower():match("^%s*(.-)%s*$")
        ScrollToTop()
        Update()
    end)
    window.search:SetScript("OnEnterPressed", window.search.ClearFocus)
    window.search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)

    window.characters = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    window.characters:SetSize(160, 22)
    window.characters:SetPoint("BOTTOM", 0, 8)
    window.characters:SetScript("OnClick", function()
        ns.viewAll = not ns.viewAll
        ScrollToTop()
        ns.RefreshUI()
    end)

    window.update = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    window.update:SetSize(76, 22)
    window.update:SetPoint("BOTTOMLEFT", 280, 8)
    window.update:SetText("Update!")
    window.update:SetScript("OnClick", function() ns.ShowUpdate() end)

    local options = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    options:SetSize(90, 22)
    options:SetPoint("BOTTOMRIGHT", -14, 8)
    options:SetText("Options")
    options:SetScript("OnClick", function() ns.OpenOptions() end)
    local recap = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    recap:SetSize(90, 22)
    recap:SetPoint("BOTTOMRIGHT", -110, 8)
    recap:SetText("This week")
    recap:SetScript("OnClick", function() ns.ShowRecap() end)
    local backup = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    backup:SetSize(80, 22)
    backup:SetPoint("BOTTOMRIGHT", -206, 8)
    backup:SetText("Backup")
    backup:SetScript("OnClick", function() ns.ShowBackup() end)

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
    if value and value >= 1 then ns.opt[field] = math.floor(value) end
    ns.Print(label:format(ns.opt[field]))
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
    elseif command == "options" then
        ns.OpenOptions()
    elseif command == "update" then
        ns.ShowUpdate()
    elseif command == "poster" then
        ns.PosterCommand()
    elseif command == "week" then
        ns.ShowRecap()
    elseif command == "backup" then
        ns.ShowBackup()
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
        ns.Print("/dn - open window | /dn options | /dn week | /dn poster | /dn backup | /dn update | /dn add - add your target | /dn remove First Last | "
            .. "/dn note Text - last words for your target or last killer | /dn sound | "
            .. "/dn link First Last | /dn unlink First Last | /dn minimap - show or hide the button | "
            .. "/dn gankkills N | /dn ganklevels N | /dn recap - show raw death data")
    end
end
