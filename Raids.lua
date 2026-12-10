-------------------------------------------------------------------------------
-- TidyAuras - Raid boss auras: settings for each spell in RaidData.lua
--
-- Each spell can play a sound when it appears, stacks up or ends (each with
-- its own sound), on its unit, for one role, at most once every few seconds,
-- and can show its icon in a group set to "Only auras picked in Raids".
-- The game plays the sounds and draws the icons (see Alerts.lua, Groups.lua).
--
-- ns.P.raid.spells[spellID] holds only what the player changed.
-------------------------------------------------------------------------------

local _, ns = ...

ns.defaults.raid = {
    on = true,
    sound = 567397,   -- the game's raid warning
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

function ns.RaidGet(spell, key)
    local s = Saved(spell)
    if s and s[key] ~= nil then return s[key] end
    if key == "on" then return spell.on == true end
    if key == "icon" then return spell.icon == true end
    if key == "role" then return spell.role or "any" end
    if key == "unit" then return spell[3] == "debuff" and "player" or "target" end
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
-- An icon needs the game to match the spell: buffs on enemies always, your
-- own debuffs only when the game never hides that spell
function ns.RaidIconPossible(spell)
    if spell[3] == "buff" then return true end
    local ok, level = pcall(C_Secrets.GetSpellAuraSecrecy, spell[1])
    return ok and level == Enum.SecrecyLevel.NeverSecret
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
-- Sounds to register (Alerts.lua) and icons to allow (Groups.lua)
-------------------------------------------------------------------------------
function ns.RaidAlerts()
    local out, raid, done = {}, ns.P.raid, {}
    if not raid.on then return out end
    ns.EachRaidSpell(function(spell)
        if done[spell[1]] or not ns.RaidGet(spell, "on") or not ForRole(spell) then return end
        done[spell[1]] = true
        local channel = ns.RaidGet(spell, "channel")
        local throttle = ns.RaidGet(spell, "throttle")
        for _, when in ipairs(ns.TRIGGERS) do
            if ns.RaidGet(spell, when) then
                local sound = ns.RaidGet(spell, "sound" .. when)
                out[#out + 1] = {
                    on = true, spell = spell[1], name = spell[2], unit = ns.RaidGet(spell, "unit"), when = when,
                    sound = sound == "default" and raid.sound or sound,
                    channel = channel == "default" and raid.channel or channel,
                    throttle = throttle == "default" and raid.throttle or throttle,
                    raid = spell,
                }
            end
        end
    end)
    return out
end

-- Spell IDs for a group showing only raid auras: buffs for HELPFUL, debuffs
-- for HARMFUL
function ns.RaidIconSpells(kind)
    local map = {}
    local want = kind == "HELPFUL" and "buff" or "debuff"
    ns.EachRaidSpell(function(spell)
        if spell[3] == want and ns.RaidGet(spell, "icon") and ns.RaidIconPossible(spell) then
            map[spell[1]] = true
        end
    end)
    return map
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
end

-- Role changes change which sounds apply
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ROLES_ASSIGNED")
ev:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
ev:SetScript("OnEvent", function()
    if ns.P and ns.P.raid.role == "auto" then ns.ApplyAll() end
end)
