import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/camera.dart';
import '../models/recording.dart';
import '../models/user_storage.dart';

class ApiService {
  static const String _prefServerUrlKey = 'camcloud_server_url';
  static const String _prefTokenKey = 'camcloud_access_token';
  static const String _prefUsernameKey = 'camcloud_username';

  // Alamat default: bisa diganti kapan saja dari UI aplikasi
  static const String defaultServerUrl = 'https://YOUR_TUNNEL.trycloudflare.com';

  static Future<String> getServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_prefServerUrlKey);
    if (url == null || url.trim().isEmpty) {
      return '';
    }
    return url.trim().replaceAll(RegExp(r'/+$'), ''); // hapus trailing slash
  }

  static Future<void> setServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    await prefs.setString(_prefServerUrlKey, cleanUrl);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefTokenKey);
  }

  static Future<void> setToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefTokenKey, token);
  }

  static Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefUsernameKey);
  }

  static Future<void> setUsername(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUsernameKey, username);
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefTokenKey);
    await prefs.remove(_prefUsernameKey);
  }

  // Uji koneksi ke /api/health
  static Future<bool> testConnection(String rawUrl) async {
    try {
      final cleanUrl = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
      if (cleanUrl.isEmpty) return false;
      final uri = Uri.parse('$cleanUrl/api/health');
      final res = await http.get(uri).timeout(const Duration(seconds: 7));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> register(String username, String password) async {
    final baseUrl = await getServerUrl();
    if (baseUrl.isEmpty) {
      throw Exception('Alamat server belum diatur.');
    }
    final uri = Uri.parse('$baseUrl/api/register');
    try {
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 201) {
        return;
      }
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Pendaftaran gagal (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server ($baseUrl). Periksa koneksi atau URL tunnel.');
    }
  }

  static Future<String> login(String username, String password) async {
    final baseUrl = await getServerUrl();
    if (baseUrl.isEmpty) {
      throw Exception('Alamat server belum diatur.');
    }
    final uri = Uri.parse('$baseUrl/api/login');
    try {
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final token = data['access_token'] as String;
        await setToken(token);
        await setUsername(username);
        return token;
      }
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Login gagal (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server ($baseUrl). Periksa koneksi atau URL tunnel.');
    }
  }

  static Future<List<CameraModel>> getCameras() async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/cameras');
    try {
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((e) => CameraModel.fromJson(e as Map<String, dynamic>)).toList();
      }
      if (res.statusCode == 401) {
        await logout();
        throw Exception('Sesi login kedaluwarsa. Silakan login kembali.');
      }
      throw Exception('Gagal memuat kamera (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }

  static Future<NewCameraResult> addCamera(String name) async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/cameras');
    try {
      final res = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'name': name}),
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 201) {
        final data = jsonDecode(res.body);
        return NewCameraResult.fromJson(data);
      }
      if (res.statusCode == 401) {
        await logout();
        throw Exception('Sesi login kedaluwarsa. Silakan login kembali.');
      }
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Gagal menambahkan kamera.');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }

  static Future<void> deleteCamera(int camId) async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/cameras/$camId');
    try {
      final res = await http.delete(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) return;
      if (res.statusCode == 404) {
        throw Exception('Kamera tidak ditemukan atau backend TrueNAS belum diperbarui.');
      }
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Gagal menghapus kamera (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }

  static Future<List<RecordingModel>> getRecordings(int camId) async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/cameras/$camId/recordings');
    try {
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final List<dynamic> list = jsonDecode(res.body);
        return list.map((e) => RecordingModel.fromJson(e as Map<String, dynamic>)).toList();
      }
      if (res.statusCode == 401) {
        await logout();
        throw Exception('Sesi login kedaluwarsa. Silakan login kembali.');
      }
      throw Exception('Gagal memuat rekaman (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }

  static String getRecordingStreamUrl(String baseUrl, int camId, String fileName) {
    return '$baseUrl/api/cameras/$camId/recordings/$fileName';
  }

  static String getLiveStreamWsUrl(String baseUrl, int camId) {
    final clean = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.startsWith('https://')) {
      return 'wss://${clean.substring(8)}/ws/stream/$camId';
    }
    if (clean.startsWith('http://')) {
      return 'ws://${clean.substring(7)}/ws/stream/$camId';
    }
    return 'ws://$clean/ws/stream/$camId';
  }

  // ---------- Manajemen Storage (Revisi Dosen) ----------
  static Future<UserStorageModel> getStorageInfo() async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/user/storage');
    try {
      final res = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return UserStorageModel.fromJson(data);
      }
      if (res.statusCode == 401) {
        await logout();
        throw Exception('Sesi login kedaluwarsa. Silakan login kembali.');
      }
      throw Exception('Gagal memuat status penyimpanan (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }

  static Future<UserStorageModel> updateStorageLimit(int limitMb) async {
    final baseUrl = await getServerUrl();
    final token = await getToken();
    if (baseUrl.isEmpty || token == null) {
      throw Exception('Sesi login tidak ditemukan.');
    }
    final uri = Uri.parse('$baseUrl/api/user/storage/limit');
    try {
      final res = await http.put(
        uri,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'limit_mb': limitMb}),
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return UserStorageModel.fromJson(data['storage'] as Map<String, dynamic>);
      }
      if (res.statusCode == 401) {
        await logout();
        throw Exception('Sesi login kedaluwarsa. Silakan login kembali.');
      }
      throw Exception('Gagal memperbarui kapasitas (kode ${res.statusCode})');
    } on SocketException {
      throw Exception('Tidak dapat terhubung ke server.');
    }
  }
}


