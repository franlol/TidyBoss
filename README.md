# TidyBoss

Raid boss auras for WoW Forever: a sound when a boss aura lands on you or
your group, and icon displays for the boss's buffs and the debuffs on you.
The game plays the sounds and draws the icons, so both work in combat.

Type `/tidyboss` or `/tboss` to open the options. `/tboss unlock` (or the
Unlock button, or a right-click on the minimap button) shows sample icons in
every display so you can drag them; again to lock. `/tboss check` prints a
self-check.

## Features

- Every known aura of Hyjal Summit and Barrow Deeps, from Warcraft Logs.
- Per aura: on/off, only for your role, channel, repeat limit. A debuff has
  its own sounds on you and on someone else in your group; a boss buff on the
  boss. Each side: a sound when it appears, stacks up or ends.
- Presets per boss (picked, all, none), search, raid-wide defaults.
- Icon displays: the buffs of a boss (Boss 1-5, targeted or not) and the
  debuffs on you, with the game's filters (boss debuff, dispellable, crowd
  control, duration) and a live preview while the options are open. Every
  icon part can be styled and placed: zoom and frame, timer, stacks, clock
  sweep, time bar, spell name, caster, dispel border.
- Profiles per character, with export / import. English and Spanish.

## Limits

These come from the game, on purpose:

- Icons cannot be picked by spell: the game does not let addons choose
  debuffs on you or boss buffs by spell, only by its own filters.
- A group sound does not say who got the debuff.
- Settings change out of combat; a change made in combat applies right after.
