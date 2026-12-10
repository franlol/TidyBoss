# TidyAuras

Raid boss auras for WoW Forever: a sound when a boss aura lands on you or
your group, and icon displays for the boss's buffs and the boss debuffs on
you. The game plays the sounds and draws the icons, so both work in combat.

Type `/tidyauras` or `/tauras` to open the options. `/tauras check` prints a
self-check.

## Features

- Every known aura of Hyjal Summit and Barrow Deeps, from Warcraft Logs.
- Your own spells too: a sound when any spell appears, stacks up or ends on
  you, your group, target, focus or pet.
- Per aura: on/off, only for your role, channel, repeat limit. A debuff has
  its own sounds on you and on someone else in your group; a boss buff on the
  boss. Each side: a sound when it appears, stacks up or ends.
- Presets per boss (picked, all, none), search, raid-wide defaults.
- Raid debuffs on you: their icon, for the ones the game allows by spell.
- Icon displays: the boss's buffs (Boss 1-5, targeted or not) and the boss
  debuffs on you, with the
  game's filters and a live preview while the options are open. Every icon
  part can be styled and placed: zoom and frame, timer, stacks, clock sweep,
  time bar, spell name, caster, dispel border.
- Profiles per character, English and Spanish.

## Limits

These come from the game, on purpose:

- Icons by spell: only for debuffs on you that the game never hides from
  addons (`/tauras check` says how many). Boss buffs only by the game's filters.
- A group sound does not say who got the debuff.
- Settings change out of combat; a change made in combat applies right after.
