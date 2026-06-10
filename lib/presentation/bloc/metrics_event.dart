part of 'metrics_bloc.dart';

sealed class MetricsEvent {}

/// Starts the periodic polling timer.
final class MetricsStarted extends MetricsEvent {}

/// Stops the polling timer and releases resources.
final class MetricsStopped extends MetricsEvent {}

/// Internal event fired by the timer on each tick.
final class _MetricsTicked extends MetricsEvent {}
