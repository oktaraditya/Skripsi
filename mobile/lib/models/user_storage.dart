class UserStorageModel {
  final int userId;
  final int usedBytes;
  final double usedMb;
  final int limitMb;
  final int limitBytes;
  final double percentage;
  final int totalFiles;
  final bool autoDeleteEnabled;

  UserStorageModel({
    required this.userId,
    required this.usedBytes,
    required this.usedMb,
    required this.limitMb,
    required this.limitBytes,
    required this.percentage,
    required this.totalFiles,
    required this.autoDeleteEnabled,
  });

  factory UserStorageModel.fromJson(Map<String, dynamic> json) {
    return UserStorageModel(
      userId: json['user_id'] as int? ?? 0,
      usedBytes: json['used_bytes'] as int? ?? 0,
      usedMb: (json['used_mb'] as num?)?.toDouble() ?? 0.0,
      limitMb: json['limit_mb'] as int? ?? 1024,
      limitBytes: json['limit_bytes'] as int? ?? 1073741824,
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
      totalFiles: json['total_files'] as int? ?? 0,
      autoDeleteEnabled: json['auto_delete_enabled'] as bool? ?? true,
    );
  }
}

