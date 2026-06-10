import 'package:equatable/equatable.dart';

/// Immutable snapshot of all system resource metrics at a single point in time.
///
/// Equatable is used so that BLoC can compare state objects by value rather
/// than by reference, preventing redundant UI rebuilds.
class MetricsSnapshot extends Equatable {
  final double cpuPercent;

  final double ramUsedMB;
  final double ramTotalMB;
  final double ramPercent;

  final double gpuPercent;
  final bool gpuAvailable;

  final double vramUsedMB;
  final double vramTotalMB;
  final double vramPercent;
  final bool vramAvailable;

  final double diskReadKBps;
  final double diskWriteKBps;

  final double netRecvKBps;
  final double netSentKBps;

  final double tempCelsius;
  final bool tempAvailable;

  const MetricsSnapshot({
    required this.cpuPercent,
    required this.ramUsedMB,
    required this.ramTotalMB,
    required this.ramPercent,
    required this.gpuPercent,
    required this.gpuAvailable,
    required this.vramUsedMB,
    required this.vramTotalMB,
    required this.vramPercent,
    required this.vramAvailable,
    required this.diskReadKBps,
    required this.diskWriteKBps,
    required this.netRecvKBps,
    required this.netSentKBps,
    required this.tempCelsius,
    required this.tempAvailable,
  });

  /// Returns a zero-value snapshot — useful as the initial BLoC state.
  factory MetricsSnapshot.empty() => const MetricsSnapshot(
        cpuPercent: 0,
        ramUsedMB: 0,
        ramTotalMB: 1,
        ramPercent: 0,
        gpuPercent: 0,
        gpuAvailable: false,
        vramUsedMB: 0,
        vramTotalMB: 1,
        vramPercent: 0,
        vramAvailable: false,
        diskReadKBps: 0,
        diskWriteKBps: 0,
        netRecvKBps: 0,
        netSentKBps: 0,
        tempCelsius: 0,
        tempAvailable: false,
      );

  @override
  List<Object?> get props => [
        cpuPercent,
        ramUsedMB,
        ramTotalMB,
        ramPercent,
        gpuPercent,
        gpuAvailable,
        vramUsedMB,
        vramTotalMB,
        vramPercent,
        vramAvailable,
        diskReadKBps,
        diskWriteKBps,
        netRecvKBps,
        netSentKBps,
        tempCelsius,
        tempAvailable,
      ];
}
