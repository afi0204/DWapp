import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

class SmsDetailScreen extends StatelessWidget {
  final String title;
  final List<String> logs;
  final bool showChart; // Flag to control chart visibility

  const SmsDetailScreen({
    super.key,
    required this.title,
    required this.logs,
    this.showChart = false, // Default to false
  });

  Map<String, int> _getChartData() {
    final Map<String, int> data = {};
    final now = DateTime.now();

    for (var i = 6; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      final formattedDate = DateFormat('EEE').format(date);
      data[formattedDate] = 0;
    }

    for (final log in logs) {
      try {
        final logDateStr = log.substring(0, 8);
        final logTime = DateFormat('HH:mm:ss').parse(logDateStr);
        final logDateTime = DateTime(
          now.year,
          now.month,
          now.day,
          logTime.hour,
          logTime.minute,
          logTime.second,
        );
        if (now.difference(logDateTime).inDays < 7) {
          final formattedDate = DateFormat('EEE').format(logDateTime);
          if (data.containsKey(formattedDate)) {
            data[formattedDate] = data[formattedDate]! + 1;
          }
        }
      } catch (e) {
        // Ignore parsing errors
      }
    }
    return data;
  }

  @override
  Widget build(BuildContext context) {
    final chartData = showChart ? _getChartData() : <String, int>{};

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          if (showChart) _buildChartCard(context, chartData),
          if (!showChart) _buildInfoCard(),
          Expanded(child: _buildLogList()),
        ],
      ),
    );
  }

  Widget _buildChartCard(BuildContext context, Map<String, int> chartData) {
    final maxYValue =
        (chartData.values.isEmpty
                ? 0
                : chartData.values.reduce((a, b) => a > b ? a : b))
            .toDouble();
    return Card(
      margin: const EdgeInsets.all(12),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Forwarding Activity (Last 7 Days)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 150,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: maxYValue == 0 ? 5 : maxYValue * 1.2,
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (group) => Colors.blueGrey,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          rod.toY.round().toString(),
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (double value, TitleMeta meta) {
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            space: 4.0,
                            child: Text(
                              chartData.keys.elementAt(value.toInt()),
                              style: const TextStyle(fontSize: 10),
                            ),
                          );
                        },
                        reservedSize: 38,
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, meta) {
                          if (value == 0 || value % 1 != 0) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 10),
                            textAlign: TextAlign.left,
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups:
                      chartData.entries.map((entry) {
                        final index = chartData.keys.toList().indexOf(
                          entry.key,
                        );
                        return BarChartGroupData(
                          x: index,
                          barRods: [
                            BarChartRodData(
                              toY: entry.value.toDouble(),
                              color: Theme.of(context).primaryColor,
                              width: 15,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(4),
                                topRight: Radius.circular(4),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Card(
      margin: const EdgeInsets.all(12),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Column(
              children: [
                Text(
                  logs.length.toString(),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
                const Text('Total Events', style: TextStyle(fontSize: 12)),
              ],
            ),
            Column(
              children: [
                Text(
                  (logs.isNotEmpty ? logs.first.substring(0, 8) : 'N/A'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                const Text('Last Event', style: TextStyle(fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'Detailed Logs:',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade700,
            ),
          ),
        ),
        Expanded(
          child:
              logs.isEmpty
                  ? const Center(child: Text("No logs in this category yet."))
                  : ListView.builder(
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 4.0,
                        ),
                        child: Text(
                          logs[index],
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                          ),
                        ),
                      );
                    },
                  ),
        ),
      ],
    );
  }
}
