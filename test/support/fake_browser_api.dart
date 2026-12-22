import 'dart:convert';

import 'package:keykey/core/platform/platform_api.g.dart';

/// Zen eklentisinin borusu yerine: gönderilen mesajları toplar.
final class FakeBrowserApi implements BrowserApi {
  final sent = <(int, Map<String, Object?>)>[];
  bool started = false;
  bool startResult = true;
  bool foreground = true;
  Set<int>? foregroundConnections;

  @override
  Future<bool> start() async {
    started = true;
    return startResult;
  }

  @override
  Future<void> send(int connection, String message) async =>
      sent.add((connection, jsonDecode(message) as Map<String, Object?>));

  @override
  Future<bool> isForeground(int connection) async =>
      foregroundConnections?.contains(connection) ?? foreground;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
