import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'live_socket.dart';

Future<LiveSocket> openSocket(Uri address, List<String> protocols) async {
  final socket = web.WebSocket(
    '$address',
    [for (final p in protocols) p.toJS].toJS,
  );
  final opened = Completer<void>();
  final said = StreamController<String>();
  final out = _Socket(socket, said.stream);
  socket.onopen = (web.Event _) {
    if (!opened.isCompleted) opened.complete();
  }.toJS;
  socket.onmessage = (web.MessageEvent e) {
    final data = e.data;
    if (data.isA<JSString>()) said.add((data as JSString).toDart);
  }.toJS;
  // (a browser says nothing of why it could not connect)
  socket.onclose = (web.CloseEvent e) {
    out.closeCode = e.code;
    if (!opened.isCompleted) opened.completeError(StateError('not opened'));
    said.close();
  }.toJS;
  await opened.future;
  return out;
}

class _Socket implements LiveSocket {
  _Socket(this._socket, this.said);
  final web.WebSocket _socket;

  @override
  final Stream<String> said;
  @override
  int? closeCode;
  @override
  void send(String text) => _socket.send(text.toJS);
  @override
  void close() => _socket.close();
}
