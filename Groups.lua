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
    filters = {}, boss = "any", maxDuration = 0,
    size = 36, spacing = 4, perRow = 10, max = 20, grow = "LEFT", rows = "DOWN",
    sort = "Default", reverse = false,
    tooltip = "always", cancel = true, clickThrough = false,
    x = 0, y = 0,
}
for _, list in pairs(ns.FILTERS) do
    for _, f in ipairs(list) do GROUP_DEFAULTS.filters[f[1]] = "any" end
end
for k, v in pairs(ns.LOOK_DEFAULTS) do GROUP_DEFAULTS[k] = v end

-------------------------------------------------------------------------------
-- Box of a group: the room its icons can take
-------------------------------------------------------------------------------
function ns.BoxSize(g)
    local perRow = math.min(g.perRow, g.max)
    local rows = math.ceil(g.max / g.perRow)
    local w, h = ns.ElementSize(g)
    return perRow * w + (perRow - 1) * g.spacing, rows * h + (rows - 1) * g.spacing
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
    -- the boss frames: shown while the boss is in the fight, targeted or not
    { key = "bossBuffs", name = "Boss buffs", set = function(g)
        g.unit, g.kind = "boss1", "HELPFUL"
        g.size, g.perRow, g.max, g.grow = 40, 6, 6, "RIGHT"
        g.x, g.y = 0, 160
    end },
    -- the known raid debuffs the game lets addons pick by spell (Raids page)
    { key = "raidDebuffs", name = "Raid debuffs on you", set = function(g)
        g.unit, g.kind, g.boss = "player", "HARMFUL", "any"
        g.size, g.perRow, g.max, g.grow = 56, 4, 4, "RIGHT"
        g.x, g.y = 0, 280
    end },
    { key = "bossDebuffs", name = "Boss debuffs on you", set = function(g)
        g.unit, g.kind, g.boss = "player", "HARMFUL", "only"
        g.size, g.perRow, g.max, g.grow = 48, 6, 6, "RIGHT"
        g.x, g.y = 0, 220
    end },
}
local STARTING = { "bossBuffs", "raidDebuffs", "bossDebuffs" }

local function NewGroup(p, key)
    local g = ns.Copy(GROUP_DEFAULTS)
    p.nextId = (p.nextId or 0) + 1
    g.id = p.nextId
    g.display = key
    for _, t in ipairs(ns.TEMPLATES) do
        if t.key == key then
            g.name = L[t.name]
            t.set(g)
        end
    end
    return g
end

-- Called for every profile that is used (Core.lua)
-- Only TidyAuras displays (they know their template); groups of personal
-- auras belong to TidyBuffs and are dropped
function ns.CompleteGroups(p)
    if type(p.groups) == "table" then
        for i = #p.groups, 1, -1 do
            local g = p.groups[i]
            if not g.display then
                if g.raidOnly == nil then
                    table.remove(p.groups, i)
                elseif g.kind == "HELPFUL" then
                    g.display = "bossBuffs"
                else
                    g.display, g.boss, g.name = "bossDebuffs", "only", L["Boss debuffs on you"]
                end
            end
            g.raidOnly = nil
            if g.display == "targetBuffs" or (g.display == "bossBuffs" and g.unit == "target") then
                g.display, g.unit, g.name = "bossBuffs", "boss1", L["Boss buffs"]
            end
        end
        if #p.groups == 0 then p.groups = nil end
    end
    if type(p.groups) ~= "table" then
        p.groups = {}
        for _, key in ipairs(STARTING) do p.groups[#p.groups + 1] = NewGroup(p, key) end
        p.hasRaidDebuffs = true
    end
    -- profiles made before the raid debuffs display get it once
    if not p.hasRaidDebuffs then
        table.insert(p.groups, 2, NewGroup(p, "raidDebuffs"))
        p.hasRaidDebuffs = true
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
    -- raid debuffs by spell; the boss debuffs display leaves them to it
    if g.testSpell then
        c.includeSpellIDs = { [g.testSpell] = true }
    elseif g.display == "raidDebuffs" then
        c.includeSpellIDs = ns.RaidIconSpells()
    elseif g.display == "bossDebuffs" and next(ns.RaidIconSpells()) then
        c.excludeSpellIDs = ns.RaidIconSpells()
    end
    if g.maxDuration > 0 then c.maxDuration = g.maxDuration end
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

-- Look of one icon. Out of combat only (the game locks icons in combat).
local function StyleButton(c, button)
    local g, p = c.g, parts[button]
    if not (g and p) then return end
    ns.StyleParts(g, p, button)
    button:EnableMouse(not g.clickThrough)
    button:SetHideTooltipInCombat(g.tooltip == "outOfCombat")
    button:SetCancelAuraButtons((g.cancel and ns.CanCancel(g) and not g.clickThrough) and "RightButtonUp" or nil)
    local corner = Corner(g)
    button:SetTooltipAnchorPoint(corner:find("TOP") and "ANCHOR_BOTTOMLEFT" or "ANCHOR_TOPLEFT")
end

-- The parts of a new icon. The game calls this when it makes icons (in
-- batches); fonts are set before the game binds texts to them.
local function BuildButton(c, button)
    local p = ns.BuildParts(button)
    parts[button] = p
    c.buttons[#c.buttons + 1] = button
    ns.BindParts(button, p)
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
        elementWidth = (ns.ElementSize(g)), elementHeight = select(2, ns.ElementSize(g)),
        elementSpacing = g.spacing, lineSpacing = g.spacing,
    })
    for _, button in ipairs(c.buttons) do StyleButton(c, button) end
