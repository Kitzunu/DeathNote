-- Options (shared by all your characters), chat filters and the settings page.
local _, ns = ...

local DEFAULTS = {
    gankKills = 3, gankLevels = 5,
    crossOutOnAssist = true, huntForAlts = true,
    markers = true, markerSize = 40,
    theme = 1, skull = 1, tooltip = true, shareDeaths = true,
    banner = true, sound = true, minimap = true, minimapAngle = 200,
    chatDeaths = true, chatKills = true, chatNearby = true, chatSightings = true,
    chatFriends = true, chatFriendDeaths = true, chatNPCs = true, chatFun = true, quietPvP = true,
}

function ns.InitOptions(account, oldCharacter)
    local opt = account.options
    if not opt then
        opt = {}
        account.options = opt
        -- Up to version 1.2 these were saved per character.
        opt.gankKills, opt.gankLevels = oldCharacter.gankKills, oldCharacter.gankLevels
        opt.minimapAngle = oldCharacter.minimapAngle
        if oldCharacter.muted then opt.sound = false end
        if oldCharacter.minimapHidden then opt.minimap = false end
    end
    for key, value in pairs(DEFAULTS) do
        if opt[key] == nil then opt[key] = value end
    end
    ns.opt = opt
end

-- Event messages. Kinds: Deaths, Kills, Nearby, Sightings, Friends, FriendDeaths, NPCs, Fun.
-- Replies to commands use ns.Print and are always shown.
local LOUD_IN_PVP = { Nearby = true, Sightings = true, Friends = true }

function ns.Say(kind, message)
    if not ns.opt["chat" .. kind] then return end
    if ns.opt.quietPvP and not LOUD_IN_PVP[kind] and ns.Context() == "pvp" then return end
    ns.Print(message)
end

---------------------------------------------------------------------------
-- Settings page (Options > AddOns > DeathNote)
---------------------------------------------------------------------------

local category

function ns.StartOptions()
    if not Settings or not Settings.RegisterVerticalLayoutCategory then return end
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("DeathNote")

    local function Header(text)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
    local function Setting(key, kind, name, onChange)
        local setting = Settings.RegisterAddOnSetting(category, "DeathNote_" .. key, key, ns.opt, kind, name, DEFAULTS[key])
        if onChange then setting:SetValueChangedCallback(onChange) end
        return setting
    end
    local function Checkbox(key, name, tooltip, onChange)
        Settings.CreateCheckbox(category, Setting(key, Settings.VarType.Boolean, name, onChange), tooltip)
    end
    local function Slider(key, name, tooltip, low, high, step, onChange)
        local options = Settings.CreateSliderOptions(low, high, step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        Settings.CreateSlider(category, Setting(key, Settings.VarType.Number, name, onChange), options, tooltip)
    end

    local function Dropdown(key, name, tooltip, choices, onChange)
        local function Options()
            local container = Settings.CreateControlTextContainer()
            for i, choice in ipairs(choices) do container:Add(i, choice.name) end
            return container:GetData()
        end
        Settings.CreateDropdown(category, Setting(key, Settings.VarType.Number, name, onChange), Options, tooltip)
    end

    Header("Looks")
    Dropdown("theme", "Theme", "Colours of the DeathNote windows.", ns.THEMES, ns.ApplyTheme)
    Dropdown("skull", "Skull", "The picture above their head and on wanted posters.", ns.SKULLS, ns.Changed)

    Header("Ganking")
    Slider("gankKills", "Kills in one day", "A player who kills you this many times in one day is a ganker.", 1, 10, 1)
    Slider("gankLevels", "Levels above you", "A player this many levels above you is a ganker.", 1, 20, 1)

    Header("The note")
    Checkbox("crossOutOnAssist", "Cross out on assists",
        "Also cross a name out when you helped kill them but someone else landed the killing blow.", ns.Changed)
    Checkbox("huntForAlts", "Hunt for your other characters",
        "Also warn about players in the DeathNotes of your other characters, and cross them out there when you kill them.",
        ns.Changed)

    Checkbox("shareDeaths", "Tell friends about every death",
        "Linked friends are told when a player kills you in the open world. When this is off they only hear about ganks. "
        .. "Deaths in battlegrounds and arenas are never sent.")

    Header("Alerts")
    Checkbox("tooltip", "History on tooltips", "Show your history with a player on their tooltip.")
    Checkbox("markers", "Skull above their head", "Needs enemy nameplates.", ns.Changed)
    Slider("markerSize", "Skull size", "Size of the skull above their head.", 20, 80, 5, ns.Changed)
    Checkbox("banner", "Revenge banner", "Show a banner when a name is crossed out.")
    Checkbox("sound", "Revenge sound", "Play a sound when a name is crossed out.")
    Checkbox("minimap", "Minimap button", "Show the DeathNote button on the minimap.", ns.UpdateMinimap)

    Header("Chat messages")
    Checkbox("chatDeaths", "Players who kill you", "Your deaths to other players.")
    Checkbox("chatKills", "Your kills and assists", "Players you kill or help kill, and names you cross out.")
    Checkbox("chatNearby", "Nearby warnings", "Someone from your DeathNote is near you.")
    Checkbox("chatSightings", "Sightings by friends", "A linked friend sees someone from your DeathNote.")
    Checkbox("chatFriends", "Friends and bounties", "Friends who get ganked, and bounties that are claimed or closed.")
    Checkbox("chatFriendDeaths", "Friends who die", "A linked friend is killed by a player, without being ganked.")
    Checkbox("chatNPCs", "Deaths to creatures and in instances", "Your deaths that no player caused.")
    Checkbox("chatFun", "Titles, streaks and awards", "Titles, kill streaks, shutdowns, most wanted, awards, achievements and the weekly recap.")
    Checkbox("quietPvP", "Quiet in battlegrounds and arenas",
        "Hide messages about kills, deaths and streaks there. Everything is still recorded.")

    Settings.RegisterAddOnCategory(category)
end

function ns.OpenOptions()
    if not category then return ns.Print("The settings page is not available.") end
    if InCombatLockdown() then return ns.Print("The settings page cannot be opened in combat.") end
    Settings.OpenToCategory(category:GetID())
end
