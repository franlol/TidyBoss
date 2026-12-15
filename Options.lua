-------------------------------------------------------------------------------
-- TidyBoss - Options window (LibFlatyUI-1.0)
--
--   Raids   : every boss aura and its sounds, raid-wide sound defaults
--   Icons   : the icon displays (boss buffs, debuffs on you): filters,
--             layout, look, place
--   General : text font
--   Profile : profiles, minimap icon, language
-- While the window is open every display shows its box, name and sample
-- icons. Changes made in combat apply after it.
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

local function Opts(list)
    local out = {}
    for i, o in ipairs(list) do out[i] = { o[1], L[o[2]] } end
    return out
end

-------------------------------------------------------------------------------
-- Icons
-------------------------------------------------------------------------------
local selDisplay = 1

local function Sel()
    local displays = ns.P.displays
    if not displays[selDisplay] then selDisplay = math.max(1, #displays) end
    return displays[selDisplay]
end
local function HasDisplay() return Sel() ~= nil end
-- the picked display, or an empty stand-in while there is none (hidden cards)
local NO_DISPLAY = { filters = {}, kind = "bossBuffs" }
local function D() return Sel() or NO_DISPLAY end
local function IsKind(key) return function() return D().kind == key end end

-- getter / setter of a setting of the picked display
local function Field(key)
    return function() return D()[key] end,
        function(v)
            D()[key] = v
            ns.ApplyAll()
        end
end

local function Seconds(v)
    if v == 0 then return L["No limit"] end
    if v < 60 then return ("%d s"):format(v) end
    return ("%d min"):format(v / 60)
end

-- One mover per display (keyed by its table: profiles reuse ids), sized
-- to its box when shown
local movers = {}
local function MoveDisplay()
    local d = Sel()
    if not d then return end
    for _, m in pairs(movers) do m:Hide() end
    local mover = movers[d]
    if not mover then
        mover = UI.Mover({
            label = d.name, point = "CENTER",
            get = function() return d.x, d.y end,
            set = function(x, y)
                d.x, d.y = x, y
                ns.PlaceDisplay(d)
            end,
            onDone = function() UI.RefreshAll() end,
        })
        movers[d] = mover
    end
    mover:SetSize(ns.BoxSize(d))
    mover:Show()
end

local function BuildDisplays(container)
    local left, right = UI.Split(container, 240)

    local card = left:Add(1, UI.Card(left.content, L["Icon displays"]))
    card:AddHeaderButton("plus", function(self)
        UI.Menu(self, Opts((function()
            local out = {}
            for _, k in ipairs(ns.DISPLAYS) do out[#out + 1] = { k.key, k.name } end
            return out
        end)()), function(key)
            selDisplay = ns.AddDisplay(key)
            UI.RefreshAll()
        end)
    end, { tip = L["New display"] })
    card:Add(UI.List(card, {
        rows = 14,
        empty = L["No displays"],
        items = function()
            local out = {}
            for i in ipairs(ns.P.displays) do out[#out + 1] = ROWS[i] end
            return out
        end,
        label = function(item) return ns.P.displays[item.index].name end,
        secondary = function(item) return L[ns.DisplayKind(ns.P.displays[item.index]).name] end,
        off = function(item) return not ns.P.displays[item.index].on end,
        checked = function(item) return ns.P.displays[item.index].on end,
        onCheck = function(item, v)
            ns.P.displays[item.index].on = v
            Done()
        end,
        selected = function(item) return item.index == selDisplay end,
        onSelect = function(i)
            selDisplay = i
            UI.RefreshAll()
        end,
        onRemove = function(i)
            ns.RemoveDisplay(i)
            if selDisplay >= i then selDisplay = math.max(1, selDisplay - 1) end
            UI.RefreshAll()
        end,
    }))

    -- the picked display: what it shows
    card = right:Add(1, UI.Card(right.content, ""))
    card.showIf = HasDisplay
    local titled = card
    local g, s = Field("on")
    card:Add(UI.Switch(card, L["Shown"], g, s))
    g, s = Field("name")
    card:Add(UI.Input(card, L["Name"], g, function(v)
        v = strtrim(v or "")
        if v ~= "" then s(v) end
    end, { saveOnBlur = true }))
    g, s = Field("unit")
    card:Add(UI.Dropdown(card, L["Boss"], Opts(ns.BOSS_UNITS), g, s, { showIf = IsKind("bossBuffs") }))
    card:Add(UI.Buttons(card, { { L["Move"], MoveDisplay, "accent" } }))

    -- filters: the game's own, so they work in combat
    card = right:Add(1, UI.Card(right.content, L["Filters"]))
    card.showIf = HasDisplay
    local MODES = Opts({ { "any", "Any" }, { "only", "Only" }, { "hide", "Hide" } })
    for _, kind in ipairs(ns.DISPLAYS) do
        for _, f in ipairs(kind.filters) do
            local key = f[1]
            card:Add(UI.Segmented(card, L[f[2]], MODES,
                function() return D().filters[key] or "any" end,
                function(v)
                    D().filters[key] = v
                    ns.ApplyAll()
                end, { showIf = IsKind(kind.key) }))
        end
    end
    g, s = Field("boss")
    card:Add(UI.Segmented(card, L["Boss debuffs"], MODES, g, s, { showIf = IsKind("myDebuffs") }))
    g, s = Field("maxDuration")
    card:Add(UI.Slider(card, L["Hide auras longer than"], 0, 600, 5, g, s,
        { format = Seconds, tip = L["Auras without a duration hide too."] }))

    -- layout
    card = right:Add(1, UI.Card(right.content, L["Layout"]))
    card.showIf = HasDisplay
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

    -- look: a folded card per part of the icon
    local function Color(key)
        return function() return D()[key] end, function() Done() end,
            { default = function() local c = ns.LOOK_DEFAULTS[key] return { r = c.r, g = c.g, b = c.b } end }
    end
    local function PartCard(title, show, size, point, x, y, color)
        card = right:Add(1, UI.Card(right.content, L[title], nil, { fold = true, folded = true }))
        card.showIf = HasDisplay
        local on = function() return D()[show] end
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
    card.showIf = HasDisplay
    g, s = Field("zoom")
    card:Add(UI.Slider(card, L["Zoom"], 0, 20, 1, g, s, { format = function(v) return v .. "%" end }))
    g, s = Field("borderSize")
    card:Add(UI.Slider(card, L["Dark frame"], 0, 4, 1, g, s, { format = UI.px }))
    g, s = Field("border")
    card:Add(UI.Switch(card, L["Border by dispel type"], g, s))
    g, s = Field("swipe")
    card:Add(UI.Switch(card, L["Clock sweep"], g, s))
    local swipe = function() return D().swipe end
    g, s = Field("swipeAlpha")
    card:Add(UI.Slider(card, L["Sweep darkness"], 0, 100, 5, g, s, { sub = true, enableIf = swipe,
        format = function(v) return v .. "%" end }))
    g, s = Field("swipeReverse")
    card:Add(UI.Switch(card, L["Sweep fills up"], g, s, { sub = true, enableIf = swipe }))

    PartCard("Time left", "timer", "timerSize", "timerPoint", "timerX", "timerY")
    PartCard("Stacks", "stacks", "stacksSize", "stacksPoint", "stacksX", "stacksY", "stacksColor")

    local barCard, barOn = PartCard("Time bar", "bar")
    g, s = Field("barSide")
    barCard:Add(UI.Segmented(barCard, L["Side"], Opts({ { "BOTTOM", "Below the icon" }, { "TOP", "Above the icon" } }),
        g, s, { enableIf = barOn }))
    g, s = Field("barHeight")
    barCard:Add(UI.Slider(barCard, L["Height"], 2, 16, 1, g, s, { enableIf = barOn, format = UI.px }))
    g, s = Field("barTexture")
    barCard:Add(UI.Dropdown(barCard, L["Texture"], function() return UI.MediaList("statusbar") end,
        function() return D().barTexture ~= "" and UI.ResolveMedia(D().barTexture) or nil end, s, { enableIf = barOn }))
    local cg, cs, copts = Color("barColor")
    copts.enableIf = barOn
    barCard:Add(UI.Swatch(barCard, L["Color"], cg, cs, copts))

    local nameCard, nameOn = PartCard("Spell name", "spellName", "nameSize", nil, nil, nil, "nameColor")
    g, s = Field("nameWidth")
    nameCard:Add(UI.Slider(nameCard, L["Width"], 30, 250, 5, g, s, { enableIf = nameOn, format = UI.px }))

    PartCard("Caster", "caster", "casterSize", "casterPoint", "casterX", "casterY")

    -- mouse
    card = right:Add(1, UI.Card(right.content, L["Mouse"], nil, { fold = true, folded = true }))
    card.showIf = HasDisplay
    g, s = Field("clickThrough")
    card:Add(UI.Check(card, L["Click-through"], g, s, { tip = L["No tooltip and no clicks: the mouse goes to what is behind."] }))
    g, s = Field("tooltip")
    card:Add(UI.Segmented(card, L["Tooltip"], Opts({ { "always", "Always" }, { "outOfCombat", "Out of combat" } }),
        g, s, { sub = true, enableIf = function() return not D().clickThrough end }))

    -- order
    card = right:Add(1, UI.Card(right.content, L["Order"]))
    card.showIf = HasDisplay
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
-- Sounds to pick: the game's raid warning, then the shared sound list
-------------------------------------------------------------------------------
local function SoundList()
    local out = { { ns.RAID_WARNING, L["Raid warning"] } }
    for _, o in ipairs(UI.MediaList("sound")) do out[#out + 1] = o end
    return out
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
        { L["Test on you"], function() ns.PlayTestSound(ns.P.raid.sound, ns.P.raid.channel) end, "accent" },
        { L["Test on others"], function() ns.PlayTestSound(ns.P.raid.soundOthers, ns.P.raid.channel) end },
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
            if ns.soundProblems[spell] then return L["Error"], { 1, 0.4, 0.4 } end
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
    local function SpellIs(kind) return function() return Spell() and Spell()[3] == kind end end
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
                ns.PlayTestSound(ns.RaidSound(Spell(), side, "Added"), ns.RaidChannel(Spell()))
            end, "accent" },
        }))
    end
    SideCard("On you", "you", SpellIs("debuff"), "onYou")
    SideCard("On someone else in your group", "others", SpellIs("debuff"), "onOthers")
    SideCard("On the boss", "unit", SpellIs("buff"))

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
        ns.UseProfile))
    card:Add(UI.Input(card, L["New profile"], function() return "" end, function(v)
        v = strtrim(v or "")
        if v ~= "" then ns.UseProfile(v) end
    end))
    card:Add(UI.Buttons(card, {
        { L["Reset"], function()
            ns.ResetProfile()
            UI.RefreshAll()
        end, "danger", confirm = true },
    }))

    card = page:Add(1, UI.Card(page.content, L["Other profiles"]))
    card:Add(UI.Dropdown(card, L["Profile"], Names(true), function() return other end,
        function(v) other = v end))
    card:Add(UI.Buttons(card, {
        { L["Copy into this one"], function()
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
    win = UI.Window({ name = "TidyBossOptions", title = "TidyBoss", version = ns.version,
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
    win:AddNav("icons", L["Icons"], BuildDisplays)
    win:AddNav("general", L["General"], BuildGeneral)
    win:AddNav("profile", L["Profile"], BuildProfile)
    win:Select("raids")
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
