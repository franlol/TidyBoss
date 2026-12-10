-------------------------------------------------------------------------------
-- TidyAuras - Options window (LibFlatyUI-1.0)
--
--   Groups  : the list of groups and the picked one (what it shows, filters,
--             layout, icons, order, place)
--   General : the game's own frames, text font
--   Profile : profiles, minimap icon, language
-- While the window is open every group shows its box and name, so empty
-- groups can be found and moved. Changes made in combat apply after it.
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local UI = ns.UI

UI.OnChange = function() UI.RefreshAll() end
local STRINGS = { confirm = "Click again to confirm", search = "Search...", accept = "Accept",
    cancel = "Cancel", reset = "Reset", none = "None" }
UI.strings = setmetatable({}, { __index = function(_, key) return L[STRINGS[key]] end })

local win
local Relabel   -- the window again in the new language (below)

local function Done()
    ns.ApplyAll()
    UI.RefreshAll()
end

-- List rows by position, kept between refreshes: the list knows a row by
-- its table (a remove asks twice on the same row)
local ROWS = setmetatable({}, { __index = function(t, i) t[i] = { index = i } return t[i] end })
local ALERT_ROWS = setmetatable({}, { __index = function(t, i) t[i] = { index = i } return t[i] end })

local function Opts(list)
    local out = {}
    for i, o in ipairs(list) do out[i] = { o[1], L[o[2]] } end
    return out
end

-------------------------------------------------------------------------------
-- Groups
-------------------------------------------------------------------------------
local UNITS = { { "boss1", "Boss 1" }, { "boss2", "Boss 2" }, { "boss3", "Boss 3" }, { "boss4", "Boss 4" },
    { "boss5", "Boss 5" }, { "player", "You" }, { "target", "Target" }, { "focus", "Focus" }, { "pet", "Pet" } }
local UNIT_NAMES = {}
for _, u in ipairs(UNITS) do UNIT_NAMES[u[1]] = u[2] end
-- Sounds can also watch every group member
local ALERT_UNITS = { { "player", "You" }, { "group", "Your group" }, { "others", "Your group, not you" },
    { "target", "Target" }, { "focus", "Focus" }, { "pet", "Pet" } }
UNIT_NAMES.group, UNIT_NAMES.others = "Your group", "Your group, not you"

local function Sel()
    local groups = ns.P.groups
    if not groups[ns.selGroup or 0] then ns.selGroup = #groups > 0 and 1 or nil end
    return groups[ns.selGroup or 0]
end
local function HasGroup() return Sel() ~= nil end
-- the picked group, or an empty stand-in while there is none (hidden cards)
local NO_GROUP = { filters = {} }
local function G() return Sel() or NO_GROUP end

-- getter / setter of a setting of the picked group
local function Field(key)
    return function() return G()[key] end,
        function(v)
            G()[key] = v
            ns.ApplyAll()
        end
end

local function Kind(kind) return function() return G().kind == kind end end

local function Seconds(v)
    if v == 0 then return L["No limit"] end
    if v < 60 then return ("%d s"):format(v) end
    return ("%d min"):format(v / 60)
end

local movers = {}
local function MoveGroup()
    local g = Sel()
    if not g then return end
    local w, h = ns.BoxSize(g)
    local key = g.id .. ":" .. w .. "x" .. h
    for _, m in pairs(movers) do m:Hide() end
    local mover = movers[key]
    if not mover then
        mover = UI.Mover({
            label = g.name, width = w, height = h, point = "CENTER",
            get = function() return g.x, g.y end,
            set = function(x, y)
                g.x, g.y = x, y
                ns.PlaceGroup(g)
            end,
            onDone = function() UI.RefreshAll() end,
        })
        movers[key] = mover
    end
    mover:Show()
end

