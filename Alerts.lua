-------------------------------------------------------------------------------
-- TidyBoss - Sounds: registered with the game, which plays them
--
-- C_UnitAuras.AddAuraSound matches the exact spell on the unit, so it works
-- in combat even for debuffs the game hides from addons. Sounds are
-- registered when no restriction is on (out of combat, auras not secret)
-- and kept until the settings change; the game stops each after 5 seconds.
-- What to register comes from the raid auras (Raids.lua).
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L

-- The game's raid warning, always in the list
ns.RAID_WARNING = 567397

ns.CHANNELS = { { "Master", "Master" }, { "SFX", "Effects" }, { "Music", "Music" },
    { "Ambience", "Ambience" }, { "Dialog", "Dialog" } }

local function SoundArgs(sound)
    local id = tonumber(sound)
    if id then return nil, id end
    return sound, nil
end

function ns.TestAlert(alert)
    local file, id = SoundArgs(alert.sound)
    PlaySoundFile(id or file, alert.channel)
end

-------------------------------------------------------------------------------
-- Registering with the game
-------------------------------------------------------------------------------
local registered = {}   -- sound IDs from the game
ns.alertProblems = {}   -- raid spell -> why it does not work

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

local function Restricted()
    return InCombatLockdown() or C_Secrets.ShouldAurasBeSecret()
end

local function Sync()
    if Restricted() then
        ns.soundsWaiting = true
        return
    end
    ns.soundsWaiting = false
    for _, id in ipairs(registered) do pcall(C_UnitAuras.RemoveAuraSound, id) end
    wipe(registered)
    wipe(ns.alertProblems)
    ns.raidRegistered, ns.groupAccepted, ns.groupRefused = 0, 0, 0
    for _, alert in ipairs(ns.RaidAlerts()) do
        local file, fileID = SoundArgs(alert.sound)
        local isGroup = alert.unit == "others"
        for _, token in ipairs(UnitTokens(alert.unit)) do
            local ok, id = pcall(C_UnitAuras.AddAuraSound, Enum.UnitAuraSoundTrigger[alert.when], {
                unitToken = token, spellID = alert.spell,
                soundFileName = file, soundFileID = fileID,
                outputChannel = alert.channel, throttleSeconds = alert.throttle,
            })
            if ok and id then
                registered[#registered + 1] = id
                ns.raidRegistered = ns.raidRegistered + 1
                if isGroup then ns.groupAccepted = ns.groupAccepted + 1 end
            else
                if isGroup then ns.groupRefused = ns.groupRefused + 1 end
                ns.alertProblems[alert.raid] = ok and L["The game refused this sound."] or tostring(id)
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
        if event == "GROUP_ROSTER_UPDATE" then ns.soundsWaiting = true end
        if ns.soundsWaiting then Sync() end
    end)
end

ns.Module(Start, Sync)

-- Self-check lines
function ns.AlertReport()
    local lines = {}
    if ns.soundsWaiting then lines[1] = L["Sounds wait until auras are no longer secret."] end
    if ns.P.raid.on and not ns.soundsWaiting then
        lines[#lines + 1] = L["Raid debuff sounds registered: %d"]:format(ns.raidRegistered or 0)
    end
    if (ns.groupAccepted or 0) + (ns.groupRefused or 0) > 0 then
        lines[#lines + 1] = L["Group member sounds: %d accepted, %d refused by the game"]:format(ns.groupAccepted, ns.groupRefused)
    end
    return lines
end
