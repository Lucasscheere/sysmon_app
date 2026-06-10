import 'dart:io';

import '../../domain/entities/metrics_snapshot.dart';
import '../../domain/repositories/metrics_repository.dart';
import '../datasources/android_metrics_datasource.dart';
import '../datasources/linux_metrics_datasource.dart';

/// Concrete implementation of [MetricsRepository].
///
/// Selects the correct data source at runtime based on the platform:
/// - Linux → Go subprocess via HTTP
/// - Android → direct /proc reads from Dart
///
/// This is the only place in the app that contains platform branching logic.
class MetricsRepositoryImpl implements MetricsRepository {
  MetricsRepositoryImpl()
      : _linuxSource = Platform.isLinux ? LinuxMetricsDataSource() : null,
        _androidSource = Platform.isAndroid ? AndroidMetricsDataSource() : null;

  final LinuxMetricsDataSource? _linuxSource;
  final AndroidMetricsDataSource? _androidSource;

  @override
  Future<MetricsSnapshot> getMetrics() async {
    if (Platform.isLinux) {
      final dto = await _linuxSource!.fetchMetrics();
      return dto.toEntity();
    }
    if (Platform.isAndroid) {
      final dto = await _androidSource!.fetchMetrics();
      return dto.toEntity();
    }
    throw UnsupportedError('Platform ${Platform.operatingSystem} is not supported');
  }

  @override
  Future<void> dispose() async {
    await _linuxSource?.dispose();
  }
}
