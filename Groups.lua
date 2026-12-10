-------------------------------------------------------------------------------
-- TidyAuras - Icon displays: one native aura container each, showing only
-- the raid auras picked to show their icon
--
-- The game draws every icon: which auras pass, their icon, time, stacks and
-- dispel border. The addon only sets filters, size and place, so it never
-- reads aura data and works in combat. Settings change only out of combat
-- (ns.ApplyAll waits), since the game locks the icons while auras are secret.
--
-- A group (ns.P.groups[i]):
--   id, name, on, unit ("player" | "target" | "focus" | "pet"),
--   kind ("HELPFUL" | "HARMFUL"),
--   filters[KEY] = "any" | "only" | "hide"  (game filters, see FILTERS),
--   boss = "any" | "only" | "hide", maxDuration (s, 0 = no limit),
--   size, spacing, perRow, max, grow ("LEFT" | "RIGHT"), rows ("DOWN" | "UP"),
--   sort, reverse, timer, swipe, stacks, border, tooltip, cancel, clickThrough,
--   x, y (centre of the group's box, from the centre of the screen)
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local UI = ns.UI

ns.defaults.font = STANDARD_TEXT_FONT
ns.defaults.outline = "OUTLINE"

-- Game filters a group can require ("only") or exclude ("hide"), by kind
ns.FILTERS = {
    HELPFUL = {
        { "PLAYER", "Cast by you" },
        { "CANCELABLE", "You can cancel" },
        { "RAID", "You can cast" },
        { "EXTERNAL_DEFENSIVE", "External defensives" },
        { "BIG_DEFENSIVE", "Big defensives" },
        { "IMPORTANT", "Important" },
    },
    HARMFUL = {
        { "PLAYER", "Cast by you" },
        { "CROWD_CONTROL", "Crowd control" },
        { "RAID", "You can dispel" },
        { "RAID_PLAYER_DISPELLABLE", "Your group can dispel" },
        { "DISPELLABLE", "Dispellable" },
    },
}

ns.SORTS = {
    { "Default", "Game order" },
    { "ExpirationOnly", "Time left" },
    { "NameOnly", "Name" },
    { "AuraInstanceIDOnly", "Order applied" },
}

local GROUP_DEFAULTS = {
    name = "", on = true, unit = "player", kind = "HARMFUL",
    filters = {}, boss = "any", maxDuration = 0, raidOnly = true,
    size = 36, spacing = 4, perRow = 10, max = 20, grow = "LEFT", rows = "DOWN",
    sort = "Default", reverse = false,
    timer = true, swipe = true, stacks = true, border = true,
    tooltip = "always", cancel = true, clickThrough = false,
    x = 0, y = 0,
}
for _, list in pairs(ns.FILTERS) do
    for _, f in ipairs(list) do GROUP_DEFAULTS.filters[f[1]] = "any" end
end

-------------------------------------------------------------------------------
-- Box of a group: the room its icons can take
-------------------------------------------------------------------------------
function ns.BoxSize(g)
    local perRow = math.min(g.perRow, g.max)
    local rows = math.ceil(g.max / g.perRow)
    return perRow * g.size + (perRow - 1) * g.spacing, rows * g.size + (rows - 1) * g.spacing
end

-- A box placed against a corner of the screen: its centre offset
local function FromCorner(g, corner, dx, dy)
    local w, h = ns.BoxSize(g)
    local sw, sh = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local x = corner:find("RIGHT") and (sw - dx - w / 2) or (-sw + dx + w / 2)
    local y = corner:find("TOP") and (sh - dy - h / 2) or (-sh + dy + h / 2)
    return math.floor(x + 0.5), math.floor(y + 0.5)
end

-------------------------------------------------------------------------------
-- Templates: the starting groups and the "add" menu
-------------------------------------------------------------------------------
ns.TEMPLATES = {
    { key = "raidBuffs", name = "Boss buffs", set = function(g)
        g.unit, g.kind, g.raidOnly = "target", "HELPFUL", true
        g.size, g.perRow, g.max, g.grow = 40, 6, 6, "RIGHT"
        g.x, g.y = 0, 160
    end },
    { key = "raidDebuffs", name = "Raid debuffs on you", set = function(g)
        g.unit, g.kind, g.raidOnly = "player", "HARMFUL", true
        g.size, g.perRow, g.max, g.grow = 48, 6, 6, "RIGHT"
        g.x, g.y = 0, 220
    end },
}
local STARTING = { "raidBuffs", "raidDebuffs" }

local function NewGroup(p, key)
    local g = ns.Copy(GROUP_DEFAULTS)
    p.nextId = (p.nextId or 0) + 1
    g.id = p.nextId
    for _, t in ipairs(ns.TEMPLATES) do
        if t.key == key then
            g.name = L[t.name]
            t.set(g)
        end
    end
    return g
end

-- Called for every profile that is used (Core.lua)
-- Only raid icon displays: groups of personal auras (TidyBuffs) are dropped
function ns.CompleteGroups(p)
    if type(p.groups) == "table" then
        for i = #p.groups, 1, -1 do
            if not p.groups[i].raidOnly then table.remove(p.groups, i) end
        end
        if #p.groups == 0 then p.groups = nil end
    end
    if type(p.groups) ~= "table" then
        p.groups = {}
        for _, key in ipairs(STARTING) do p.groups[#p.groups + 1] = NewGroup(p, key) end
    end
    for _, g in ipairs(p.groups) do ns.Fill(g, GROUP_DEFAULTS) end
end

function ns.AddGroup(key)
    local g = NewGroup(ns.P, key)
    ns.P.groups[#ns.P.groups + 1] = g
    ns.ApplyAll()
    return #ns.P.groups
end

function ns.RemoveGroup(i)
    table.remove(ns.P.groups, i)
    ns.ApplyAll()
end

-------------------------------------------------------------------------------
-- Settings to the game's words
-------------------------------------------------------------------------------
function ns.FilterString(g)
    local parts = { g.kind }
    for _, f in ipairs(ns.FILTERS[g.kind]) do
        local mode = g.filters[f[1]]
        if mode == "only" then
            parts[#parts + 1] = f[1]
        elseif mode == "hide" then
            parts[#parts + 1] = "!" .. f[1]
        end
    end
    return table.concat(parts, "|")
end

local function CandidateFilters(g)
    local c = {}
    if g.kind == "HARMFUL" and g.boss ~= "any" then c.isBossAura = g.boss == "only" end
    if g.maxDuration > 0 then c.maxDuration = g.maxDuration end
    if g.raidOnly and ns.RaidIconSpells then c.includeSpellIDs = ns.RaidIconSpells(g.kind) end
    return c
end

-- The corner the icons start from, and the game's growth directions
local function Corner(g)
    return (g.rows == "DOWN" and "TOP" or "BOTTOM") .. (g.grow == "LEFT" and "RIGHT" or "LEFT")
end

local function Growth(g)
    local dir = AnchorUtil.FlowDirection
    return g.grow == "LEFT" and dir.Left or dir.Right, g.rows == "DOWN" and dir.Down or dir.Up
end

-- Right-click cancels only your own buffs
function ns.CanCancel(g)
    return g.unit == "player" and g.kind == "HELPFUL"
end

-------------------------------------------------------------------------------
-- Containers, one per group id. Frames cannot be destroyed: a removed group's
-- container is switched off and hidden, and comes back if the id is used again.
-------------------------------------------------------------------------------
local containers = {}   -- id -> { holder, container, g, buttons = {}, problem }
local parts = {}        -- button -> our frames on it
ns.problems = {}

local function SetFont(fs, size)
    UI.SetFontFile(fs, UI.ResolveMedia(ns.P.font) or STANDARD_TEXT_FONT, size, ns.P.outline)
end

-- Look of one icon. Out of combat only (the game locks icons in combat).
local function StyleButton(c, button)
    local g, p = c.g, parts[button]
    if not (g and p) then return end
    button:SetSize(g.size, g.size)
    local textSize = math.max(8, math.floor(g.size * 0.32 + 0.5))
    SetFont(p.time, textSize)
    SetFont(p.count, textSize)
    p.timeFrame:SetShown(g.timer)
    p.swipeFrame:SetShown(g.swipe)
    p.countFrame:SetShown(g.stacks)
    p.borderFrame:SetShown(g.border)
    button:EnableMouse(not g.clickThrough)
    button:SetHideTooltipInCombat(g.tooltip == "outOfCombat")
    button:SetCancelAuraButtons((g.cancel and ns.CanCancel(g) and not g.clickThrough) and "RightButtonUp" or nil)
    local corner = Corner(g)
    button:SetTooltipAnchorPoint(corner:find("TOP") and "ANCHOR_BOTTOMLEFT" or "ANCHOR_TOPLEFT")
end

local function Layer(button, level)
    local f = CreateFrame("Frame", nil, button)
    f:SetAllPoints(button)
    f:SetFrameLevel(button:GetFrameLevel() + level)
    return f
end

-- The parts of a new icon. The game calls this when it makes icons (in
-- batches); fonts are set before the game binds texts to them.
local function BuildButton(c, button)
    local p = {}
    parts[button] = p
    c.buttons[#c.buttons + 1] = button

    p.bg = button:CreateTexture(nil, "BACKGROUND")
    p.bg:SetAllPoints(button)
    p.bg:SetColorTexture(0, 0, 0, 1)
    p.icon = button:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 1, -1)
    p.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    p.swipeFrame = Layer(button, 1)
    p.cooldown = CreateFrame("Cooldown", nil, p.swipeFrame, "CooldownFrameTemplate")
    p.cooldown:SetAllPoints(p.icon)
    p.cooldown:SetDrawBling(false)
    p.cooldown:SetDrawEdge(false)
    p.cooldown:SetReverse(true)
    p.cooldown:SetHideCountdownNumbers(true)

    p.borderFrame = Layer(button, 2)
    p.border = p.borderFrame:CreateTexture(nil, "OVERLAY")
    p.border:SetAllPoints(button)

    p.timeFrame = Layer(button, 3)
    p.time = p.timeFrame:CreateFontString(nil, "OVERLAY")
    p.time:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
    p.countFrame = Layer(button, 3)
    p.count = p.countFrame:CreateFontString(nil, "OVERLAY")
    p.count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
    SetFont(p.time, 12)
    SetFont(p.count, 12)

    button:SetIcon(p.icon)
    button:SetDurationCooldown(p.cooldown)
    button:SetDurationText(p.time)
    button:SetApplicationCount(p.count)
    button:AddDispelTypeTexture(p.border, {
        showWhenHarmful = true,
        style = Enum.CustomAuraButtonDispelTypeTextureStyle.Border,
    })
    -- the game may make icons in combat; a refused change must not stop it
    local ok, err = pcall(StyleButton, c, button)
    if not ok then c.problem = c.problem or tostring(err) end
end

local function CreateContainer(g)
    local c = { buttons = {} }
    c.holder = CreateFrame("Frame", nil, UIParent)
    c.holder:SetFrameStrata("LOW")
    -- outline shown while the options are open, so empty groups can be found
    c.box = c.holder:CreateTexture(nil, "BACKGROUND")
    c.box:SetAllPoints()
    c.box:SetColorTexture(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3], 0.12)
    c.label = c.holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    c.label:SetPoint("BOTTOM", c.holder, "TOP", 0, 2)
    c.box:Hide()
    c.label:Hide()

    c.container = CreateFrame("AuraContainer", nil, c.holder, "CustomAuraContainerTemplate")
    c.container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    c.container:SetUnit(g.unit)
    c.g = g
    local ok, err = pcall(c.container.AddAuraGroup, c.container, "Auras", ns.FilterString(g), {
        maxFrameCount = g.max,
        initializeFrame = function(button) BuildButton(c, button) end,
    })
    if not ok then
        c.container:Hide()
        c.failed = tostring(err)
    end
    containers[g.id] = c
    return c
end

-- Everything of one group to the game (out of combat)
local function Configure(c, g)
    local w, h = ns.BoxSize(g)
    c.holder:SetSize(w, h)
    c.holder:ClearAllPoints()
    c.holder:SetPoint("CENTER", UIParent, "CENTER", g.x, g.y)
    c.label:SetText(g.name)

    local container, corner = c.container, Corner(g)
    container:ClearAllPoints()
    container:SetPoint(corner, c.holder, corner)
    container:SetUnit(g.unit)
    container:SetFlowLayoutAnchorPoint(corner)
    container:SetFlowLayoutGrowthDirection(Growth(g))
    container:SetFlowLayoutMaximumLineSize(w + 0.5)
    container:SetAuraGroupFilterString("Auras", ns.FilterString(g))
    container:SetAuraGroupCandidateFilters("Auras", CandidateFilters(g))
    container:SetAuraGroupSortMethod("Auras", AuraContainerSortMethod[g.sort] or AuraContainerSortMethod.Default,
        g.reverse and AuraContainerSortDirection.Reverse or AuraContainerSortDirection.Normal)
    container:SetAuraGroupMaxFrameCount("Auras", g.max)
    container:SetAuraGroupLayout("Auras", {
        elementWidth = g.size, elementHeight = g.size,
        elementSpacing = g.spacing, lineSpacing = g.spacing,
    })
    for _, button in ipairs(c.buttons) do StyleButton(c, button) end
end

local showBoxes = false

local function Apply()
    if not ns.nativeReady then return end
    local used = {}
    for _, g in ipairs(ns.P.groups) do
        used[g.id] = true
        local c = containers[g.id] or CreateContainer(g)
        c.g = g
        c.problem = c.failed
        if not c.failed then
            if g.on then
                local ok, err = pcall(Configure, c, g)
                c.problem = not ok and tostring(err) or nil
                c.holder:Show()
                c.container:SetEnabled(ok)
            else
                c.container:SetEnabled(false)
                c.holder:Hide()
            end
        end
        c.box:SetShown(showBoxes)
        c.label:SetShown(showBoxes)
    end
    for id, c in pairs(containers) do
        if not used[id] then
            c.container:SetEnabled(false)
            c.holder:Hide()
        end
    end
end

-- Outlines of every group while the options are open
function ns.ShowBoxes(on)
    showBoxes = on
    for _, c in pairs(containers) do
        c.box:SetShown(on)
        c.label:SetShown(on)
    end
end

-- Live move from the options' mover (only the box: no game call needed)
function ns.PlaceGroup(g)
    local c = containers[g.id]
    if not c then return end
    if InCombatLockdown() then return ns.ApplyAll() end
    c.holder:ClearAllPoints()
    c.holder:SetPoint("CENTER", UIParent, "CENTER", g.x, g.y)
end

-------------------------------------------------------------------------------
-- Target, focus and pet changes: the game does not refresh these by itself
-------------------------------------------------------------------------------
local UNIT_EVENTS = { PLAYER_TARGET_CHANGED = "target", PLAYER_FOCUS_CHANGED = "focus", UNIT_PET = "pet" }

local function OnUnitChanged(_, event)
    local unit = UNIT_EVENTS[event]
    for _, c in pairs(containers) do
        if c.g and c.g.on and c.g.unit == unit and not c.failed then
            pcall(c.container.UpdateAllAuras, c.container)
        end
    end
end

-------------------------------------------------------------------------------
-- Start: load the game's aura displays
-------------------------------------------------------------------------------
local function Start()
    if not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        local loaded, reason = C_AddOns.LoadAddOn("Blizzard_AuraContainer")
        if not loaded then
            ns.nativeError = tostring(reason)
            return
        end
    end
    ns.nativeReady = CustomAuraContainerAuraProcessingPolicy ~= nil
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_TARGET_CHANGED")
    ev:RegisterEvent("PLAYER_FOCUS_CHANGED")
    ev:RegisterUnitEvent("UNIT_PET", "player")
    ev:SetScript("OnEvent", OnUnitChanged)
end

ns.Module(Start, Apply)

-------------------------------------------------------------------------------
-- Self-check lines and the login warning
-------------------------------------------------------------------------------
function ns.GroupReport()
    local lines = {}
    for _, g in ipairs(ns.P.groups) do
        local c = containers[g.id]
        local state
        if not g.on then
            state = L["off"]
        elseif not c then
            state = "|cffff6666" .. L["not built"] .. "|r"
        elseif c.problem then
            state = "|cffff6666" .. c.problem .. "|r"
        else
            state = L["working (%d icons made)"]:format(#c.buttons)
        end
        lines[#lines + 1] = ("%s (%s): %s"):format(g.name, (ns.FilterString(g):gsub("|", "||")), state)
    end
    return lines
end

function ns.ReportProblems()
    if not ns.nativeReady then
        ns.Print("|cffff6666" .. L["The game's aura displays could not load: %s"]:format(ns.nativeError or "?") .. "|r")
        return
    end
    for _, g in ipairs(ns.P.groups) do
        local c = containers[g.id]
        if g.on and c and c.problem then
            ns.Print("|cffff6666" .. L["The group \"%s\" does not work: %s"]:format(g.name, c.problem) .. "|r")
        end
    end
end
