-- Wanted poster: made for screenshots.
local _, ns = ...

local INK = { 0.20, 0.11, 0.05 }
local BLOOD = { 0.55, 0.05, 0.05 }

local poster

local function Text(font, y, color, width)
    local text = poster:CreateFontString(nil, "ARTWORK", font)
    text:SetPoint("TOP", 0, y)
    text:SetWidth(width or 290)
    text:SetTextColor(unpack(color))
    text:SetShadowOffset(0, 0)
    return text
end

local function Fill(layer, inset, r, g, b)
    local texture = poster:CreateTexture(nil, "BACKGROUND", nil, layer)
    texture:SetPoint("TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", -inset, inset)
    texture:SetColorTexture(r, g, b, 1)
end

local function CreatePoster()
    poster = ns.CreatePanel("DeathNotePoster", 340, 470)
    Fill(0, 0, 0.23, 0.14, 0.07)   -- wood
    Fill(1, 8, 0.80, 0.69, 0.48)   -- burnt edge
    Fill(2, 12, 0.90, 0.81, 0.62)  -- paper

    Text("GameFontNormalHuge", -30, BLOOD):SetText("W A N T E D")
    Text("GameFontNormal", -58, INK):SetText("DEAD. JUST DEAD.")
    poster.skull = poster:CreateTexture(nil, "ARTWORK")
    poster.skull:SetSize(96, 96)
    poster.skull:SetPoint("TOP", 0, -84)
    poster.name = Text("GameFontNormalHuge", -192, INK, 310)
    poster.about = Text("GameFontNormal", -222, INK)
    poster.crimes = Text("GameFontNormal", -254, INK)
    poster.crimes:SetSpacing(6)
    poster.reward = poster:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    poster.reward:SetPoint("BOTTOM", 0, 34)
    poster.reward:SetWidth(290)
    poster.reward:SetTextColor(unpack(BLOOD))
    poster.reward:SetShadowOffset(0, 0)
end

local function ClassName(class)
    return class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
        or class:sub(1, 1) .. class:sub(2):lower()) or nil
end
ns.ClassName = ClassName

function ns.ShowPoster(rec, key)
    if not poster then CreatePoster() end
    poster.skull:SetTexture(ns.SkullTexture())
    poster.name:SetText((rec.name or "Unknown player"):upper())
    local title = key == ns.db.mostWanted and "Most Wanted" or ns.Title(rec)
    poster.about:SetText(("%sLevel %s %s"):format(title and (title .. ", ") or "",
        ns.LevelText(rec.level), ClassName(rec.class) or "adventurer"))

    local crimes = {}
    if (rec.kills or 0) > 0 then
        crimes[#crimes + 1] = ("For the murder of %s,\n%s"):format(ns.db.character or "a brave hero",
            rec.kills == 1 and "in cold blood" or (rec.kills .. " times over"))
    end
    for _, bounty in pairs(rec.bounties or {}) do
        if #crimes >= 4 then break end
        crimes[#crimes + 1] = ("For ganking %s"):format(bounty.name)
    end
    if rec.levelGap then crimes[#crimes + 1] = "For picking on the weak" end
    if rec.campKills then crimes[#crimes + 1] = "For corpse camping" end
    if rec.zone then crimes[#crimes + 1] = "Last seen in " .. rec.zone end
    poster.crimes:SetText(table.concat(crimes, "\n"))

    local friends = 0
    for _ in pairs(rec.bounties or {}) do friends = friends + 1 end
    poster.reward:SetText(friends > 0 and ("REWARD: the thanks of %d friend%s"):format(friends, friends > 1 and "s" or "")
        or "REWARD: eternal glory")
    poster:Show()
end

function ns.PosterCommand()
    local key = ns.TargetOrLastKiller()
    if not key then return ns.Print("There is nobody in the DeathNote to make a poster of.") end
    ns.ShowPoster(ns.db.note[key], key)
end
