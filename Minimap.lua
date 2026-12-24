-- Minimap button: click to open DeathNote, drag to move it around the edge.
local _, ns = ...

local button

local function Place()
    local angle = math.rad(ns.opt.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function FollowCursor()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    ns.opt.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
    Place()
end

local function ShowTooltip(self)
    local names, bounties = 0, 0
    for _, rec in pairs(ns.db.note) do
        names = names + 1
        if rec.bounties then bounties = bounties + 1 end
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("DeathNote")
    GameTooltip:AddLine(("Names: %d   Bounties: %d"):format(names, bounties), 1, 1, 1)
    GameTooltip:AddLine(("Kill streak: %d   Best: %d"):format(ns.db.streak, ns.db.bestStreak), 1, 1, 1)
    GameTooltip:AddLine("Click to open. Drag to move.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

function ns.StartMinimap()
    button = CreateFrame("Button", "DeathNoteMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture("Interface\\AddOns\\DeathNote\\Icon")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", DeathNote_Toggle)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate", FollowCursor)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    Place()
    ns.UpdateMinimap()
end

function ns.UpdateMinimap()
    button:SetShown(ns.opt.minimap)
end

function ns.ToggleMinimap()
    ns.opt.minimap = not ns.opt.minimap
    ns.UpdateMinimap()
    ns.Print(ns.opt.minimap and "Minimap button shown." or "Minimap button hidden.")
end
