import '../entities/metrics_snapshot.dart';

/// Contract that every metrics data source must satisfy.
///
/// Depending on the platform, the concrete implementation will either
/// talk to the local Go subprocess (Linux) or read Android APIs directly.
abstract class MetricsRepository {
  /// Fetches one snapshot of all system metrics.
  Future<MetricsSnapshot> getMetrics();

  /// Releases any resources held by the repository (e.g. terminates the
  /// Go subprocess on Linux).
  Future<void> dispose();
}
