part of 'text_box_editor.dart';

/// What a page only read asks of its text boxes (ADR 65), which take no
/// presses of their own there.
extension TextBoxReading on TextBoxEditorState {
  /// How far beside a link a finger may land and still be on it.
  static const double _finger = 6;

  /// The link, or the attached file, at [global] on the screen, if any.
  ({String? link, BlockEmbed? file}) targetAt(Offset global) {
    const nothing = (link: null, file: null);
    final hit = _hitTest(global);
    if (hit == null) return nothing;
    final index = hit.position.block;
    if (hit.embed) return (link: null, file: _fileAt(index));
    final paragraph = _paragraph(index);
    if (paragraph == null) return nothing;
    final local = paragraph.globalToLocal(global);
    final view = _viewFor(index);
    final block = _blocks[index];
    for (final (i, span) in RichTextEditing.runSpans(block).indexed) {
      final link = block.runs[i].marks.link;
      if (link == null || span.end <= span.start) continue;
      final rects = paragraph.rangeRects(
        view.toView(span.start),
        view.toView(span.end),
      );
      if (rects.any((rect) => rect.inflate(_finger).contains(local))) {
        return (link: link, file: null);
      }
    }
    return nothing;
  }

  /// Where paragraph [index] lies in the box, in the box's own units, or
  /// null while it is not laid out.
  Rect? paragraphRect(int index) {
    final row = _row(index);
    final box = context.findRenderObject();
    if (row == null || box is! RenderBox) return null;
    return MatrixUtils.transformRect(
      row.getTransformTo(box),
      Offset.zero & row.size,
    );
  }
}
