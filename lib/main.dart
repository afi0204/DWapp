import 'dart:convert';
import 'package:another_telephony/telephony.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'consumption_detail_screen.dart';
import 'models/water_meter_reading.dart';
import 'sms_detail_screen.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AquaFlow Gateway', // Renamed App
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const SMSForwarderScreen(),
    );
  }
}

class SMSForwarderScreen extends StatefulWidget {
  const SMSForwarderScreen({super.key});

  @override
  _SMSForwarderScreenState createState() => _SMSForwarderScreenState();
}

class _SMSForwarderScreenState extends State<SMSForwarderScreen> {
  final Telephony telephony = Telephony.instance;
  String serverUrl = '';
  List<String> logs = [];
  List<Map<String, String>> recentReadings = [];
  bool isScanning = false;
  int totalSMSReceived = 0;
  int totalForwarded = 0;
  int totalErrors = 0;
  String lastSMSTime = 'Never';
  List<Map<String, dynamic>> serverData = [];
  bool isFetching = false;
  String lastFetchTime = 'Never';

  @override
  void initState() {
    super.initState();
    _loadServerUrl();
    if (!kIsWeb) {
      _requestPermissions();
      _setupSMSListener();
    }
  }

  Future<void> _loadServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      serverUrl = prefs.getString('server_url') ?? '';
    });
  }

  Future<void> _saveServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', url);
    if (!mounted) return;
    setState(() {
      serverUrl = url;
    });
  }

  Future<void> _requestPermissions() async {
    if (kIsWeb) return;
    await Permission.sms.request();
    await Permission.phone.request();
  }

  void _setupSMSListener() {
    if (kIsWeb) return;
    telephony.listenIncomingSms(
      onNewMessage: (SmsMessage message) {
        _processSMS(message.body ?? '', message.address ?? '');
      },
      listenInBackground: false,
    );
  }

  void _processSMS(String body, String sender) {
    if (!mounted) return;
    setState(() {
      totalSMSReceived++;
      lastSMSTime = DateTime.now().toString().substring(11, 19);
    });

    final WaterMeterReading? reading = WaterMeterReading.fromSMS(body, sender);

    if (reading != null) {
      _forwardSMSToServer(reading);
    } else {
      _addLog('✗ Failed to parse SMS from $sender. Ignored.');
      setState(() {
        totalErrors++;
      });
    }
  }

  Future<void> _forwardSMSToServer(WaterMeterReading reading) async {
    if (serverUrl.isEmpty) {
      _addLog('Error: Server URL not configured');
      if (!mounted) return;
      setState(() {
        totalErrors++;
      });
      return;
    }

    // This URL matches the new ASP.NET Core controller
    final fullUrl = '$serverUrl/api/Data/reading';

    try {
      final response = await http.post(
        Uri.parse(fullUrl),
        headers: {'Content-Type': 'application/json'},
        // The reading.toJson() method will now correctly format the data
        body: jsonEncode(reading.toJson()),
      );

      if (response.statusCode == 200) {
        _addLog('✓ Sent to $fullUrl - ${reading.deviceId}: ${reading.usage}L');
        if (!mounted) return;
        setState(() {
          totalForwarded++;
          recentReadings.insert(0, {
            'deviceId': reading.deviceId,
            'reading': '${reading.usage}L',
            'battery': reading.batteryPercentage.toStringAsFixed(0),
            'network': reading.network.toString(),
            'time': DateTime.now().toString().substring(11, 19),
          });
          if (recentReadings.length > 10) recentReadings.removeLast();
        });
      } else {
        _addLog(
          '✗ Failed to send to $fullUrl (Status: ${response.statusCode})',
        );
        if (!mounted) return;
        setState(() {
          totalErrors++;
        });
      }
    } catch (e) {
      _addLog('✗ Error sending to $fullUrl: ${e.toString()}');
      if (!mounted) return;
      setState(() {
        totalErrors++;
      });
    }
  }

  Future<void> _manualSend() async {
    _addLog('▶️ Preparing to send a manual test reading...');
    // This format matches the validation in your new controller
    const testSmsBody = "#,S,MANUAL-TEST,@,4150,95,123";
    const testSender = "local_app";

    final WaterMeterReading? reading = WaterMeterReading.fromSMS(
      testSmsBody,
      testSender,
    );

    if (reading != null) {
      _addLog(
        '✔️ Test reading created: ${reading.deviceId} | ${reading.usage}L',
      );
      if (!mounted) return;
      setState(() {
        totalSMSReceived++;
        lastSMSTime = DateTime.now().toString().substring(11, 19);
      });
      await _forwardSMSToServer(reading);
    } else {
      _addLog('❌ Failed to create a test reading from simulated SMS.');
      if (!mounted) return;
      setState(() {
        totalErrors++;
      });
    }
  }

  Future<void> _scanRecentSMS() async {
    if (kIsWeb) {
      _addLog('Scanning for SMS is not supported on the web.');
      return;
    }
    if (!mounted) return;
    setState(() {
      isScanning = true;
    });

    try {
      final messages = await telephony.getInboxSms(
        columns: [SmsColumn.ADDRESS, SmsColumn.BODY, SmsColumn.DATE],
        filter: SmsFilter.where(SmsColumn.DATE).greaterThan(
          DateTime.now()
              .subtract(const Duration(days: 7))
              .millisecondsSinceEpoch
              .toString(),
        ),
      );

      _addLog('Scan found ${messages.length} messages in the last 7 days.');
      int processedCount = 0;
      for (var message in messages) {
        if (!mounted) return;
        setState(() {
          totalSMSReceived++;
        });

        final WaterMeterReading? reading = WaterMeterReading.fromSMS(
          message.body ?? '',
          message.address ?? '',
        );

        if (reading != null) {
          await _forwardSMSToServer(reading);
          processedCount++;
        }
      }

      _addLog('Scan complete: $processedCount valid readings processed.');
    } catch (e) {
      _addLog('Scan error: $e');
    }
    if (!mounted) return;
    setState(() {
      isScanning = false;
    });
  }

  Future<void> _fetchServerData() async {
    if (serverUrl.isEmpty) {
      _addLog('Error: Server URL not configured');
      return;
    }
    if (!mounted) return;
    setState(() {
      isFetching = true;
    });

    // UPDATED: This URL now points to the correct endpoint for getting devices.
    final fullUrl = '$serverUrl/api/Data/devices';

    try {
      _addLog("▶️ Fetching data from $fullUrl...");
      final response = await http.get(
        Uri.parse(fullUrl),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        if (!mounted) return;
        setState(() {
          serverData = data.cast<Map<String, dynamic>>();
          lastFetchTime = DateTime.now().toString().substring(11, 19);
        });
        _addLog('✓ Fetched ${data.length} devices from server');
      } else {
        _addLog(
          '✗ Failed to fetch data from $fullUrl (Status: ${response.statusCode})',
        );
      }
    } catch (e) {
      _addLog('✗ Fetch error from $fullUrl: $e');
    }
    if (!mounted) return;
    setState(() {
      isFetching = false;
    });
  }

  void _addLog(String message) {
    if (!mounted) return;
    setState(() {
      logs.insert(
        0,
        '${DateTime.now().toString().substring(11, 19)} - $message',
      );
      if (logs.length > 100) logs.removeLast();
    });
  }

  void _showSettingsDialog() {
    // CORRECT
    final controller = TextEditingController(text: serverUrl);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Server Settings'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Server URL',
            hintText: 'http://your.server.ip:port',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              _saveServerUrl(controller.text);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showLogDetails(
    String title,
    List<String> filteredLogs, {
    bool showChart = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SmsDetailScreen(
          title: title,
          logs: filteredLogs,
          showChart: showChart,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AquaFlow Gateway'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: _showSettingsDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue[50],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Dashboard',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildStatCard(
                      'SMS Received',
                      totalSMSReceived.toString(),
                      Colors.blue,
                      () {
                        final consumptionLogs = logs
                            .where(
                              (log) => log.contains('L') && log.contains('✓'),
                            )
                            .toList();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ConsumptionDetailScreen(
                              title: 'Consumption Analysis',
                              logs: consumptionLogs,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildStatCard(
                      'Forwarded',
                      totalForwarded.toString(),
                      Colors.green,
                      () {
                        final forwardedLogs =
                            logs.where((log) => log.contains('✓')).toList();
                        _showLogDetails(
                          'Forwarded SMS',
                          forwardedLogs,
                          showChart: true,
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildStatCard(
                      'Errors',
                      totalErrors.toString(),
                      Colors.red,
                      () {
                        final errorLogs = logs
                            .where(
                              (log) =>
                                  log.contains('✗') || log.contains('Error:'),
                            )
                            .toList();
                        _showLogDetails(
                          'Error Logs',
                          errorLogs,
                          showChart: false,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Last SMS: $lastSMSTime | Last Fetch: $lastFetchTime',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
                const SizedBox(height: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      serverUrl.isEmpty
                          ? 'No server configured'
                          : 'Server: $serverUrl',
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        ElevatedButton(
                          onPressed: serverUrl.isEmpty ? null : _manualSend,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange,
                          ),
                          child: const Text('Send Test'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: isScanning ? null : _scanRecentSMS,
                          child: isScanning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Scan SMS'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: isFetching ? null : _fetchServerData,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                          ),
                          child: isFetching
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Fetch Data'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (recentReadings.isNotEmpty || serverData.isNotEmpty)
            SizedBox(
              height: 180,
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      labelColor: Colors.blue,
                      unselectedLabelColor: Colors.grey,
                      tabs: [
                        Tab(text: 'Recent Local'),
                        Tab(text: 'Server Devices'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          ListView.builder(
                            itemCount: recentReadings.length,
                            itemBuilder: (context, index) {
                              final reading = recentReadings[index];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  '${reading['deviceId']}: ${reading['reading']}',
                                ),
                                subtitle: Text(
                                  'Bat: ${reading['battery']}% | Net: ${reading['network']}%',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: Text(reading['time'] ?? ''),
                              );
                            },
                          ),
                          // UPDATED: This ListView now correctly displays device data from the new server
                          ListView.builder(
                            itemCount: serverData.length,
                            itemBuilder: (context, index) {
                              final device = serverData[index];
                              final deviceName = device['name'] ?? 'N/A';
                              final lastVolume =
                                  device['lastKnownVolume'] ?? 'N/A';
                              final status = device['status'] ?? 'unknown';

                              IconData statusIcon = Icons.check_circle;
                              Color statusColor = Colors.green;
                              if (status == 'maintenance') {
                                statusIcon = Icons.build;
                                statusColor = Colors.orange;
                              } else if (status == 'tampering') {
                                statusIcon = Icons.warning;
                                statusColor = Colors.red;
                              }

                              return ListTile(
                                dense: true,
                                title: Text('$deviceName: ${lastVolume}L'),
                                subtitle: Text('Status: $status'),
                                trailing: Icon(
                                  statusIcon,
                                  color: statusColor,
                                  size: 20,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    'Activity Log:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          log,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: log.contains('✓')
                                ? Colors.green[700]
                                : log.contains('✗') || log.contains('Error:')
                                    ? Colors.red[700]
                                    : null,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    Color color,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