end

local showBoxes = false
local Preview   -- sample icons (below)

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
        Preview(c)
    end
    for id, c in pairs(containers) do
        if not used[id] then
            c.container:SetEnabled(false)
            c.holder:Hide()
        end
    end
end

-- Sample icons in each box while the options are open, laid out as the game
-- lays out its icons
local PREVIEW_MAX = 20

function Preview(c)
    local g = c.g
    c.preview = c.preview or {}
    local count = (showBoxes and g.on) and math.min(g.max, PREVIEW_MAX) or 0
    local w, h = ns.ElementSize(g)
    local corner = Corner(g)
    local sx = g.grow == "LEFT" and -1 or 1
    local sy = g.rows == "DOWN" and -1 or 1
    for i = 1, math.max(count, #c.preview) do
        local f = c.preview[i]
        if i <= count then
            if not f then
                f = CreateFrame("Frame", nil, c.holder)
                f:SetFrameLevel(c.holder:GetFrameLevel() + 20)
                f.parts = ns.BuildParts(f)
                c.preview[i] = f
            end
            ns.StyleParts(g, f.parts, f)
            ns.FillSample(f.parts, i)
            local col, row = (i - 1) % g.perRow, math.floor((i - 1) / g.perRow)
            f:ClearAllPoints()
            f:SetPoint(corner, c.holder, corner, sx * col * (w + g.spacing), sy * row * (h + g.spacing))
            f:Show()
        elseif f then
            f:Hide()
        end
    end
end

-- Outlines and samples of every group while the options are open
function ns.ShowBoxes(on)
    showBoxes = on
    for _, c in pairs(containers) do
        c.box:SetShown(on)
        c.label:SetShown(on)
        Preview(c)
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
        local u = c.g and c.g.unit
        if c.g and c.g.on and not c.failed
            and (u == unit or (event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" and u and u:find("^boss"))) then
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
    ev:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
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
        lines[#lines + 1] = ("%s (%s, %s): %s"):format(g.name, g.unit, (ns.FilterString(g):gsub("|", "||")), state)
    end
    return lines
end

-- The debuffs on you now and what the game says about each, for the
-- self-check: why a debuff shows in a display or not (how many icons a
-- display shows cannot be read: the game keeps that secret)
local function Readable(v)
    if v == nil or issecretvalue(v) then return nil end
    return v
end

function ns.DebuffReport()
    local lines = {}
    if C_Secrets.ShouldAurasBeSecret() then
        return { L["(secret right now: check out of combat)"] }
    end
    for i = 1, 40 do
        local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HARMFUL")
        if not a then break end
        local id, name, boss = Readable(a.spellId), Readable(a.name), Readable(a.isBossAura)
        if not id then
            lines[#lines + 1] = L["(secret right now: check out of combat)"]
            break
        end
        local level = C_Secrets.GetSpellAuraSecrecy(id)
        lines[#lines + 1] = ("%s (%d): %s %s, %s %s"):format(name or "?", id,
            L["boss debuff"], boss and L["yes"] or L["no"],
            L["icon by spell"], level == Enum.SecrecyLevel.NeverSecret and L["yes"] or L["no"])
    end
    if #lines == 0 then lines[1] = L["none"] end
    return lines
end

-- /tauras test <spell ID>: two rows in the middle of the screen, every
-- debuff on you (top) and only that spell (bottom). The top row shows the
-- display works; the bottom one, whether the game accepts the spell ID.
local tests = {}
function ns.TestIcons(spellID)
    if InCombatLockdown() then return ns.Print(L["Changes wait for the end of combat."]) end
    for _, c in ipairs(tests) do
        c.container:SetEnabled(false)
        c.holder:Hide()
    end
    if not spellID then
        tests = {}
        return ns.Print(L["Test icons off."])
    end
    if #tests == 0 then
        for i, y in ipairs({ 40, -40 }) do
            local g = ns.Copy(GROUP_DEFAULTS)
            g.id, g.name, g.unit, g.kind, g.boss = "test" .. i, "", "player", "HARMFUL", "any"
            g.size, g.max, g.perRow, g.x, g.y = 48, 8, 8, 0, y
            tests[i] = CreateContainer(g)
            tests[i].g = g
            containers[g.id] = nil   -- not a saved display
        end
    end
    tests[2].g.testSpell = spellID
    for _, c in ipairs(tests) do
        pcall(Configure, c, c.g)
        c.holder:Show()
        c.container:SetEnabled(true)
    end
    ns.Print(L["Test icons: top row every debuff on you, bottom row only %s (%d). /tauras test to hide."]
        :format(C_Spell.GetSpellName(spellID) or "?", spellID))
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
