import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/metrics_snapshot.dart';
import '../../domain/usecases/get_metrics.dart';

part 'metrics_event.dart';
part 'metrics_state.dart';

/// Maximum number of data points kept in each sparkline history list.
/// 60 points at 1s interval = 60 seconds of history.
const _historyLength = 60;

/// Poll interval — one second matches the monitor screenshot and is
/// sufficient for a resource monitor without being CPU-intensive.
const _pollInterval = Duration(seconds: 1);

/// [MetricsBloc] orchestrates periodic polling and history accumulation.
///
/// It does not know how metrics are fetched (Linux subprocess, Android /proc,
/// or a mock in tests) — that is the concern of [GetMetrics] and the repository.
class MetricsBloc extends Bloc<MetricsEvent, MetricsState> {
  MetricsBloc({required GetMetrics getMetrics})
      : _getMetrics = getMetrics,
        super(const MetricsInitial()) {
    on<MetricsStarted>(_onStarted);
    on<MetricsStopped>(_onStopped);
    on<_MetricsTicked>(_onTicked);
  }

  final GetMetrics _getMetrics;
  Timer? _timer;

  // Mutable history — updated on every tick, then copied into the immutable state.
  final Map<String, List<double>> _history = {
    'cpu': [],
    'ram': [],
    'gpu': [],
    'vram': [],
    'diskRead': [],
    'diskWrite': [],
    'netRecv': [],
    'netSent': [],
    'temp': [],
  };

  Future<void> _onStarted(MetricsStarted event, Emitter<MetricsState> emit) async {
    if (_timer != null) return; // Already running.
    // Fire the first tick immediately so the UI is not blank.
    add(_MetricsTicked());
    _timer = Timer.periodic(_pollInterval, (_) => add(_MetricsTicked()));
  }

  Future<void> _onStopped(MetricsStopped event, Emitter<MetricsState> emit) async {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _onTicked(_MetricsTicked event, Emitter<MetricsState> emit) async {
    try {
      final snapshot = await _getMetrics();
      _appendHistory(snapshot);
      emit(MetricsLoaded(
        snapshot: snapshot,
        history: Map<String, List<double>>.unmodifiable({
          for (final e in _history.entries)
            e.key: List<double>.unmodifiable(e.value),
        }),
      ));
    } catch (e) {
      emit(MetricsError(message: e.toString()));
    }
  }

  void _appendHistory(MetricsSnapshot s) {
    _push('cpu', s.cpuPercent);
    _push('ram', s.ramPercent);
    _push('gpu', s.gpuPercent);
    _push('vram', s.vramPercent);
    _push('diskRead', s.diskReadKBps);
    _push('diskWrite', s.diskWriteKBps);
    _push('netRecv', s.netRecvKBps);
    _push('netSent', s.netSentKBps);
    _push('temp', s.tempCelsius);
  }

  void _push(String key, double value) {
    final list = _history[key]!;
    list.add(value);
    if (list.length > _historyLength) list.removeAt(0);
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    return super.close();
  }
}
