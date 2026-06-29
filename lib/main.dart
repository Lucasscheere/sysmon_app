import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

void main() {
  runApp(const SystemMonitorApp());
}

// ─────────────────────────────────────────────
//  App root
// ─────────────────────────────────────────────
class SystemMonitorApp extends StatelessWidget {
  const SystemMonitorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monitor de Sistema',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'monospace',
      ),
      home: const MonitorPage(),
    );
  }
}

// ─────────────────────────────────────────────
//  Data model
// ─────────────────────────────────────────────
class ResourceData {
  final String name;
  final String label;
  final Color color;
  final String unit; // '%' para métricas percentuais, 'KB/s' para vazão
  double current;
  double previous;
  final List<double> history;
  String delta;

  ResourceData({
    required this.name,
    required this.label,
    required this.color,
    this.unit = '%',
    this.current = 0,
    this.previous = 0,
    List<double>? history,
    this.delta = '0%',
  }) : history = history ?? List.filled(100, 0, growable: true);

  bool get isPercent => unit == '%';

  void addSample(double value) {
    previous = current;
    current = value;
    history.removeAt(0);
    history.add(value);
    final diff = (current - previous).round();
    delta = isPercent
        ? (diff >= 0 ? '+$diff%' : '$diff%')
        : (diff >= 0 ? '+$diff' : '$diff');
  }

  /// Teto do eixo Y do gráfico: fixo em 100 para percentuais, dinâmico
  /// (pico recente + margem de 20%) para métricas de vazão sem limite natural.
  double get chartMaxY {
    if (isPercent) return 100;
    if (history.isEmpty) return 1;
    final peak = history.reduce((a, b) => a > b ? a : b);
    return peak <= 0 ? 1 : peak * 1.2;
  }
}

// ─────────────────────────────────────────────
//  Linux system reader
// ─────────────────────────────────────────────
class SystemReader {
  // CPU: read /proc/stat two times and compute usage
  List<int> _prevCpuStats = [];

  Future<double> readCpu() async {
    try {
      final raw = await File('/proc/stat').readAsString();
      final line = raw.split('\n').first; // cpu line
      final parts = line.split(RegExp(r'\s+')).skip(1).map(int.parse).toList();

      if (_prevCpuStats.isEmpty) {
        _prevCpuStats = parts;
        return 0;
      }

      final idle = parts[3];
      final total = parts.reduce((a, b) => a + b);
      final prevIdle = _prevCpuStats[3];
      final prevTotal = _prevCpuStats.reduce((a, b) => a + b);

      final diffTotal = total - prevTotal;
      final diffIdle = idle - prevIdle;

      _prevCpuStats = parts;

      if (diffTotal == 0) return 0;
      return ((diffTotal - diffIdle) / diffTotal * 100).clamp(0, 100);
    } catch (_) {
      return 0;
    }
  }

  Future<double> readRam() async {
    try {
      final raw = await File('/proc/meminfo').readAsString();
      final lines = raw.split('\n');
      double total = 0, available = 0;
      for (final l in lines) {
        if (l.startsWith('MemTotal:')) {
          total = double.tryParse(l.split(RegExp(r'\s+'))[1]) ?? 0;
        } else if (l.startsWith('MemAvailable:')) {
          available = double.tryParse(l.split(RegExp(r'\s+'))[1]) ?? 0;
        }
      }
      if (total == 0) return 0;
      return ((total - available) / total * 100).clamp(0, 100);
    } catch (_) {
      return 0;
    }
  }

  Future<double> readGpu() async {
    // Try nvidia-smi first
    try {
      final result = await Process.run(
        'nvidia-smi',
        ['--query-gpu=utilization.gpu', '--format=csv,noheader,nounits'],
      );
      if (result.exitCode == 0) {
        return double.tryParse(result.stdout.toString().trim()) ?? 0;
      }
    } catch (_) {}

    // Fallback: try reading from sysfs (AMD/Intel)
    try {
      final busy = await File(
          '/sys/class/drm/card0/device/gpu_busy_percent')
          .readAsString();
      return double.tryParse(busy.trim()) ?? 0;
    } catch (_) {}

    return 0; // GPU not readable
  }

  Future<double> readVram() async {
    try {
      final result = await Process.run('nvidia-smi', [
        '--query-gpu=memory.used,memory.total',
        '--format=csv,noheader,nounits',
      ]);
      if (result.exitCode == 0) {
        final parts = result.stdout.toString().trim().split(',');
        final used = double.tryParse(parts[0].trim()) ?? 0;
        final total = double.tryParse(parts[1].trim()) ?? 1;
        return (used / total * 100).clamp(0, 100);
      }
    } catch (_) {}

    // AMD fallback
    try {
      final usedRaw =
      await File('/sys/class/drm/card0/device/mem_info_vram_used')
          .readAsString();
      final totalRaw =
      await File('/sys/class/drm/card0/device/mem_info_vram_total')
          .readAsString();
      final used = double.tryParse(usedRaw.trim()) ?? 0;
      final total = double.tryParse(totalRaw.trim()) ?? 1;
      return (used / total * 100).clamp(0, 100);
    } catch (_) {}

    return 0;
  }

