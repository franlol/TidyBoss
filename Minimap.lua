-------------------------------------------------------------------------------
-- TidyBoss - Minimap button (LibDBIcon)
-------------------------------------------------------------------------------

local ADDON, ns = ...
local L = ns.L

local DBIcon = LibStub("LibDBIcon-1.0")
local LDB = LibStub("LibDataBroker-1.1")

local function Start()
    local obj = LDB:NewDataObject(ADDON, {
        type = "launcher",
        text = ADDON,
        icon = "Interface\\Icons\\INV_Misc_Bone_OrcSkull_01",   -- as in the TOC
        OnClick = function(_, button)
            if button == "RightButton" then ns.ToggleUnlock() else ns.ToggleOptions() end
        end,
        OnTooltipShow = function(tip)
            tip:AddLine("|cffffc74d" .. ADDON .. "|r")
            tip:AddLine(L["Profile"] .. ": |cffffffff" .. ns.profileName .. "|r")
            tip:AddLine(" ")
            tip:AddDoubleLine(L["Click"], L["Open the options"], 0.7, 0.7, 0.7, 1, 1, 1)
            tip:AddDoubleLine(L["Right-click"], ns.IsUnlocked() and L["Lock the icons"] or L["Unlock the icons"],
                0.7, 0.7, 0.7, 1, 1, 1)
        end,
    })
    DBIcon:Register(ADDON, obj, ns.db.icon)
end

function ns.SetMinimapIcon(show)
    ns.db.icon.hide = not show
    if show then DBIcon:Show(ADDON) else DBIcon:Hide(ADDON) end
end

ns.Module(Start)
