-------------------------------------------------------------------------------
-- TidyBoss - Icon displays: one native aura container each
--
-- Two kinds of display (ns.DISPLAYS): the buffs of a boss, and the debuffs
-- on you. The game draws every icon: which auras pass, their icon, time,
-- stacks and dispel border. The addon sets filters, size and place, so it
-- never reads aura data and works in combat. Settings change only out of
-- combat (ns.ApplyAll waits), since the game locks the icons while auras are
-- secret. The game does not let addons pick these auras by spell, only by
-- its own filters.
--
-- A display (ns.P.displays[i]):
--   id, name, on, kind ("bossBuffs" | "myDebuffs"), unit (bossBuffs: "boss1"-"boss5"),
--   filters[KEY] = "any" | "only" | "hide"  (game filters of the kind),
--   boss = "any" | "only" | "hide" (myDebuffs), maxDuration (s, 0 = no limit),
--   size, spacing, perRow, max, grow ("LEFT" | "RIGHT"), rows ("DOWN" | "UP"),
--   sort, reverse, tooltip, clickThrough, the look (Look.lua),
--   x, y (centre of the display's box, from the centre of the screen)
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L

ns.defaults.font = STANDARD_TEXT_FONT
ns.defaults.outline = "OUTLINE"

-- What each kind shows, its game filters and where a new one starts
ns.DISPLAYS = {
    { key = "bossBuffs", name = "Boss buffs", auras = "HELPFUL",
        filters = { { "IMPORTANT", "Important" } },
        new = { unit = "boss1", size = 40, y = 160 } },
    { key = "myDebuffs", name = "Debuffs on you", auras = "HARMFUL", unit = "player", bossFilter = true,
        filters = {
            { "CROWD_CONTROL", "Crowd control" },
            { "RAID", "You can dispel" },
            { "RAID_PLAYER_DISPELLABLE", "Your group can dispel" },
            { "DISPELLABLE", "Dispellable" },
        },
        new = { size = 48, y = 220 } },
}
local DISPLAY = {}
for _, d in ipairs(ns.DISPLAYS) do DISPLAY[d.key] = d end

function ns.DisplayKind(d) return DISPLAY[d.kind] end

ns.BOSS_UNITS = { { "boss1", "Boss 1" }, { "boss2", "Boss 2" }, { "boss3", "Boss 3" },
    { "boss4", "Boss 4" }, { "boss5", "Boss 5" } }

ns.SORTS = {
    { "Default", "Game order" },
    { "ExpirationOnly", "Time left" },
    { "NameOnly", "Name" },
    { "AuraInstanceIDOnly", "Order applied" },
}

local DISPLAY_DEFAULTS = {
    name = "", on = true,
    filters = {}, boss = "any", maxDuration = 0,
    size = 40, spacing = 4, perRow = 6, max = 6, grow = "RIGHT", rows = "DOWN",
    sort = "Default", reverse = false, tooltip = "always", clickThrough = false,
    x = 0, y = 0,
}
for k, v in pairs(ns.LOOK_DEFAULTS) do DISPLAY_DEFAULTS[k] = v end

-- The unit a display watches
local function Unit(d)
    return DISPLAY[d.kind].unit or d.unit
end

-------------------------------------------------------------------------------
-- Box of a display: the room its icons can take
-------------------------------------------------------------------------------
function ns.BoxSize(d)
    local perRow = math.min(d.perRow, d.max)
    local rows = math.ceil(d.max / d.perRow)
    local w, h = ns.ElementSize(d)
    return perRow * w + (perRow - 1) * d.spacing, rows * h + (rows - 1) * d.spacing
end

-------------------------------------------------------------------------------
-- The displays of a profile: a new profile starts with one of each kind
-------------------------------------------------------------------------------
local function NewDisplay(p, key)
    local d = ns.Copy(DISPLAY_DEFAULTS)
    p.nextId = (p.nextId or 0) + 1
    d.id, d.kind, d.name = p.nextId, key, L[DISPLAY[key].name]
    for k, v in pairs(DISPLAY[key].new) do d[k] = v end
    return d
end

-- Called for every profile that is used (Core.lua)
function ns.CompleteDisplays(p)
    if not p.displays then
        p.displays = {}
        for _, kind in ipairs(ns.DISPLAYS) do p.displays[#p.displays + 1] = NewDisplay(p, kind.key) end
    end
    for _, d in ipairs(p.displays) do ns.Fill(d, DISPLAY_DEFAULTS) end
end

function ns.AddDisplay(key)
    local displays = ns.P.displays
    displays[#displays + 1] = NewDisplay(ns.P, key)
    ns.ApplyAll()
    return #displays
end

function ns.RemoveDisplay(i)
    table.remove(ns.P.displays, i)
    ns.ApplyAll()
end

-------------------------------------------------------------------------------
-- Settings to the game's words
-------------------------------------------------------------------------------
function ns.FilterString(d)
    local kind = DISPLAY[d.kind]
    local parts = { kind.auras }
    for _, f in ipairs(kind.filters) do
        local mode = d.filters[f[1]]
        if mode == "only" then
            parts[#parts + 1] = f[1]
        elseif mode == "hide" then
            parts[#parts + 1] = "!" .. f[1]
        end
    end
    return table.concat(parts, "|")
end

local function CandidateFilters(d)
    local c = {}
    if DISPLAY[d.kind].bossFilter and d.boss ~= "any" then c.isBossAura = d.boss == "only" end
    if d.maxDuration > 0 then c.maxDuration = d.maxDuration end
    return c
end

-- The corner the icons start from, and the game's growth directions
local function Corner(d)
    return (d.rows == "DOWN" and "TOP" or "BOTTOM") .. (d.grow == "LEFT" and "RIGHT" or "LEFT")
end

local function Growth(d)
    local dir = AnchorUtil.FlowDirection
    return d.grow == "LEFT" and dir.Left or dir.Right, d.rows == "DOWN" and dir.Down or dir.Up
end

-------------------------------------------------------------------------------
-- Containers, one per display id. Frames cannot be destroyed: a removed
-- display's container is switched off and hidden.
-------------------------------------------------------------------------------
local containers = {}   -- id -> { holder, box, label, container, d, buttons, preview, failed, problem }
local parts = {}        -- button -> our frames on it

-- Look of one icon. Out of combat only (the game locks icons in combat).
local function StyleButton(c, button)
    local d, p = c.d, parts[button]
    ns.StyleParts(d, p, button)
    button:EnableMouse(not d.clickThrough)
    button:SetHideTooltipInCombat(d.tooltip == "outOfCombat")
    button:SetTooltipAnchorPoint(Corner(d):find("TOP") and "ANCHOR_BOTTOMLEFT" or "ANCHOR_TOPLEFT")
end

-- The parts of a new icon. The game calls this when it makes icons (in
-- batches); fonts are set before the game binds texts to them.
local function BuildButton(c, button)
    local p = ns.BuildParts(button)
    parts[button] = p
    c.buttons[#c.buttons + 1] = button
    ns.BindParts(button, p)
    -- the game may make icons in combat, where a style change is refused
    local ok, err = pcall(StyleButton, c, button)
    if not ok then c.problem = c.problem or tostring(err) end
end

-- While unlocked a display is dragged by its box; it keeps the centre offset
local function StopDrag(c)
    c.holder:StopMovingOrSizing()
    local x, y = c.holder:GetCenter()
    local px, py = UIParent:GetCenter()
    c.d.x, c.d.y = math.floor(x - px + 0.5), math.floor(y - py + 0.5)
    ns.PlaceDisplay(c.d)
    ns.UI.RefreshAll()
end

local function CreateContainer(d)
    local c = { buttons = {}, preview = {}, d = d }
    c.holder = CreateFrame("Frame", nil, UIParent)
    c.holder:SetFrameStrata("LOW")
    c.holder:SetMovable(true)
    c.holder:SetClampedToScreen(true)
    c.holder:RegisterForDrag("LeftButton")
    c.holder:SetScript("OnDragStart", c.holder.StartMoving)
    c.holder:SetScript("OnDragStop", function() StopDrag(c) end)
    -- box and name shown while the options are open or the displays are
    -- unlocked, so empty displays can be found
    c.box = c.holder:CreateTexture(nil, "BACKGROUND")
    c.box:SetAllPoints()
    c.box:SetColorTexture(ns.ACCENT[1], ns.ACCENT[2], ns.ACCENT[3], 0.12)
    c.label = c.holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    c.label:SetPoint("BOTTOM", c.holder, "TOP", 0, 2)

    c.container = CreateFrame("AuraContainer", nil, c.holder, "CustomAuraContainerTemplate")
    c.container:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.None)
    c.container:SetUnit(Unit(d))
    local ok, err = pcall(c.container.AddAuraGroup, c.container, "Auras", ns.FilterString(d), {
        maxFrameCount = d.max,
        initializeFrame = function(button) BuildButton(c, button) end,
    })
    if not ok then
        c.container:Hide()
        c.failed = tostring(err)
    end
    containers[d.id] = c
    return c
end

-- Everything of one display to the game (out of combat)
local function Configure(c, d)
    local w, h = ns.BoxSize(d)
    c.holder:SetSize(w, h)
    c.holder:ClearAllPoints()
    c.holder:SetPoint("CENTER", UIParent, "CENTER", d.x, d.y)
    c.label:SetText(d.name)

    local container, corner = c.container, Corner(d)
    local ew, eh = ns.ElementSize(d)
    container:ClearAllPoints()
    container:SetPoint(corner, c.holder, corner)
    container:SetUnit(Unit(d))
    container:SetFlowLayoutAnchorPoint(corner)
    container:SetFlowLayoutGrowthDirection(Growth(d))
    container:SetFlowLayoutMaximumLineSize(w + 0.5)
    container:SetAuraGroupFilterString("Auras", ns.FilterString(d))
    container:SetAuraGroupCandidateFilters("Auras", CandidateFilters(d))
    container:SetAuraGroupSortMethod("Auras", AuraContainerSortMethod[d.sort] or AuraContainerSortMethod.Default,
        d.reverse and AuraContainerSortDirection.Reverse or AuraContainerSortDirection.Normal)
    container:SetAuraGroupMaxFrameCount("Auras", d.max)
    container:SetAuraGroupLayout("Auras", {
        elementWidth = ew, elementHeight = eh, elementSpacing = d.spacing, lineSpacing = d.spacing,
    })
    for _, button in ipairs(c.buttons) do StyleButton(c, button) end
end

-------------------------------------------------------------------------------
-- Preview: while the options are open or the displays are unlocked, each
-- box shows its name and sample icons, laid out as the game lays out its
-- icons. Unlocked boxes can be dragged.
-------------------------------------------------------------------------------
local PREVIEW_MAX = 20
local showBoxes = false   -- options open
local unlocked = false

local function Preview(c)
    local d = c.d
    local shown = showBoxes or unlocked
    local count = (shown and d.on) and math.min(d.max, PREVIEW_MAX) or 0
    c.box:SetShown(shown)
    c.label:SetShown(shown)
    c.holder:EnableMouse(unlocked)
    local w, h = ns.ElementSize(d)
    local corner = Corner(d)
    local sx = d.grow == "LEFT" and -1 or 1
    local sy = d.rows == "DOWN" and -1 or 1
    for i = 1, math.max(count, #c.preview) do
        local f = c.preview[i]
        if i <= count then
            if not f then
                f = CreateFrame("Frame", nil, c.holder)
                f:SetFrameLevel(c.holder:GetFrameLevel() + 20)
                f.parts = ns.BuildParts(f)
                c.preview[i] = f
            end
            ns.StyleParts(d, f.parts, f)
            ns.FillSample(f.parts, i)
            local col, row = (i - 1) % d.perRow, math.floor((i - 1) / d.perRow)
            f:ClearAllPoints()
            f:SetPoint(corner, c.holder, corner, sx * col * (w + d.spacing), sy * row * (h + d.spacing))
            f:Show()
        elseif f then
            f:Hide()
        end
    end
end

function ns.ShowBoxes(on)
    showBoxes = on
    for _, c in pairs(containers) do Preview(c) end
end

function ns.IsUnlocked() return unlocked end

-- Unlocked: every display shows sample icons and can be dragged, also with
-- the options closed
function ns.ToggleUnlock()
    unlocked = not unlocked
    for _, c in pairs(containers) do Preview(c) end
    ns.UI.RefreshAll()
end

-- A new place, live (only the box: no game call needed)
function ns.PlaceDisplay(d)
    local c = containers[d.id]
    if not c then return end
    if InCombatLockdown() then return ns.ApplyAll() end
    c.holder:ClearAllPoints()
    c.holder:SetPoint("CENTER", UIParent, "CENTER", d.x, d.y)
end

local function Apply()
    if not ns.nativeReady then return end
    local used = {}
    for _, d in ipairs(ns.P.displays) do
        used[d.id] = true
        local c = containers[d.id] or CreateContainer(d)
        c.d = d
        c.problem = c.failed
        if not c.failed then
            if d.on then
                local ok, err = pcall(Configure, c, d)
                c.problem = not ok and tostring(err) or nil
                c.holder:Show()
                c.container:SetEnabled(ok)
            else
                c.container:SetEnabled(false)
                c.holder:Hide()
            end
        end
        Preview(c)
    end
    for id, c in pairs(containers) do
        if not used[id] then
            c.container:SetEnabled(false)
            c.holder:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- Start: load the game's aura displays. A boss joining the fight changes
-- what boss1-5 are, which the containers do not follow by themselves.
-------------------------------------------------------------------------------
local function OnBossChanged()
    for _, c in pairs(containers) do
        if c.d.on and not c.failed and c.d.kind == "bossBuffs" then
            pcall(c.container.UpdateAllAuras, c.container)
        end
    end
end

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
    ev:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    ev:SetScript("OnEvent", OnBossChanged)
end

ns.Module(Start, Apply)

-------------------------------------------------------------------------------
-- Self-check lines and the login warning
-------------------------------------------------------------------------------
function ns.DisplayReport()
    local lines = {}
    for _, d in ipairs(ns.P.displays) do
        local c = containers[d.id]
        local state
        if not d.on then
            state = L["off"]
        elseif not c then
            state = "|cffff6666" .. L["not built"] .. "|r"
        elseif c.problem then
            state = "|cffff6666" .. c.problem .. "|r"
        else
            state = L["working (%d icons made)"]:format(#c.buttons)
        end
        lines[#lines + 1] = ("%s (%s): %s"):format(d.name, Unit(d), state)
    end
    return lines
end

function ns.ReportProblems()
    if not ns.nativeReady then
        ns.Print("|cffff6666" .. L["The game's aura displays could not load: %s"]:format(ns.nativeError or "?") .. "|r")
        return
    end
    for _, d in ipairs(ns.P.displays) do
        local c = containers[d.id]
        if d.on and c and c.problem then
            ns.Print("|cffff6666" .. L["The display \"%s\" does not work: %s"]:format(d.name, c.problem) .. "|r")
        end
    end
end
