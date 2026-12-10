-------------------------------------------------------------------------------
-- TidyAuras - Raid boss auras: settings for each spell in RaidData.lua
--
-- Each spell can play a sound when it appears, stacks up or ends (each with
-- its own sound), for one role, at most once every few seconds. A debuff has
-- two sides, each with its own sounds: on you, and on someone else in your
-- group. A boss buff has one, on the unit picked for it.
-- The game plays the sounds (see Alerts.lua). A debuff on you can also show
-- its icon, when the game lets addons pick that spell (see RaidIconPossible).
--
-- ns.P.raid.spells[spellID] holds only what the player changed.
-------------------------------------------------------------------------------

local _, ns = ...

ns.defaults.raid = {
    on = true,
    sound = 567397,   -- the game's raid warning
    soundOthers = 567397,
    channel = "Master",
    throttle = 1,
    role = "auto",
    spells = {},
}

ns.TRIGGERS = { "Added", "ApplicationsIncreased", "Removed" }
ns.ROLES = { "TANK", "HEALER", "DAMAGER" }

-------------------------------------------------------------------------------
-- One spell's settings: what the player set, else the spell's defaults
-------------------------------------------------------------------------------
local function Saved(spell) return ns.P.raid.spells[spell[1]] end

-- The sides of a spell: "you" and "others" for a debuff, "unit" for a buff
function ns.RaidSides(spell)
    return spell[3] == "debuff" and { "you", "others" } or { "unit" }
end

-- The key of a side setting: the "others" side keeps its own copy
function ns.RaidKey(side, key)
    return side == "others" and "others_" .. key or key
end

function ns.RaidGet(spell, key)
    local s = Saved(spell)
    if s and s[key] ~= nil then return s[key] end
    if key == "onYou" or key == "icon" then return true end
    if key == "onOthers" then return false end
    key = key:gsub("^others_", "")
    if key == "on" then return spell.on == true end
    if key == "role" then return spell.role or "any" end
    if key == "unit" then return "boss1" end
    if key == "throttle" or key == "channel" then return "default" end
    if key == "Added" then return true end
    if key == "ApplicationsIncreased" or key == "Removed" then return false end
    if key:find("^sound") then return "default" end
end

function ns.RaidSet(spell, key, value)
    local spells = ns.P.raid.spells
    spells[spell[1]] = spells[spell[1]] or {}
    spells[spell[1]][key] = value
    ns.ApplyAll()
end

-- Back to the spell's defaults
function ns.RaidReset(spell)
    ns.P.raid.spells[spell[1]] = nil
    ns.ApplyAll()
end

function ns.RaidChanged(spell)
    return next(Saved(spell) or {}) ~= nil
end

-- Presets for a whole boss: "picked" (the defaults), "all", "none"
function ns.RaidPreset(boss, preset)
    for _, spell in ipairs(boss.spells) do
        if preset == "picked" then
            ns.P.raid.spells[spell[1]] = nil
        else
            local s = ns.P.raid.spells[spell[1]] or {}
            s.on = preset == "all"
            ns.P.raid.spells[spell[1]] = s
        end
    end
    ns.ApplyAll()
end

-------------------------------------------------------------------------------
-- What the game allows
-------------------------------------------------------------------------------
-- An icon by spell for a debuff on you: only for spells the game never keeps
-- secret (Blizzard_AuraContainerUtil, CanApplyIdentityCandidateFilters)
function ns.RaidIconPossible(spell)
    if spell[3] ~= "debuff" then return false end
    local ok, level = pcall(C_Secrets.GetSpellAuraSecrecy, spell[1])
    return ok and level == Enum.SecrecyLevel.NeverSecret
end

-- Debuffs shown in the "Raid debuffs on you" display, by spell ID
function ns.RaidIconSpells()
    local map = {}
    ns.EachRaidSpell(function(spell)
        if ns.RaidGet(spell, "icon") and ns.RaidIconPossible(spell) then map[spell[1]] = true end
    end)
    return map
end

