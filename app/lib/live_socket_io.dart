import 'dart:io';

import 'live_socket.dart';

Future<LiveSocket> openSocket(Uri address, List<String> protocols) async =>
    _Socket(await WebSocket.connect('$address', protocols: protocols));

class _Socket implements LiveSocket {
  _Socket(this._socket);
  final WebSocket _socket;

  @override
  late final Stream<String> said = _socket
      .where((m) => m is String)
      .cast<String>();
  @override
  int? get closeCode => _socket.closeCode;
  @override
  void send(String text) => _socket.add(text);
  @override
  void close() => _socket.close();
}
