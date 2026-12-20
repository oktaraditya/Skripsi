import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';
import '../models/camera.dart';
import '../models/recording.dart';
import '../services/api_service.dart';

class VideoPlayerScreen extends StatefulWidget {
  final CameraModel camera;
  final RecordingModel recording;

  const VideoPlayerScreen({
    super.key,
    required this.camera,
    required this.recording,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _isLoading = true;
  String? _errorMessage;
  String _loadingStatus = 'Menyiapkan pemutaran...';
  bool _isSeeking = false;
  bool _wasPlayingBeforeSeek = false;
  double _sliderValue = 0.0;

  @override
  void initState() {
    super.initState();
    _loadAndPlayVideo();
  }

  Future<void> _loadAndPlayVideo() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _loadingStatus = 'Mengunduh rekaman dari TrueNAS...';
    });

    try {
      final baseUrl = await ApiService.getServerUrl();
      final token = await ApiService.getToken();

      if (baseUrl.isEmpty || token == null) {
        throw Exception('Sesi login atau URL server belum diatur.');
      }

      final streamUrl = ApiService.getRecordingStreamUrl(
        baseUrl,
        widget.camera.id,
        widget.recording.name,
      );

      final tempDir = Directory.systemTemp;
      final localFile = File('${tempDir.path}/cam_${widget.camera.id}_${widget.recording.name}');

      // Jika file belum di-cache atau ukurannya berbeda, unduh dari TrueNAS
      final bool needDownload = !await localFile.exists() ||
          (await localFile.length()) != widget.recording.size;

      if (needDownload) {
        final uri = Uri.parse(streamUrl);
        final response = await http.get(
          uri,
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 30));

        if (response.statusCode != 200) {
          throw Exception('Gagal mengunduh rekaman (kode ${response.statusCode})');
        }

        await localFile.writeAsBytes(response.bodyBytes);
      }

      setState(() {
        _loadingStatus = 'Menginisialisasi pemutar video...';
      });

      // Menggunakan VideoPlayerController.file() dari file lokal
      // Ini memungkinkan seeking/maju-mundur berjalan mulus tanpa mengulang dari awal
      _controller = VideoPlayerController.file(localFile);
      await _controller!.initialize();