  // Disco: lê /proc/diskstats e calcula KB/s por delta entre chamadas.
  // Campo 5 = setores lidos, campo 9 = setores escritos (setor = 512 bytes).
  int? _prevDiskRead;
  int? _prevDiskWrite;
  DateTime? _prevDiskTime;

  Future<Map<String, double>> readDisk() async {
    try {
      final raw = await File('/proc/diskstats').readAsString();
      int readSectors = 0, writeSectors = 0;

      for (final line in raw.split('\n')) {
        final fields = line.trim().split(RegExp(r'\s+'));
        if (fields.length < 14) continue;
        if (!_isPhysicalDisk(fields[2])) continue;
        readSectors += int.tryParse(fields[5]) ?? 0;
        writeSectors += int.tryParse(fields[9]) ?? 0;
      }

      final now = DateTime.now();
      if (_prevDiskRead == null) {
        _prevDiskRead = readSectors;
        _prevDiskWrite = writeSectors;
        _prevDiskTime = now;
        return {'read': 0, 'write': 0};
      }

      final elapsed = now.difference(_prevDiskTime!).inMilliseconds / 1000;
      final safeElapsed = elapsed <= 0 ? 1 : elapsed;

      final readKBps = (readSectors - _prevDiskRead!) * 512 / 1024 / safeElapsed;
      final writeKBps = (writeSectors - _prevDiskWrite!) * 512 / 1024 / safeElapsed;

      _prevDiskRead = readSectors;
      _prevDiskWrite = writeSectors;
      _prevDiskTime = now;

      return {
        'read': readKBps < 0 ? 0.0 : readKBps,
        'write': writeKBps < 0 ? 0.0 : writeKBps,
      };
    } catch (_) {
      return {'read': 0, 'write': 0};
    }
  }

  // Considera apenas dispositivos inteiros (sda, nvme0n1, mmcblk0...),
  // excluindo partições (sda1, nvme0n1p1, mmcblk0p1...).
  bool _isPhysicalDisk(String name) {
    return RegExp(r'^(sd[a-z]+|hd[a-z]+|vd[a-z]+|mmcblk\d+|nvme\d+n\d+)$')
        .hasMatch(name);
  }

  // Rede: lê /proc/net/dev e calcula KB/s por delta, somando todas as
  // interfaces exceto loopback. Campo 0 = bytes recebidos, campo 8 = enviados.
  int? _prevNetRecv;
  int? _prevNetSent;
  DateTime? _prevNetTime;

  Future<Map<String, double>> readNetwork() async {
    try {
      final raw = await File('/proc/net/dev').readAsString();
      final lines = raw.split('\n').skip(2); // pula as 2 linhas de cabeçalho
      int recvBytes = 0, sentBytes = 0;

      for (final line in lines) {
        final parts = line.trim().split(':');
        if (parts.length < 2) continue;
        final iface = parts[0].trim();
        if (iface.isEmpty || iface == 'lo') continue;
        final fields = parts[1].trim().split(RegExp(r'\s+'));
        if (fields.length < 9) continue;
        recvBytes += int.tryParse(fields[0]) ?? 0;
        sentBytes += int.tryParse(fields[8]) ?? 0;
      }

      final now = DateTime.now();
      if (_prevNetRecv == null) {
        _prevNetRecv = recvBytes;
        _prevNetSent = sentBytes;
        _prevNetTime = now;
        return {'recv': 0, 'sent': 0};
      }

      final elapsed = now.difference(_prevNetTime!).inMilliseconds / 1000;
      final safeElapsed = elapsed <= 0 ? 1 : elapsed;

      final recvKBps = (recvBytes - _prevNetRecv!) / 1024 / safeElapsed;
      final sentKBps = (sentBytes - _prevNetSent!) / 1024 / safeElapsed;

      _prevNetRecv = recvBytes;
      _prevNetSent = sentBytes;
      _prevNetTime = now;

      return {
        'recv': recvKBps < 0 ? 0.0 : recvKBps,
        'sent': sentKBps < 0 ? 0.0 : sentKBps,
      };
    } catch (_) {
      return {'recv': 0, 'sent': 0};
    }
  }
}

// ─────────────────────────────────────────────
//  Main page
// ─────────────────────────────────────────────
class MonitorPage extends StatefulWidget {
  const MonitorPage({super.key});

  @override
  State<MonitorPage> createState() => _MonitorPageState();
}

class _MonitorPageState extends State<MonitorPage> {
  final _reader = SystemReader();
  Timer? _timer;

