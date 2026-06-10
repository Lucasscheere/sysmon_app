part of 'metrics_bloc.dart';

sealed class MetricsState extends Equatable {
  const MetricsState();
}

/// Initial state before the first successful poll.
final class MetricsInitial extends MetricsState {
  const MetricsInitial();

  @override
  List<Object?> get props => [];
}

/// A successful snapshot has been received.
final class MetricsLoaded extends MetricsState {
  const MetricsLoaded({required this.snapshot, required this.history});

  /// The latest snapshot.
  final MetricsSnapshot snapshot;

  /// Rolling history for each resource (keyed by resource name).
  /// Used to draw sparkline charts without coupling the UI to raw lists.
  final Map<String, List<double>> history;

  @override
  List<Object?> get props => [snapshot, history];
}

/// An error occurred while fetching metrics.
final class MetricsError extends MetricsState {
  const MetricsError({required this.message});

  final String message;

  @override
  List<Object?> get props => [message];
}
