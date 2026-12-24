import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/widgets/app_widgets.dart';
import '../core/widgets/motion.dart';
import 'school_api.dart';

/// Grafik naik dari nol saat pertama tampil.
class _Grow extends StatelessWidget {
  const _Grow(this.builder);
  final Widget Function(double) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 800),
    curve: Curves.easeOutCubic,
    builder: (context, value, _) => builder(value),
  );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, this.detail, required this.child});
  final String title;
  final String? detail;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (detail case final text?)
            Text(
              text,
              style: const TextStyle(fontSize: 12, color: Brand.muted),
            ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

/// Sebaran status sebagai cincin, dengan persentase hadir di tengah.
class StatusDonut extends StatelessWidget {
  const StatusDonut({
    super.key,
    required this.records,
    this.title = 'Distribusi status',
  });
  final List<RowData> records;
  final String title;

  @override
  Widget build(BuildContext context) {
    final counts = {
      for (final status in AttendanceStatus.values)
        status: countOf(records, {status}),
    };
    final total = countOf(records);
    final percent = '${(presence(records) * 100).round()}%';
    final ring = SizedBox.square(
      dimension: 148,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: _Grow(
              (grow) => PieChart(
                PieChartData(
                  startDegreeOffset: -90,
                  sectionsSpace: 3,
                  centerSpaceRadius: 50,
                  sections: [
                    for (final entry in counts.entries)
                      if (entry.value > 0)
                        PieChartSectionData(
                          value: entry.value.toDouble(),
                          color: entry.key.color,
                          radius: 4 + 16 * grow,
                          showTitle: false,
                        ),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CountUp(
                percent,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Text(
                'hadir',
                style: TextStyle(fontSize: 12, color: Brand.muted),
              ),
            ],
          ),
        ],
      ),
    );
    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in counts.entries)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(entry.key.icon, size: 18, color: entry.key.color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.key.label,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Text(
                    '${entry.value}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    return _ChartCard(
      title: title,
      detail: '$total catatan',
      child: LayoutBuilder(
        builder: (context, size) => size.maxWidth < 300
            ? Column(children: [ring, const SizedBox(height: 12), legend])
            : Row(
                children: [
                  ring,
                  const SizedBox(width: 20),
                  Expanded(child: legend),
                ],
              ),
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart(this.days);

  /// Tanggal dan persentase hadirnya, terlama lebih dulu.
  final List<(DateTime, double)> days;

  static String _short(DateTime date) =>
      '${date.day} ${months[date.month - 1].substring(0, 3)}';

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 200,
    child: LayoutBuilder(
      builder: (context, size) {
        final slot = (size.maxWidth - 36) / days.length;
        // Label tanggal diberi jarak agar tidak bertumpuk.
        final every = (48 / slot).ceil().clamp(1, days.length);
        const axis = TextStyle(fontSize: 10, color: Brand.muted);
        return _Grow(
          (grow) => BarChart(
            BarChartData(
              minY: 0,
              maxY: 100,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 25,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: Brand.line, strokeWidth: 1),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => Brand.ink,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                      BarTooltipItem(
                        '${_short(days[groupIndex].$1)}\n${days[groupIndex].$2.round()}%',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    interval: 50,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text('${value.round()}%', style: axis),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      // Dihitung dari hari terakhir agar hari itu berlabel.
                      if ((days.length - 1 - index) % every != 0) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(_short(days[index].$1), style: axis),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (final (index, day) in days.indexed)
                  BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: day.$2 * grow,
                        width: (slot * .6).clamp(2.0, 22.0),
                        color: index == days.length - 1
                            ? Brand.blue
                            : const Color(0xFF9DB0EC),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class AttendanceCharts extends StatelessWidget {
  const AttendanceCharts({super.key, required this.records});
  final List<RowData> records;

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const EmptyState(
        icon: Icons.bar_chart_outlined,
        title: 'Belum ada data statistik.',
      );
    }
    final perDate = grouped(records, 'tanggal').entries.toList()
      ..sort((a, b) => num.parse(a.key).compareTo(num.parse(b.key)));
    final perClass = grouped(records, 'kelas').entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChartCard(
          title: 'Tren kehadiran',
          detail:
              'Rata-rata ${(presence(records) * 100).round()}% · ketuk batang untuk rinciannya',
          child: _TrendChart([
            for (final entry in perDate)
              (toWib(num.parse(entry.key)), presence(entry.value) * 100),
          ]),
        ),
        _ChartCard(
          title: 'Perbandingan antar kelas',
          child: Column(
            children: [
              for (final entry in perClass)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.key, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 4),
                      PersentaseBar(fraction: presence(entry.value)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        StatusDonut(records: records),
      ],
    );
  }
}