  late final List<ResourceData> _resources = [
    ResourceData(
      name: 'CPU',
      label: 'Processador',
      color: const Color(0xFF6C63FF),
    ),
    ResourceData(
      name: 'RAM',
      label: 'Memória',
      color: const Color(0xFFFF6584),
    ),
    ResourceData(
      name: 'GPU',
      label: 'Placa de Vídeo',
      color: const Color(0xFF43C6AC),
    ),
    ResourceData(
      name: 'VRAM',
      label: 'Mem. Vídeo',
      color: const Color(0xFFFFBE76),
    ),
    ResourceData(
      name: 'DISCO  leitura',
      label: 'Leitura do disco',
      color: const Color(0xFF78C1F3),
      unit: 'KB/s',
    ),
    ResourceData(
      name: 'DISCO  escrita',
      label: 'Escrita no disco',
      color: const Color(0xFFB784A7),
      unit: 'KB/s',
    ),
    ResourceData(
      name: 'REDE  download',
      label: 'Download',
      color: const Color(0xFF80ED99),
      unit: 'KB/s',
    ),
    ResourceData(
      name: 'REDE  upload',
      label: 'Upload',
      color: const Color(0xFFFFD166),
      unit: 'KB/s',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pollAll();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _pollAll());
  }

  Future<void> _pollAll() async {
    final cpu = await _reader.readCpu();
    final ram = await _reader.readRam();
    final gpu = await _reader.readGpu();
    final vram = await _reader.readVram();
    final disk = await _reader.readDisk();
    final net = await _reader.readNetwork();

    if (!mounted) return;
    setState(() {
      _resources[0].addSample(cpu);
      _resources[1].addSample(ram);
      _resources[2].addSample(gpu);
      _resources[3].addSample(vram);
      _resources[4].addSample(disk['read']!);
      _resources[5].addSample(disk['write']!);
      _resources[6].addSample(net['recv']!);
      _resources[7].addSample(net['sent']!);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  // ── Header ─────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF16162A),
        border: Border(
          bottom: BorderSide(color: Color(0xFF2A2A45), width: 1),
        ),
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
          // Live indicator
          _LiveDot(),
        ],
      ),
    );
  }

  // ── Body ───────────────────────────────────
  Widget _buildBody() {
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
        ..._resources.map((r) => _ResourceCard(data: r)),
      ],
    );
  }
}

// ─────────────────────────────────────────────
//  Live blinking dot
// ─────────────────────────────────────────────
class _LiveDot extends StatefulWidget {
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _ctrl,
      child: Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: Color(0xFF43C6AC),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Resource card
// ─────────────────────────────────────────────
class _ResourceCard extends StatelessWidget {
  final ResourceData data;
  const _ResourceCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final valueLabel = data.isPercent
        ? '${data.current.round()}%'
        : '${data.current.toStringAsFixed(1)} KB/s';
    final deltaColor = _deltaColor(data.delta);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A2A45), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name + value row
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                data.name,
                style: const TextStyle(
                  color: Color(0xFF9090C0),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  valueLabel,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFFE8E8FF),
                    fontSize: data.isPercent ? 26 : 20,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Delta
          Row(
            children: [
              Text(
                'Agora ',
                style: const TextStyle(
                  color: Color(0xFF6E6E9E),
                  fontSize: 10,
                ),
              ),
              Text(
                data.delta,
                style: TextStyle(
                  color: deltaColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Chart
          SizedBox(
            height: 60,
            child: _SparkLine(
              history: data.history,
              color: data.color,
              maxValue: data.chartMaxY,
            ),
          ),
        ],
      ),
    );
  }

  Color _deltaColor(String delta) {
    if (delta.startsWith('+')) return const Color(0xFFFF6584);
    if (delta.startsWith('-')) return const Color(0xFF43C6AC);
    return const Color(0xFF6E6E9E);
  }
}

// ─────────────────────────────────────────────
//  Spark line chart
// ─────────────────────────────────────────────
class _SparkLine extends StatelessWidget {
  final List<double> history;
  final Color color;
  final double maxValue;
  const _SparkLine({
    required this.history,
    required this.color,
    this.maxValue = 100,
  });

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    for (int i = 0; i < history.length; i++) {
      spots.add(FlSpot(i.toDouble(), history[i]));
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: 99,
        minY: 0,
        maxY: maxValue,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxValue / 2,
          getDrawingHorizontalLine: (_) => FlLine(
            color: const Color(0xFF2A2A45),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 99,
              reservedSize: 14,
              getTitlesWidget: (value, meta) {
                final label = value == 0 ? '0' : maxValue.round().toString();
                return Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF4A4A6A),
                    fontSize: 9,
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.3,
            color: color,
            barWidth: 1.5,
            isStrokeCapRound: true,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withOpacity(0.3),
                  color.withOpacity(0.0),
                ],
              ),
            ),
          ),
        ],
      ),
      duration: Duration.zero,
    );
  }
}