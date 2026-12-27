# Gen3 Eons Soaring

Fly over the outdoor maps of Pokémon Ruby, Sapphire, Emerald, FireRed and LeafGreen with Latios or Latias in Gen1Recomp.
The mod adds a **SOAR** action to an eligible Pokémon's party menu.

## Requirements

- Gen1Recomp 0.4.20 or newer
- Pokémon Ruby, Sapphire, Emerald, FireRed or LeafGreen
- A conscious Latios or Latias in your party

No HM or badge is required. Flight uses animated Red Rescue Team sprites when the optional pack is installed through IMPORTERS → Pokémon Mystery Dungeon. Otherwise, it uses the included Latias and Latios animation sheets.

## Installation

Import `hoenn_eons_soaring-0.1.14.zip` through **MODS → Import mod .zip**, enable the mod
for your game, and restart the game if prompted.

## Controls

1. Open the party menu outdoors, select Latios or Latias, then choose **SOAR**.
2. Move with the directional controls. You can fly over water, obstacles and
   ordinary terrain. Connected outdoor routes and towns can be crossed at their
   map edges.
3. Press **B** over a walkable, unoccupied ground tile to land. Doors, warps,
   water and forced-movement tiles are excluded.
4. Press **START** to return to the last safe landing tile before opening the
   menu. Saving is disabled while airborne.

## Scope and limitations

This is a free-flight adaptation of the remakes' soaring mechanic. It uses
the active game's existing maps and sprites. Disconnected maps and islands cannot be
reached by crossing map edges, and the mod does not add a separate 3D world map,
hidden islands or new encounters. The voxel presentation depends on the
SuperVoxel69 generation 3 API when that mod is active.

In Papermon’s 3D, Original and HGSS views, the flying Pokémon is drawn
over the scene at twice its previous display size. Its ground shadow retains
its size. Papermon Off retains the classic display.

The flying sprite follows Papermon’s outdoor time-of-day colours when a clock
provider is available. The foreground sprite uses a colour tint based on
Papermon’s palette by Nexhas28. Local lights and scene shadows are not sampled.
See [Papermon](https://github.com/Nexhas28/papermon) for its source and license.
Disable SuperVoxel69 when using Papermon, as required by Papermon.

The mod was developed against the Gen1Recomp 0.4.20 source. Visual behavior and
map transitions should also be checked in the game.

In FireRed and LeafGreen, Latios and Latias must be obtained through a compatible trade or an existing save.

The internal mod ID remains unchanged so existing installations and saves can receive updates.
