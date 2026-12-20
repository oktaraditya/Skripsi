import 'package:intl/intl.dart';

class RecordingModel {
  final String name;
  final int size;
  final DateTime modified;
  final bool inProgress;

  RecordingModel({
    required this.name,
    required this.size,
    required this.modified,
    required this.inProgress,
  });

  factory RecordingModel.fromJson(Map<String, dynamic> json) {
    final double ts = (json['modified'] as num).toDouble();
    return RecordingModel(
      name: json['name'] as String,
      size: json['size'] as int,
      modified: DateTime.fromMillisecondsSinceEpoch((ts * 1000).toInt()),
      inProgress: json['in_progress'] as bool? ?? false,
    );
  }

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String get formattedDate {
    return DateFormat('dd MMM yyyy, HH:mm:ss').format(modified);
  }
}

