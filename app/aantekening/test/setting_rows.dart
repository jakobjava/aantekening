/// A page of the settings by itself, for a test of what is on it.
library;

import 'package:aantekening/src/layer/field_cursor.dart';
import 'package:flutter/material.dart';

/// [page], with a cursor for its rows as the settings give it one.
class SettingRows extends StatefulWidget {
  const SettingRows(this.page, {super.key});

  final Widget page;

  @override
  State<SettingRows> createState() => _SettingRowsState();
}

class _SettingRowsState extends State<SettingRows> {
  final FieldCursor _cursor = FieldCursor();

  @override
  void dispose() {
    _cursor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: CursorField(cursor: _cursor, child: widget.page),
  );
}