-- How many known debuffs can show an icon, for the self-check
function ns.RaidIconCount()
    local yes, all, seen = 0, 0, {}
    ns.EachRaidSpell(function(spell)
        if spell[3] == "debuff" and not seen[spell[1]] then
            seen[spell[1]] = true
            all = all + 1
            if ns.RaidIconPossible(spell) then yes = yes + 1 end
        end
    end)
    return yes, all
end

function ns.PlayerRole()
    local role = ns.P.raid.role
    if role ~= "auto" then return role end
    role = UnitGroupRolesAssigned("player")
    if role and role ~= "NONE" then return role end
    local spec = GetSpecialization and GetSpecialization()
    role = spec and GetSpecializationRole and GetSpecializationRole(spec)
    return role or "DAMAGER"
end

local function ForRole(spell)
    local role = ns.RaidGet(spell, "role")
    return role == "any" or role == ns.PlayerRole()
end

function ns.EachRaidSpell(fn)
    for _, raid in ipairs(ns.RAIDS) do
        for _, boss in ipairs(raid.bosses) do
            for _, spell in ipairs(boss.spells) do fn(spell, boss, raid) end
        end
    end
end

-------------------------------------------------------------------------------
-- Sounds to register (Alerts.lua)
-------------------------------------------------------------------------------
function ns.RaidAlerts()
    local out, raid, done = {}, ns.P.raid, {}
    if not raid.on then return out end
    ns.EachRaidSpell(function(spell)
        if done[spell[1]] or not ns.RaidGet(spell, "on") or not ForRole(spell) then return end
        done[spell[1]] = true
        local channel = ns.RaidGet(spell, "channel")
        local throttle = ns.RaidGet(spell, "throttle")
        for _, side in ipairs(ns.RaidSides(spell)) do
            if ns.RaidSideOn(spell, side) then
                local unit = side == "you" and "player" or side == "others" and "others" or ns.RaidGet(spell, "unit")
                for _, when in ipairs(ns.TRIGGERS) do
                    if ns.RaidGet(spell, ns.RaidKey(side, when)) then
                        out[#out + 1] = {
                            on = true, spell = spell[1], name = spell[2], unit = unit, when = when,
                            sound = ns.RaidSound(spell, side, when),
                            channel = channel == "default" and raid.channel or channel,
                            throttle = throttle == "default" and raid.throttle or throttle,
                            raid = spell,
                        }
                    end
                end
            end
        end
    end)
    return out
end

function ns.RaidSideOn(spell, side)
    if side == "you" then return ns.RaidGet(spell, "onYou") end
    if side == "others" then return ns.RaidGet(spell, "onOthers") end
    return true
end

-- The sound a side plays for a trigger, the raid default when not set
function ns.RaidSound(spell, side, when)
    local sound = ns.RaidGet(spell, ns.RaidKey(side, "sound" .. when))
    if sound ~= "default" then return sound end
    return side == "others" and ns.P.raid.soundOthers or ns.P.raid.sound
end

-- Settings from the first version (one switch per spell)
function ns.MigrateRaids(p)
    if p.raidSpells then
        for id, on in pairs(p.raidSpells) do
            p.raid.spells[id] = p.raid.spells[id] or { on = on }
        end
    end
    if p.raidOn == false then p.raid.on = false end
    p.raidSpells, p.raidOn, p.raidSound, p.raidChannel = nil, nil, nil, nil
    -- one unit per debuff before: now a side on you and a side on others
    local debuffs = {}
    ns.EachRaidSpell(function(spell) if spell[3] == "debuff" then debuffs[spell[1]] = true end end)
    for id, s in pairs(p.raid.spells) do
        if debuffs[id] and s.unit then
            if s.unit == "group" then
                s.onOthers = true
            elseif s.unit == "others" then
                s.onYou, s.onOthers = false, true
                local moved = {}
                for k, v in pairs(s) do
                    if k:find("^sound") or k == "Added" or k == "ApplicationsIncreased" or k == "Removed" then
                        moved[k] = v
                    end
                end
                for k, v in pairs(moved) do s["others_" .. k], s[k] = v, nil end
            end
            s.unit = nil
        end
    end
end

-- Role changes change which sounds apply
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ROLES_ASSIGNED")
ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
ev:SetScript("OnEvent", function()
    if ns.P and ns.P.raid.role == "auto" then ns.ApplyAll() end
end)