local function BuildGroups(container)
    local left, right = UI.Split(container, 240)

    local card = left:Add(1, UI.Card(left.content, L["Icon displays"]))
    card:AddHeaderButton("plus", function(self)
        local items = {}
        for _, t in ipairs(ns.TEMPLATES) do items[#items + 1] = { t.key, L[t.name] } end
        UI.Menu(self, items, function(key)
            ns.selGroup = ns.AddGroup(key)
            UI.RefreshAll()
        end)
    end, { tip = L["New group"] })
    card:Add(UI.List(card, {
        rows = 14,
        empty = L["No groups"],
        items = function()
            local out = {}
            for i in ipairs(ns.P.groups) do out[#out + 1] = ROWS[i] end
            return out
        end,
        label = function(item) return ns.P.groups[item.index].name end,
        secondary = function(item) return L[UNIT_NAMES[ns.P.groups[item.index].unit]] end,
        off = function(item) return not ns.P.groups[item.index].on end,
        checked = function(item) return ns.P.groups[item.index].on end,
        onCheck = function(item, v)
            ns.P.groups[item.index].on = v
            Done()
        end,
        selected = function(item) return item.index == ns.selGroup end,
        onSelect = function(i)
            ns.selGroup = i
            UI.RefreshAll()
        end,
        onRemove = function(i)
            ns.RemoveGroup(i)
            if ns.selGroup and ns.selGroup >= i then ns.selGroup = math.max(1, ns.selGroup - 1) end
            UI.RefreshAll()
        end,
    }))

    -- the picked group: what it shows
    card = right:Add(1, UI.Card(right.content, ""))
    card.showIf = HasGroup
    local titled = card
    local g, s = Field("on")
    card:Add(UI.Switch(card, L["Shown"], g, s))
    g, s = Field("name")
    card:Add(UI.Input(card, L["Name"], g, function(v)
        v = strtrim(v or "")
        if v ~= "" then s(v) end
    end, { saveOnBlur = true }))
    g, s = Field("unit")
    card:Add(UI.Dropdown(card, L["Unit"], Opts(UNITS), g, s))
    g, s = Field("kind")
    card:Add(UI.Segmented(card, L["Auras"], Opts({ { "HELPFUL", "Buffs" }, { "HARMFUL", "Debuffs" } }), g, s))
    card:Add(UI.Buttons(card, { { L["Move"], MoveGroup, "accent" } }))

    -- filters: the game's own, so they work in combat
    card = right:Add(1, UI.Card(right.content, L["Filters"]))
    card.showIf = HasGroup
    local MODES = Opts({ { "any", "Any" }, { "only", "Only" }, { "hide", "Hide" } })
    for _, kind in ipairs({ "HELPFUL", "HARMFUL" }) do
        for _, f in ipairs(ns.FILTERS[kind]) do
            local key = f[1]
            card:Add(UI.Segmented(card, L[f[2]], MODES,
                function() return G().filters[key] end,
                function(v)
                    G().filters[key] = v
                    ns.ApplyAll()
                end, { showIf = Kind(kind) }))
        end
    end
    g, s = Field("boss")
    card:Add(UI.Segmented(card, L["Boss debuffs"], MODES, g, s, { showIf = Kind("HARMFUL") }))
    g, s = Field("maxDuration")
    card:Add(UI.Slider(card, L["Hide auras longer than"], 0, 600, 5, g, s,
        { format = Seconds, tip = L["Auras without a duration hide too."] }))

    -- layout
    card = right:Add(1, UI.Card(right.content, L["Layout"]))
    card.showIf = HasGroup
    g, s = Field("size")
    card:Add(UI.Slider(card, L["Icon size"], 16, 80, 1, g, s, { format = UI.px }))
    g, s = Field("spacing")
    card:Add(UI.Slider(card, L["Spacing"], 0, 20, 1, g, s, { format = UI.px }))
    g, s = Field("perRow")
    card:Add(UI.Slider(card, L["Icons per row"], 1, 20, 1, g, s))
    g, s = Field("max")
    card:Add(UI.Slider(card, L["Most icons"], 1, 40, 1, g, s))
    g, s = Field("grow")
    card:Add(UI.Segmented(card, L["Grow"], Opts({ { "LEFT", "Left" }, { "RIGHT", "Right" } }), g, s))
    g, s = Field("rows")
    card:Add(UI.Segmented(card, L["New rows"], Opts({ { "DOWN", "Down" }, { "UP", "Up" } }), g, s))

    -- icon
    local function Color(key)
        return function() return G()[key] end, function() Done() end,
            { default = function() local d = ns.LOOK_DEFAULTS[key] return { r = d.r, g = d.g, b = d.b } end }
    end
    local function TextCards(title, show, size, point, x, y, color)
        card = right:Add(1, UI.Card(right.content, L[title], nil, { fold = true, folded = true }))
        card.showIf = HasGroup
        local on = function() return G()[show] end
        g, s = Field(show)
        card:Add(UI.Switch(card, L["Show"], g, s))
        if size then
            g, s = Field(size)
            card:Add(UI.Slider(card, L["Text size"], 0, 32, 1, g, s, { enableIf = on,
                format = function(v) return v == 0 and L["Auto"] or UI.px(v) end }))
        end
        if point then
            g, s = Field(point)
            card:Add(UI.Dropdown(card, L["Position"], Opts(ns.TEXT_POINTS), g, s, { enableIf = on }))
            g, s = Field(x)
            card:Add(UI.Slider(card, L["Move sideways"], -40, 40, 1, g, s, { enableIf = on, format = UI.px }))
            g, s = Field(y)
            card:Add(UI.Slider(card, L["Move up or down"], -40, 40, 1, g, s, { enableIf = on, format = UI.px }))
        end
        if color then
            local cg, cs, copts = Color(color)
            copts.enableIf = on
            card:Add(UI.Swatch(card, L["Color"], cg, cs, copts))
        end
        return card, on
    end

    card = right:Add(1, UI.Card(right.content, L["Icon"], nil, { fold = true, folded = true }))
    card.showIf = HasGroup
    g, s = Field("zoom")
    card:Add(UI.Slider(card, L["Zoom"], 0, 20, 1, g, s, { format = function(v) return v .. "%" end }))
    g, s = Field("borderSize")
    card:Add(UI.Slider(card, L["Dark frame"], 0, 4, 1, g, s, { format = UI.px }))
    g, s = Field("border")
    card:Add(UI.Switch(card, L["Border by dispel type"], g, s))
    g, s = Field("swipe")
    card:Add(UI.Switch(card, L["Clock sweep"], g, s))
    local swipe = function() return G().swipe end
    g, s = Field("swipeAlpha")
    card:Add(UI.Slider(card, L["Sweep darkness"], 0, 100, 5, g, s, { sub = true, enableIf = swipe,
        format = function(v) return v .. "%" end }))
    g, s = Field("swipeReverse")
    card:Add(UI.Switch(card, L["Sweep fills up"], g, s, { sub = true, enableIf = swipe }))

    TextCards("Time left", "timer", "timerSize", "timerPoint", "timerX", "timerY")
    TextCards("Stacks", "stacks", "stacksSize", "stacksPoint", "stacksX", "stacksY", "stacksColor")

    local barCard, barOn = TextCards("Time bar", "bar")
    g, s = Field("barSide")
    barCard:Add(UI.Segmented(barCard, L["Side"], Opts({ { "BOTTOM", "Below the icon" }, { "TOP", "Above the icon" } }),
        g, s, { enableIf = barOn }))
    g, s = Field("barHeight")
    barCard:Add(UI.Slider(barCard, L["Height"], 2, 16, 1, g, s, { enableIf = barOn, format = UI.px }))
    g, s = Field("barTexture")
    barCard:Add(UI.Dropdown(barCard, L["Texture"], function() return UI.MediaList("statusbar") end,
        function() return G().barTexture ~= "" and UI.ResolveMedia(G().barTexture) or nil end, s, { enableIf = barOn }))
    local cg, cs, copts = Color("barColor")
    copts.enableIf = barOn
    barCard:Add(UI.Swatch(barCard, L["Color"], cg, cs, copts))

    local nameCard, nameOn = TextCards("Spell name", "spellName", "nameSize", nil, nil, nil, "nameColor")
    g, s = Field("nameWidth")
    nameCard:Add(UI.Slider(nameCard, L["Width"], 30, 250, 5, g, s, { enableIf = nameOn, format = UI.px }))

    TextCards("Caster", "caster", "casterSize", "casterPoint", "casterX", "casterY")

    -- mouse
    card = right:Add(1, UI.Card(right.content, L["Mouse"], nil, { fold = true, folded = true }))
    card.showIf = HasGroup
    local mouse = function() return not G().clickThrough end
    g, s = Field("clickThrough")
    card:Add(UI.Check(card, L["Click-through"], g, s, { tip = L["No tooltip and no clicks: the mouse goes to what is behind."] }))
    g, s = Field("tooltip")
    card:Add(UI.Segmented(card, L["Tooltip"], Opts({ { "always", "Always" }, { "outOfCombat", "Out of combat" } }),
        g, s, { sub = true, enableIf = mouse }))
    g, s = Field("cancel")
    card:Add(UI.Check(card, L["Right-click cancels"], g, s,
        { sub = true, enableIf = function() return mouse() and ns.CanCancel(G()) end }))

    -- order
    card = right:Add(1, UI.Card(right.content, L["Order"]))
    card.showIf = HasGroup
    g, s = Field("sort")
    card:Add(UI.Dropdown(card, L["Sort by"], Opts(ns.SORTS), g, s))
    g, s = Field("reverse")
    card:Add(UI.Check(card, L["Reverse"], g, s))

    local refresh = UI.OnRefresh
    UI.OnRefresh = function()
        if refresh then refresh() end
        if Sel() then titled.title:SetText(Sel().name) end
    end

    left:Layout()
    right:Layout()
end

-------------------------------------------------------------------------------
-- Alerts: a sound when one spell appears, stacks up or ends
-------------------------------------------------------------------------------
local spellStatus = ""

local function SelAlert()
    local alerts = ns.P.alerts
    if not alerts[ns.selAlert or 0] then ns.selAlert = #alerts > 0 and 1 or nil end
    return alerts[ns.selAlert or 0]
end
local function HasAlert() return SelAlert() ~= nil end
local NO_ALERT = {}
local function A() return SelAlert() or NO_ALERT end

local function AlertField(key)
    return function() return A()[key] end,
        function(v)
            A()[key] = v
            ns.ApplyAll()
        end
end

local function SoundList()
    local out = { { ns.RAID_WARNING, L["Raid warning"] } }
    for _, o in ipairs(UI.MediaList("sound")) do out[#out + 1] = o end
    return out
end

local function BuildAlerts(container)
    local left, right = UI.Split(container, 240)

    local card = left:Add(1, UI.Card(left.content, L["Alerts"]))
    card:AddHeaderButton("plus", function()
        ns.selAlert = ns.NewAlert()
        spellStatus = ""
        UI.RefreshAll()
    end, { tip = L["New alert"] })
    card:Add(UI.List(card, {
        rows = 14,
        lead = "icon",
        empty = L["No alerts yet"],
        items = function()
            local out = {}
            for i in ipairs(ns.P.alerts) do out[#out + 1] = ALERT_ROWS[i] end
            return out
        end,
        label = function(item) return ns.P.alerts[item.index].name or L["New alert"] end,
        icon = function(item) return ns.SpellIcon(ns.P.alerts[item.index]) end,
        secondary = function(item) return L[UNIT_NAMES[ns.P.alerts[item.index].unit]] end,
        tag = function(item)
            if ns.alertProblems[ns.P.alerts[item.index]] then return L["Error"], { 1, 0.4, 0.4 } end
        end,
        off = function(item) return not ns.P.alerts[item.index].on end,
        checked = function(item) return ns.P.alerts[item.index].on end,
        onCheck = function(item, v)
            ns.P.alerts[item.index].on = v
            Done()
        end,
        selected = function(item) return item.index == ns.selAlert end,
        onSelect = function(i)
            ns.selAlert = i
            spellStatus = ""
            UI.RefreshAll()
        end,
        onRemove = function(i)
            ns.RemoveAlert(i)
            if ns.selAlert and ns.selAlert >= i then ns.selAlert = math.max(1, ns.selAlert - 1) end
            UI.RefreshAll()
        end,
    }))
    card:Add(UI.Note(card, L["The game plays these sounds itself, so they work in combat, also for debuffs the game hides from addons."]))

    card = right:Add(1, UI.Card(right.content, ""))
    card.showIf = HasAlert
    local titled = card
    local g, s = AlertField("on")
    card:Add(UI.Switch(card, L["On"], g, s))
    card:Add(UI.Input(card, L["Spell (name or ID)"], function() return A().name or "" end, function(v)
        local id, name = ns.ResolveSpell(v)
        if id then
            A().spell, A().name = id, name
            spellStatus = ""
            ns.ApplyAll()
        elseif v and strtrim(v) ~= "" then
            spellStatus = L["Spell not found: %s"]:format(strtrim(v))
        end
        UI.RefreshAll()
    end, { saveOnBlur = true }))
    local status = UI.Note(card, "", { sub = true, showIf = function()
        return spellStatus ~= "" or ns.alertProblems[A()] ~= nil or A().spell ~= nil
    end })
    card:Add(status)
    g, s = AlertField("unit")
    card:Add(UI.Dropdown(card, L["Unit"], Opts(ALERT_UNITS), g, s))
    g, s = AlertField("when")
    card:Add(UI.Segmented(card, L["When"],
        Opts({ { "Added", "Appears" }, { "ApplicationsIncreased", "Stacks up" }, { "Removed", "Ends" } }), g, s))
    g, s = AlertField("sound")
    card:Add(UI.Dropdown(card, L["Sound"], SoundList, function()
        local v = A().sound
        return type(v) == "string" and UI.ResolveMedia(v) or v
    end, s))
    g, s = AlertField("channel")
    card:Add(UI.Dropdown(card, L["Channel"], Opts(ns.CHANNELS), g, s))
    card:Add(UI.Buttons(card, { { L["Test"], function() ns.TestAlert(A()) end, "accent" } }))

    local refresh = UI.OnRefresh
    UI.OnRefresh = function()
        if refresh then refresh() end
        local a = SelAlert()
        if not a then return end
        titled.title:SetText(a.name or L["New alert"])
        local text
        if spellStatus ~= "" then
            text = "|cffff7359" .. spellStatus .. "|r"
        elseif ns.alertProblems[a] then
            text = "|cffff7359" .. ns.alertProblems[a] .. "|r"
        elseif a.spell then
            text = L["Spell ID: %d"]:format(a.spell)
        end
        status:SetText(text or "")
    end

    left:Layout()
    right:Layout()
end

-------------------------------------------------------------------------------
-- Raids: every known boss aura, each with its own sounds, unit, role and icon
-------------------------------------------------------------------------------
local selRaid, selBoss, selSpell = 1, 1, 1
local search = ""
local closedRaids = {}

local function SpellName(spell) return C_Spell.GetSpellName(spell[1]) or spell[2] end

local function Matches(text)
    return search == "" or text:lower():find(search, 1, true) ~= nil
end

local function SpellShown(spell)
    return Matches(SpellName(spell)) or Matches(tostring(spell[1]))
end

local function BossShown(boss)
    if Matches(boss.name) then return true end
    for _, spell in ipairs(boss.spells) do
        if SpellShown(spell) then return true end
    end
end

local function Boss()
    local raid = ns.RAIDS[selRaid] or ns.RAIDS[1]
    return raid.bosses[selBoss] or raid.bosses[1]
end

local function Spells()
    local boss, out = Boss(), {}
    local all = Matches(boss.name)
    for _, spell in ipairs(boss.spells) do
        if all or SpellShown(spell) then out[#out + 1] = spell end
    end
    return out
end

local function Spell()
    local list = Spells()
    if not list[selSpell] then selSpell = 1 end
    return list[selSpell]
end
local function HasSpell() return Spell() ~= nil end

local function CountOn(boss)
    local n = 0
    for _, spell in ipairs(boss.spells) do
        if ns.RaidGet(spell, "on") then n = n + 1 end
    end
    return n
end

-- A setting of the picked spell
local function SpellField(key)
    return function() return Spell() and ns.RaidGet(Spell(), key) end,
        function(v)
            ns.RaidSet(Spell(), key, v)
            UI.RefreshAll()
        end
end

local function RaidField(key)
    return function() return ns.P.raid[key] end,
        function(v)
            ns.P.raid[key] = v
            Done()
        end
end

local ROLE_NAMES = { any = "Any role", TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }

local function WithDefault(list)
    return function()
        local out = { { "default", L["Default"] } }
        for _, o in ipairs(type(list) == "function" and list() or list) do out[#out + 1] = o end
        return out
    end
end

local function ShownSound(v)
    return type(v) == "string" and v ~= "default" and UI.ResolveMedia(v) or v
end

local THROTTLES = {}
for i = 0, 5 do THROTTLES[#THROTTLES + 1] = { i, i == 0 and L["Every time"] or L["At most every %d s"]:format(i) } end

local function BuildRaids(container)
    local left, right = UI.Split(container, 240)
    local raidOn = function() return ns.P.raid.on end

    -- Left: raids and bosses
    local card = left:Add(1, UI.Card(left.content, L["Raids"]))
    card:Add(UI.SearchBox(card, L["Boss, spell or ID"], function(text)
        search = strtrim(text or ""):lower()
        selSpell = 1
        UI.RefreshAll()
    end))
    card:Add(UI.List(card, {
        rows = 21,
        empty = L["Nothing found"],
        items = function()
            local out = {}
            for ri, raid in ipairs(ns.RAIDS) do
                local bosses = {}
                for bi, boss in ipairs(raid.bosses) do
                    if BossShown(boss) then bosses[#bosses + 1] = { boss = boss, ri = ri, bi = bi } end
                end
                if #bosses > 0 then
                    local closed = closedRaids[ri] and search == ""
                    out[#out + 1] = { header = true, label = raid.name, count = #bosses, closed = closed, ri = ri }
                    if not closed then
                        for _, b in ipairs(bosses) do out[#out + 1] = b end
                    end
                end
            end
            return out
        end,
        label = function(item) return item.boss.name end,
        secondary = function(item)
            local boss = item.boss
            if #boss.spells == 0 then return L["no data"] end
            return CountOn(boss) .. "/" .. #boss.spells
        end,
        off = function(item) return #item.boss.spells == 0 or not ns.P.raid.on end,
        selected = function(item) return item.ri == selRaid and item.bi == selBoss end,
        onSelect = function(_, item)
            selRaid, selBoss, selSpell = item.ri, item.bi, 1
            UI.RefreshAll()
        end,
        onToggle = function(item)
            closedRaids[item.ri] = not closedRaids[item.ri]
            UI.RefreshAll()
        end,
    }))

    -- Right, 1: defaults for every raid aura
    card = right:Add(1, UI.Card(right.content, L["Raid defaults"], nil, {
        fold = true, folded = true, store = ns.db, key = "raidDefaultsFolded",
        summary = function()
            if not ns.P.raid.on then return L["Off"] end
            return L[ROLE_NAMES[ns.PlayerRole()]] .. (ns.P.raid.role == "auto" and (" (" .. L["auto"] .. ")") or "")
        end,
    }))
    local g, s = RaidField("on")
    card:Add(UI.Switch(card, L["Raid aura sounds"], g, s))
    g, s = RaidField("sound")
    card:Add(UI.Dropdown(card, L["Sound on you"], SoundList, function() return ShownSound(ns.P.raid.sound) end, s,
        { enableIf = raidOn }))
    g, s = RaidField("soundOthers")
    card:Add(UI.Dropdown(card, L["Sound on others"], SoundList, function() return ShownSound(ns.P.raid.soundOthers) end, s,
        { enableIf = raidOn }))
    g, s = RaidField("channel")
    card:Add(UI.Dropdown(card, L["Channel"], Opts(ns.CHANNELS), g, s, { enableIf = raidOn }))
    g, s = RaidField("throttle")
    card:Add(UI.Dropdown(card, L["Repeat"], THROTTLES, g, s, { enableIf = raidOn }))
    g, s = RaidField("role")
    card:Add(UI.Dropdown(card, L["Your role"], function()
        local out = { { "auto", L["From your spec"] } }
        for _, r in ipairs(ns.ROLES) do out[#out + 1] = { r, L[ROLE_NAMES[r]] } end
        return out
    end, g, s, { enableIf = raidOn }))
    card:Add(UI.Buttons(card, {
        { L["Test on you"], function() ns.TestAlert({ sound = ns.P.raid.sound, channel = ns.P.raid.channel }) end, "accent" },
        { L["Test on others"], function() ns.TestAlert({ sound = ns.P.raid.soundOthers, channel = ns.P.raid.channel }) end },
    }))

    -- Right, 2: the boss and its auras
    card = right:Add(1, UI.Card(right.content, ""))
    local bossCard = card
    card:Add(UI.Buttons(card, {
        { L["Picked"], function() ns.RaidPreset(Boss(), "picked") UI.RefreshAll() end },
        { L["All"], function() ns.RaidPreset(Boss(), "all") UI.RefreshAll() end },
        { L["None"], function() ns.RaidPreset(Boss(), "none") UI.RefreshAll() end },
    }))
    card:Add(UI.List(card, {
        rows = 8,
        lead = "icon",
        empty = L["No data yet for this boss"],
        columns = { L["Aura"], L["Role"], "" },
        items = Spells,
        label = function(spell) return SpellName(spell) end,
        icon = function(spell) return C_Spell.GetSpellTexture(spell[1]) end,
        spell = function(spell) return spell[1] end,
        secondary = function(spell)
            local role = ns.RaidGet(spell, "role")
            return role ~= "any" and L[ROLE_NAMES[role]] or ""
        end,
        tag = function(spell)
            if ns.alertProblems[spell] then return L["Error"], { 1, 0.4, 0.4 } end
            if spell[3] == "buff" then return L["Boss buff"], { 0.55, 0.75, 1 } end
            local you, others = ns.RaidGet(spell, "onYou"), ns.RaidGet(spell, "onOthers")
            if you and others then return L["You + others"], { 1, 0.78, 0.3 } end
            if others then return L["On others"], { 0.6, 0.85, 0.5 } end
            if you then return L["On you"], { 1, 0.6, 0.4 } end
            return L["Silent"], { 0.5, 0.5, 0.5 }
        end,
        off = function(spell) return not ns.RaidGet(spell, "on") or not ns.P.raid.on end,
        checked = function(spell) return ns.RaidGet(spell, "on") end,
        onCheck = function(spell, v)
            ns.RaidSet(spell, "on", v)
            UI.RefreshAll()
        end,
        selected = function(_, i) return i == selSpell end,
        onSelect = function(i)
            selSpell = i
            UI.RefreshAll()
        end,
    }))

    -- Right, 3: the picked aura
    card = right:Add(1, UI.Card(right.content, ""))
    card.showIf = HasSpell
    local spellCard = card
    local on = function() return Spell() and ns.RaidGet(Spell(), "on") end

    g, s = SpellField("on")
    card:Add(UI.Switch(card, L["On"], g, s))
    g, s = SpellField("role")
    card:Add(UI.Dropdown(card, L["Only when you are"], function()
        local out = { { "any", L["Any role"] } }
        for _, r in ipairs(ns.ROLES) do out[#out + 1] = { r, L[ROLE_NAMES[r]] } end
        return out
    end, g, s, { enableIf = on }))
    g, s = SpellField("channel")
    card:Add(UI.Dropdown(card, L["Channel"], WithDefault(Opts(ns.CHANNELS)), g, s, { enableIf = on }))
    g, s = SpellField("throttle")
    card:Add(UI.Dropdown(card, L["Repeat"], WithDefault(THROTTLES), g, s, { enableIf = on }))
    card:Add(UI.Buttons(card, {
        { L["Reset"], function()
            ns.RaidReset(Spell())
            UI.RefreshAll()
        end },
    }))

    -- Right, 4-6: the sides of the picked aura, each with its own sounds
    local function IsKind(kind) return function() return Spell() and Spell()[3] == kind end end
    local function SideCard(title, side, showIf, switchKey)
        card = right:Add(1, UI.Card(right.content, L[title]))
        card.showIf = function() return HasSpell() and showIf() end
        local sideOn = function() return on() and ns.RaidSideOn(Spell(), side) end
        if switchKey then
            g, s = SpellField(switchKey)
            card:Add(UI.Switch(card, L["Play sounds"], g, s, { enableIf = on }))
            if side == "others" then
                card:Add(UI.Note(card, L["Plays for anyone in your group, without saying who."], { sub = true }))
            end
            if side == "you" then
                g, s = SpellField("icon")
                card:Add(UI.Switch(card, L["Show icon"], g, s, {
                    enableIf = function() return on() and ns.RaidIconPossible(Spell()) end }))
                card:Add(UI.Note(card, L["The game hides this debuff from addons: sound only."], { sub = true,
                    showIf = function() return HasSpell() and not ns.RaidIconPossible(Spell()) end }))
            end
        else
            g, s = SpellField("unit")
            card:Add(UI.Dropdown(card, L["Unit"], Opts({ { "boss1", "Boss 1" }, { "boss2", "Boss 2" }, { "boss3", "Boss 3" },
                { "target", "Target" }, { "focus", "Focus" } }), g, s, { enableIf = on }))
        end
        for _, when in ipairs(ns.TRIGGERS) do
            local label = ({ Added = "When it appears", ApplicationsIncreased = "When it stacks up", Removed = "When it ends" })[when]
            g, s = SpellField(ns.RaidKey(side, when))
            local trig = g
            card:Add(UI.Switch(card, L[label], g, s, { enableIf = sideOn }))
            g, s = SpellField(ns.RaidKey(side, "sound" .. when))
            local sg = g
            card:Add(UI.Dropdown(card, L["Sound"], WithDefault(SoundList), function() return ShownSound(sg()) end, s, {
                sub = true, enableIf = function() return sideOn() and trig() end }))
        end
        card:Add(UI.Buttons(card, {
            { L["Test"], function()
                local channel = ns.RaidGet(Spell(), "channel")
                ns.TestAlert({ sound = ns.RaidSound(Spell(), side, "Added"),
                    channel = channel == "default" and ns.P.raid.channel or channel })
            end, "accent" },
        }))
    end
    SideCard("On you", "you", IsKind("debuff"), "onYou")
    SideCard("On someone else in your group", "others", IsKind("debuff"), "onOthers")
    SideCard("On the boss", "unit", IsKind("buff"))

    local refresh = UI.OnRefresh
    UI.OnRefresh = function()
        if refresh then refresh() end
        bossCard.title:SetText(Boss().name)
        local sp = Spell()
        if sp then
            local text = SpellName(sp) .. "  |cff808080" .. sp[1] .. "|r"
            if ns.RaidChanged(sp) then text = text .. "  |cffffc74d" .. L["changed"] .. "|r" end
            spellCard.title:SetText(text)
        end
    end

    left:Layout()
    right:Layout()
end

-------------------------------------------------------------------------------
-- General
-------------------------------------------------------------------------------
local function BuildGeneral(container)
    local page = UI.Page(container, 2)

    local card = page:Add(1, UI.Card(page.content, L["Text"]))
    card:Add(UI.Dropdown(card, L["Font"], function() return UI.MediaList("font") end,
        function() return UI.ResolveMedia(ns.P.font) end,
        function(v) ns.P.font = v ns.ApplyAll() end))
    card:Add(UI.Segmented(card, L["Outline"],
        Opts({ { "", "None" }, { "OUTLINE", "Thin" }, { "THICKOUTLINE", "Thick" } }),
        function() return ns.P.outline end, function(v) ns.P.outline = v ns.ApplyAll() end))

    page:Layout()
end

-------------------------------------------------------------------------------
-- Profile
-------------------------------------------------------------------------------
local function BuildProfile(container)
    local page = UI.Page(container, 2)
    local other

    local function Names(skipCurrent)
        return function()
            local out = {}
            for _, name in ipairs(ns.ProfileNames()) do
                if not (skipCurrent and name == ns.profileName) then out[#out + 1] = { name, name } end
            end
            return out
        end
    end
    local hasOther = function() return other ~= nil and ns.db.profiles[other] ~= nil end

    local card = page:Add(1, UI.Card(page.content, L["Profile"]))
    card:Add(UI.Dropdown(card, L["In use"], Names(false), function() return ns.profileName end,
        function(v)
            ns.selGroup = 1
            ns.UseProfile(v)
        end))
    card:Add(UI.Input(card, L["New profile"], function() return "" end, function(v)
        v = strtrim(v or "")
        if v ~= "" then
            ns.selGroup = 1
            ns.UseProfile(v)
        end
    end))
    card:Add(UI.Buttons(card, {
        { L["Reset"], function()
            ns.selGroup = 1
            ns.ResetProfile()
            UI.RefreshAll()
        end, "danger", confirm = true },
    }))

    card = page:Add(1, UI.Card(page.content, L["Other profiles"]))
    card:Add(UI.Dropdown(card, L["Profile"], Names(true), function() return other end,
        function(v) other = v end))
    card:Add(UI.Buttons(card, {
        { L["Copy into this one"], function()
            ns.selGroup = 1
            ns.CopyProfile(other)
            UI.RefreshAll()
        end, nil, confirm = true },
        { L["Delete"], function()
            ns.DeleteProfile(other)
            other = nil
            UI.RefreshAll()
        end, "danger", confirm = true },
    }, { enableIf = hasOther }))

    card = page:Add(2, UI.Card(page.content, L["Addon"]))
    card:Add(UI.Check(card, L["Minimap icon"], function() return not ns.db.icon.hide end,
        function(v) ns.SetMinimapIcon(v) end))
    card:Add(UI.Segmented(card, L["Language"], { { "enUS", "English" }, { "esES", "Español" } },
        function() return ns.language end, function(v)
            if v == ns.language then return end
            ns.SetLanguagePref(v)
            C_Timer.After(0, Relabel)
        end))

    page:Layout()
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local function ShowPending()
    if not win then return end
    if ns.pending then
        win:SetIndicator(L["Applies after combat"], { 1, 0.6, 0.2 }, true)
    else
        win:SetIndicator(nil)
    end
end
ns.OnPending = ShowPending

local function Build()
    UI.OnRefresh = nil
    win = UI.Window({ name = "TidyAurasOptions", title = "TidyAuras", version = ns.version,
        width = 900, height = 620, navWidth = 120 })
    local window = win
    UI.OnRefresh = function()
        window:SetSubtitle(L["Profile: %s"]:format(ns.profileName or ""))
    end
    win:HookScript("OnShow", function() ns.ShowBoxes(true) end)
    win:HookScript("OnHide", function()
        ns.ShowBoxes(false)
        for _, m in pairs(movers) do m:Hide() end
    end)
    win:AddNav("raids", L["Raids"], BuildRaids)
    win:AddNav("alerts", L["Your spells"], BuildAlerts)
    win:AddNav("groups", L["Icons"], BuildGroups)
    win:AddNav("general", L["General"], BuildGeneral)
    win:AddNav("profile", L["Profile"], BuildProfile)
    win:Select("groups")
    ShowPending()
end

-- a new language: the window is built again where it was, on the same page
Relabel = function()
    local old, page = win, win.current
    local point = { old:GetPoint(1) }
    old:Hide()
    Build()
    if point[1] then
        win:ClearAllPoints()
        win:SetPoint(unpack(point))
    end
    win:Select(page)
    win:Show()
end

function ns.ToggleOptions()
    if not win then
        Build()
        win:Show()
        return
    end
    win:Toggle()
end
