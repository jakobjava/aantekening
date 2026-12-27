/// The way to where one is in the layer: the menu, what was opened from it, and
/// what is open there.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/palette.dart';
import 'layer.dart';

/// The way here, each step by its name, and a click on one goes back to it.
class LayerPath extends ConsumerWidget {
  const LayerPath({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final places = ref.watch(layerProvider).places;
    if (places.isEmpty) return const SizedBox.shrink();
    final last = places.last;
    if (last is! ViewPlace) return _path(ref, places);
    return ValueListenableBuilder<List<PathPart>>(
      valueListenable: last.path,
      builder: (context, on, _) => _path(ref, places, on),
    );
  }

  static final TextStyle _said = Lettering.label();
  static final TextStyle _here = Lettering.label(color: Palette.text)
      .copyWith(fontWeight: FontWeight.w700);

  Widget _path(
    WidgetRef ref,
    List<LayerPlace> places, [
    List<PathPart> on = const <PathPart>[],
  ]) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (final (index, place) in places.indexed) ...<Widget>[
        if (index > 0) const _Next(),
        Semantics(
          header: index == places.length - 1,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final layer = ref.read(layerProvider.notifier);
              for (var i = places.length - 1; i > index; i--) {
                layer.back();
              }
            },
            child: Text(place.title, style: _here),
          ),
        ),
      ],
      for (final part in on) ...<Widget>[
        const _Next(),
        if (part.colour case final colour?) ...<Widget>[
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: colour,
              borderRadius: Corners.mark,
            ),
          ),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            part.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _said,
          ),
        ),
      ],
    ],
  );
}

class _Next extends StatelessWidget {
  const _Next();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Text('›', style: Lettering.label(color: Palette.dim)),
  );
}
