-------------------------------------------------------------------------------
-- TidyBoss - Minimap button (LibFlatyUI's, on LibDBIcon): click opens the
-- options, right click locks / unlocks the icons
-------------------------------------------------------------------------------

local ADDON, ns = ...
local L = ns.L

local function Start()
    ns.minimapButton = ns.UI.MinimapButton({
        name = ADDON, version = ns.version,
        icon = "Interface\\Icons\\INV_Misc_Bone_OrcSkull_01",   -- as in the TOC
        db = ns.db.icon,
        onClick = ns.ToggleOptions,
        rightClick = {
            function() return ns.IsUnlocked() and L["Lock the icons"] or L["Unlock the icons"] end,
            ns.ToggleUnlock,
        },
        info = function() return { { L["Profile"], ns.profileName } } end,
    })
end

ns.Module(Start)
