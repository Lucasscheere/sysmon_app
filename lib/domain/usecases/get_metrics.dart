import '../entities/metrics_snapshot.dart';
import '../repositories/metrics_repository.dart';

/// Single-responsibility use case: fetch one metrics snapshot.
///
/// Separating this from the BLoC keeps the domain layer testable
/// without any Flutter framework dependency.
class GetMetrics {
  const GetMetrics(this._repository);

  final MetricsRepository _repository;

  Future<MetricsSnapshot> call() => _repository.getMetrics();
}
