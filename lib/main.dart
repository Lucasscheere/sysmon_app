import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/repositories/metrics_repository_impl.dart';
import 'domain/usecases/get_metrics.dart';
import 'presentation/bloc/metrics_bloc.dart';
import 'presentation/pages/monitor_page.dart';

void main() {
  runApp(const SysMonApp());
}

class SysMonApp extends StatelessWidget {
  const SysMonApp({super.key});

  @override
  Widget build(BuildContext context) {
    final repository = MetricsRepositoryImpl();
    final getMetrics = GetMetrics(repository);

    return BlocProvider(
      create: (_) => MetricsBloc(getMetrics: getMetrics),
      child: _AppLifecycleObserver(
        onDetach: repository.dispose,
        child: MaterialApp(
          title: 'Monitor de Sistema',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF6C63FF),
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          home: const MonitorPage(),
        ),
      ),
    );
  }
}

class _AppLifecycleObserver extends StatefulWidget {
  const _AppLifecycleObserver({
    required this.child,
    required this.onDetach,
  });

  final Widget child;
  final Future<void> Function() onDetach;

  @override
  State<_AppLifecycleObserver> createState() => _AppLifecycleObserverState();
}

class _AppLifecycleObserverState extends State<_AppLifecycleObserver>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      widget.onDetach();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
