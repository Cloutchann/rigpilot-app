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

  Map<String, dynamic> _buildChatPayload({
    required String threadId,
    required String message,
    List<String> imageDataUrls = const <String>[],
    String? model,
    bool structuredMode = false,
    String? fileText,
    String? fileName,
  }) {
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
    return payload;
  }

  ChatReply _parseChatReplyBody(String rawBody) {
    final raw = rawBody.trim();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final rawTools = decoded['tool_calls'];
        final toolCalls = rawTools is List
            ? rawTools
                .whereType<Map<String, dynamic>>()
                .map(ToolCallItem.fromJson)
                .toList()
            : const <ToolCallItem>[];
        final rawPlan = decoded['plan'];
        final rawTelemetry = decoded['telemetry'];
        return ChatReply(
          reply: (decoded['reply'] ?? decoded['response'] ?? decoded['content'] ?? '')
              .toString(),
          toolCalls: toolCalls,
          thinking: (decoded['thinking'] ?? '').toString(),
          pendingApproval: decoded['pending_approval'] == true ||
              toolCalls.any((t) => t.pendingApproval),
          awaitingUserInput: decoded['awaiting_user_input'] == true ||
              toolCalls.any((t) => t.needsUserInput),
          plan: rawPlan is Map<String, dynamic>
              ? ExecutionPlan.fromJson(rawPlan)
              : null,
          telemetry: rawTelemetry is Map<String, dynamic>
              ? MessageTelemetry.fromJson(rawTelemetry)
              : null,
        );
      }
    } catch (_) {
      // Plain text / streamed vision fallback
    }
    return ChatReply(reply: raw);
  }

  List<ToolCallItem> _upsertToolCall(List<ToolCallItem> list, ToolCallItem tc) {
    if (tc.id.isEmpty) {
      return <ToolCallItem>[...list, tc];
    }
    final idx = list.indexWhere((item) => item.id == tc.id);
    if (idx >= 0) {
      final next = List<ToolCallItem>.from(list);
      next[idx] = tc;
      return next;
    }
    return <ToolCallItem>[...list, tc];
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
    final payload = _buildChatPayload(
      threadId: threadId,
      message: message,
      imageDataUrls: imageDataUrls,
      model: model,
      structuredMode: structuredMode,
      fileText: fileText,
      fileName: fileName,
    );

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

    return _parseChatReplyBody(resp.body);
  }

  Future<ChatReply> streamMessage(
    ServerConfig config, {
    required String threadId,
    required String message,
    List<String> imageDataUrls = const <String>[],
    String? model,
    bool structuredMode = false,
    String? fileText,
    String? fileName,
    void Function(ChatStreamEvent event)? onEvent,
  }) async {
    final payload = <String, dynamic>{
      ..._buildChatPayload(
        threadId: threadId,
        message: message,
        imageDataUrls: imageDataUrls,
        model: model,
        structuredMode: structuredMode,
        fileText: fileText,
        fileName: fileName,
      ),
      'stream': true,
    };

    final req = http.Request('POST', _uri(config, '/api/chat'))
      ..headers.addAll(<String, String>{
        ...config.authHeaders(),
        'Content-Type': 'application/json; charset=UTF-8',
        'Accept': 'text/event-stream, application/json, text/plain, */*',
      })
      ..body = jsonEncode(payload);

    final streamed = await _client.send(req).timeout(const Duration(seconds: 180));
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      final resp = await http.Response.fromStream(streamed);
      _checkStatus(resp, 'Send message');
    }

    final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
    if (!contentType.contains('text/event-stream')) {
      final resp = await http.Response.fromStream(streamed);
      final parsed = _parseChatReplyBody(resp.body);
      onEvent?.call(ChatStreamEvent(
        type: 'done',
        reply: parsed.reply,
        thinking: parsed.thinking,
        toolCalls: parsed.toolCalls,
        pendingApproval: parsed.pendingApproval,
        awaitingUserInput: parsed.awaitingUserInput,
        plan: parsed.plan,
        telemetry: parsed.telemetry,
      ));
      return parsed;
    }

    var accReply = '';
    var accThinking = '';
    var accToolCalls = <ToolCallItem>[];
    var accPendingApproval = false;
    var accAwaitingUserInput = false;
    ExecutionPlan? accPlan;
    MessageTelemetry? accTelemetry;
    var accCancelled = false;

    void processFrame(String frameText) {
      final dataLines = <String>[];
      for (final line in frameText.split('\n')) {
        if (line.startsWith('data:')) {
          dataLines.add(line.substring(5).trimLeft());
        }
      }
      if (dataLines.isEmpty) return;
      final rawData = dataLines.join('\n').trim();
      if (rawData.isEmpty || rawData == '[DONE]') return;

      Map<String, dynamic> decoded;
      try {
        final parsed = jsonDecode(rawData);
        if (parsed is! Map<String, dynamic>) return;
        decoded = parsed;
      } catch (_) {
        return;
      }

      final evt = ChatStreamEvent.fromJson(decoded);
      switch (evt.type) {
        case 'snapshot':
          accReply = evt.content ?? '';
          accThinking = evt.thinking ?? '';
          if (evt.toolCalls != null) accToolCalls = evt.toolCalls!;
          if (evt.pendingApproval != null) accPendingApproval = evt.pendingApproval!;
          if (evt.awaitingUserInput != null) {
            accAwaitingUserInput = evt.awaitingUserInput!;
          }
          if (evt.plan != null) accPlan = evt.plan;
        case 'thinking':
          if (evt.delta != null) accThinking += evt.delta!;
        case 'content':
          if (evt.delta != null) accReply += evt.delta!;
        case 'status':
        case 'tool_result':
          if (evt.toolCall != null) {
            accToolCalls = _upsertToolCall(accToolCalls, evt.toolCall!);
          }
        case 'plan_updated':
          if (evt.plan != null) accPlan = evt.plan;
        case 'user_input_required':
          accAwaitingUserInput = true;
          if (evt.toolCalls != null) {
            accToolCalls = evt.toolCalls!;
          } else if (evt.toolCall != null) {
            accToolCalls = _upsertToolCall(accToolCalls, evt.toolCall!);
          }
        case 'approval_required':
          accPendingApproval = true;
          if (evt.toolCalls != null) {
            accToolCalls = evt.toolCalls!;
          } else if (evt.toolCall != null) {
            accToolCalls = _upsertToolCall(accToolCalls, evt.toolCall!);
          }
        case 'cancelled':
          accCancelled = true;
          if (evt.reply != null && evt.reply!.isNotEmpty) accReply = evt.reply!;
          if (evt.thinking != null && evt.thinking!.isNotEmpty) {
            accThinking = evt.thinking!;
          }
          if (evt.toolCalls != null) accToolCalls = evt.toolCalls!;
        case 'done':
          if (evt.reply != null && evt.reply!.isNotEmpty) accReply = evt.reply!;
          if (evt.thinking != null && evt.thinking!.isNotEmpty) {
            accThinking = evt.thinking!;
          }
          if (evt.toolCalls != null) accToolCalls = evt.toolCalls!;
          if (evt.pendingApproval != null) accPendingApproval = evt.pendingApproval!;
          if (evt.awaitingUserInput != null) {
            accAwaitingUserInput = evt.awaitingUserInput!;
          }
          if (evt.plan != null) accPlan = evt.plan;
          if (evt.telemetry != null) accTelemetry = evt.telemetry;
          if (evt.cancelled) accCancelled = true;
      }

      onEvent?.call(evt);
    }

    var buffer = '';
    await for (final chunk in streamed.stream.transform(utf8.decoder)) {
      buffer += chunk.replaceAll('\r\n', '\n');
      var sepIdx = buffer.indexOf('\n\n');
      while (sepIdx != -1) {
        final frame = buffer.substring(0, sepIdx);
        buffer = buffer.substring(sepIdx + 2);
        if (frame.trim().isNotEmpty) processFrame(frame);
        sepIdx = buffer.indexOf('\n\n');
      }
    }
    final tail = buffer.trim();
    if (tail.isNotEmpty) processFrame(tail);

    return ChatReply(
      reply: accReply,
      thinking: accThinking,
      toolCalls: accToolCalls,
      pendingApproval:
          accPendingApproval || accToolCalls.any((t) => t.pendingApproval),
      awaitingUserInput:
          accAwaitingUserInput || accToolCalls.any((t) => t.needsUserInput),
      plan: accPlan,
      telemetry: accTelemetry,
      cancelled: accCancelled,
    );
  }

  Future<InboxResponse> fetchInbox(
    ServerConfig config, {
    bool unreadOnly = false,
    int limit = 50,
  }) async {
    final query = unreadOnly ? '?unread=1&limit=$limit' : '?limit=$limit';
    final resp = await _client
        .get(_uri(config, '/api/inbox$query'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load inbox');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      return InboxResponse.fromJson(decoded);
    }
    return const InboxResponse();
  }

  Future<void> markInboxRead(ServerConfig config, int itemId) async {
    final resp = await _client
        .post(
          _uri(config, '/api/inbox/$itemId/read'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Mark inbox item read');
  }

  Future<void> markAllInboxRead(ServerConfig config) async {
    final resp = await _client
        .post(
          _uri(config, '/api/inbox/read-all'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Mark all inbox items read');
  }

  Future<void> deleteInboxItem(ServerConfig config, int itemId) async {
    final resp = await _client
        .delete(
          _uri(config, '/api/inbox/$itemId'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Delete inbox item');
  }

  Future<List<ScheduledTask>> fetchSchedules(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/schedules'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load schedules');
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ScheduledTask.fromJson)
          .toList();
    }
    return const <ScheduledTask>[];
  }

  Future<ScheduledTask> createSchedule(
    ServerConfig config, {
    required String name,
    String kind = 'prompt',
    int intervalMinutes = 60,
    int? delayMinutes,
    bool oneShot = false,
    String prompt = '',
  }) async {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'kind': kind,
      'interval_minutes': intervalMinutes < 1 ? 1 : intervalMinutes,
      'one_shot': oneShot,
      'prompt': prompt.trim(),
    };
    if (delayMinutes != null) {
      payload['delay_minutes'] = delayMinutes < 1 ? 1 : delayMinutes;
    }
    final resp = await _client
        .post(
          _uri(config, '/api/schedules'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Create schedule');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawSchedule = decoded['schedule'];
    if (rawSchedule is Map<String, dynamic>) {
      return ScheduledTask.fromJson(rawSchedule);
    }
    return ScheduledTask.fromJson(decoded);
  }

  Future<ScheduledTask> updateSchedule(
    ServerConfig config,
    int taskId, {
    bool? enabled,
  }) async {
    final payload = <String, dynamic>{};
    if (enabled != null) payload['enabled'] = enabled;
    final resp = await _client
        .patch(
          _uri(config, '/api/schedules/$taskId'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Update schedule');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawSchedule = decoded['schedule'];
    if (rawSchedule is Map<String, dynamic>) {
      return ScheduledTask.fromJson(rawSchedule);
    }
    return ScheduledTask.fromJson(decoded);
  }

  Future<void> deleteSchedule(ServerConfig config, int taskId) async {
    final resp = await _client
        .delete(
          _uri(config, '/api/schedules/$taskId'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Delete schedule');
  }

  Future<ScheduleRunResult> runScheduleNow(ServerConfig config, int taskId) async {
    final resp = await _client
        .post(
          _uri(config, '/api/schedules/$taskId/run'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 180));
    if (resp.statusCode == 409) {
      try {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          return ScheduleRunResult.fromJson(<String, dynamic>{
            ...decoded,
            'already_running': true,
          });
        }
      } catch (_) {
        // Fall through to generic status check
      }
    }
    _checkStatus(resp, 'Run schedule');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      return ScheduleRunResult.fromJson(decoded);
    }
    return ScheduleRunResult(ok: true, taskId: taskId);
  }

  Future<List<UserMemory>> fetchUserMemories(
    ServerConfig config, {
    String category = '',
  }) async {
    final query =
        category.trim().isNotEmpty ? '?category=${Uri.encodeQueryComponent(category.trim())}' : '';
    final resp = await _client
        .get(_uri(config, '/api/memory$query'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load memories');
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(UserMemory.fromJson)
          .toList();
    }
    return const <UserMemory>[];
  }

  Future<UserMemory> saveUserMemory(
    ServerConfig config, {
    required String content,
    String category = 'general',
    int? memoryId,
  }) async {
    final payload = <String, dynamic>{
      'content': content.trim(),
      'category': category.trim().isNotEmpty ? category.trim() : 'general',
    };
    if (memoryId != null) {
      payload['id'] = memoryId;
    }
    final resp = await _client
        .post(
          _uri(config, '/api/memory'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Save memory');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawMem = decoded['memory'];
    if (rawMem is Map<String, dynamic>) {
      return UserMemory.fromJson(rawMem);
    }
    return UserMemory.fromJson(decoded);
  }

  Future<void> deleteUserMemory(ServerConfig config, int memoryId) async {
    final resp = await _client
        .delete(
          _uri(config, '/api/memory/$memoryId'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Delete memory');
  }

  Future<int> consolidateMemories(ServerConfig config) async {
    final resp = await _client
        .post(
          _uri(config, '/api/memory/consolidate'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 30));
    _checkStatus(resp, 'Deduplicate memories');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      final raw = decoded['removed'];
      if (raw is int) return raw;
      return int.tryParse('$raw') ?? 0;
    }
    return 0;
  }

  Future<MemoryStatus> fetchMemoryStatus(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/memory/status'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load memory status');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      return MemoryStatus.fromJson(decoded);
    }
    return const MemoryStatus();
  }

  Future<int> reindexMemories(ServerConfig config) async {
    final resp = await _client
        .post(
          _uri(config, '/api/memory/reindex'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 60));
    _checkStatus(resp, 'Reindex memories');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      final embeddings = decoded['embeddings'];
      if (embeddings is Map<String, dynamic>) {
        final raw = embeddings['computed'];
        if (raw is int) return raw;
        return int.tryParse('$raw') ?? 0;
      }
    }
    return 0;
  }

  Future<AgentProfile> fetchAgentProfile(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/profile'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load agent profile');
    final decoded = jsonDecode(resp.body);
    if (decoded is Map<String, dynamic>) {
      return AgentProfile.fromJson(decoded);
    }
    return const AgentProfile();
  }

  Future<AgentProfile> saveAgentProfile(
    ServerConfig config,
    AgentProfile profile,
  ) async {
    final resp = await _client
        .post(
          _uri(config, '/api/profile'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(profile.toJson()),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Save agent profile');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawProfile = decoded['profile'];
    if (rawProfile is Map<String, dynamic>) {
      return AgentProfile.fromJson(rawProfile);
    }
    return AgentProfile.fromJson(decoded);
  }

  Future<CommunityFeed> fetchCommunityMessages(ServerConfig config) async {
    final resp = await _client
        .get(_uri(config, '/api/community'), headers: config.authHeaders())
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Load community board');
    final currentUser = resp.headers['x-current-user-email'] ?? '';
    final isOwner = resp.headers['x-is-owner'] == '1';
    final decoded = jsonDecode(resp.body);
    final rawList = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic> && decoded['messages'] is List
            ? decoded['messages'] as List
            : const <dynamic>[]);
    final messages = rawList
        .whereType<Map<String, dynamic>>()
        .map(CommunityMessage.fromJson)
        .toList();
    return CommunityFeed(
      messages: messages,
      currentUser: currentUser,
      isOwner: isOwner,
    );
  }

  Future<CommunityMessage> postCommunityMessage(
    ServerConfig config, {
    required String content,
    int? replyToId,
  }) async {
    final payload = <String, dynamic>{'content': content.trim()};
    if (replyToId != null) {
      payload['reply_to_id'] = replyToId;
    }
    final resp = await _client
        .post(
          _uri(config, '/api/community'),
          headers: <String, String>{
            ...config.authHeaders(),
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 180));
    _checkStatus(resp, 'Post community message');
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    return CommunityMessage.fromJson(decoded);
  }

  Future<void> deleteCommunityMessage(ServerConfig config, int id) async {
    final resp = await _client
        .delete(
          _uri(config, '/api/community/$id'),
          headers: config.authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkStatus(resp, 'Delete community message');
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
