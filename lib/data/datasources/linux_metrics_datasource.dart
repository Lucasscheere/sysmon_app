import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/metrics_dto.dart';

/// Data source for Linux desktop.
///
/// On first [fetchMetrics] call it extracts the Go binary from Flutter assets,
/// starts it as a subprocess, and then polls the local HTTP server it exposes.
/// The subprocess is terminated cleanly on [dispose].
class LinuxMetricsDataSource {
  static const _port = 7070;
  static const _baseUrl = 'http://127.0.0.1:$_port';
  static const _binaryAsset = 'assets/metrics_server';

  final Dio _dio;
  Process? _process;
  bool _ready = false;

  LinuxMetricsDataSource({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 3),
              receiveTimeout: const Duration(seconds: 3),
            ));

  /// Starts the Go subprocess if it is not already running.
  Future<void> ensureStarted() async {
    if (_ready) return;
    final binPath = await _extractBinary();
    await _startProcess(binPath);
    await _waitUntilHealthy();
    _ready = true;
  }

  /// Fetches one metrics snapshot from the Go HTTP server.
  Future<MetricsDto> fetchMetrics() async {
    await ensureStarted();
    final response = await _dio.get<Map<String, dynamic>>('$_baseUrl/metrics');
    return MetricsDto.fromJson(response.data!);
  }

  /// Terminates the Go subprocess gracefully.
  Future<void> dispose() async {
    _process?.kill(ProcessSignal.sigterm);
    await _process?.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        _process?.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    _process = null;
    _ready = false;
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  Future<String> _extractBinary() async {
    final tmpDir = await getTemporaryDirectory();
    final binPath = p.join(tmpDir.path, 'sysmon_server');
    final file = File(binPath);

    // Extract only if not already present (avoids re-writing on every launch).
    if (!file.existsSync()) {
      final data = await rootBundle.load(_binaryAsset);
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await Process.run('chmod', ['+x', binPath]);
    }
    return binPath;
  }

  Future<void> _startProcess(String binPath) async {
    _process = await Process.start(
      binPath,
      ['--port', '$_port'],
      mode: ProcessStartMode.normal,
    );
    // Pipe subprocess stderr to the host process stderr for debugging.
    _process!.stderr.listen(
      (bytes) => stderr.add(bytes),
      onError: (_) {},
    );
  }

  /// Polls /health until the server responds or the timeout expires.
  Future<void> _waitUntilHealthy() async {
    const maxAttempts = 20;
    const delay = Duration(milliseconds: 150);

    for (var i = 0; i < maxAttempts; i++) {
      await Future<void>.delayed(delay);
      try {
        final res = await _dio.get<dynamic>('$_baseUrl/health');
        if (res.statusCode == 200) return;
      } catch (_) {
        // Server not ready yet — keep polling.
      }
    }
    throw StateError('Go server did not become healthy in time');
  }
}
