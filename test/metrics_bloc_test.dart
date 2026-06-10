import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:sysmon/domain/entities/metrics_snapshot.dart';
import 'package:sysmon/domain/repositories/metrics_repository.dart';
import 'package:sysmon/domain/usecases/get_metrics.dart';
import 'package:sysmon/presentation/bloc/metrics_bloc.dart';

// ── Mocks ─────────────────────────────────────────────────────────────────────

class MockMetricsRepository extends Mock implements MetricsRepository {}

// ── Fixtures ──────────────────────────────────────────────────────────────────

final _snapshot = MetricsSnapshot(
  cpuPercent: 25,
  ramUsedMB: 4096,
  ramTotalMB: 8192,
  ramPercent: 50,
  gpuPercent: 10,
  gpuAvailable: true,
  vramUsedMB: 512,
  vramTotalMB: 4096,
  vramPercent: 12.5,
  vramAvailable: true,
  diskReadKBps: 100,
  diskWriteKBps: 50,
  netRecvKBps: 200,
  netSentKBps: 80,
  tempCelsius: 62,
  tempAvailable: true,
);

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  late MockMetricsRepository repository;
  late GetMetrics getMetrics;

  setUp(() {
    repository = MockMetricsRepository();
    getMetrics = GetMetrics(repository);
  });

  group('MetricsBloc', () {
    test('initial state is MetricsInitial', () {
      final bloc = MetricsBloc(getMetrics: getMetrics);
      expect(bloc.state, isA<MetricsInitial>());
      bloc.close();
    });

    blocTest<MetricsBloc, MetricsState>(
      'emits MetricsLoaded after MetricsStarted when repository succeeds',
      setUp: () {
        when(() => repository.getMetrics()).thenAnswer((_) async => _snapshot);
        when(() => repository.dispose()).thenAnswer((_) async {});
      },
      build: () => MetricsBloc(getMetrics: getMetrics),
      act: (bloc) async {
        bloc.add(MetricsStarted());
        // Allow the first tick to complete.
        await Future<void>.delayed(const Duration(milliseconds: 100));
        bloc.add(MetricsStopped());
      },
      expect: () => [
        isA<MetricsLoaded>().having(
          (s) => s.snapshot.cpuPercent,
          'cpuPercent',
          25,
        ),
      ],
      verify: (_) {
        verify(() => repository.getMetrics()).called(greaterThan(0));
      },
    );

    blocTest<MetricsBloc, MetricsState>(
      'emits MetricsError when repository throws',
      setUp: () {
        when(() => repository.getMetrics())
            .thenThrow(Exception('connection refused'));
        when(() => repository.dispose()).thenAnswer((_) async {});
      },
      build: () => MetricsBloc(getMetrics: getMetrics),
      act: (bloc) async {
        bloc.add(MetricsStarted());
        await Future<void>.delayed(const Duration(milliseconds: 100));
        bloc.add(MetricsStopped());
      },
      expect: () => [
        isA<MetricsError>().having(
          (s) => s.message,
          'message',
          contains('connection refused'),
        ),
      ],
    );

    blocTest<MetricsBloc, MetricsState>(
      'history accumulates across multiple ticks',
      setUp: () {
        when(() => repository.getMetrics()).thenAnswer((_) async => _snapshot);
        when(() => repository.dispose()).thenAnswer((_) async {});
      },
      build: () => MetricsBloc(getMetrics: getMetrics),
      act: (bloc) async {
        bloc.add(MetricsStarted());
        await Future<void>.delayed(const Duration(milliseconds: 2100));
        bloc.add(MetricsStopped());
      },
      verify: (bloc) {
        final state = bloc.state;
        expect(state, isA<MetricsLoaded>());
        final history = (state as MetricsLoaded).history['cpu']!;
        expect(history.length, greaterThan(1));
      },
    );
  });
}
