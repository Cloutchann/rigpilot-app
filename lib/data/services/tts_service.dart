import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/chat_models.dart';

String stripMarkdownForSpeech(String text) {
  if (text.trim().isEmpty) return '';
  return text
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'```[\s\S]*?```'), ' code block omitted. ')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'[*_~>|]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<String> _splitIntoSpeechChunks(String cleanText, {int maxChars = 1800}) {
  if (cleanText.isEmpty) return const <String>[];
  final sentences = RegExp(r'[^.!?\n]+[.!?]*')
      .allMatches(cleanText)
      .map((m) => (m.group(0) ?? '').trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final source = sentences.isEmpty ? <String>[cleanText] : sentences;
  final out = <String>[];
  for (final s in source) {
    if (s.length <= maxChars) {
      out.add(s);
    } else {
      for (var i = 0; i < s.length; i += maxChars) {
        final end = (i + maxChars < s.length) ? i + maxChars : s.length;
        final part = s.substring(i, end).trim();
        if (part.isNotEmpty) out.add(part);
      }
    }
  }
  return out;
}

class TtsService {
  TtsService({
    http.Client? client,
    this.playAudioOverride,
    this.speakLocalOverride,
    this.stopOverride,
    this.getCacheDirOverride,
    this.isAndroidOverride,
  }) : _client = client ?? http.Client();

  static const MethodChannel _channel =
      MethodChannel('com.rigpilot.rigpilot/tts');

  final http.Client _client;
  final Future<bool> Function(String path)? playAudioOverride;
  final Future<bool> Function(String text, double speed)? speakLocalOverride;
  final Future<void> Function()? stopOverride;
  final Future<String> Function()? getCacheDirOverride;
  final bool? isAndroidOverride;

  int _generation = 0;

  bool get _isAndroid =>
      isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  Future<TtsStatus> fetchStatus(ServerConfig config) async {
    if (!config.isConfigured) return const TtsStatus();
    try {
      final resp = await _client
          .get(
            Uri.parse('${config.normalizedBaseUrl}/api/tts/status'),
            headers: config.authHeaders(),
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          return TtsStatus.fromJson(decoded);
        }
      }
    } catch (_) {
      // Gracefully fall back to default local TTS status
    }
    return const TtsStatus();
  }

  Future<Uint8List?> synthesizeSpeech(
    ServerConfig config, {
    required String text,
    required String voice,
    double speed = 1.0,
  }) async {
    if (!config.isConfigured) return null;
    try {
      final resp = await _client
          .post(
            Uri.parse('${config.normalizedBaseUrl}/api/tts'),
            headers: <String, String>{
              ...config.authHeaders(),
              'Content-Type': 'application/json; charset=UTF-8',
            },
            body: jsonEncode(<String, dynamic>{
              'text': text,
              'voice': voice,
              'speed': speed.clamp(0.5, 2.0),
            }),
          )
          .timeout(const Duration(seconds: 30));
      final ct = (resp.headers['content-type'] ?? '').toLowerCase();
      if (resp.statusCode >= 200 &&
          resp.statusCode < 300 &&
          !ct.contains('application/json') &&
          resp.bodyBytes.isNotEmpty) {
        return resp.bodyBytes;
      }
    } catch (_) {
      // Fall back to on-device TTS
    }
    return null;
  }

  Future<String?> _getCacheDir() async {
    final override = getCacheDirOverride;
    if (override != null) return override();
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getTtsCacheDir');
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> _playAudioFile(String path) async {
    final override = playAudioOverride;
    if (override != null) return override(path);
    if (!_isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'playAudioFile',
        <String, dynamic>{'path': path},
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> _speakLocal(String text, double speed) async {
    final override = speakLocalOverride;
    if (override != null) return override(text, speed);
    if (!_isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'speakLocal',
        <String, dynamic>{
          'text': text,
          'speed': speed.clamp(0.5, 2.0),
        },
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> stop() async {
    _generation += 1;
    final override = stopOverride;
    if (override != null) {
      await override();
      return;
    }
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('stop');
    } on MissingPluginException {
      // Ignore in environments without native TTS channel
    }
  }

  Future<void> speakText(
    ServerConfig config,
    String rawText, {
    required TtsStatus status,
    String? voice,
    double speed = 1.0,
  }) async {
    await stop();
    final gen = _generation;
    final clean = stripMarkdownForSpeech(rawText);
    final chunks = _splitIntoSpeechChunks(clean);
    if (chunks.isEmpty) return;

    final resolvedVoice =
        (voice != null && voice.trim().isNotEmpty) ? voice.trim() : status.voice;

    for (final chunk in chunks) {
      if (_generation != gen) return;
      var playedBackend = false;
      if (status.usesBackendAudio && config.isConfigured) {
        final audioBytes = await synthesizeSpeech(
          config,
          text: chunk,
          voice: resolvedVoice,
          speed: speed,
        );
        if (_generation != gen) return;
        if (audioBytes != null && audioBytes.isNotEmpty) {
          final cacheDir = await _getCacheDir();
          if (cacheDir != null && cacheDir.isNotEmpty) {
            final dir = Directory(cacheDir);
            if (!dir.existsSync()) {
              dir.createSync(recursive: true);
            }
            final file =
                File('${dir.path}${Platform.pathSeparator}tts_chunk.mp3');
            file.writeAsBytesSync(audioBytes, flush: true);
            if (_generation != gen) return;
            playedBackend = await _playAudioFile(file.path);
          }
        }
      }
      if (!playedBackend && _generation == gen) {
        await _speakLocal(chunk, speed);
      }
    }
  }
}
