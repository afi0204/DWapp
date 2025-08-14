// lib/models/water_meter_reading.dart

class WaterMeterReading {
  final String status;
  final String deviceId;
  final int battery;
  final int network;
  final int usage;
  final DateTime timestamp;
  final String sender;
  final String rawSMS; // This field is now the most important one!

  WaterMeterReading({
    required this.status,
    required this.deviceId,
    required this.battery,
    required this.network,
    required this.usage,
    required this.timestamp,
    required this.sender,
    required this.rawSMS,
  });

  /// The fromSMS factory constructor remains the same. It's great for validation.
  static WaterMeterReading? fromSMS(String smsBody, String sender) {
    try {
      final parts = smsBody.split(',');
      if (parts.length == 7 && parts[0] == '#' && parts[3] == '@') {
        return WaterMeterReading(
          status: parts[1],
          deviceId: parts[2],
          battery: int.parse(parts[4]),
          network: int.parse(parts[5]),
          usage: int.parse(parts[6]),
          timestamp: DateTime.now(),
          sender: sender,
          rawSMS: smsBody,
        );
      }
    } catch (e) {
      return null;
    }
    return null;
  }

  /// The batteryPercentage getter also remains the same.
  double get batteryPercentage =>
      ((battery - 3200) / (4200 - 3200) * 100).clamp(0.0, 100.0);

  /// *** THIS IS THE CRITICAL FIX ***
  /// This method now creates the JSON object that the new C# controller expects.
  Map<String, dynamic> toJson() => {
    // The ONLY key is "RawData", matching the C# SmsReadingDto.
    'RawData': rawSMS,
  };
}
