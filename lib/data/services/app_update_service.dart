import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionName,
    required this.buildNumber,
    this.updatesDir,
  });

  final String versionName;
  final int buildNumber;
  final String? updatesDir;

  String get displayLabel => 'v$versionName (#$buildNumber)';
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.versionName,
    required this.buildNumber,
    required this.apkUrl,
    this.commit = '',
    this.notes = '',
    this.publishedAt = '',
  });

  final String versionName;
  final int buildNumber;
  final String apkUrl;
  final String commit;
  final String notes;
  final String publishedAt;

  String get displayLabel => 'v$versionName (#$buildNumber)';

  factory AppReleaseInfo.fromJson(Map<String, dynamic> json) {
    final rawBuild = json['build_number'];
    final buildNumber =
        rawBuild is int ? rawBuild : int.tryParse('$rawBuild') ?? 0;
    return AppReleaseInfo(
      versionName: (json['version_name'] ?? '1.0.0').toString().trim(),
      buildNumber: buildNumber,
      apkUrl: (json['apk_url'] ?? '').toString().trim(),
      commit: (json['commit'] ?? '').toString().trim(),
      notes: (json['notes'] ?? '').toString().trim(),
      publishedAt: (json['published_at'] ?? '').toString().trim(),
    );
  }
}

enum InstallApkStatus {
  launched,
  permissionRequired,
  unsupported,
}

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  permissionNeeded,
  error,
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    this.manifestUrl = defaultManifestUrl,
    this.getAppInfoOverride,
    this.downloadApkOverride,
    this.installApkOverride,
    this.isAndroidOverride,
  }) : _client = client ?? http.Client();

  static const String defaultManifestUrl =
      'https://github.com/Cloutchann/rigpilot-app/releases/download/latest/version.json';
  static const String _channelName = 'com.rigpilot.rigpilot/updater';
  static const MethodChannel _channel = MethodChannel(_channelName);

  final http.Client _client;
  final String manifestUrl;
  final Future<AppVersionInfo> Function()? getAppInfoOverride;
  final Future<String> Function(
    String apkUrl,
    String updatesDir,
    void Function(double? progress)? onProgress,
  )? downloadApkOverride;
  final Future<InstallApkStatus> Function(String apkPath)? installApkOverride;
  final bool? isAndroidOverride;

  bool get _isAndroid =>
      isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  Future<AppVersionInfo> getInstalledVersion() async {
    final override = getAppInfoOverride;
    if (override != null) {
      return override();
    }
    if (!_isAndroid) {
      return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getAppInfo');
      if (raw != null) {
        final rawBuild = raw['buildNumber'];
        final buildNumber =
            rawBuild is int ? rawBuild : int.tryParse('$rawBuild') ?? 1;
        return AppVersionInfo(
          versionName: (raw['versionName'] ?? '1.0.0').toString(),
          buildNumber: buildNumber,
          updatesDir: raw['updatesDir']?.toString(),
        );
      }
    } on MissingPluginException {
      // Fallback when running in environments without the native channel.
    }
    return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
  }

  Future<AppReleaseInfo> fetchLatestRelease() async {
    final resp = await _client
        .get(
          Uri.parse(manifestUrl),
          headers: const <String, String>{
            'Accept': 'application/json',
            'Cache-Control': 'no-cache',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Update check failed (HTTP ${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid update manifest format.');
    }
    final release = AppReleaseInfo.fromJson(decoded);
    final uri = Uri.tryParse(release.apkUrl);
    if (release.buildNumber <= 0 ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw Exception('Invalid release metadata in version.json.');
    }
    return release;
  }

  Future<String> downloadApk(
    String apkUrl, {
    required String updatesDir,
    void Function(double? progress)? onProgress,
  }) async {
    final override = downloadApkOverride;
    if (override != null) {
      return override(apkUrl, updatesDir, onProgress);
    }
    final dir = Directory(updatesDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final sep = Platform.pathSeparator;
    final tmpFile = File('${dir.path}${sep}LocalAgent-android.apk.tmp');
    final finalFile = File('${dir.path}${sep}LocalAgent-android.apk');

    final req = http.Request('GET', Uri.parse(apkUrl));
    final streamed = await _client.send(req).timeout(const Duration(minutes: 3));
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      throw Exception('APK download failed (HTTP ${streamed.statusCode})');
    }

    final total = streamed.contentLength ?? 0;
    var received = 0;
    final sink = tmpFile.openWrite();
    try {
      await for (final chunk in streamed.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (onProgress != null) {
          onProgress(total > 0 ? (received / total).clamp(0.0, 1.0) : null);
        }
      }
      await sink.flush();
    } catch (_) {
      await sink.close();
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
      rethrow;
    }
    await sink.close();

    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await tmpFile.rename(finalFile.path);
    onProgress?.call(1.0);
    return finalFile.path;
  }

  Future<InstallApkStatus> installApk(String apkPath) async {
    final override = installApkOverride;
    if (override != null) {
      return override(apkPath);
    }
    if (!_isAndroid) {
      return InstallApkStatus.unsupported;
    }
    final result = await _channel.invokeMethod<String>(
      'installApk',
      <String, dynamic>{'path': apkPath},
    );
    return switch (result) {
      'launched' => InstallApkStatus.launched,
      'permission_required' => InstallApkStatus.permissionRequired,
      _ => InstallApkStatus.unsupported,
    };
  }
}
