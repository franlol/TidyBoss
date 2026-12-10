-- Boss spell survey from a WoW combat log.
-- usage: lua parselog.lua <log> [out.tsv]
-- For every encounter: spells cast by NPCs (Creature-/Vehicle-), split into
-- debuffs on players, buffs/debuffs on NPCs, casts and damage, with counts,
-- average aura time, max stacks and how many tries showed it.
local path, outPath = arg[1], arg[2]

local function split(s)
  local out, i, n = {}, 1, #s
  while i <= n do
    if s:sub(i, i) == '"' then
      local j = s:find('"', i + 1, true)
      out[#out + 1] = s:sub(i + 1, j - 1)
      i = j + 2
    else
      local j = s:find(",", i, true) or (n + 1)
      out[#out + 1] = s:sub(i, j - 1)
      i = j + 1
    end
  end
  return out
end

local function secs(ts)
  local h, m, s = ts:match("(%d+):(%d+):([%d%.]+)")
  return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
end

local function isNPC(guid) return guid and (guid:find("^Creature%-") or guid:find("^Vehicle%-")) end
-- reaction hostile (0x40) or neutral (0x20): not a player's totem or pet
local function hostile(flags)
  local n = tonumber(flags or "0")
  return n and (n & 0x60) ~= 0
end
local function isPlayer(guid) return guid and guid:find("^Player%-") end

local enc            -- current encounter
local bosses = {}    -- name -> { id, tries, kills, spells = {} }
local order = {}

local function Spell(boss, id, name)
  local s = boss.spells[id]
  if not s then
    s = { id = id, name = name, sources = {}, onPlayers = 0, onNPCs = 0, auraType = "", casts = 0,
          hits = 0, dmg = 0, maxStack = 1, durSum = 0, durN = 0, tries = {}, targetsPerTry = {} }
    boss.spells[id] = s
  end
  return s
end

local open = {}  -- dst..spell -> applied time

for line in io.lines(path) do
  local ts, rest = line:match("^%S+ (%S+)  (.*)$")
  if rest then
    local ev = rest:match("^([%u_]+),")
    if ev == "ENCOUNTER_START" then
      local f = split(rest)
      local name = f[3]
      if not bosses[name] then
        bosses[name] = { id = f[2], tries = 0, kills = 0, spells = {}, diff = f[4], size = f[5] }
        order[#order + 1] = name
      end
      enc = bosses[name]
      enc.tries = enc.tries + 1
      open = {}
    elseif ev == "ENCOUNTER_END" then
      local f = split(rest)
      if enc and f[6] == "1" then enc.kills = enc.kills + 1 end
      enc = nil
    elseif enc and ev then
      local f = split(rest)
      local src, srcName, dst, dstName = f[2], f[3], f[6], f[7]
      local id, name = tonumber(f[10]), f[11]
      if id and isNPC(src) and hostile(f[4]) then
        local s = Spell(enc, id, name)
        s.sources[srcName] = true
        s.tries[enc.tries] = true
        if ev == "SPELL_AURA_APPLIED" or ev == "SPELL_AURA_REFRESH" then
          s.auraType = f[13] or s.auraType
          if isPlayer(dst) then
            s.onPlayers = s.onPlayers + 1
            local key = enc.tries .. ":" .. id
            s.targetsPerTry[key] = (s.targetsPerTry[key] or 0) + 1
          else
            s.onNPCs = s.onNPCs + 1
          end
          if ev == "SPELL_AURA_APPLIED" then open[dst .. id] = secs(ts) end
        elseif ev == "SPELL_AURA_APPLIED_DOSE" then
          local n = tonumber(f[14]) or 1
          if n > s.maxStack then s.maxStack = n end
        elseif ev == "SPELL_AURA_REMOVED" then
          local t0 = open[dst .. id]
          if t0 then
            local d = secs(ts) - t0
            if d >= 0 and d < 600 then s.durSum, s.durN = s.durSum + d, s.durN + 1 end
            open[dst .. id] = nil
          end
        elseif ev == "SPELL_CAST_SUCCESS" or ev == "SPELL_CAST_START" then
          if ev == "SPELL_CAST_SUCCESS" then s.casts = s.casts + 1 end
        elseif ev:find("_DAMAGE$") and isPlayer(dst) then
          s.hits = s.hits + 1
        end
      elseif id and src == "0000000000000000" and isPlayer(dst) and ev == "SPELL_AURA_APPLIED" then
        -- auras with no source (often boss mechanics)
        local s = Spell(enc, id, name)
        s.sources["(no source)"] = true
        s.tries[enc.tries] = true
        s.auraType = f[13] or s.auraType
        s.onPlayers = s.onPlayers + 1
        open[dst .. id] = secs(ts)
      end
    end
  end
end

local out = outPath and io.open(outPath, "w") or io.stdout
out:write("boss\tencounterID\ttries\tkills\tspellID\tname\tsources\tkind\tauraType\tonPlayers\tonNPCs\tcasts\thitsOnPlayers\tmaxStack\tavgDuration\ttriesSeen\n")
for _, bname in ipairs(order) do
  local b = bosses[bname]
  local list = {}
  for _, s in pairs(b.spells) do list[#list + 1] = s end
  table.sort(list, function(a, c) return (a.onPlayers + a.casts + a.hits) > (c.onPlayers + c.casts + c.hits) end)
  for _, s in ipairs(list) do
    local kind
    if s.onPlayers > 0 then kind = s.auraType == "BUFF" and "buff on players" or "debuff on players"
    elseif s.onNPCs > 0 then kind = s.auraType == "BUFF" and "buff on NPCs" or "debuff on NPCs"
    elseif s.hits > 0 then kind = "damage"
    else kind = "cast" end
    local src = {}
    for k in pairs(s.sources) do src[#src + 1] = k end
    table.sort(src)
    local seen = 0
    for _ in pairs(s.tries) do seen = seen + 1 end
    out:write(table.concat({ bname, b.id, b.tries, b.kills, s.id, s.name, table.concat(src, "; "), kind, s.auraType,
      s.onPlayers, s.onNPCs, s.casts, s.hits, s.maxStack,
      s.durN > 0 and ("%.1f"):format(s.durSum / s.durN) or "", seen }, "\t"), "\n")
  end
end
if outPath then out:close() end
