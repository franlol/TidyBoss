# Raid aura data

`RaidData.lua` is generated: do not edit it by hand.

1. `node pull.mjs <zoneID> <zone.json>`: what each boss of a zone does, from
   Warcraft Logs Forever (API client in `WCL_ID` / `WCL_SECRET`, or `./token`).
2. `node merge.mjs <zone.json>... wcl-auras.tsv`: every zone in one table;
   debuffs that show on many bosses (class spells) are left out.
3. `node gendata.mjs`: builds `../../RaidData.lua` from `wcl-auras.tsv`, the
   boss order and the picks in the script (`on` = sound by default, `role`).
   Set `on` only for auras the player has to react to.

Also here:
- `parselog.lua`: lists what hostile NPCs did per encounter in a
  `Logs/WoWCombatLog-*.txt` (`lua parselog.lua <log> out.tsv`), for bosses
  Warcraft Logs has no data on.
- `hyjal-log.tsv`, `hyjal-guides.tsv`: Hyjal notes from logs and guides.
