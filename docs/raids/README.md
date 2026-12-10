# Raid debuff data

- `parselog.lua`: reads a `Logs/WoWCombatLog-*.txt` and lists every spell
  hostile NPCs used per encounter (debuffs on players, buffs on NPCs, casts),
  with counts, average aura time, max stacks and tries seen.
  `lua parselog.lua <log> out.tsv`
- `hyjal-log.tsv`: output from the logs recorded so far.
- `hyjal-guides.tsv`: abilities and spell IDs from public guides (unverified).

New IDs go to `ns.RAIDS` in `Raids.lua`; set `on = true` only for debuffs
the player has to react to.
