import 'dart:js_interop';

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction f, bool capture);
  external void removeEventListener(String type, JSFunction f, bool capture);
}

extension type _Event(JSObject _) implements JSObject {
  external JSArray<_Node> composedPath();
}

extension type _Node(JSObject _) implements JSObject {
  external String? get localName;
}

/// Flutter's hidden "enable accessibility" button.
const _button = 'flt-semantics-placeholder';

/// Calls [found] once, when the hidden button is focused or pressed.
void watchForReader(void Function() found) {
  late final JSFunction listen;
  listen = ((_Event e) {
    // (the button may be in a shadow root, where only the path shows it)
    final path = e.composedPath().toDart;
    if (path.isEmpty || path.first.localName != _button) return;
    for (final type in const ['focusin', 'click']) {
      _document.removeEventListener(type, listen, true);
    }
    found();
  }).toJS;
  for (final type in const ['focusin', 'click']) {
    _document.addEventListener(type, listen, true);
  }
}
