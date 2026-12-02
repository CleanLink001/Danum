import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../models/water_quality.dart';
import '../services/simulation_service.dart';
import '../services/settings_service.dart';
import '../utils/ui_helpers.dart';

class MonitoringScreen extends StatefulWidget {
  const MonitoringScreen({super.key});

  @override
  State<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends State<MonitoringScreen> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  bool _showPh = true;
  bool _showTds = true;
  bool _showTurb = true;
  bool _showGraphs = true;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final simulationService = Provider.of<SimulationService>(context);
    final settings = Provider.of<SettingsService>(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Flexible(
              child: Text(
                settings.translate('real_time_monitor'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            _buildLiveIndicator(),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline_rounded, color: Color(0xFF0284C7)),
            onPressed: () => UIHelpers.showScoreExplanation(context),
            tooltip: settings.translate('tooltip_score_exp'),
          ),
          IconButton(
            icon: Icon(_showGraphs ? Icons.list_alt_rounded : Icons.show_chart_rounded),
            onPressed: () => setState(() => _showGraphs = !_showGraphs),
            tooltip: _showGraphs ? settings.translate('tooltip_view_archive') : settings.translate('tooltip_view_analysis'),
          ),
        ],
      ),
      body: StreamBuilder<WaterQualityData>(
        stream: simulationService.dataStream,
        builder: (context, snapshot) {
          final history = simulationService.history;
          if (history.isEmpty) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF22D3EE)),
                  const SizedBox(height: 16),
                  Text(
                    settings.isSimulationMode
                        ? settings.translate('init_local_stream')
                        : settings.translate('connecting_firebase'),
                    style: TextStyle(
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            );
          }

