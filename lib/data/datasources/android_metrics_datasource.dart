import 'dart:io';

import '../models/metrics_dto.dart';

/// Data source for Android.
///
/// Android does not allow spawning arbitrary binaries from assets, so we read
/// the Linux kernel interfaces that are available to app processes directly
/// from Dart. GPU and temperature sensors require root or specific permissions
/// and are marked unavailable when inaccessible.
class AndroidMetricsDataSource {
  // CPU delta state.
  int _prevTotal = 0;
  int _prevIdle = 0;

  // Network delta state.
  int _prevRecv = 0;
  int _prevSent = 0;
  DateTime _prevNetTime = DateTime.now();

  Future<MetricsDto> fetchMetrics() async {
    final cpu = await _readCPU();
    final ram = await _readRAM();
    final net = _readNetwork();

    return MetricsDto(
      cpuUsagePercent: cpu,
      ramUsedMB: ram['used']!,
      ramTotalMB: ram['total']!,
      ramUsagePercent: ram['pct']!,
      gpuUsagePercent: 0,
      gpuAvailable: false,
      vramUsedMB: 0,
      vramTotalMB: 1,
      vramUsagePercent: 0,
      vramAvailable: false,
      diskReadKBps: 0,
      diskWriteKBps: 0,
      netRecvKBps: net['recv']!,
      netSentKBps: net['sent']!,
      tempCelsius: 0,
      tempAvailable: false,
    );
  }

  Future<double> _readCPU() async {
    try {
      final raw = await File('/proc/stat').readAsString();
      final line = raw.split('\n').first;
      final vals = line
          .split(RegExp(r'\s+'))
          .skip(1)
          .map(int.parse)
          .toList();

      final total = vals.reduce((a, b) => a + b);
      final idle = vals[3] + (vals.length > 4 ? vals[4] : 0);

      final diffTotal = total - _prevTotal;
      final diffIdle = idle - _prevIdle;
      _prevTotal = total;
      _prevIdle = idle;

      if (diffTotal == 0) return 0;
      return ((diffTotal - diffIdle) / diffTotal * 100).clamp(0, 100);
    } catch (_) {
      return 0;
    }
  }

  Future<Map<String, double>> _readRAM() async {
    try {
      final raw = await File('/proc/meminfo').readAsString();
      double totalKB = 0, availKB = 0;
      for (final line in raw.split('\n')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length < 2) continue;
        final val = double.tryParse(parts[1]) ?? 0;
        if (line.startsWith('MemTotal:')) totalKB = val;
        if (line.startsWith('MemAvailable:')) availKB = val;
      }
      final usedMB = (totalKB - availKB) / 1024;
      final totalMB = totalKB / 1024;
      return {
        'used': usedMB,
        'total': totalMB,
        'pct': totalMB > 0 ? (usedMB / totalMB * 100).clamp(0, 100) : 0,
      };
    } catch (_) {
      return {'used': 0, 'total': 1, 'pct': 0};
    }
  }

  Map<String, double> _readNetwork() {
    try {
      final lines = File('/proc/net/dev').readAsLinesSync();
      int recv = 0, sent = 0;
      for (final line in lines.skip(2)) {
        final parts = line.trim().split(':');
        if (parts.length != 2 || parts[0].trim() == 'lo') continue;
        final fields = parts[1].trim().split(RegExp(r'\s+'));
        if (fields.length < 9) continue;
        recv += int.tryParse(fields[0]) ?? 0;
        sent += int.tryParse(fields[8]) ?? 0;
      }

      final now = DateTime.now();
      final elapsed = now.difference(_prevNetTime).inMilliseconds / 1000;
      final recvKBps = elapsed > 0 ? (recv - _prevRecv) / 1024 / elapsed : 0.0;
      final sentKBps = elapsed > 0 ? (sent - _prevSent) / 1024 / elapsed : 0.0;

      _prevRecv = recv;
      _prevSent = sent;
      _prevNetTime = now;

      return {
        'recv': recvKBps.clamp(0, double.infinity).toDouble(),
        'sent': sentKBps.clamp(0, double.infinity).toDouble(),
      };
    } catch (_) {
      return {'recv': 0, 'sent': 0};
    }
  }
}
