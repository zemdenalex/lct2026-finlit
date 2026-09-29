import 'package:flutter/material.dart';

import '../../core/art/asset_registry.dart';

/// Картинка вещи по id каталога (`tech_laptop`, `transport_bike`, …) из
/// реестра арта ([AssetRegistry.item]); нет арта — ничего. Реестр читается
/// сам: экраны целей и копилки его не держат.
class CatalogPicture extends StatefulWidget {
  const CatalogPicture(this.id, {super.key, this.size = 48});

  final String id;
  final double size;

  @override
  State<CatalogPicture> createState() => _CatalogPictureState();
}

class _CatalogPictureState extends State<CatalogPicture> {
  String? _path;

  @override
  void initState() {
    super.initState();
    AssetRegistry.load().then((AssetRegistry r) {
      if (mounted) setState(() => _path = r.item(widget.id));
    }, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final String? p = _path;
    if (p == null) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: SizedBox.square(
        key: ValueKey<String>('picture:${widget.id}'),
        dimension: widget.size,
        child: Image.asset(p,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const SizedBox.shrink()),
      ),
    );
  }
}
