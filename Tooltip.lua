-- Your history with a player, on their tooltip.
local _, ns = ...
local Clean = ns.Clean

local function AddHistory(tooltip, data)
    if tooltip ~= GameTooltip or not ns.opt.tooltip then return end
    data = Clean(data)
    local guid = data and Clean(data.guid)
    if type(guid) ~= "string" or not guid:find("^Player%-") then return end

    local statsKey = ns.FindKey(ns.db.stats, guid)
    local stats = statsKey and ns.db.stats[statsKey]
    local rec, key, alt = ns.FindHunted(guid)
    if not stats and not rec then return end

    if rec then
        local title = ns.Title(rec)
        local owner = alt and ((alt.character or "your alt") .. "'s ") or ""
        tooltip:AddLine(("In %sDeathNote%s%s"):format(owner, title and (" as " .. title) or "",
            key == ns.db.mostWanted and " (MOST WANTED)" or ""), 1, 0.25, 0.25)
    end
    if stats then
        local kills = (stats.worldKills or 0) + (stats.pvpKills or 0)
        local deaths = (stats.worldDeaths or 0) + (stats.pvpDeaths or 0)
        local assists = (stats.worldAssists or 0) + (stats.pvpAssists or 0)
        tooltip:AddLine(("Killed you %d times, you killed them %d times%s"):format(deaths, kills,
            assists > 0 and (", " .. assists .. " assists") or ""), 0.9, 0.8, 0.5)
    end
    if rec then
        local bounty = ns.BountyText(rec)
        if bounty then tooltip:AddLine("Bounty: avenge " .. bounty, 1, 0.82, 0) end
        if rec.words then tooltip:AddLine('"' .. rec.words .. '"', 0.7, 0.7, 0.7, true) end
    end
end

function ns.StartTooltip()
    if TooltipDataProcessor and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddHistory)
    end
end
