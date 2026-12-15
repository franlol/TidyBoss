-------------------------------------------------------------------------------
-- TidyBoss - Sounds: registered with the game, which plays them
--
-- C_UnitAuras.AddAuraSound matches the exact spell on the unit, so it works
-- in combat even for debuffs the game hides from addons. Sounds are
-- registered when no restriction is on (out of combat, auras not secret)
-- and kept until the settings change. What to register comes from the raid
-- auras (Raids.lua).
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L

-- The game's raid warning, always first in the sound lists
ns.RAID_WARNING = 567397

ns.CHANNELS = { { "Master", "Master" }, { "SFX", "Effects" }, { "Music", "Music" },
    { "Ambience", "Ambience" }, { "Dialog", "Dialog" } }

-- A sound is a file ID (number) or a file path (string)
local function SoundArgs(sound)
    local id = tonumber(sound)
    if id then return nil, id end
    return sound, nil
end

function ns.PlayTestSound(sound, channel)
    local file, id = SoundArgs(sound)
    PlaySoundFile(id or file, channel)
end

-------------------------------------------------------------------------------
-- Registering with the game
-------------------------------------------------------------------------------
local registered = {}   -- sound IDs from the game
ns.soundProblems = {}   -- raid spell -> why its sound does not work
local counts = { registered = 0, groupAccepted = 0, groupRefused = 0 }
local waiting = false

-- "others" stands for every member but you: one sound per unit token
local function UnitTokens(unit)
    if unit ~= "others" then return { unit } end
    local out = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local token = "raid" .. i
            if not UnitIsUnit(token, "player") then out[#out + 1] = token end
        end
    else
        for i = 1, GetNumSubgroupMembers() do out[#out + 1] = "party" .. i end
    end
    return out
end

local function Sync()
    if InCombatLockdown() or C_Secrets.ShouldAurasBeSecret() then
        waiting = true
        return
    end
    waiting = false
    for _, id in ipairs(registered) do C_UnitAuras.RemoveAuraSound(id) end
    wipe(registered)
    wipe(ns.soundProblems)
    counts.registered, counts.groupAccepted, counts.groupRefused = 0, 0, 0
    for _, s in ipairs(ns.RaidSounds()) do
        local file, fileID = SoundArgs(s.sound)
        local isGroup = s.unit == "others"
        for _, token in ipairs(UnitTokens(s.unit)) do
            local ok, id = pcall(C_UnitAuras.AddAuraSound, Enum.UnitAuraSoundTrigger[s.when], {
                unitToken = token, spellID = s.aura[1],
                soundFileName = file, soundFileID = fileID,
                outputChannel = s.channel, throttleSeconds = s.throttle,
            })
            if ok and id then
                registered[#registered + 1] = id
                counts.registered = counts.registered + 1
                if isGroup then counts.groupAccepted = counts.groupAccepted + 1 end
            else
                if isGroup then counts.groupRefused = counts.groupRefused + 1 end
                ns.soundProblems[s.aura] = ok and L["The game refused this sound."] or tostring(id)
            end
        end
    end
end

local function Start()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    ev:RegisterEvent("GROUP_ROSTER_UPDATE")
    ev:SetScript("OnEvent", function(_, event)
        -- members joining or leaving change the group units
        if event == "GROUP_ROSTER_UPDATE" or waiting then Sync() end
    end)
end

ns.Module(Start, Sync)

-- Self-check lines
function ns.SoundReport()
    if waiting then return { L["Sounds wait until auras are no longer secret."] } end
    local lines = {}
    if ns.P.raid.on then
        lines[1] = L["Raid aura sounds registered: %d"]:format(counts.registered)
    end
    if counts.groupAccepted + counts.groupRefused > 0 then
        lines[#lines + 1] = L["Group member sounds: %d accepted, %d refused by the game"]
            :format(counts.groupAccepted, counts.groupRefused)
    end
    return lines
end
