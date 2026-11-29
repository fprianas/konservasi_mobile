import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_update_service.dart';

class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const AppUpdateDialog({super.key, required this.info});

  static Future<void> checkAndShow(
    BuildContext context, {
    required String appKey,
  }) async {
    final info = await AppUpdateService.checkForUpdate(appKey: appKey);
    if (info == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => AppUpdateDialog(info: info),
    );
  }

  static Future<void> checkAndShowManual(
    BuildContext context, {
    required String appKey,
  }) async {
    final result = await AppUpdateService.checkForUpdateDetailed(appKey: appKey);
    if (!context.mounted) return;

    if (result.status == UpdateCheckStatus.updateAvailable && result.info != null) {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => AppUpdateDialog(info: result.info!),
      );
      return;
    }

    final isUpToDate = result.status == UpdateCheckStatus.upToDate;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              isUpToDate ? Icons.check_circle_outline : Icons.cloud_off_outlined,
              color: isUpToDate ? const Color(0xFF16A34A) : const Color(0xFFD97706),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isUpToDate ? 'Aplikasi Sudah Terbaru' : 'Gagal Memeriksa Pembaruan',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          isUpToDate
              ? 'Anda sudah menggunakan versi terbaru (v${AppUpdateService.currentVersion}).'
              : 'Tidak dapat terhubung ke server pembaruan. Pastikan koneksi internet aktif atau cek folder Google Drive secara manual.',
          style: const TextStyle(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await launchUrl(
                Uri.parse(result.fallbackUrl),
                mode: LaunchMode.externalApplication,
              );
            },
            icon: const Icon(Icons.folder_open, size: 18),
            label: const Text('Buka Google Drive'),
          ),
        ],
      ),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _isDownloading = false;
  double _progress = 0;
  String? _statusText;

  Future<void> _startUpdate() async {
    if (Platform.isWindows) {
      setState(() {
        _isDownloading = true;
        _progress = 0;
        _statusText = 'Mengunduh installer pembaruan...';
      });

      final exePath = await AppUpdateService.downloadWindowsInstaller(
        widget.info.downloadUrl,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );

      if (exePath != null) {
        if (mounted) {
          setState(() => _statusText = 'Menjalankan pembaruan otomatis...');
        }
        await Process.start(
          exePath,
          ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
          mode: ProcessStartMode.detached,
        );
        exit(0);
      }
    }

    // Fallback: buka link Google Drive / halaman unduhan di browser
    final uri = Uri.parse(widget.info.downloadUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.system_update_alt, color: Color(0xFF2563EB)),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Pembaruan Tersedia',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Versi baru v${widget.info.latestVersion} tersedia (versi saat ini v${widget.info.currentVersion}).',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          if (widget.info.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Text(
                widget.info.notes,
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF334155)),
              ),
            ),
          ],
          if (_isDownloading) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            const SizedBox(height: 6),
            Text(
              _statusText ?? 'Memproses...',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ],
      ),
      actions: [
        if (!_isDownloading)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Nanti'),
          ),
        ElevatedButton.icon(
          onPressed: _isDownloading ? null : _startUpdate,
          icon: const Icon(Icons.download, size: 18),
          label: Text(Platform.isWindows ? 'Update Sekarang' : 'Unduh Versi Baru'),
        ),
      ],
    );
  }
}
