-- Rivalry card: click a player in the window to see your whole history with them.
local _, ns = ...

local card, current

local function Favourite(counts)
    local best
    for name, count in pairs(counts or {}) do
        if not best or count > counts[best] or (count == counts[best] and name < best) then best = name end
    end
    return best and ("%s (%dx)"):format(best, counts[best]) or "-"
end

function ns.Duration(seconds)
    if seconds < 3600 then return math.max(1, math.floor(seconds / 60)) .. " min" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. " h" end
    return math.floor(seconds / 86400) .. " days"
end

local function Lines(who)
    local view = ns.View()
    local statsKey = ns.FindKey(view.stats, who.guid, who.name)
    local stats = statsKey and view.stats[statsKey] or {}
    local noteKey = ns.FindKey(view.note, who.guid, who.name)
    local note = noteKey and view.note[noteKey]

    local avenged, last = 0, nil
    for _, entry in ipairs(view.avenged) do -- newest first
        if entry.key == who.guid or (entry.name and entry.name == who.name) then
            avenged = avenged + 1
            last = last or entry
        end
    end

    local kills = (stats.worldKills or 0) + (stats.pvpKills or 0)
    local deaths = (stats.worldDeaths or 0) + (stats.pvpDeaths or 0)
    local verdict = kills == deaths and "Even" or kills > deaths and "You are ahead" or "They are ahead"
    local lines = {
        ("Score: |cff40ff40%d|r - |cffff4040%d|r   (%s)"):format(kills, deaths, verdict),
        ("World: %d - %d     BG/arena: %d - %d"):format(stats.worldKills or 0, stats.worldDeaths or 0,
            stats.pvpKills or 0, stats.pvpDeaths or 0),
        ("Assists: %d"):format((stats.worldAssists or 0) + (stats.pvpAssists or 0)),
        "Usually kills you in: " .. Favourite(stats.zones),
        "Usually kills you with: " .. Favourite(stats.spells),
        ("Crossed out: %d time(s)%s"):format(avenged, last and (", last on " .. date("%Y-%m-%d", last.time)) or ""),
    }
    if note then
        local title, gank, bounty = ns.Title(note), ns.GankText(note), ns.BountyText(note)
        lines[#lines + 1] = "|cffff4040In " .. (ns.viewAll and "a" or "your") .. " DeathNote|r" .. (title and (" as " .. title) or "")
            .. (ns.db.mostWanted == noteKey and " |cffffd100(MOST WANTED)|r" or "")
        if gank then lines[#lines + 1] = "Ganked you: " .. gank end
        if bounty then lines[#lines + 1] = "|cffffd100Bounty for: " .. bounty .. "|r" end
    end
    return lines, stats, note, noteKey
end

local function Fill()
    local lines, stats, note, noteKey = Lines(current)
    local level = (note and note.level) or stats.level or current.level
    card.title:SetText(ns.Describe({ name = current.name, class = current.class or stats.class }))
    card.level:SetText("Level " .. ns.LevelText(level))
    card.body:SetText(table.concat(lines, "\n"))
    card.noteKey = noteKey
    -- Last words belong to this character's own note.
    local own = noteKey ~= nil and ns.db.note[noteKey] ~= nil
    card.wordsLabel:SetShown(own)
    card.words:SetShown(own)
    card.save:SetShown(own)
end

local function SaveWords()
    card.words:ClearFocus()
    ns.SetWords(card.noteKey, card.words:GetText())
end

local function CreateCard()
    card = CreateFrame("Frame", "DeathNoteCard", UIParent)
    card:Hide()
    card:SetSize(400, 310)
    card:SetPoint("CENTER")
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetMovable(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    tinsert(UISpecialFrames, "DeathNoteCard")
    ns.PaintFrame(card)

    card.title = card:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    card.title:SetPoint("TOPLEFT", 16, -14)
    card.level = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.level:SetPoint("TOPLEFT", 16, -36)
    card.body = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.body:SetPoint("TOPLEFT", 16, -58)
    card.body:SetWidth(368)
    card.body:SetJustifyH("LEFT")
    card.body:SetSpacing(6)
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    card.wordsLabel = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    card.wordsLabel:SetPoint("BOTTOMLEFT", 16, 42)
    card.wordsLabel:SetText("Last words (shown when they are nearby)")
    card.words = CreateFrame("EditBox", nil, card, "InputBoxTemplate")
    card.words:SetSize(280, 22)
    card.words:SetPoint("BOTTOMLEFT", 22, 14)
    card.words:SetAutoFocus(false)
    card.words:SetMaxLetters(120)
    card.words:SetScript("OnEnterPressed", SaveWords)
    card.words:SetScript("OnEscapePressed", card.words.ClearFocus)
    card.save = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
    card.save:SetSize(70, 22)
    card.save:SetPoint("BOTTOMRIGHT", -14, 14)
    card.save:SetText("Save")
    card.save:SetScript("OnClick", SaveWords)
end

-- who: { guid, name, class, level }
function ns.ShowCard(who)
    if not who.name then return end
    if not card then CreateCard() end
    current = who
    Fill()
    local note = card.noteKey and ns.db.note[card.noteKey]
    card.words:SetText(note and note.words or "")
    card:Show()
end

function ns.RefreshCard()
    if card and card:IsShown() then Fill() end
end
