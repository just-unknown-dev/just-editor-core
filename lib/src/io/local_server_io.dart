// The native half of `LocalServer`; local_server_web.dart is the web's. Keep
// the two in step.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A server other programs on this computer, and no others, talk to a line
/// of text at a time: it listens on the loopback address, on a port the
/// system picks. Plain TCP rather than HTTP, so that a page in a browser
/// cannot talk to it.
final class LocalServer {
  LocalServer._(this._socket);

  final ServerSocket _socket;
  final Set<LocalConnection> _open = {};

  /// Starts one, handing each program that connects to [onConnection]. A
  /// connection that sends a line longer than [maxLineBytes] is closed.
  static Future<LocalServer> start(
    void Function(LocalConnection connection) onConnection, {
    required int maxLineBytes,
  }) async {
    final server = LocalServer._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    );
    server._socket.listen((socket) {
      final connection = LocalConnection._(socket, maxLineBytes);
      server._open.add(connection);
      unawaited(
        connection.done.whenComplete(() => server._open.remove(connection)),
      );
      onConnection(connection);
    });
    return server;
  }

  /// The port it listens on.
  int get port => _socket.port;

  /// Stops listening and closes every connection.
  Future<void> close() async {
    for (final connection in _open.toList()) {
      connection.close();
    }
    await _socket.close();
  }
}

/// One program connected to a [LocalServer].
final class LocalConnection {
  LocalConnection._(this._socket, this._maxLineBytes) {
    // A caller gone while something is written to it: the end of the
    // connection says so.
    unawaited(_socket.done.then((_) => close(), onError: (_) => close()));
    _reading = _socket.listen(
      _read,
      onError: (Object _) => close(),
      onDone: close,
    );
  }

  final Socket _socket;
  final int _maxLineBytes;
  late final StreamSubscription<Uint8List> _reading;
  final StreamController<String> _lines = StreamController();
  final Completer<void> _done = Completer();
  BytesBuilder _line = BytesBuilder(copy: false);

  /// What it sends, a line at a time, without the line's end.
  Stream<String> get lines => _lines.stream;

  /// Completes once the connection is closed, whoever closed it.
  Future<void> get done => _done.future;

  void _read(Uint8List bytes) {
    var from = 0;
    while (true) {
      final end = bytes.indexOf(10, from);
      final part = Uint8List.sublistView(
        bytes,
        from,
        end < 0 ? bytes.length : end,
      );
      if (_line.length + part.length > _maxLineBytes) return close();
      _line.add(part);
      if (end < 0) return;
      final line = utf8.decode(_line.takeBytes(), allowMalformed: true).trim();
      _line = BytesBuilder(copy: false);
      if (line.isNotEmpty) _lines.add(line);
      if (_done.isCompleted) return;
      from = end + 1;
    }
  }

  /// Sends [line], which must hold no line break. Nothing once closed.
  void send(String line) {
    if (_done.isCompleted) return;
    try {
      _socket.add(utf8.encode('$line\n'));
    } on Object {
      close();
    }
  }

  /// Closes the connection once what was sent has gone.
  void close() {
    if (_done.isCompleted) return;
    _done.complete();
    unawaited(_reading.cancel());
    unawaited(_lines.close());
    unawaited(
      _socket
          .flush()
          .timeout(const Duration(seconds: 2))
          .then((_) {}, onError: (Object _) {})
          .whenComplete(_socket.destroy),
    );
  }
}
