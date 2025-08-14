import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

class ConsumptionDetailScreen extends StatefulWidget {
  final String title;
  final List<String> logs;

  const ConsumptionDetailScreen({
    super.key,
    required this.title,
    required this.logs,
  });

  @override
  State<ConsumptionDetailScreen> createState() =>
      _ConsumptionDetailScreenState();
}

class _ConsumptionDetailScreenState extends State<ConsumptionDetailScreen> {
  int touchedIndex = -1;

  Map<String, double> _getPieChartData() {
    final Map<String, double> data = {'Day': 0.0, 'Night': 0.0};

    // Regex to find the consumption value (the number before "L")
    final RegExp consumptionRegExp = RegExp(r'(\d+)L');

    for (final log in widget.logs) {
      try {
        final logTimeStr = log.substring(0, 8); // "HH:mm:ss"
        final logTime = DateFormat('HH:mm:ss').parse(logTimeStr);
        final hour = logTime.hour;

        final match = consumptionRegExp.firstMatch(log);
        if (match != null) {
          final consumption = double.tryParse(match.group(1) ?? '0') ?? 0.0;

          // Day is 6 AM to 6 PM (6:00 to 17:59)
          if (hour >= 6 && hour < 18) {
            data['Day'] = data['Day']! + consumption;
          } else {
            data['Night'] = data['Night']! + consumption;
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
    final pieData = _getPieChartData();
    final totalConsumption = pieData.values.reduce((a, b) => a + b);

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            elevation: 4,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text(
                    "Day vs. Night Consumption",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 180,
                    child:
                        (totalConsumption == 0)
                            ? const Center(
                              child: Text("No consumption data to display."),
                            )
                            : PieChart(
                              PieChartData(
                                pieTouchData: PieTouchData(
                                  touchCallback: (
                                    FlTouchEvent event,
                                    pieTouchResponse,
                                  ) {
                                    setState(() {
                                      if (!event.isInterestedForInteractions ||
                                          pieTouchResponse == null ||
                                          pieTouchResponse.touchedSection ==
                                              null) {
                                        touchedIndex = -1;
                                        return;
                                      }
                                      touchedIndex =
                                          pieTouchResponse
                                              .touchedSection!
                                              .touchedSectionIndex;
                                    });
                                  },
                                ),
                                borderData: FlBorderData(show: false),
                                sectionsSpace: 2,
                                centerSpaceRadius: 40,
                                sections: _buildPieChartSections(
                                  pieData,
                                  totalConsumption,
                                ),
                              ),
                            ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: _buildLogList()),
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildPieChartSections(
    Map<String, double> pieData,
    double total,
  ) {
    return pieData.entries.map((entry) {
      final isTouched =
          pieData.keys.toList().indexOf(entry.key) == touchedIndex;
      final fontSize = isTouched ? 20.0 : 14.0;
      final radius = isTouched ? 60.0 : 50.0;
      final percentage = total > 0 ? (entry.value / total * 100) : 0;

      return PieChartSectionData(
        color: entry.key == 'Day' ? Colors.amber : Colors.indigo,
        value: entry.value,
        title: '${percentage.toStringAsFixed(1)}%',
        radius: radius,
        titleStyle: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          shadows: const [Shadow(color: Colors.black, blurRadius: 2)],
        ),
      );
    }).toList();
  }

  Widget _buildLogList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(
            'Consumption Logs:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(
          child:
              widget.logs.isEmpty
                  ? const Center(child: Text("No forwarded logs found."))
                  : ListView.builder(
                    itemCount: widget.logs.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 4.0,
                        ),
                        child: Text(
                          widget.logs[index],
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
