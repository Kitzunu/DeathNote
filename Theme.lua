-- Looks: window themes, the choice of skull, and a simple text panel.
local _, ns = ...

-- border and background: red, green, blue, opacity
ns.THEMES = {
    { name = "Classic", border = { 0.45, 0.05, 0.08, 1 }, background = { 0.05, 0.05, 0.06, 0.96 } },
    { name = "Blood", border = { 0.75, 0.08, 0.08, 1 }, background = { 0.17, 0.02, 0.03, 0.96 } },
    { name = "Old leather", border = { 0.62, 0.47, 0.22, 1 }, background = { 0.16, 0.11, 0.06, 0.97 } },
    { name = "Shadow", border = { 0.42, 0.24, 0.62, 1 }, background = { 0.07, 0.04, 0.11, 0.96 } },
    { name = "Plain black", border = { 0.25, 0.25, 0.25, 1 }, background = { 0, 0, 0, 1 } },
}

ns.SKULLS = {
    { name = "Skull", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },
    { name = "DeathNote book", texture = "Interface\\AddOns\\DeathNote\\Icon" },
    { name = "Old bones", texture = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
    { name = "Red cross", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7" },
}

local painted = {}

local function Paint(frame)
    local theme = ns.THEMES[ns.opt.theme] or ns.THEMES[1]
    frame.themeBorder:SetColorTexture(unpack(theme.border))
    frame.themeBackground:SetColorTexture(unpack(theme.background))
end

function ns.PaintFrame(frame)
    frame.themeBorder = frame:CreateTexture(nil, "BACKGROUND", nil, 0)
    frame.themeBorder:SetAllPoints()
    frame.themeBackground = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame.themeBackground:SetPoint("TOPLEFT", 1, -1)
    frame.themeBackground:SetPoint("BOTTOMRIGHT", -1, 1)
    painted[#painted + 1] = frame
    Paint(frame)
end

function ns.ApplyTheme()
    for _, frame in ipairs(painted) do Paint(frame) end
end

function ns.SkullTexture()
    return (ns.SKULLS[ns.opt.skull] or ns.SKULLS[1]).texture
end

-- A movable frame that closes with Escape.
function ns.CreatePanel(name, width, height)
    local panel = CreateFrame("Frame", name, UIParent)
    panel:Hide()
    panel:SetSize(width, height)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    tinsert(UISpecialFrames, name)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    return panel
end
