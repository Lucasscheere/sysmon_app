import 'package:flutter/material.dart';

import 'spark_line.dart';

/// Displays a single resource metric (name, current value, delta, sparkline).
class ResourceCard extends StatelessWidget {
  const ResourceCard({
    super.key,
    required this.name,
    required this.valueLabel,
    required this.deltaLabel,
    required this.history,
    required this.color,
    this.unavailableLabel,
    this.maxValue = 100,
  });

  final String name;

  /// Formatted current value, e.g. "25%" or "1.2 GB/s".
  final String valueLabel;

  /// Signed delta string, e.g. "+3%" or "-1%".
  final String deltaLabel;

  final List<double> history;
  final Color color;

  /// When not null, renders a "not available" badge instead of the chart.
  final String? unavailableLabel;

  final double maxValue;

  @override
  Widget build(BuildContext context) {
    final isDelta = deltaLabel.startsWith('+');
    final deltaColor = isDelta ? const Color(0xFFFF6584) : const Color(0xFF43C6AC);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16162A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A2A45), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                name,
                style: const TextStyle(
                  color: Color(0xFF9090C0),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              Text(
                valueLabel,
                style: const TextStyle(
                  color: Color(0xFFE8E8FF),
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              const Text(
                'Agora ',
                style: TextStyle(color: Color(0xFF6E6E9E), fontSize: 10),
              ),
              Text(
                deltaLabel,
                style: TextStyle(
                  color: deltaColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 80,
            child: unavailableLabel != null
                ? Center(
                    child: Text(
                      unavailableLabel!,
                      style: const TextStyle(
                        color: Color(0xFF4A4A6A),
                        fontSize: 11,
                      ),
                    ),
                  )
                : SparkLine(
                    data: history,
                    color: color,
                    maxValue: maxValue,
                  ),
          ),
        ],
      ),
    );
  }
}
