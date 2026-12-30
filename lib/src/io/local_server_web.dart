// The web's stand-in for local_server_io.dart: the same names, and nothing
// that listens. The editor never starts on the web.
import 'dart:async';

/// A server other programs on this computer talk to; the web has none.
final class LocalServer {
  LocalServer._();

  /// Throws: a page cannot listen for connections.
  static Future<LocalServer> start(
    void Function(LocalConnection connection) onConnection, {
    required int maxLineBytes,
  }) async => throw UnsupportedError(
    'A page cannot listen for connections: the editor runs on a desktop.',
  );

  /// The port it listens on: none.
  int get port => 0;

  /// Nothing to close.
  Future<void> close() async {}
}

/// One program connected to a [LocalServer]: never made on the web.
final class LocalConnection {
  LocalConnection._();

  /// Nothing is sent.
  Stream<String> get lines => const Stream.empty();

  /// Closed from the start.
  Future<void> get done => Future.value();

  /// Does nothing.
  void send(String line) {}

  /// Does nothing.
  void close() {}
}
