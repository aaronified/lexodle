import 'package:flutter/semantics.dart' show SemanticsHandle;
import 'package:flutter/widgets.dart';

import 'app_log.dart';
import 'reader_detect_stub.dart'
    if (dart.library.js_interop) 'reader_detect_web.dart';

/// Keeps the semantics on once a screen reader was found.
SemanticsHandle? _on;

/// Turns the semantics on in a browser once a screen reader is there (#343).
/// Android turns them on by itself; the web build draws on a canvas and keeps
/// only a hidden "enable accessibility" button until then, as the tree of
/// every frame is not free. A page cannot ask a browser whether a reader runs:
/// what tells is that hidden button being reached (focused) or pressed, which
/// a pointer cannot do.
void detectScreenReader() {
  try {
    watchForReader(() {
      try {
        if (_on != null) return;
        _on = WidgetsBinding.instance.ensureSemantics();
        appLog.i('semantics', 'on: a screen reader was found');
      } catch (e) {
        appLog.w('semantics', 'could not turn on: ${e.runtimeType}');
      }
    });
  } catch (e) {
    appLog.w('semantics', 'could not watch: ${e.runtimeType}');
  }
}
