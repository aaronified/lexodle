import 'live_socket_io.dart'
    if (dart.library.js_interop) 'live_socket_web.dart';

/// A line to the server that stays open, for a live versus: text both ways.
abstract interface class LiveSocket {
  /// What is said, until the line is gone.
  Stream<String> get said;

  /// Why it closed (4000: opened on another device), once [said] is done.
  int? get closeCode;
  void send(String text);
  void close();
}

typedef LiveConnect = Future<LiveSocket> Function(
  Uri address,
  List<String> protocols,
);

/// Opens a line to [address]; throws when there is no way through.
Future<LiveSocket> connectLive(Uri address, List<String> protocols) =>
    openSocket(address, protocols);
