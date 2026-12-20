import 'package:flutter/material.dart';
import '../models/user_storage.dart';
import '../services/api_service.dart';

class StorageManagementScreen extends StatefulWidget {
  const StorageManagementScreen({super.key});

  @override
  State<StorageManagementScreen> createState() => _StorageManagementScreenState();
}

class _StorageManagementScreenState extends State<StorageManagementScreen> {
  UserStorageModel? _storage;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadStorage();
  }

  Future<void> _loadStorage() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final info = await ApiService.getStorageInfo();
      setState(() {
        _storage = info;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception:', '').trim();
        _isLoading = false;
      });
    }
  }

  String _formatMb(double mb) {
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kapasitas Penyimpanan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadStorage,
            tooltip: 'Segarkan Data',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 16),
                        Text(_errorMessage!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _loadStorage,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadStorage,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _buildStorageOverviewCard(theme),
                      const SizedBox(height: 16),
                      _buildAutoDeleteCard(theme),
                      const SizedBox(height: 16),
                      _buildNasArchitectureCard(theme),
                    ],
                  ),
                ),
    );
  }

  Widget _buildStorageOverviewCard(ThemeData theme) {
    final s = _storage!;
    final pct = (s.percentage / 100.0).clamp(0.0, 1.0);
    final isFull = s.percentage >= 95.0;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cloud_done_rounded,
                  color: isFull ? Colors.orange : theme.colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Text(
                  'Kapasitas Cloud Storage',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isFull ? Colors.orange.withOpacity(0.2) : Colors.teal.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${s.percentage.toStringAsFixed(1)}% Terpakai',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isFull ? Colors.deepOrange : Colors.teal[800],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 12,
                backgroundColor: Colors.grey.withOpacity(0.2),
                valueColor: AlwaysStoppedAnimation<Color>(
                  isFull ? Colors.deepOrange : theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Terpakai', style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[600])),
                    const SizedBox(height: 2),
                    Text(
                      _formatMb(s.usedMb),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text('Batas Kuota', style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[600])),
                    const SizedBox(height: 2),
                    Text(
                      _formatMb(s.limitMb.toDouble()),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Total File', style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[600])),
                    const SizedBox(height: 2),
                    Text(
                      '${s.totalFiles} rekaman',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoDeleteCard(ThemeData theme) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_delete_rounded, color: Colors.blueAccent),
                const SizedBox(width: 8),
                Text(
                  'Auto-Delete File Terlama (FIFO)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'AKTIF',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Sistem secara otomatis akan menghapus rekaman video paling lama ketika kuota penyimpanan Anda penuh, sehingga kamera ESP32 dapat terus merekam tanpa terhenti.',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[700], height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNasArchitectureCard(ThemeData theme) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.dns_rounded, color: Colors.teal),
                const SizedBox(width: 8),
                Text(
                  'Penyimpanan Terpusat ZFS NAS',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Alokasi ruang simpan dikelola secara terpusat oleh server NAS melalui ZFS Storage Pool. Penyimpanan fisik dapat diperluas (extend pool) tanpa mempengaruhi akses data pengguna.',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey[700], height: 1.4),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildInfoBadge('Status: Normal', Colors.green),
                const SizedBox(width: 8),
                _buildInfoBadge('Storage: ZFS Pool', Colors.teal),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}
