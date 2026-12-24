-- Titles, kill streaks, the revenge banner, last words, the most wanted
-- player and NPC awards.
local _, ns = ...

---------------------------------------------------------------------------
-- Titles: ranks a player earns by killing you
---------------------------------------------------------------------------

local TITLES = { { 10, "Archenemy" }, { 6, "Nemesis" }, { 4, "Menace" }, { 2, "Nuisance" } }

function ns.Title(rec)
    for _, title in ipairs(TITLES) do
        if (rec.kills or 0) >= title[1] then return title[2] end
    end
end

function ns.AnnouncePromotion(rec)
    for _, title in ipairs(TITLES) do
        if rec.kills == title[1] then
            ns.Say("Fun", ("%s has earned a title: |cffff8000%s|r."):format(ns.Describe(rec), title[2]))
        end
    end
end

---------------------------------------------------------------------------
-- NPC awards
---------------------------------------------------------------------------

local CREATURE_AWARDS = { { 25, "Your landlord" }, { 10, "Your archenemy" }, { 5, "Your nemesis" }, { 3, "Your bully" } }
local INSTANCE_AWARDS = { { 25, "Your final resting place" }, { 10, "Your second home" }, { 5, "Your holiday resort" } }

local function Award(awards, deaths)
    for _, award in ipairs(awards) do
        if deaths >= award[1] then return award[2], deaths == award[1] end
    end
end

function ns.CreatureAward(deaths) return Award(CREATURE_AWARDS, deaths) end
function ns.InstanceAward(deaths) return Award(INSTANCE_AWARDS, deaths) end

function ns.AnnounceAward(name, deaths, award, isNew)
    if isNew then
        ns.Say("Fun", ("|cffff8000%s has killed you %d times and is now: %s.|r"):format(name, deaths, award))
    end
end

---------------------------------------------------------------------------
-- Kill streaks
---------------------------------------------------------------------------

local STREAKS = { [3] = "Killing spree", [5] = "Rampage", [7] = "Unstoppable", [10] = "Godlike" }
local FARMED = 3 -- kills in a row on you that make your revenge a shutdown

function ns.OnKill(stats)
    if (stats.unanswered or 0) >= FARMED then
        ns.Say("Fun", ("|cffffd100Shutdown!|r %s had killed you %d times in a row."):format(
            ns.Describe(stats), stats.unanswered))
        ns.Track("shutdown", stats)
    end
    stats.unanswered = 0

    ns.db.streak = ns.db.streak + 1
    ns.db.bestStreak = math.max(ns.db.bestStreak, ns.db.streak)
    local name = STREAKS[ns.db.streak] or (ns.db.streak > 10 and ns.db.streak % 5 == 0 and "Beyond godlike")
    if name then
        ns.Say("Fun", ("|cffff8000%s!|r %d player kills without dying."):format(name, ns.db.streak))
    end
end

function ns.OnDeath()
    if ns.db.streak >= 3 then
        ns.Say("Fun", ("Your streak of %d kills is over. Best: %d."):format(ns.db.streak, ns.db.bestStreak))
    end
    ns.db.streak = 0
end

---------------------------------------------------------------------------
-- Banner, for revenge and achievements
---------------------------------------------------------------------------

local HOLD, FADE = 3, 1.5
local MAX_QUEUE = 4
local banner
local queue = {}

local function NextBanner()
    local item = table.remove(queue, 1)
    if not item then return banner:Hide() end
    banner.age = 0
    banner:SetAlpha(1)
    banner.name:SetText(item.name)
    banner.text:SetText(item.text)
    banner:Show()
    if ns.opt.sound then PlaySound(SOUNDKIT.UI_RAID_BOSS_DEFEATED) end
end

local function CreateBanner()
    banner = CreateFrame("Frame", nil, UIParent)
    banner:Hide()
    banner:SetSize(800, 80)
    banner:SetPoint("CENTER", 0, 220)
    banner:SetFrameStrata("HIGH")
    banner.name = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    banner.name:SetPoint("TOP")
    banner.name:SetTextColor(0.85, 0.1, 0.15)
    banner.text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.text:SetPoint("TOP", banner.name, "BOTTOM", 0, -6)
    banner:SetScript("OnUpdate", function(self, elapsed)
        self.age = self.age + elapsed
        if self.age >= HOLD + FADE then
            NextBanner()
        elseif self.age > HOLD then
            self:SetAlpha(1 - (self.age - HOLD) / FADE)
        end
    end)
end

-- One at a time; others wait their turn.
function ns.ShowBanner(name, text)
    if not ns.opt.banner then
        if ns.opt.sound then PlaySound(SOUNDKIT.UI_RAID_BOSS_DEFEATED) end
        return
    end
    if not banner then CreateBanner() end
    if #queue >= MAX_QUEUE then return end
    queue[#queue + 1] = { name = name:upper(), text = text }
    if not banner:IsShown() then NextBanner() end
end

function ns.ShowRevenge(name)
    ns.ShowBanner(name, "HAS BEEN CROSSED OUT")
end

function ns.ToggleSound()
    ns.opt.sound = not ns.opt.sound
    ns.Print(ns.opt.sound and "Revenge sound is on." or "Revenge sound is off.")
end

---------------------------------------------------------------------------
-- Last words: your own note on an entry
---------------------------------------------------------------------------

function ns.SetWords(key, words)
    local rec = key and ns.db.note[key]
    if not rec then return end
    words = words:gsub("[|%c]", ""):match("^%s*(.-)%s*$"):sub(1, 120)
    rec.words = words ~= "" and words or nil
    ns.Print(rec.words and ("Last words for %s: \"%s\""):format(ns.Describe(rec), rec.words)
        or ("Last words for %s were removed."):format(ns.Describe(rec)))
    ns.Changed()
end

-- Your target if they are in the note, otherwise whoever killed you last.
function ns.TargetOrLastKiller()
    local who = ns.ReadUnit("target")
    local key = who and ns.FindKey(ns.db.note, who.guid, who.name)
    if not key then
        local latest = 0
        for k, rec in pairs(ns.db.note) do
            if (rec.lastKill or 0) > latest then key, latest = k, rec.lastKill end
        end
    end
    return key
end

function ns.WordsCommand(words)
    local key = ns.TargetOrLastKiller()
    if not key then return ns.Print("There is nobody in the DeathNote to write about.") end
    ns.SetWords(key, words)
end

---------------------------------------------------------------------------
-- Most wanted: hunted by the most people among you and your linked friends
---------------------------------------------------------------------------

local function WantedBy(rec)
    local count = (rec.kills or 0) > 0 and 1 or 0
    for _ in pairs(rec.bounties or {}) do count = count + 1 end
    return count
end

function ns.UpdateMostWanted()
    local best, bestCount, bestKills
    for key, rec in pairs(ns.db.note) do
        local count, kills = WantedBy(rec), rec.kills or 0
        for _, bounty in pairs(rec.bounties or {}) do kills = kills + bounty.kills end
        if count >= 2 and (not best or count > bestCount or (count == bestCount and
            (kills > bestKills or (kills == bestKills and key < best)))) then
            best, bestCount, bestKills = key, count, kills
        end
    end
    if best and best ~= ns.db.mostWanted then
        ns.Say("Fun", ("|cffffd100MOST WANTED:|r %s is now hunted by %d of you."):format(
            ns.Describe(ns.db.note[best]), bestCount))
    end
    ns.db.mostWanted = best
end
