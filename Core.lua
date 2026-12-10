-------------------------------------------------------------------------------
-- TidyAuras - Settings, profiles, modules, slash command
--
-- TidyAurasDB = {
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
ns.CHAT = "|cffffc74dTidyAuras|r: "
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
        if ns.OnPending then ns.OnPending() end
        return
    end
    ns.pending = false
    for _, m in ipairs(ns.modules) do
        if m.apply then m.apply() end
    end
    if ns.OnPending then ns.OnPending() end
end

-------------------------------------------------------------------------------
-- Profiles
-------------------------------------------------------------------------------
local DEFAULT = "Default"

-- Forever: characters have a surname, so it is part of the key
local function CharKey()
    local name, surname = UnitName("player")
    if surname and surname ~= "" then name = name .. " " .. surname end
    return (name or "?") .. " - " .. (GetRealmName() or "?")
end

-- Fill the profile: settings from ns.defaults, the starting groups when it
-- has none (Groups.lua), and new settings in every group
local function Complete(p)
    Fill(p, ns.defaults)
    if ns.CompleteGroups then ns.CompleteGroups(p) end
    if ns.MigrateRaids then ns.MigrateRaids(p) end
end

local function SetProfile(name)
    local db = ns.db
    db.profiles[name] = db.profiles[name] or {}
    db.profileOf[ns.charKey] = name
    ns.profileName = name
    ns.P = db.profiles[name]
    Complete(ns.P)
end

function ns.UseProfile(name)
    SetProfile(name)
    ns.ApplyAll()
end

function ns.CopyProfile(from)
    local src = ns.db.profiles[from]
    if not src or from == ns.profileName then return end
    wipe(ns.P)
    for k, v in pairs(Copy(src)) do ns.P[k] = v end
    Complete(ns.P)
    ns.ApplyAll()
end

function ns.ResetProfile()
    wipe(ns.P)
    Complete(ns.P)
    ns.ApplyAll()
end

function ns.DeleteProfile(name)
    if name == ns.profileName then return end
    ns.db.profiles[name] = nil
    for char, p in pairs(ns.db.profileOf) do
        if p == name then ns.db.profileOf[char] = nil end
    end
end

function ns.ProfileNames()
    local list = {}
    for name in pairs(ns.db.profiles) do list[#list + 1] = name end
    table.sort(list)
    return list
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
        TidyAurasDB = TidyAurasDB or {}
        ns.db = TidyAurasDB
        ns.db.profiles = ns.db.profiles or {}
        ns.db.profileOf = ns.db.profileOf or {}
        ns.db.icon = ns.db.icon or {}
        ns.SetLanguage(ns.db.language or "enUS")
    elseif event == "PLAYER_LOGIN" then
        ns.charKey = CharKey()
        SetProfile(ns.db.profileOf[ns.charKey] or DEFAULT)
        for _, m in ipairs(ns.modules) do
            if m.start then m.start() end
        end
        ns.ApplyAll()
        if ns.ReportProblems then ns.ReportProblems() end
    elseif ns.pending then
        ns.ApplyAll()
    end
end)

-------------------------------------------------------------------------------
-- /tidyauras or /tauras: the options. "check": a plain-words self-check.
-- "test <spell ID>": test icons for one debuff on you (Groups.lua).
-------------------------------------------------------------------------------
SLASH_TIDYAURAS1 = "/tidyauras"
SLASH_TIDYAURAS2 = "/tauras"
SlashCmdList.TIDYAURAS = function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "check" then return ns.Check() end
    local test = msg:match("^test%s*(%d*)$")
    if test then return ns.TestIcons(tonumber(test)) end
    ns.ToggleOptions()
end

function TidyAuras_OnCompartmentClick()
    ns.ToggleOptions()
end

function ns.Check()
    ns.Print(L["Self-check"])
    print("  " .. L["Native aura displays: %s"]:format(ns.nativeReady and L["ready"] or ("|cffff6666" .. L["not available"] .. "|r")))
    print("  " .. L["Auras secret right now: %s"]:format(C_Secrets.ShouldAurasBeSecret() and L["yes"] or L["no"]))
    if ns.pending then print("  " .. L["Changes wait for the end of combat."]) end
    for _, line in ipairs(ns.GroupReport and ns.GroupReport() or {}) do
        print("  " .. line)
    end
    for _, line in ipairs(ns.AlertReport and ns.AlertReport() or {}) do
        print("  " .. line)
    end
    print("  " .. L["Debuffs on you now:"])
    local ok, lines = pcall(ns.DebuffReport)
    if not ok then lines = { "|cffff6666" .. tostring(lines) .. "|r" } end
    for _, line in ipairs(lines or {}) do
        print("    " .. line)
    end
end
