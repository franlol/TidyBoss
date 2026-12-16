-------------------------------------------------------------------------------
-- TidyBoss - Settings, profiles, modules, slash command
--
-- TidyBossDB = {
--     language  = "enUS" | "esES",
--     profiles  = { [name] = settings },
--     profileOf = { [character] = name },
--     icon      = LibDBIcon's saved state (account-wide),
-- }
-- ns.P is the profile in use. Changes apply at once, or right after combat:
-- the game does not let addons change aura displays while auras are secret.
-------------------------------------------------------------------------------

local ADDON, ns = ...
local L = ns.L

ns.version = C_AddOns.GetAddOnMetadata(ADDON, "Version") or ""
if ns.version:find("^@") then ns.version = "dev" end

ns.ACCENT = { 1, 0.78, 0.3 }
ns.CHAT = "|cffffc74dTidyBoss|r: "
ns.UI = LibStub("LibFlatyUI-1.0"):New({ accent = ns.ACCENT })

function ns.Print(msg)
    print(ns.CHAT .. msg)
end

-- Every module adds its own settings to ns.defaults (before PLAYER_LOGIN)
ns.defaults = {}

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end
ns.Copy = Copy

-- Missing keys of t from def (the rest is kept)
local function Fill(t, def)
    for k, v in pairs(def) do
        if type(v) == "table" then
            if type(t[k]) ~= "table" then t[k] = {} end
            Fill(t[k], v)
        elseif t[k] == nil then
            t[k] = v
        end
    end
end
ns.Fill = Fill

-------------------------------------------------------------------------------
-- Modules: start() once at login, apply() after every change.
-- ns.ApplyAll waits for the end of combat when a fight is on.
-------------------------------------------------------------------------------
ns.modules = {}
function ns.Module(start, apply)
    ns.modules[#ns.modules + 1] = { start = start, apply = apply }
end

ns.pending = false

function ns.ApplyAll()
    if InCombatLockdown() then
        ns.pending = true
        ns.OnPending()
        return
    end
    ns.pending = false
    for _, m in ipairs(ns.modules) do
        if m.apply then m.apply() end
    end
    ns.OnPending()
end

-------------------------------------------------------------------------------
-- Profiles
-------------------------------------------------------------------------------
-- Fill the profile: settings from ns.defaults, the starting displays when it
-- has none and new settings in every display (Icons.lua)
local function Complete(p)
    Fill(p, ns.defaults)
    ns.CompleteDisplays(p)
end

-- The profiles: LibFlatyUI's store (ns.profiles); ns.P is the one in use
local function LoadProfiles()
    ns.profiles = LibStub("LibFlatyUI-1.0").Profiles(ns.db, {
        complete = Complete,
        loaded = function(p, name) ns.P, ns.profileName = p, name end,
        apply = function() ns.ApplyAll() end,
    })
    ns.charKey = ns.profiles.key
end

function ns.SetLanguagePref(lang)
    ns.db.language = lang
    ns.SetLanguage(lang)
end

-------------------------------------------------------------------------------
-- Loading
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        TidyBossDB = TidyBossDB or {}
        ns.db = TidyBossDB
        ns.db.icon = ns.db.icon or {}
        ns.SetLanguage(ns.db.language or "enUS")
    elseif event == "PLAYER_LOGIN" then
        LoadProfiles()
        for _, m in ipairs(ns.modules) do
            if m.start then m.start() end
        end
        ns.ApplyAll()
        ns.ReportProblems()
    elseif ns.pending then
        ns.ApplyAll()
    end
end)

-------------------------------------------------------------------------------
-- /tidyboss or /tboss: the options. "check": a plain-words self-check.
-- "unlock": drag the icon displays (again to lock them).
-------------------------------------------------------------------------------
SLASH_TIDYBOSS1 = "/tidyboss"
SLASH_TIDYBOSS2 = "/tboss"
SlashCmdList.TIDYBOSS = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "check" then return ns.Check() end
    if msg == "unlock" then return ns.ToggleUnlock() end
    ns.ToggleOptions()
end

function TidyBoss_OnCompartmentClick()
    ns.ToggleOptions()
end

function ns.Check()
    ns.Print(L["Self-check"])
    print("  " .. L["Native aura displays: %s"]:format(ns.nativeReady and L["ready"] or ("|cffff6666" .. L["not available"] .. "|r")))
    print("  " .. L["Auras secret right now: %s"]:format(C_Secrets.ShouldAurasBeSecret() and L["yes"] or L["no"]))
    if ns.pending then print("  " .. L["Changes wait for the end of combat."]) end
    for _, line in ipairs(ns.DisplayReport()) do print("  " .. line) end
    for _, line in ipairs(ns.SoundReport()) do print("  " .. line) end
end
