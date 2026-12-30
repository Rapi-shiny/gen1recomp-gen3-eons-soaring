# Eons Soaring

Fly with Latios or Latias over outdoor maps in Pokémon Ruby, Sapphire, Emerald,
FireRed, LeafGreen, HeartGold, SoulSilver, Black and White in Gen1Recomp.

## Requirements

- Gen1Recomp 0.4.29 or newer
- A conscious Latios or Latias in your party

No HM or badge is required. The mod uses its included flight sheets on DS games.
Gen 3 can also use the optional Red Rescue Team sprite pack through
IMPORTERS → Pokémon Mystery Dungeon.

## Installation

Import `hoenn_eons_soaring-0.3.13.zip` through **MODS → Import mod .zip**, enable
the mod for your game and restart if prompted. The internal ID is unchanged
for existing installations.

## Controls

1. Outdoors, open the party menu, select Latios or Latias and choose **SOAR**.
2. Move with the directional controls. You can fly over water and obstacles.
3. Press **B** on open, unoccupied ground to land.
4. Press **START** to return to the takeoff tile.

In Black and White, **SOAR** also appears indoors or for a fainted Latios or
Latias. Selecting it explains why takeoff is unavailable.

## Scope and limitations

HeartGold and SoulSilver use their own field camera and map data. Flight can cross connected
outdoor maps on the same matrix. Caves, interiors and disconnected regions are
excluded. The flight sprite and shadow are drawn over the field. The mod does
not add a separate world map or unlock inaccessible regions.

The Gen 3 Papermon integration remains available. Its foreground sprite follows
Papermon's outdoor time-of-day colours when a clock provider is available.
Local lights and scene shadows are not sampled. Disable SuperVoxel69 when using
Papermon, as required by Papermon.

Black and White use the Unova field projection. Flight is limited to connected
outdoor maps on the same matrix. Land on walkable ground. The adaptation has been
checked against the Gen1Recomp source. In-game visuals and map transitions still
need testing.
The flight camera smoothly follows the terrain mesh, independently of the
mount's height over bridge decks and roofs. Height changes settle over about
0.3 seconds. The mount previews structures up to three tiles ahead to climb
before reaching roofs. Small changes of up to 4 field units are ignored to reduce
bobbing at terrain seams. The camera sits 8 field units above that
surface, and the flying sprite has a minimum clearance of 32 units (two tiles).
The ground shadow is a mesh draped over the terrain at the mount's
interpolated world position, independently of flight height and props. It uses
field depth testing. Complex models, transparent roofs and
animated geometry may still need individual handling. Small decorative props
are excluded from flight height sampling, and the native walking-camera delay
is disabled during flight to avoid double smoothing.

In FireRed and LeafGreen, Latios and Latias must be obtained through a compatible
trade or an existing save.

## Credits

Papermon’s time-of-day palette is by [Nexhas28](https://github.com/Nexhas28/papermon).
