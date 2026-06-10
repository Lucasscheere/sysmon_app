import 'package:flutter_test/flutter_test.dart';
import 'package:sysmon/data/models/metrics_dto.dart';

void main() {
  group('MetricsDto.fromJson', () {
    test('parses a complete JSON payload correctly', () {
      final json = {
        'cpu': {'usage_percent': 42.5},
        'ram': {'used_mb': 2048.0, 'total_mb': 8192.0, 'usage_percent': 25.0},
        'gpu': {'usage_percent': 15.0, 'available': true},
        'vram': {
          'used_mb': 512.0,
          'total_mb': 4096.0,
          'usage_percent': 12.5,
          'available': true,
        },
        'disk': {'read_kbps': 100.0, 'write_kbps': 50.0},
        'network': {'recv_kbps': 200.0, 'sent_kbps': 80.0},
        'temperature': {'cpu_celsius': 65.0, 'available': true},
      };

      final dto = MetricsDto.fromJson(json);

      expect(dto.cpuUsagePercent, 42.5);
      expect(dto.ramUsedMB, 2048.0);
      expect(dto.ramTotalMB, 8192.0);
      expect(dto.gpuAvailable, isTrue);
      expect(dto.tempCelsius, 65.0);
    });

    test('handles missing optional fields gracefully', () {
      final dto = MetricsDto.fromJson({});

      expect(dto.cpuUsagePercent, 0);
      expect(dto.ramTotalMB, 1); // safe default to avoid division by zero
      expect(dto.gpuAvailable, isFalse);
      expect(dto.tempAvailable, isFalse);
    });

    test('toEntity maps all fields to MetricsSnapshot', () {
      final dto = MetricsDto.fromJson({
        'cpu': {'usage_percent': 30.0},
        'ram': {'used_mb': 1024.0, 'total_mb': 4096.0, 'usage_percent': 25.0},
        'gpu': {'usage_percent': 0.0, 'available': false},
        'vram': {'used_mb': 0.0, 'total_mb': 1.0, 'usage_percent': 0.0, 'available': false},
        'disk': {'read_kbps': 0.0, 'write_kbps': 0.0},
        'network': {'recv_kbps': 0.0, 'sent_kbps': 0.0},
        'temperature': {'cpu_celsius': 0.0, 'available': false},
      });

      final entity = dto.toEntity();

      expect(entity.cpuPercent, 30.0);
      expect(entity.ramUsedMB, 1024.0);
      expect(entity.gpuAvailable, isFalse);
    });
  });
}
