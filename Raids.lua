-------------------------------------------------------------------------------
-- TidyBoss - Raid boss auras: settings for each spell in RaidData.lua
--
-- Each spell can play a sound when it appears, stacks up or ends (each with
-- its own sound), for one role, at most once every few seconds. A debuff has
-- two sides, each with its own sounds: on you, and on someone else in your
-- group. A boss buff has one, on the unit picked for it. The game plays the
-- sounds (Sounds.lua).
--
-- ns.P.raid.spells[spellID] holds only what the player changed; the "others"
-- side keeps its settings under "others_" keys.
-------------------------------------------------------------------------------

local _, ns = ...

ns.defaults.raid = {
    on = true,
    sound = ns.RAID_WARNING,
    soundOthers = ns.RAID_WARNING,
    channel = "Master",
    throttle = 1,
    role = "auto",
    spells = {},
}

ns.TRIGGERS = { "Added", "ApplicationsIncreased", "Removed" }
ns.ROLES = { "TANK", "HEALER", "DAMAGER" }

-- A spell's settings before the player changes them ("default": the raid's).
-- "on" and "role" come from the spell itself (RaidData.lua).
local SPELL_DEFAULTS = {
    onYou = true, onOthers = false, unit = "boss1",
    channel = "default", throttle = "default",
    Added = true, ApplicationsIncreased = false, Removed = false,
    soundAdded = "default", soundApplicationsIncreased = "default", soundRemoved = "default",
}

-------------------------------------------------------------------------------
-- One spell's settings
-------------------------------------------------------------------------------
-- The sides of a spell: "you" and "others" for a debuff, "unit" for a buff
function ns.RaidSides(spell)
    return spell[3] == "debuff" and { "you", "others" } or { "unit" }
end

-- The key of a side's setting
function ns.RaidKey(side, key)
    return side == "others" and "others_" .. key or key
end

function ns.RaidGet(spell, key)
    local s = ns.P.raid.spells[spell[1]]
    if s and s[key] ~= nil then return s[key] end
    if key == "on" then return spell.on == true end
    if key == "role" then return spell.role or "any" end
    return SPELL_DEFAULTS[key:gsub("^others_", "")]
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
    return next(ns.P.raid.spells[spell[1]] or {}) ~= nil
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

function ns.RaidSideOn(spell, side)
    if side == "you" then return ns.RaidGet(spell, "onYou") end
    if side == "others" then return ns.RaidGet(spell, "onOthers") end
    return true
end

-- The sound a side plays for a trigger
function ns.RaidSound(spell, side, when)
    local sound = ns.RaidGet(spell, ns.RaidKey(side, "sound" .. when))
    if sound ~= "default" then return sound end
    return side == "others" and ns.P.raid.soundOthers or ns.P.raid.sound
end

-- The channel a spell plays on
function ns.RaidChannel(spell)
    local channel = ns.RaidGet(spell, "channel")
    return channel == "default" and ns.P.raid.channel or channel
end

-------------------------------------------------------------------------------
-- Role: picked in the options, else the group role, else the spec's
-------------------------------------------------------------------------------
function ns.PlayerRole()
    local role = ns.P.raid.role
    if role ~= "auto" then return role end
    role = UnitGroupRolesAssigned("player")
    if role ~= "NONE" then return role end
    local spec = C_SpecializationInfo.GetSpecialization()
    role = spec and select(5, C_SpecializationInfo.GetSpecializationInfo(spec))
    return role or "DAMAGER"
end

local function ForRole(spell)
    local role = ns.RaidGet(spell, "role")
    return role == "any" or role == ns.PlayerRole()
end

-------------------------------------------------------------------------------
-- The sounds to register (Sounds.lua): one per spell, side and trigger
-------------------------------------------------------------------------------
function ns.RaidSounds()
    local out, raid, done = {}, ns.P.raid, {}
    if not raid.on then return out end
    for _, r in ipairs(ns.RAIDS) do
        for _, boss in ipairs(r.bosses) do
            for _, spell in ipairs(boss.spells) do
                -- a spell some bosses share is registered once
                if not done[spell[1]] and ns.RaidGet(spell, "on") and ForRole(spell) then
                    done[spell[1]] = true
                    local throttle = ns.RaidGet(spell, "throttle")
                    for _, side in ipairs(ns.RaidSides(spell)) do
                        if ns.RaidSideOn(spell, side) then
                            local unit = side == "you" and "player" or side == "others" and "others"
                                or ns.RaidGet(spell, "unit")
                            for _, when in ipairs(ns.TRIGGERS) do
                                if ns.RaidGet(spell, ns.RaidKey(side, when)) then
                                    out[#out + 1] = {
                                        aura = spell, unit = unit, when = when,
                                        sound = ns.RaidSound(spell, side, when),
                                        channel = ns.RaidChannel(spell),
                                        throttle = throttle == "default" and raid.throttle or throttle,
                                    }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

-- Role changes change which sounds apply
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ROLES_ASSIGNED")
ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
ev:SetScript("OnEvent", function()
    if ns.P and ns.P.raid.role == "auto" then ns.ApplyAll() end
end)