          if (!_showGraphs) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _buildHistoryTable(context, history, settings),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAdvancedMetricsHeader(history, settings),
                const SizedBox(height: 25),
                _buildComparisonChart(history, settings),
                const SizedBox(height: 30),
                _buildDetailedTrend(
                  settings.translate('ph_trends'),
                  history,
                  (data) => data.ph,
                  Colors.blueAccent,
                  'pH',
                  () => _showMetricDetails(context, simulationService, 'ph', settings),
                ),
                const SizedBox(height: 25),
                _buildDetailedTrend(
                  settings.translate('tds_trends'),
                  history,
                  (data) => data.tds,
                  Colors.cyanAccent,
                  'ppm',
                  () => _showMetricDetails(context, simulationService, 'tds', settings),
                ),
                const SizedBox(height: 25),
                _buildDetailedTrend(
                  settings.translate('turb_trends'),
                  history,
                  (data) => data.turbidity,
                  Colors.deepPurpleAccent,
                  'NTU',
                  () => _showMetricDetails(context, simulationService, 'turbidity', settings),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showMetricDetails(BuildContext context, SimulationService simulationService, String metricType, SettingsService settings) {
    final data = simulationService.history.isNotEmpty
        ? simulationService.history.last
        : WaterQualityData(
            ph: 7.2,
            tds: 145.0,
            turbidity: 1.2,
            filterHealth: 98.0,
            valveOpen: true,
            solarVoltage: 12.8,
            timestamp: DateTime.now(),
          );

    switch (metricType) {
      case 'ph':
        UIHelpers.showMetricDetails(
          context, 
          settings.translate('ph_level'), 
          data.ph.toStringAsFixed(1), 
          'pH', 
          data.ph >= 6.5 && data.ph <= 8.5, 
          settings.translate('ph_info'), 
          '6.5 - 8.5 pH', 
          Colors.blueAccent
        );
        break;
      case 'tds':
        UIHelpers.showMetricDetails(
          context, 
          settings.translate('total_dissolved_solids'), 
          data.tds.toStringAsFixed(0), 
          'ppm', 
          data.tds <= 600, 
          settings.translate('tds_info'), 
          '< 600 ppm', 
          Colors.cyanAccent
        );
        break;
      case 'turbidity':
        UIHelpers.showMetricDetails(
          context, 
          settings.translate('turbidity'), 
          data.turbidity.toStringAsFixed(1), 
          'NTU', 
          data.turbidity <= 5, 
          settings.translate('turb_info'), 
          '< 5 NTU', 
          Colors.deepPurpleAccent
        );
        break;
    }
  }

  Widget _buildLiveIndicator() {
    return ScaleTransition(
      scale: Tween(begin: 0.8, end: 1.2).animate(
        CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Colors.redAccent,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.redAccent, blurRadius: 4)],
        ),
      ),
    );
  }

  Widget _buildAdvancedMetricsHeader(List<WaterQualityData> history, SettingsService settings) {
    // Calculate session volatility (clamped 0-100%)
    double phMin = history.map((e) => e.ph).reduce((a, b) => a < b ? a : b);
    double phMax = history.map((e) => e.ph).reduce((a, b) => a > b ? a : b);
    double stability = (100 - (phMax - phMin) * 20).clamp(0.0, 100.0);
    double tdsAvg = history.map((e) => e.tds).reduce((a, b) => a + b) / history.length;
    double turbMax = history.map((e) => e.turbidity).reduce((a, b) => a > b ? a : b);

    return Row(
      children: [
        _buildAdvancedChip(settings.translate('stability'), '${stability.toStringAsFixed(1)}%', Colors.greenAccent),
        const SizedBox(width: 10),
        _buildAdvancedChip(settings.translate('avg_tds'), '${tdsAvg.toInt()} ppm', Colors.cyanAccent),
        const SizedBox(width: 10),
        _buildAdvancedChip(settings.translate('max_turb'), '${turbMax.toStringAsFixed(1)} NTU', Colors.deepPurpleAccent),
      ],
    );
  }

  Widget _buildAdvancedChip(String label, String value, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = isDark ? color.withValues(alpha: 0.8) : const Color(0xFF0369A1);
    final valueColor = isDark ? color : const Color(0xFF0F172A);
    final cardBg = isDark ? color.withValues(alpha: 0.08) : Colors.white;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: labelColor, fontSize: 9, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(color: valueColor, fontSize: 13, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }

  Widget _buildComparisonChart(List<WaterQualityData> history, SettingsService settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardTheme.color;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.06);
    final bool showDots = history.length <= 5;
    final List<String> activeLabels = [
      if (_showPh) 'pH',
      if (_showTds) 'TDS',
      if (_showTurb) 'TURB',
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  settings.translate('correlation_analysis'),
                  style: TextStyle(color: textColor, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: Icon(Icons.info_outline_rounded, size: 16, color: subColor),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => _showCorrelationInfo(context, settings),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 150,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: 100,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (value) => FlLine(
                    color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: 50,
                      getTitlesWidget: (value, meta) => Text(
                        '${value.toInt()}%',
                        style: TextStyle(color: subColor, fontSize: 9),
                      ),
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => isDark ? const Color(0xFF0F172A) : Colors.white,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.asMap().entries.map((entry) {
                        final int lineOrder = entry.key;
                        final spot = entry.value;
                        final int idx = spot.spotIndex.clamp(0, history.length - 1);
                        final d = history[idx];
                        final String series = lineOrder < activeLabels.length ? activeLabels[lineOrder] : '';
                        String text;
                        Color c;
                        if (series == 'pH') {
                          text = 'pH: ${d.ph.toStringAsFixed(2)}';
                          c = Colors.blueAccent;
                        } else if (series == 'TDS') {
                          text = 'TDS: ${d.tds.toInt()} ppm';
                          c = Colors.cyanAccent;
                        } else {
                          text = 'Turb: ${d.turbidity.toStringAsFixed(1)} NTU';
                          c = Colors.deepPurpleAccent;
                        }
                        if (lineOrder == 0) {
                          text = '${_formatTime(d.timestamp)}\n$text';
                        }
                        return LineTooltipItem(
                          text,
                          TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.bold),
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  if (_showPh)
                    LineChartBarData(
                      spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), (e.value.ph / 14.0 * 100.0).clamp(0.0, 100.0))).toList(),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: Colors.blueAccent,
                      barWidth: 2,
                      dotData: FlDotData(show: showDots),
                    ),
                  if (_showTds)
                    LineChartBarData(
                      spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), (e.value.tds / 1000.0 * 100.0).clamp(0.0, 100.0))).toList(),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: Colors.cyanAccent,
                      barWidth: 2,
                      dotData: FlDotData(show: showDots),
                    ),
                  if (_showTurb)
                    LineChartBarData(
                      spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), (e.value.turbidity / 20.0 * 100.0).clamp(0.0, 100.0))).toList(),
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: Colors.deepPurpleAccent,
                      barWidth: 2,
                      dotData: FlDotData(show: showDots),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildInteractiveLegend('pH', Colors.blueAccent, _showPh, () => setState(() => _showPh = !_showPh), isDark, subColor),
              const SizedBox(width: 15),
              _buildInteractiveLegend('TDS', Colors.cyanAccent, _showTds, () => setState(() => _showTds = !_showTds), isDark, subColor),
              const SizedBox(width: 15),
              _buildInteractiveLegend('TURB', Colors.deepPurpleAccent, _showTurb, () => setState(() => _showTurb = !_showTurb), isDark, subColor),
            ],
          ),
        ],
      ),
    );
  }

  void _showCorrelationInfo(BuildContext context, SettingsService settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subColor = isDark ? Colors.white70 : const Color(0xFF475569);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(30),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(settings.translate('correlation_analysis'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Text(
              settings.translate('correlation_desc'),
              textAlign: TextAlign.center,
              style: TextStyle(color: subColor, height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent.withValues(alpha: 0.12),
                  foregroundColor: Colors.blueAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  side: BorderSide(color: Colors.blueAccent.withValues(alpha: 0.3)),
                  elevation: 0,
                ),
                child: Text(settings.translate('got_it'), style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailedTrend(String title, List<WaterQualityData> history, double Function(WaterQualityData) getValue, Color color, String unit, VoidCallback onTap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardTheme.color;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.06);

    final current = getValue(history.last);
    final previous = history.length > 1 ? getValue(history[history.length - 2]) : current;
    final diff = current - previous;
    final bool isSteady = diff.abs() < 0.005;
    final bool isWorsening = unit == 'pH'
        ? (current - 7.0).abs() > (previous - 7.0).abs()
        : diff > 0;
    final Color trendColor = isSteady
        ? subColor
        : (isWorsening ? Colors.redAccent : const Color(0xFF10B981));
    final IconData trendIcon = isSteady
        ? Icons.trending_flat_rounded
        : (diff > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded);

    final values = history.map(getValue).toList();
    double minVal = values.reduce((a, b) => a < b ? a : b);
    double maxVal = values.reduce((a, b) => a > b ? a : b);
    final double defaultPad = unit == 'pH' ? 0.5 : (unit == 'ppm' ? 20.0 : 1.0);
    final double range = maxVal - minVal;
    final double pad = range == 0 ? defaultPad : range * 0.2;
    double minY = (minVal - pad).clamp(0.0, double.infinity);
    double maxY = maxVal + pad;
    if (unit == 'pH' && maxY > 14.0) maxY = 14.0;
    if (maxY <= minY) maxY = minY + defaultPad;

    final bool showDots = history.length <= 5;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: subColor, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(Icons.info_outline_rounded, size: 14, color: color.withValues(alpha: 0.6)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Text(current.toStringAsFixed(1), style: TextStyle(color: textColor, fontSize: 24, fontWeight: FontWeight.w900)),
                            const SizedBox(width: 5),
                            Text(unit, style: TextStyle(color: subColor, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: trendColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(trendIcon, color: trendColor, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          diff.abs().toStringAsFixed(2),
                          style: TextStyle(color: trendColor, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 90,
                child: LineChart(
                  LineChartData(
                    minY: minY,
                    maxY: maxY,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: (maxY - minY) / 2,
                      getDrawingHorizontalLine: (value) => FlLine(
                        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.05),
                        strokeWidth: 1,
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          interval: (maxY - minY) / 2,
                          getTitlesWidget: (value, meta) => Text(
                            unit == 'ppm' ? value.toInt().toString() : value.toStringAsFixed(1),
                            style: TextStyle(color: subColor, fontSize: 9),
                          ),
                        ),
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => isDark ? const Color(0xFF0F172A) : Colors.white,
                        getTooltipItems: (touchedSpots) {
                          return touchedSpots.map((spot) {
                            final int idx = spot.spotIndex.clamp(0, history.length - 1);
                            final d = history[idx];
                            final String valStr = unit == 'ppm'
                                ? '${spot.y.toInt()} $unit'
                                : '${spot.y.toStringAsFixed(2)} $unit';
                            return LineTooltipItem(
                              '$valStr\n${_formatTime(d.timestamp)}',
                              TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
                            );
                          }).toList();
                        },
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), getValue(e.value))).toList(),
                        isCurved: true,
                        preventCurveOverShooting: true,
                        color: color,
                        barWidth: 3,
                        dotData: FlDotData(show: showDots),
                        belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.08)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInteractiveLegend(String label, Color color, bool isActive, VoidCallback onTap, bool isDark, Color subColor) {
    final inactiveBorder = isDark ? Colors.white10 : Colors.black12;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? color.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isActive ? color.withValues(alpha: 0.3) : inactiveBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? color : subColor.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isActive ? color : subColor,
                fontSize: 10,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTable(BuildContext context, List<WaterQualityData> history, SettingsService settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final recentLogs = history.reversed.take(10).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(settings.translate('sensor_log_archive'), style: TextStyle(color: subColor, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1)),
        const SizedBox(height: 15),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: recentLogs.asMap().entries.map((entry) => _buildLogRow(entry.value, entry.key + 1, isDark)).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildLogRow(WaterQualityData log, int index, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final dateStr = '${log.timestamp.month.toString().padLeft(2, '0')}/${log.timestamp.day.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.03))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _formatTime(log.timestamp),
                style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              Text(
                '$dateStr • #$index',
                style: TextStyle(color: subColor, fontSize: 10),
              ),
            ],
          ),
          Text('${log.ph.toStringAsFixed(1)} pH', style: const TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          Text('${log.tds.toInt()} ppm', style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          Text('${log.turbidity.toStringAsFixed(1)} NTU', style: const TextStyle(color: Colors.deepPurpleAccent, fontWeight: FontWeight.bold, fontSize: 12)),
          _buildStatusDot(log.status),
        ],
      ),
    );
  }

  Widget _buildStatusDot(String status) {
    Color color = status == 'Good' ? Colors.greenAccent : (status == 'Fair' ? Colors.orangeAccent : Colors.redAccent);
    return Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
  }
}
