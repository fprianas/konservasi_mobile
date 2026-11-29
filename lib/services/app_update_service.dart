import 'dart:convert';
import 'dart:io';

class AppUpdateInfo {
  final String latestVersion;
  final String currentVersion;
  final String downloadUrl;
  final String notes;

  const AppUpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.downloadUrl,
    required this.notes,
  });
}

class AppUpdateService {
  static const String currentVersion = '1.0.0';
  static const String versionUrl =
      'https://laporan-minerba.my.id/v2/app_version.json';

  static Future<AppUpdateInfo?> checkForUpdate({
    required String appKey,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(versionUrl));
      request.headers.set('Cache-Control', 'no-cache');
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final body = await response.transform(utf8.decoder).join();
      if (body.trim().isEmpty) return null;

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;

      final appData = decoded[appKey];
      if (appData is! Map<String, dynamic>) return null;

      final latestVersion = appData['version']?.toString().trim() ?? '';
      if (latestVersion.isEmpty || !_isNewerVersion(latestVersion, currentVersion)) {
        return null;
      }

      final platformKey = _platformKey();
      final downloadUrl = appData[platformKey]?.toString().trim() ?? '';
      if (downloadUrl.isEmpty) return null;

      final notes = appData['notes']?.toString().trim() ?? '';
      return AppUpdateInfo(
        latestVersion: latestVersion,
        currentVersion: currentVersion,
        downloadUrl: downloadUrl,
        notes: notes,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String _platformKey() {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'windows';
  }

  static bool _isNewerVersion(String latest, String current) {
    final latestParts = _parseVersion(latest);
    final currentParts = _parseVersion(current);
    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;
    for (int i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static List<int> _parseVersion(String v) {
    final clean = v.split('+').first.split('-').first.trim();
    return clean.split('.').map((p) => int.tryParse(p.trim()) ?? 0).toList();
  }

  /// Unduh installer Windows (.exe) jika URL langsung mengarah ke binary PE (MZ).
  /// Mengembalikan path file lokal jika valid, atau null jika URL berupa halaman web/folder.
  static Future<String?> downloadWindowsInstaller(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) return null;

      final contentType = response.headers.contentType?.mimeType.toLowerCase() ?? '';
      if (contentType.contains('text/html')) return null;

      final totalBytes = response.contentLength;
      final tempFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}Setup_Update_${DateTime.now().millisecondsSinceEpoch}.exe',
      );
      final sink = tempFile.openWrite();
      int received = 0;
      List<int>? headerBytes;

      await for (final chunk in response) {
        headerBytes ??= chunk.length >= 2 ? chunk.sublist(0, 2) : chunk;
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress((received / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.close();

      // Verifikasi magic bytes 'MZ' agar tidak mengeksekusi file HTML/error
      if (headerBytes == null ||
          headerBytes.length < 2 ||
          headerBytes[0] != 0x4D ||
          headerBytes[1] != 0x5A) {
        if (await tempFile.exists()) await tempFile.delete();
        return null;
      }

      return tempFile.path;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
