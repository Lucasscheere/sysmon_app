import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/metrics_snapshot.dart';
import '../bloc/metrics_bloc.dart';
import '../widgets/live_dot.dart';
import '../widgets/resource_card.dart';

/// The main page of the app.
///
/// It drives a [TabBar] for navigation and delegates resource display to
/// [_OverviewTab]. All data access goes through the [MetricsBloc] — this
/// widget never touches the repository directly.
class MonitorPage extends StatefulWidget {
  const MonitorPage({super.key});

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  static const _tabs = ['Visão Geral', 'Detalhes', 'Alertas', 'Configurações'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    context.read<MetricsBloc>().add(MetricsStarted());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildTabBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  const _OverviewTab(),
                  _placeholderTab('Detalhes'),
                  _placeholderTab('Alertas'),
                  _placeholderTab('Configurações'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF16162A),
        border: Border(bottom: BorderSide(color: Color(0xFF2A2A45), width: 0.5)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFF6C63FF),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Monitor de Sistema',
            style: TextStyle(
              color: Color(0xFFE0E0FF),
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const Spacer(),
          const LiveDot(),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: const Color(0xFF16162A),
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        indicatorColor: const Color(0xFF6C63FF),
        indicatorWeight: 2,
        labelColor: const Color(0xFF6C63FF),
        unselectedLabelColor: const Color(0xFF6E6E9E),
        labelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w400,
        ),
        tabs: _tabs.map((t) => Tab(text: t)).toList(),
      ),
    );
  }

  Widget _placeholderTab(String label) => Center(
        child: Text(
          '$label\n(em breve)',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF4A4A6A), fontSize: 14),
        ),
      );
}

// ── Overview tab ──────────────────────────────────────────────────────────────

class _OverviewTab extends StatelessWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MetricsBloc, MetricsState>(
      builder: (context, state) {
        return switch (state) {
          MetricsInitial() => const Center(
              child: CircularProgressIndicator(color: Color(0xFF6C63FF)),
            ),
          MetricsError(:final message) => Center(
              child: Text(
                'Erro: $message',
                style: const TextStyle(color: Color(0xFFFF6584)),
                textAlign: TextAlign.center,
              ),
            ),
          MetricsLoaded(:final snapshot, :final history) =>
            _buildList(snapshot, history),
        };
      },
    );
  }

  Widget _buildList(MetricsSnapshot s, Map<String, List<double>> h) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8, top: 4, left: 4),
          child: Text(
            'Recursos',
            style: TextStyle(
              color: Color(0xFFE0E0FF),
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
        ResourceCard(
          name: 'CPU',
          valueLabel: '${s.cpuPercent.round()}%',
          deltaLabel: _delta(h['cpu']!),
          history: h['cpu']!,
          color: const Color(0xFF6C63FF),
        ),
        ResourceCard(
          name: 'RAM',
          valueLabel: '${s.ramPercent.round()}%',
          deltaLabel: _delta(h['ram']!),
          history: h['ram']!,
          color: const Color(0xFFFF6584),
        ),
        ResourceCard(
          name: 'GPU',
          valueLabel: '${s.gpuPercent.round()}%',
          deltaLabel: _delta(h['gpu']!),
          history: h['gpu']!,
          color: const Color(0xFF43C6AC),
          unavailableLabel: s.gpuAvailable ? null : 'GPU não detectada',
        ),
        ResourceCard(
          name: 'VRAM',
          valueLabel: '${s.vramPercent.round()}%',
          deltaLabel: _delta(h['vram']!),
          history: h['vram']!,
          color: const Color(0xFFFFBE76),
          unavailableLabel: s.vramAvailable ? null : 'VRAM não detectada',
        ),
        ResourceCard(
          name: 'DISCO  leitura',
          valueLabel: '${s.diskReadKBps.toStringAsFixed(1)} KB/s',
          deltaLabel: _delta(h['diskRead']!),
          history: h['diskRead']!,
          color: const Color(0xFF78C1F3),
          maxValue: _safeMax(h['diskRead']!),
        ),
        ResourceCard(
          name: 'DISCO  escrita',
          valueLabel: '${s.diskWriteKBps.toStringAsFixed(1)} KB/s',
          deltaLabel: _delta(h['diskWrite']!),
          history: h['diskWrite']!,
          color: const Color(0xFFB784A7),
          maxValue: _safeMax(h['diskWrite']!),
        ),
        ResourceCard(
          name: 'REDE  download',
          valueLabel: '${s.netRecvKBps.toStringAsFixed(1)} KB/s',
          deltaLabel: _delta(h['netRecv']!),
          history: h['netRecv']!,
          color: const Color(0xFF80ED99),
          maxValue: _safeMax(h['netRecv']!),
        ),
        ResourceCard(
          name: 'REDE  upload',
          valueLabel: '${s.netSentKBps.toStringAsFixed(1)} KB/s',
          deltaLabel: _delta(h['netSent']!),
          history: h['netSent']!,
          color: const Color(0xFFFFD166),
          maxValue: _safeMax(h['netSent']!),
        ),
        if (s.tempAvailable)
          ResourceCard(
            name: 'TEMPERATURA',
            valueLabel: '${s.tempCelsius.round()}°C',
            deltaLabel: _delta(h['temp']!),
            history: h['temp']!,
            color: const Color(0xFFFF9A3C),
            maxValue: 120,
          ),
      ],
    );
  }

  String _delta(List<double> hist) {
    if (hist.length < 2) return '+0%';
    final diff = (hist.last - hist[hist.length - 2]).round();
    return diff >= 0 ? '+$diff' : '$diff';
  }

  double _safeMax(List<double> hist) {
    if (hist.isEmpty) return 1;
    final m = hist.reduce((a, b) => a > b ? a : b);
    return m <= 0 ? 1 : m * 1.2;
  }
}
