# Room-lab A — isometric room demo

Separate entry point `lib/roomlab_a_main.dart`; the game does not import this folder.

- 8x8 floor, tile 64x32 (constants in `iso.dart`), two back walls, door (left), window (right, day/night).
- Free placement on the grid with green/red footprint; wall items snap to wall slots.
- Toggle «свободно / по мишеням»: in targets mode a floor item jumps to the nearest free target cell
  (`roomLabTargets` in `catalog.dart`), as in Focus Friend / My Sticker Room.
- Depth: `depth.dart` (scheme of `docs/final/room-iso-razbor.md` §6 in H004), tests `test/roomlab/`.
- New art: `assets/art/roomlab/<id>@3x.png` replaces the game picture or the procedural box.
