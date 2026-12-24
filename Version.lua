-- Update notice. Addons cannot reach the internet, so copies of DeathNote tell
-- each other their version through the guild, the group and linked friends.
local _, ns = ...
local Clean = ns.Clean

local PREFIX = "DeathNoteVer"
local URL = "https://github.com/Kitzunu/DeathNote/releases/latest"
local REMEMBER = 14 * 86400 -- a newer version is remembered this long after it was last heard of
local QUIET = 60            -- seconds between two announcements on one channel

local mine
local announced = {} -- [channel] = GetTime() of the last time this version or a newer one was sent
local answering = {}
local notified

-- "1.5.0" -> 1005000, or nil when it is not a version.
local function Rank(version)
    local major, minor, patch = tostring(version):match("^(%d%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
    return major and major * 1000000 + minor * 1000 + patch or nil
end

local function Notify()
    local newest = DeathNoteAccountDB.newest
    if notified or not newest then return end
    notified = true
    ns.Print(("|cffffd100DeathNote %s is out!|r You have %s. Download it from %s or type /dn update for a link you can copy.")
        :format(newest.version, mine, URL))
    if ns.RefreshUI then ns.RefreshUI() end
end

-- True while a newer version is known.
function ns.UpdateAvailable()
    local newest = DeathNoteAccountDB.newest
    return newest and newest.version
end

-- Someone else's version. Returns true if they are behind.
function ns.HeardVersion(version)
    local theirs, own = Rank(version), Rank(mine)
    if not theirs or not own then return false end
    -- Nobody is several major versions ahead: that is a joke or a broken message.
    if theirs > own and theirs < own + 2000000 then
        local newest = DeathNoteAccountDB.newest
        if not newest or theirs >= Rank(newest.version) then
            DeathNoteAccountDB.newest = { version = version, heard = time() }
        end
        Notify()
    end
    return theirs < own
end

local function Announce(channel)
    if not mine or (announced[channel] and GetTime() - announced[channel] < QUIET) then return end
    announced[channel] = GetTime()
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, mine, channel)
end

function ns.TellVersion(name)
    if mine then ns.SendTo(name, "Y", mine) end
end

local function GroupChannel()
    return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
end

local function OnVersion(version, channel)
    if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then return end
    if not ns.HeardVersion(version) then
        -- Equal or newer: nobody needs to hear it from us as well.
        if Rank(version) then announced[channel] = GetTime() end
        return
    end
    -- They are behind. One player answers: whoever's random delay ends first.
    if answering[channel] then return end
    answering[channel] = true
    C_Timer.After(1 + math.random() * 5, function()
        answering[channel] = nil
        Announce(channel)
    end)
end

---------------------------------------------------------------------------
-- Window with the link
---------------------------------------------------------------------------

local panel

function ns.ShowUpdate()
    if not panel then
        panel = ns.CreatePanel("DeathNoteUpdate", 440, 120)
        ns.PaintFrame(panel)
        panel.title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
        panel.title:SetPoint("TOPLEFT", 16, -14)
        local help = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        help:SetPoint("TOPLEFT", 16, -42)
        help:SetText("Press Ctrl+C to copy the link, then open it in your browser.")
        panel.link = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        panel.link:SetSize(400, 22)
        panel.link:SetPoint("TOPLEFT", 22, -68)
        panel.link:SetScript("OnEscapePressed", function() panel:Hide() end)
    end
    local newest = ns.UpdateAvailable()
    panel.title:SetText(newest and ("DeathNote " .. newest .. " is out (you have " .. mine .. ")")
        or ("You have DeathNote " .. tostring(mine)))
    panel.link:SetText(URL)
    panel:Show()
    panel.link:SetFocus()
    panel.link:HighlightText()
end

function ns.StartVersion()
    mine = C_AddOns.GetAddOnMetadata("DeathNote", "Version")
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

    -- Forget it once you have updated, or when nobody has mentioned it for a while.
    local newest = DeathNoteAccountDB.newest
    if newest and (not Rank(newest.version) or not Rank(mine) or Rank(newest.version) <= Rank(mine)
        or time() - newest.heard > REMEMBER) then
        DeathNoteAccountDB.newest = nil
    end

    local grouped
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    frame:SetScript("OnEvent", function(_, event, prefix, text, channel)
        if event == "CHAT_MSG_ADDON" then
            if Clean(prefix) ~= PREFIX then return end
            text, channel = Clean(text), Clean(channel)
            if text and channel then OnVersion(text, channel) end
        else
            local now = GroupChannel()
            if now and not grouped then C_Timer.After(3, function()
                if GroupChannel() then Announce(GroupChannel()) end
            end) end
            grouped = now ~= nil
        end
    end)
    C_Timer.After(8, function()
        Notify()
        if IsInGuild() then Announce("GUILD") end
        if GroupChannel() then Announce(GroupChannel()) end
    end)
end
