# Trink v0.2.52

## Auto slots and cooldowns

- When one trinket needs to change, **Auto** prefers to replace a passive trinket. For example, Hyjal Postal Clasp can replace Cleansed Vilebranch Icon while Golden Banana stays equipped and ready to use.
- Reordering two equally eligible Auto rules and clicking **Save** now updates the equipped slots. Fixed slots and manual choices still take priority.

## Movement

- Keep running into or out of the Deeprun Tram without having to stop and start again. Loading time no longer counts toward the movement delay.
- Movement swaps now follow the configured delay more closely. The bar can update as soon as the equipped item is confirmed, even if the usual equipment event arrives late.
- Use `/trink timing` to check the last Movement swap and icon refresh.

## Targets and raids

- `/trink status` now explains when WoW hides a target's creature type or a manual swap has paused a slot. Trink can still match the target when either its type name or ID is available.
- The raid picker now lists Barrow Deeps, Hyjal Summit and Onyxia's Lair. Previously saved raid rules are preserved.
