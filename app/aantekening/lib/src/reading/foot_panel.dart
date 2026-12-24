/// A panel on a phone (grondwet A7): it lies at the foot, the whole width,
/// as high as it needs and four fifths of the screen at most.
library;

import 'package:flutter/material.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/tones.dart';

/// Shows [builder]'s slivers under the heading [title]; it closes with back,
/// and with a tap beside it.
Future<T?> showFootPanel<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext context) builder,
  String aside = '',
}) => showAppDialog<T>(
  context: context,
  builder: (context) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: double.infinity,
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Material(
        color: context.tones.base,
        shape: Border(top: BorderSide(color: context.tones.frame)),
        child: CustomScrollView(
          shrinkWrap: true,
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(child: Heading(title, aside: aside)),
            ),
            ...builder(context),
            const SliverToBoxAdapter(child: SizedBox(height: Sizes.groupGap)),
          ],
        ),
      ),
    ),
  ),
);
