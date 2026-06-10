import '../../domain/entities/metrics_snapshot.dart';

/// Data Transfer Object that mirrors the JSON shape returned by the Go server.
/// The [toEntity] method converts it to the domain entity used by the rest of
/// the application, keeping JSON concerns out of the domain layer.
class MetricsDto {
  const MetricsDto({
    required this.cpuUsagePercent,
    required this.ramUsedMB,
    required this.ramTotalMB,
    required this.ramUsagePercent,
    required this.gpuUsagePercent,
    required this.gpuAvailable,
    required this.vramUsedMB,
    required this.vramTotalMB,
    required this.vramUsagePercent,
    required this.vramAvailable,
    required this.diskReadKBps,
    required this.diskWriteKBps,
    required this.netRecvKBps,
    required this.netSentKBps,
    required this.tempCelsius,
    required this.tempAvailable,
  });

  final double cpuUsagePercent;
  final double ramUsedMB;
  final double ramTotalMB;
  final double ramUsagePercent;
  final double gpuUsagePercent;
  final bool gpuAvailable;
  final double vramUsedMB;
  final double vramTotalMB;
  final double vramUsagePercent;
  final bool vramAvailable;
  final double diskReadKBps;
  final double diskWriteKBps;
  final double netRecvKBps;
  final double netSentKBps;
  final double tempCelsius;
  final bool tempAvailable;

  factory MetricsDto.fromJson(Map<String, dynamic> json) {
    final cpu = json['cpu'] as Map<String, dynamic>? ?? {};
    final ram = json['ram'] as Map<String, dynamic>? ?? {};
    final gpu = json['gpu'] as Map<String, dynamic>? ?? {};
    final vram = json['vram'] as Map<String, dynamic>? ?? {};
    final disk = json['disk'] as Map<String, dynamic>? ?? {};
    final net = json['network'] as Map<String, dynamic>? ?? {};
    final temp = json['temperature'] as Map<String, dynamic>? ?? {};

    return MetricsDto(
      cpuUsagePercent: (cpu['usage_percent'] as num? ?? 0).toDouble(),
      ramUsedMB: (ram['used_mb'] as num? ?? 0).toDouble(),
      ramTotalMB: (ram['total_mb'] as num? ?? 1).toDouble(),
      ramUsagePercent: (ram['usage_percent'] as num? ?? 0).toDouble(),
      gpuUsagePercent: (gpu['usage_percent'] as num? ?? 0).toDouble(),
      gpuAvailable: gpu['available'] as bool? ?? false,
      vramUsedMB: (vram['used_mb'] as num? ?? 0).toDouble(),
      vramTotalMB: (vram['total_mb'] as num? ?? 1).toDouble(),
      vramUsagePercent: (vram['usage_percent'] as num? ?? 0).toDouble(),
      vramAvailable: vram['available'] as bool? ?? false,
      diskReadKBps: (disk['read_kbps'] as num? ?? 0).toDouble(),
      diskWriteKBps: (disk['write_kbps'] as num? ?? 0).toDouble(),
      netRecvKBps: (net['recv_kbps'] as num? ?? 0).toDouble(),
      netSentKBps: (net['sent_kbps'] as num? ?? 0).toDouble(),
      tempCelsius: (temp['cpu_celsius'] as num? ?? 0).toDouble(),
      tempAvailable: temp['available'] as bool? ?? false,
    );
  }

  MetricsSnapshot toEntity() => MetricsSnapshot(
        cpuPercent: cpuUsagePercent,
        ramUsedMB: ramUsedMB,
        ramTotalMB: ramTotalMB,
        ramPercent: ramUsagePercent,
        gpuPercent: gpuUsagePercent,
        gpuAvailable: gpuAvailable,
        vramUsedMB: vramUsedMB,
        vramTotalMB: vramTotalMB,
        vramPercent: vramUsagePercent,
        vramAvailable: vramAvailable,
        diskReadKBps: diskReadKBps,
        diskWriteKBps: diskWriteKBps,
        netRecvKBps: netRecvKBps,
        netSentKBps: netSentKBps,
        tempCelsius: tempCelsius,
        tempAvailable: tempAvailable,
      );
}
