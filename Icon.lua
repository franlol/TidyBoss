-------------------------------------------------------------------------------
-- TidyAuras - Minimap button (LibDBIcon)
-------------------------------------------------------------------------------

local ADDON, ns = ...
local L = ns.L

local DBIcon = LibStub("LibDBIcon-1.0", true)
local LDB = LibStub("LibDataBroker-1.1", true)

local ICON = "Interface\\Icons\\Spell_Holy_WordFortitude"

local function Start()
    if not (DBIcon and LDB) then return end
    local obj = LDB:NewDataObject(ADDON, {
        type = "launcher",
        text = "TidyAuras",
        icon = ICON,
        OnClick = function() ns.ToggleOptions() end,
        OnTooltipShow = function(tip)
            tip:AddLine("|cffffc74dTidyAuras|r")
            tip:AddLine(L["Profile"] .. ": |cffffffff" .. (ns.profileName or "") .. "|r")
            tip:AddLine(" ")
            tip:AddDoubleLine(L["Click"], L["Open the options"], 0.7, 0.7, 0.7, 1, 1, 1)
        end,
    })
    DBIcon:Register(ADDON, obj, ns.db.icon)
end

function ns.SetMinimapIcon(show)
    ns.db.icon.hide = not show
    if not DBIcon then return end
    if show then DBIcon:Show(ADDON) else DBIcon:Hide(ADDON) end
end

ns.Module(Start)