      _controller!.addListener(_onControllerUpdate);
      await _controller!.play();

      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _onControllerUpdate() {
    if (!mounted || _controller == null || _isSeeking) return;
    final position = _controller!.value.position.inMilliseconds.toDouble();
    final duration = _controller!.value.duration.inMilliseconds.toDouble();
    if (duration > 0) {
      setState(() {
        _sliderValue = (position / duration).clamp(0.0, 1.0);
      });
    }
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _seekRelative(int seconds) async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    final current = _controller!.value.position;
    final target = current + Duration(seconds: seconds);
    final total = _controller!.value.duration;

    Duration finalTarget = target;
    if (target < Duration.zero) {
      finalTarget = Duration.zero;
    } else if (target > total) {
      finalTarget = total;
    }
    await _controller!.seekTo(finalTarget);
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasController = _controller != null && _controller!.value.isInitialized;
    final isPlaying = hasController && _controller!.value.isPlaying;
    final currentPos = hasController ? _controller!.value.position : Duration.zero;
    final totalDur = hasController ? _controller!.value.duration : Duration.zero;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.recording.name, style: const TextStyle(fontSize: 16)),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. AREA TAMPILAN VIDEO (Bersih tanpa tombol yang menghalangi)
            Container(
              height: 250,
              color: Colors.black,
              child: _isLoading
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(color: Colors.teal),
                          const SizedBox(height: 12),
                          Text(
                            _loadingStatus,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  : _errorMessage != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.cloud_off, color: Colors.redAccent, size: 48),
                                const SizedBox(height: 10),
                                Text(
                                  _errorMessage!,
                                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  onPressed: _loadAndPlayVideo,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Coba Lagi'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : GestureDetector(
                          onTap: () {
                            if (hasController) {
                              setState(() {
                                isPlaying ? _controller!.pause() : _controller!.play();
                              });
                            }
                          },
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: _controller!.value.aspectRatio > 0
                                  ? _controller!.value.aspectRatio
                                  : 4 / 3,
                              child: VideoPlayer(_controller!),
                            ),
                          ),
                        ),
            ),

            // 2. KONTROL PEMUTAR VIDEO (Diletakkan rapi di BAWAH video)
            if (hasController)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  border: Border(
                    bottom: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                child: Column(
                  children: [
                    // Baris 1: Slider Waktu & Indikator Menit/Detik
                    Row(
                      children: [
                        Text(
                          _formatDuration(currentPos),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade800,
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: _sliderValue,
                            activeColor: Colors.teal,
                            inactiveColor: Colors.grey.shade300,
                            onChangeStart: (_) {
                              _isSeeking = true;
                              _wasPlayingBeforeSeek = _controller?.value.isPlaying ?? false;
                              _controller?.pause();
                            },
                            onChanged: (val) {
                              setState(() {
                                _sliderValue = val;
                              });
                            },
                            onChangeEnd: (val) async {
                              final targetMs = (val * totalDur.inMilliseconds).toInt();
                              await _controller!.seekTo(Duration(milliseconds: targetMs));
                              _isSeeking = false;
                              if (_wasPlayingBeforeSeek) {
                                _controller!.play();
                              }
                            },
                          ),
                        ),
                        Text(
                          _formatDuration(totalDur),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade800,
                          ),
                        ),
                      ],
                    ),

                    // Baris 2: Tombol Aksi (Mundur 10s, Play/Pause, Maju 10s, Replay)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Tombol Ulangi dari Awal
                        IconButton(
                          icon: const Icon(Icons.replay),
                          tooltip: 'Ulangi dari Awal',
                          color: Colors.blueGrey,
                          onPressed: () {
                            _controller!.seekTo(Duration.zero);
                            _controller!.play();
                          },
                        ),

                        // Tombol Mundur 10 Detik
                        IconButton(
                          icon: const Icon(Icons.replay_10_rounded),
                          iconSize: 34,
                          tooltip: 'Mundur 10 Detik',
                          color: Colors.teal.shade700,
                          onPressed: () => _seekRelative(-10),
                        ),

                        // Tombol Play / Pause Utama
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              isPlaying ? _controller!.pause() : _controller!.play();
                            });
                          },
                          style: ElevatedButton.styleFrom(
                            shape: const CircleBorder(),
                            padding: const EdgeInsets.all(14),
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                            elevation: 2,
                          ),
                          child: Icon(
                            isPlaying ? Icons.pause : Icons.play_arrow,
                            size: 32,
                          ),
                        ),

                        // Tombol Maju 10 Detik
                        IconButton(
                          icon: const Icon(Icons.forward_10_rounded),
                          iconSize: 34,
                          tooltip: 'Maju 10 Detik',
                          color: Colors.teal.shade700,
                          onPressed: () => _seekRelative(10),
                        ),

                        // Tombol Mute / Unmute
                        IconButton(
                          icon: Icon(
                            _controller!.value.volume > 0
                                ? Icons.volume_up
                                : Icons.volume_off,
                            color: Colors.blueGrey,
                          ),
                          tooltip: 'Volume',
                          onPressed: () {
                            setState(() {
                              _controller!.setVolume(
                                _controller!.value.volume > 0 ? 0.0 : 1.0,
                              );
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // 3. INFORMASI REKAMAN TRUENAS
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                elevation: 1.5,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Informasi Rekaman Video',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const Divider(height: 20),
                      _buildInfoRow('Kamera', widget.camera.name),
                      _buildInfoRow('Nama File', widget.recording.name),
                      _buildInfoRow('Waktu Rekam', widget.recording.formattedDate),
                      _buildInfoRow('Ukuran File', widget.recording.formattedSize),
                      _buildInfoRow('Format', 'MP4 (H.264 / AAC)'),
                      _buildInfoRow(
                        'Status Rekaman',
                        widget.recording.inProgress ? 'Sedang Merekam (Aktif)' : 'Selesai (Tersimpan)',
                        isHighlight: widget.recording.inProgress,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.storage, size: 20, color: Colors.teal),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Dataset TrueNAS SCALE:\nTrueNAS_Pool/camcloud/data/u.../c${widget.camera.id}/${widget.recording.name}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.teal.shade900,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {bool isHighlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isHighlight ? Colors.red : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
