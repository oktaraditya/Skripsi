import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/camera.dart';
import '../services/api_service.dart';
import 'recordings_screen.dart';

class LiveStreamScreen extends StatefulWidget {
  final CameraModel camera;

  const LiveStreamScreen({super.key, required this.camera});

  @override
  State<LiveStreamScreen> createState() => _LiveStreamScreenState();
}

class _LiveStreamScreenState extends State<LiveStreamScreen> {
  WebSocket? _socket;
  StreamSubscription? _sub;
  Uint8List? _currentFrame;
  bool _isConnecting = true;
  bool _wsConnected = false;
  bool _cameraOnline = false;
  String? _errorMessage;
  String _serverUrl = '';
  int _frameCount = 0;
  double _currentFps = 0.0;
  int _fpsFrames = 0;
  Timer? _fpsTimer;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _cameraOnline = widget.camera.online;
    _fpsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      setState(() {
        _currentFps = _fpsFrames / 2.0;
        _fpsFrames = 0;
      });
    });
    _connectStream();
  }

  Future<void> _connectStream() async {
    await _closeSocket();
    if (!mounted) return;
    setState(() {
      _isConnecting = true;
      _wsConnected = false;
      _errorMessage = null;
    });

    try {
      final baseUrl = await ApiService.getServerUrl();
      final token = await ApiService.getToken();
      if (baseUrl.isEmpty || token == null) {
        throw Exception('Sesi login atau URL server belum diatur.');
      }

      final wsUrl = ApiService.getLiveStreamWsUrl(baseUrl, widget.camera.id);
      final socket = await WebSocket.connect(
        wsUrl,
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (!mounted) {
        await socket.close();
        return;
      }

      socket.pingInterval = const Duration(seconds: 15);
      _socket = socket;
      _serverUrl = baseUrl;

      setState(() {
        _isConnecting = false;
        _wsConnected = true;
      });

      _sub = socket.listen(
        (dynamic data) {
          if (!mounted) return;
          if (data is List<int>) {
            final bytes = data is Uint8List ? data : Uint8List.fromList(data);
            setState(() {
              _currentFrame = bytes;
              _cameraOnline = true;
              _frameCount++;
              _fpsFrames++;
            });
          } else if (data is String) {
            try {
              final decoded = jsonDecode(data);
              if (decoded is Map<String, dynamic> && decoded['type'] == 'status') {
                setState(() {
                  _cameraOnline = decoded['online'] == true;
                  if (!_cameraOnline) {
                    _currentFps = 0.0;
                  }
                });
              }
            } catch (_) {}
          }
        },
        onError: (Object err) {
          if (!mounted) return;
          setState(() {
            _wsConnected = false;
            _isConnecting = false;
            _errorMessage = 'Koneksi WebSocket terganggu: $err';
          });
        },
        onDone: () {
          if (!mounted) return;
          final closeCode = socket.closeCode;
          setState(() {
            _wsConnected = false;
            _isConnecting = false;
            if (closeCode == 4401) {
              _errorMessage = 'Sesi login kedaluwarsa. Silakan login ulang.';
            } else if (closeCode == 4404) {
              _errorMessage = 'Kamera tidak ditemukan pada akun ini.';
            } else {
              _errorMessage ??= 'Koneksi siaran langsung terputus.';
            }
          });
        },
        cancelOnError: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _wsConnected = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _closeSocket() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  @override
  void dispose() {
    _fpsTimer?.cancel();
    _sub?.cancel();
    _socket?.close();
    super.dispose();
  }

  String _networkModeLabel() {
    if (_serverUrl.startsWith('https://')) {
      return 'Cloudflare Tunnel (WSS)';
    }
    if (_serverUrl.isEmpty) {
      return '-';
    }
    return 'Jaringan Lokal (WS LAN)';
  }

  @override
  Widget build(BuildContext context) {
    final bool isStreamingActive = _wsConnected && _cameraOnline && _currentFrame != null;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Live: ${widget.camera.name}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const Text(
              'Siaran Langsung Real-Time',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(_isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
            tooltip: _isFullscreen ? 'Keluar Layar Penuh' : 'Layar Penuh',
            onPressed: () {
              setState(() => _isFullscreen = !_isFullscreen);
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Hubungkan Ulang',
            onPressed: _connectStream,
          ),
        ],
      ),
      body: Column(
        children: [
          // Status bar koneksi
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: isStreamingActive
                ? Colors.green.shade700
                : (_wsConnected ? Colors.orange.shade800 : Colors.red.shade700),
            child: Row(
              children: [
                Icon(
                  isStreamingActive
                      ? Icons.sensors
                      : (_isConnecting ? Icons.sync : Icons.wifi_off),
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isStreamingActive
                        ? 'LIVE • Tersambung via WebSocket (${_currentFps.toStringAsFixed(1)} FPS)'
                        : _isConnecting
                            ? 'Menghubungkan ke server WebSocket...'
                            : _wsConnected && !_cameraOnline
                                ? 'Kamera sedang OFFLINE — menunggu frame dari ESP32-CAM...'
                                : (_errorMessage ?? 'Terputus dari server'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Viewport video live
          Expanded(
            child: Container(
              width: double.infinity,
              color: Colors.black,
              child: Center(
                child: _currentFrame != null
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 4.0,
                            child: SizedBox.expand(
                              child: Image.memory(
                                _currentFrame!,
                                width: double.infinity,
                                height: double.infinity,
                                gaplessPlayback: true,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                          ),
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _cameraOnline ? Colors.red.shade700 : Colors.grey.shade800,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _cameraOnline ? 'LIVE' : 'LAST FRAME',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 12,
                            right: 12,
                            child: Material(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                              child: IconButton(
                                icon: Icon(
                                  _isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                                  color: Colors.white,
                                ),
                                tooltip: _isFullscreen ? 'Tampilkan Panel' : 'Perbesar Tampilan',
                                onPressed: () {
                                  setState(() => _isFullscreen = !_isFullscreen);
                                },
                              ),
                            ),
                          ),
                        ],
                      )
                    : _isConnecting
                        ? const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(color: Colors.teal),
                              SizedBox(height: 12),
                              Text(
                                'Membuka kanal WebSocket...',
                                style: TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          )
                        : Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _wsConnected ? Icons.videocam_off_outlined : Icons.cloud_off,
                                  color: Colors.white54,
                                  size: 64,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _wsConnected && !_cameraOnline
                                      ? 'ESP32-CAM belum mengirim frame.\nTampilan akan muncul otomatis saat kamera aktif.'
                                      : (_errorMessage ?? 'Gagal membuka siaran langsung.'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                                ),
                                if (!_wsConnected) ...[
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: _connectStream,
                                    icon: const Icon(Icons.refresh),
                                    label: const Text('Coba Hubungkan Lagi'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.teal,
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
              ),
            ),
          ),

          // Panel informasi aliran live & tombol navigasi
          if (!_isFullscreen)
            Container(
            color: Colors.white,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  elevation: 0,
                  color: Colors.grey.shade100,
                  margin: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Informasi Aliran Live Stream',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.teal.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text('Kamera: ${widget.camera.name} (ID: ${widget.camera.id})',
                            style: const TextStyle(fontSize: 12)),
                        const Text('Protokol: WebSocket Frame Relay (JPEG Biner)',
                            style: TextStyle(fontSize: 12)),
                        Text('Jalur: ${_networkModeLabel()}',
                            style: const TextStyle(fontSize: 12)),
                        Text(
                          'Frame diterima: $_frameCount'
                          '${_currentFrame != null ? ' (${(_currentFrame!.lengthInBytes / 1024).toStringAsFixed(1)} KB/frame)' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => RecordingsScreen(camera: widget.camera),
                            ),
                          );
                        },
                        icon: const Icon(Icons.video_library_outlined, size: 18),
                        label: const Text('Arsip Rekaman MP4'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
