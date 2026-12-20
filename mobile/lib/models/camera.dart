class CameraModel {
  final int id;
  final String name;
  final DateTime? lastSeen;
  final bool online;

  CameraModel({
    required this.id,
    required this.name,
    this.lastSeen,
    required this.online,
  });

  factory CameraModel.fromJson(Map<String, dynamic> json) {
    DateTime? dt;
    if (json['last_seen'] != null) {
      final double ts = (json['last_seen'] as num).toDouble();
      dt = DateTime.fromMillisecondsSinceEpoch((ts * 1000).toInt());
    }
    return CameraModel(
      id: json['id'] as int,
      name: json['name'] as String,
      lastSeen: dt,
      online: json['online'] as bool? ?? false,
    );
  }
}

class NewCameraResult {
  final int id;
  final String name;
  final String deviceToken;

  NewCameraResult({
    required this.id,
    required this.name,
    required this.deviceToken,
  });

  factory NewCameraResult.fromJson(Map<String, dynamic> json) {
    return NewCameraResult(
      id: json['id'] as int,
      name: json['name'] as String,
      deviceToken: json['device_token'] as String,
    );
  }
}

