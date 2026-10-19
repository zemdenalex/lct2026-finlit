import 'depth.dart';
import 'model.dart';

/// One entry of the depth-sorted list: a floor item or Finni.
class Drawable {
  const Drawable.item(Placed this.item) : hero = false;
  const Drawable.hero()
      : item = null,
        hero = true;

  final Placed? item;
  final bool hero;
}

/// Tie id for Finni in the depth graph (items use their uid ≥ 1).
const int heroTie = 0;

/// What to draw and in which order, back to front:
/// floor tiles → rugs → walls → wall items → [sorted] (floor items +
/// Finni, §6 topological order) → ceiling lamps.
///
/// Ceiling lamps hang above everything a child can stand next to, so they
/// are a separate top layer, not part of the depth graph (journal B).
class DrawPlan {
  DrawPlan({
    required this.rugs,
    required this.wall,
    required this.sorted,
    required this.ceiling,
    required this.cycleFallback,
  });

  final List<Placed> rugs;
  final List<Placed> wall;
  final List<Drawable> sorted;
  final List<Placed> ceiling;
  final bool cycleFallback;
}

DrawPlan buildDrawPlan(RoomModel m, {(double, double)? hero}) {
  final List<Placed> rugs = <Placed>[];
  final List<Placed> wall = <Placed>[];
  final List<Placed> ceiling = <Placed>[];
  final List<Drawable> floor = <Drawable>[];
  final List<DepthBox> boxes = <DepthBox>[];
  for (final Placed p in m.items) {
    switch (p.def.layer) {
      case ItemLayer.rug:
        rugs.add(p);
      case ItemLayer.wall:
        wall.add(p);
      case ItemLayer.ceiling:
        ceiling.add(p);
      case ItemLayer.floor:
        floor.add(Drawable.item(p));
        boxes.add(p.depthBox);
    }
  }
  if (hero != null) {
    floor.add(const Drawable.hero());
    boxes.add(DepthBox.point(hero.$1, hero.$2, tie: heroTie));
  }
  final DepthResult r = depthOrder(boxes);
  // Rugs never overlap each other: any stable order is right.
  rugs.sort((Placed a, Placed b) => (a.x + a.y).compareTo(b.x + b.y));
  // Ceiling lamps: plain back-to-front by the cell they hang over.
  ceiling.sort((Placed a, Placed b) => (a.x + a.y).compareTo(b.x + b.y));
  return DrawPlan(
    rugs: rugs,
    wall: wall,
    sorted: <Drawable>[for (final int i in r.order) floor[i]],
    ceiling: ceiling,
    cycleFallback: r.cycleFallback,
  );
}
