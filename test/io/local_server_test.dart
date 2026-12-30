// The server the assistant bridge listens with: this computer only, a line
// of text at a time, and nothing left open.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/io.dart' show LocalConnection, LocalServer;

void main() {
  late LocalServer server;
  final connections = <LocalConnection>[];

  setUp(() async {
    connections.clear();
    server = await LocalServer.start(connections.add, maxLineBytes: 64);
    addTearDown(server.close);
  });

  Future<Socket> connect() async {
    final had = connections.length;
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      server.port,
    );
    addTearDown(socket.destroy);
    while (connections.length == had) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return socket;
  }

  test('lines come whole, however they were cut up on the way', () async {
    final socket = await connect();
    final lines = <String>[];
    final three = Completer<void>();
    connections.single.lines.listen((line) {
      lines.add(line);
      if (lines.length == 3) three.complete();
    });
    final sent = utf8.encode('one\r\n\nzwölf\nthree\n');
    for (final byte in sent) {
      socket.add([byte]);
      await socket.flush();
    }
    await three.future;
    expect(lines, ['one', 'zwölf', 'three']);
  });

  test('what is sent arrives, with the line ended', () async {
    final socket = await connect();
    connections.single
      ..send('hello')
      ..send('again')
      ..close();
    expect(await utf8.decodeStream(socket), 'hello\nagain\n');
    connections.single.send('too late');
  });

  test('a line past the limit ends the connection', () async {
    final socket = await connect();
    final lines = <String>[];
    connections.single.lines.listen(lines.add);
    socket.write('x' * 65);
    await socket.flush();
    await connections.single.done;
    expect(lines, isEmpty);
  });

  test('closing it lets go of everyone, and nobody else gets in', () async {
    final socket = await connect();
    final gone = socket.drain<void>();
    final port = server.port;
    await server.close();
    await gone;
    await connections.single.done;
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, port),
      throwsA(isA<SocketException>()),
    );
  });

  test('it is not there for other computers', () async {
    final others = [
      for (final interface in await NetworkInterface.list())
        ...interface.addresses.where(
          (a) => a.type == InternetAddressType.IPv4 && !a.isLoopback,
        ),
    ];
    for (final address in others.take(2)) {
      await expectLater(
        Socket.connect(
          address,
          server.port,
          timeout: const Duration(seconds: 2),
        ),
        throwsA(isA<SocketException>()),
        reason: address.address,
      );
    }
  });
}
