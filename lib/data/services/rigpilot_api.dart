import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

import '../models/chat_models.dart';

class RigPilotApiException implements Exception {
  RigPilotApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class RigPilotApi {
  RigPilotApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri _uri(ServerConfig config, String path) {
    final base = config.normalizedBaseUrl;
    if (base.isEmpty) {
      throw RigPilotApiException('Server URL is not configured yet.');
    }
    return Uri.parse('$base$path');
  }

  void _checkStatus(http.Response resp, String action) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    var detail = '';
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        detail = (decoded['error'] ?? decoded['message'] ?? '').toString();
      }
    } catch (_) {
      // Non-JSON error body
    }
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw RigPilotApiException(
        detail.isNotEmpty
            ? 'Auth rejected (${resp.statusCode}): $detail'
            : 'Authentication required (${resp.statusCode}). Check your server token in Settings.',
        statusCode: resp.statusCode,
      );
    }
    throw RigPilotApiException(
      detail.isNotEmpty ? detail : '$action failed (HTTP ${resp.statusCode})',
      statusCode: resp.statusCode,
    );
  }

  Future<List<String>> fetchModels(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/models'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 8));
    _checkStatus(resp, 'Load models');
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      final list = decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) return list;
    }
    return const <String>['google/gemma-4-e4b'];
  }

  Future<MentionsBundle> fetchMentions(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/mentions'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 8));
    _checkStatus(resp, 'Load mentions');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      return MentionsBundle.fromJson(decoded);
    }
    return const MentionsBundle();
  }

  Future<List<ChatThread>> fetchThreads(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/threads'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load threads');
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatThread.fromJson)
          .toList();
    }
    return const <ChatThread>[];
  }

  Future<ChatThread> createThread(ServerConfig config, {String title = 'New Chat'}) async {
    final resp = await _client
        .post(
          _uri(config, '/api/threads'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(<String, dynamic>{'title': title}),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Create thread');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return ChatThread.fromJson(decoded);
  }

  Future<void> deleteThread(ServerConfig config, String threadId) async {
    final resp = await _client
        .delete(
          _uri(config, '/api/threads/${Uri.encodeComponent(threadId)}'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Delete thread');
  }

  Future<List<ChatMessage>> fetchMessages(ServerConfig config, String threadId) async {
    final resp = await _client
        .get(
          _uri(config, '/api/threads/${Uri.encodeComponent(threadId)}/messages'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load messages');
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
    }
    return const <ChatMessage>[];
  }

  Future<String> extractFile(ServerConfig config, String filename, Uint8List bytes) async {
    final req = http.MultipartRequest('POST', _uri(config, '/api/extract_file'));
    req.headers.addAll(config.authHeaders());
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final streamed = await _client.send(req).timeout(const Duration(seconds: 20));
    final resp = await http.Response.fromStream(streamed);
    _checkStatus(resp, 'Extract file');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return (decoded['text'] ?? '').toString();
  }

  Future<ChatReply> sendMessage(
    ServerConfig config, {
    required String threadId,
    required String message,
    List<String> imageDataUrls = const <String>[],
    String? model,
    bool structuredMode = false,
    String? fileText,
    String? fileName,
  }) async {
    final payload = <String, dynamic>{
      'thread_id': threadId,
      'message': message,
    };
    if (imageDataUrls.isNotEmpty) {
      payload['image_data'] = imageDataUrls.first;
      payload['images'] = imageDataUrls;
    }
    if (model != null && model.trim().isNotEmpty) {
      payload['model'] = model.trim();
    }
    if (structuredMode) {
      payload['structured_mode'] = true;
    }
    if (fileText != null && fileText.isNotEmpty) {
      payload['file_text'] = fileText;
      payload['file_name'] = fileName ?? 'attachment';
    }

    final resp = await _client
        .post(
          _uri(config, '/api/chat'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 180));
    _checkStatus(resp, 'Send message');

    final raw = resp.body.trim();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final rawTools = decoded['tool_calls'];
        final toolCalls = rawTools is List
            ? rawTools.whereType<Map<String, dynamic>>().map(ToolCallItem.fromJson).toList()
            : const <ToolCallItem>[];
        return ChatReply(
          reply: (decoded['reply'] ?? decoded['response'] ?? decoded['content'] ?? '').toString(),
          toolCalls: toolCalls,
          thinking: (decoded['thinking'] ?? '').toString(),
          pendingApproval: decoded['pending_approval'] == true ||
              toolCalls.any((t) => t.pendingApproval),
        );
      }
    } catch (_) {
      // Plain text / streamed vision fallback
    }
    return ChatReply(reply: raw);
  }

  Future<bool> toggleStop(ServerConfig config, {required bool currentlyStopped}) async {
    final path = currentlyStopped ? '/api/resume' : '/api/stop';
    final resp = await _client
        .post(_uri(config, path), headers: config.authHeaders())
        .timeout(const Duration(seconds: 8));
    _checkStatus(resp, 'Toggle stop');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return decoded['stopped'] == true;
  }

  Future<void> testConnection(ServerConfig config) async {
    await fetchModels(config);
  }
}
