/// The infinite-canvas rendering and input engine.
///
/// The canvas owns layout, navigation and ink; the host application supplies
/// the widgets for text, maths, images and PDFs through a
/// [CanvasElementBuilder]. That split keeps this package free of dependencies
/// on the maths and document renderers while still letting those elements be
/// real, focusable, editable widgets.
library;

import 'src/infinite_canvas.dart' show CanvasElementBuilder;

export 'src/canvas_controller.dart';
export 'src/canvas_motion.dart' show Coasting;
export 'src/canvas_painters.dart'
    show BackgroundPainter, InkLayer, InkPainter, InkTiles, SelectionPainter;
export 'src/canvas_scope.dart';
export 'src/canvas_scroll.dart' show ScrollSpan;
export 'src/canvas_text.dart';
export 'src/canvas_viewport.dart';
export 'src/infinite_canvas.dart';
export 'src/lasso.dart';
export 'src/page_scrollbar.dart';
export 'src/placed_content.dart';
export 'src/selection_handles.dart';
export 'src/sheet_painter.dart' show SheetThumbnail, paintSheet;
export 'src/tools.dart';
export 'src/trackpad_gesture.dart';
export 'src/zoom_snapshot.dart' show ZoomSnapshot;
