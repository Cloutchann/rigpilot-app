import 'dart:convert';
import 'dart:typed_data';

enum AuthMode { none, bearerToken, cloudflareServiceToken }

class ServerConfig {
  const ServerConfig({
    this.baseUrl = '',
    this.authMode = AuthMode.none,
    this.bearerToken = '',
    this.cfClientId = '',
    this.cfClientSecret = '',
  });

  final String baseUrl;
  final AuthMode authMode;
  final String bearerToken;
  final String cfClientId;
  final String cfClientSecret;

  bool get isConfigured => normalizedBaseUrl.isNotEmpty;

  String get normalizedBaseUrl {
    var trimmed = baseUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Map<String, String> authHeaders() {
    final headers = <String, String>{'Accept': 'application/json, text/plain, */*'};
    switch (authMode) {
      case AuthMode.none:
        break;
      case AuthMode.bearerToken:
        if (bearerToken.trim().isNotEmpty) {
          headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
        }
      case AuthMode.cloudflareServiceToken:
        if (cfClientId.trim().isNotEmpty && cfClientSecret.trim().isNotEmpty) {
          headers['CF-Access-Client-Id'] = cfClientId.trim();
          headers['CF-Access-Client-Secret'] = cfClientSecret.trim();
        }
    }
    return headers;
  }

  ServerConfig copyWith({
    String? baseUrl,
    AuthMode? authMode,
    String? bearerToken,
    String? cfClientId,
    String? cfClientSecret,
  }) {
    return ServerConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      authMode: authMode ?? this.authMode,
      bearerToken: bearerToken ?? this.bearerToken,
      cfClientId: cfClientId ?? this.cfClientId,
      cfClientSecret: cfClientSecret ?? this.cfClientSecret,
    );
  }
}

class ChatThread {
  const ChatThread({required this.id, required this.title});

  final String id;
  final String title;

  factory ChatThread.fromJson(Map<String, dynamic> json) {
    return ChatThread(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'New Chat').toString(),
    );
  }
}

class PlanStep {
  const PlanStep({
    required this.title,
    this.status = 'pending',
  });

  final String title;
  final String status;

  factory PlanStep.fromJson(Map<String, dynamic> json) {
    return PlanStep(
      title: (json['title'] ?? json['label'] ?? json['text'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
    );
  }
}

class ExecutionPlan {
  const ExecutionPlan({
    this.title = 'Execution Plan',
    this.steps = const <PlanStep>[],
  });

  final String title;
  final List<PlanStep> steps;

  int get doneCount => steps.where((s) => s.status == 'done').length;

  factory ExecutionPlan.fromJson(Map<String, dynamic> json) {
    final rawTitle = (json['title'] ?? '').toString().trim();
    final rawSteps = json['steps'];
    final steps = <PlanStep>[];
    if (rawSteps is List) {
      for (final item in rawSteps) {
        if (item is Map<String, dynamic>) {
          steps.add(PlanStep.fromJson(item));
        }
      }
    }
    return ExecutionPlan(
      title: rawTitle.isEmpty ? 'Execution Plan' : rawTitle,
      steps: steps,
    );
  }
}

class MessageTelemetry {
  const MessageTelemetry({
    this.tokensPerSec,
    this.contextFillPct,
    this.durationMs,
    this.promptTokens,
    this.completionTokens,
    this.roundsUsed,
  });

  final double? tokensPerSec;
  final double? contextFillPct;
  final double? durationMs;
  final int? promptTokens;
  final int? completionTokens;
  final int? roundsUsed;

  bool get hasDisplayData =>
      tokensPerSec != null || contextFillPct != null || durationMs != null;

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }

  static String _fmtNum(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(1);
  }

  factory MessageTelemetry.fromJson(Map<String, dynamic> json) {
    return MessageTelemetry(
      tokensPerSec: _parseDouble(json['tokens_per_sec']),
      contextFillPct: _parseDouble(json['context_fill_pct']),
      durationMs: _parseDouble(json['duration_ms']),
      promptTokens: _parseInt(json['prompt_tokens']),
      completionTokens: _parseInt(json['completion_tokens']),
      roundsUsed: _parseInt(json['rounds_used']),
    );
  }

  String formatBadge() {
    final parts = <String>[];
    if (tokensPerSec != null) {
      parts.add('${_fmtNum(tokensPerSec!)} tok/s');
    }
    if (contextFillPct != null) {
      parts.add('${_fmtNum(contextFillPct!)}% ctx');
    }
    if (durationMs != null) {
      final ms = durationMs!;
      parts.add(ms < 1000 ? '${ms.round()}ms' : '${(ms / 1000).toStringAsFixed(1)}s');
    }
    return parts.join(' · ');
  }

  String tooltipText() {
    return 'Prompt: ${promptTokens ?? '?'} tok · Completion: ${completionTokens ?? '?'} tok · Rounds: ${roundsUsed ?? '?'}';
  }
}

class ToolCallItem {
  const ToolCallItem({
    required this.name,
    this.id = '',
    this.status = 'pass',
    this.args = '',
    this.result = '',
    this.pendingApproval = false,
    this.needsUserInput = false,
    this.question = '',
    this.options = const <String>[],
    this.reason = '',
    this.command = '',
  });

  final String name;
  final String id;
  final String status;
  final String args;
  final String result;
  final bool pendingApproval;
  final bool needsUserInput;
  final String question;
  final List<String> options;
  final String reason;
  final String command;

  static Map<String, dynamic>? _asJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, dynamic>) return decoded;
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  static List<String> _parseOptions(dynamic raw) {
    if (raw is! List) return const <String>[];
    return raw
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  factory ToolCallItem.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? 'pass').toString();
    final isPending = statusStr == 'pending_approval' || json['pending_approval'] == true;
    final isAwaitingInput =
        statusStr == 'awaiting_user_input' || json['needs_user_input'] == true;
    final argsMap = _asJsonMap(json['args']);
    final resultMap = _asJsonMap(json['result']);
    final rawOptions = resultMap?['options'] ?? argsMap?['options'] ?? json['options'];
    final questionText = (resultMap?['question'] ??
            argsMap?['question'] ??
            json['question'] ??
            '')
        .toString();
    final reasonText =
        (json['reason'] ?? resultMap?['reason'] ?? '').toString();
    final commandText = (json['command'] ??
            argsMap?['command'] ??
            resultMap?['command'] ??
            '')
        .toString();

    return ToolCallItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['tool'] ?? 'tool').toString(),
      status: statusStr,
      args: json['args'] is String ? json['args'] as String : jsonEncode(json['args'] ?? ''),
      result: (json['result'] ?? json['error'] ?? '').toString(),
      pendingApproval: isPending,
      needsUserInput: isAwaitingInput,
      question: questionText,
      options: _parseOptions(rawOptions),
      reason: reasonText,
      command: commandText,
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.id,
    this.images = const <String>[],
    this.toolCalls = const <ToolCallItem>[],
    this.thinking = '',
    this.pendingApproval = false,
    this.awaitingUserInput = false,
    this.plan,
    this.telemetry,
    this.streaming = false,
    this.statusText = '',
  });

  final String? id;
  final String role;
  final String content;
  final List<String> images;
  final List<ToolCallItem> toolCalls;
  final String thinking;
  final bool pendingApproval;
  final bool awaitingUserInput;
  final ExecutionPlan? plan;
  final MessageTelemetry? telemetry;
  final bool streaming;
  final String statusText;

  ChatMessage copyWith({
    String? id,
    String? role,
    String? content,
    List<String>? images,
    List<ToolCallItem>? toolCalls,
    String? thinking,
    bool? pendingApproval,
    bool? awaitingUserInput,
    ExecutionPlan? plan,
    MessageTelemetry? telemetry,
    bool? streaming,
    String? statusText,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      images: images ?? this.images,
      toolCalls: toolCalls ?? this.toolCalls,
      thinking: thinking ?? this.thinking,
      pendingApproval: pendingApproval ?? this.pendingApproval,
      awaitingUserInput: awaitingUserInput ?? this.awaitingUserInput,
      plan: plan ?? this.plan,
      telemetry: telemetry ?? this.telemetry,
      streaming: streaming ?? this.streaming,
      statusText: statusText ?? this.statusText,
    );
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final imgs = <String>[];
    final rawImages = json['images'];
    if (rawImages is List) {
      for (final item in rawImages) {
        if (item is String && item.trim().isNotEmpty) imgs.add(item);
      }
    }
    final singleImg = json['image_data'];
    if (imgs.isEmpty && singleImg is String && singleImg.trim().isNotEmpty) {
      imgs.add(singleImg);
    }

    final parsedTools = <ToolCallItem>[];
    final rawTools = json['tool_calls'];
    if (rawTools is List) {
      for (final item in rawTools) {
        if (item is Map<String, dynamic>) {
          parsedTools.add(ToolCallItem.fromJson(item));
        }
      }
    }

    final rawPlan = json['plan'];
    final parsedPlan =
        rawPlan is Map<String, dynamic> ? ExecutionPlan.fromJson(rawPlan) : null;
    final rawTelemetry = json['telemetry'];
    final parsedTelemetry = rawTelemetry is Map<String, dynamic>
        ? MessageTelemetry.fromJson(rawTelemetry)
        : null;

    return ChatMessage(
      id: json['id']?.toString(),
      role: (json['role'] ?? 'assistant').toString(),
      content: (json['content'] ?? '').toString(),
      images: imgs,
      toolCalls: parsedTools,
      thinking: (json['thinking'] ?? '').toString(),
      pendingApproval: json['pending_approval'] == true ||
          parsedTools.any((t) => t.pendingApproval),
      awaitingUserInput: json['awaiting_user_input'] == true ||
          parsedTools.any((t) => t.needsUserInput),
      plan: parsedPlan,
      telemetry: parsedTelemetry,
    );
  }
}

class ChatReply {
  const ChatReply({
    required this.reply,
    this.toolCalls = const <ToolCallItem>[],
    this.thinking = '',
    this.pendingApproval = false,
    this.awaitingUserInput = false,
    this.plan,
    this.telemetry,
    this.cancelled = false,
  });

  final String reply;
  final List<ToolCallItem> toolCalls;
  final String thinking;
  final bool pendingApproval;
  final bool awaitingUserInput;
  final ExecutionPlan? plan;
  final MessageTelemetry? telemetry;
  final bool cancelled;
}

class ChatStreamEvent {
  const ChatStreamEvent({
    required this.type,
    this.delta,
    this.text,
    this.content,
    this.reply,
    this.thinking,
    this.toolCall,
    this.toolCalls,
    this.plan,
    this.telemetry,
    this.pendingApproval,
    this.awaitingUserInput,
    this.error,
    this.cancelled = false,
  });

  final String type;
  final String? delta;
  final String? text;
  final String? content;
  final String? reply;
  final String? thinking;
  final ToolCallItem? toolCall;
  final List<ToolCallItem>? toolCalls;
  final ExecutionPlan? plan;
  final MessageTelemetry? telemetry;
  final bool? pendingApproval;
  final bool? awaitingUserInput;
  final String? error;
  final bool cancelled;

  factory ChatStreamEvent.fromJson(Map<String, dynamic> json) {
    final rawToolCall = json['tool_call'];
    final rawToolCalls = json['tool_calls'];
    final rawPlan = json['plan'];
    final rawTelemetry = json['telemetry'];

    return ChatStreamEvent(
      type: (json['type'] ?? '').toString(),
      delta: json['delta'] is String ? json['delta'] as String : null,
      text: json['text'] is String ? json['text'] as String : null,
      content: json['content'] is String ? json['content'] as String : null,
      reply: json['reply'] is String ? json['reply'] as String : null,
      thinking: json['thinking'] is String ? json['thinking'] as String : null,
      toolCall: rawToolCall is Map<String, dynamic>
          ? ToolCallItem.fromJson(rawToolCall)
          : null,
      toolCalls: rawToolCalls is List
          ? rawToolCalls
              .whereType<Map<String, dynamic>>()
              .map(ToolCallItem.fromJson)
              .toList()
          : null,
      plan: rawPlan is Map<String, dynamic>
          ? ExecutionPlan.fromJson(rawPlan)
          : null,
      telemetry: rawTelemetry is Map<String, dynamic>
          ? MessageTelemetry.fromJson(rawTelemetry)
          : null,
      pendingApproval: json['pending_approval'] is bool
          ? json['pending_approval'] as bool
          : null,
      awaitingUserInput: json['awaiting_user_input'] is bool
          ? json['awaiting_user_input'] as bool
          : null,
      error: json['error']?.toString(),
      cancelled: json['cancelled'] == true,
    );
  }
}

class InboxItem {
  const InboxItem({
    required this.id,
    this.source = 'scheduler',
    this.title = '',
    this.body = '',
    this.severity = 'info',
    this.read = false,
    this.threadId,
    this.createdAt = '',
  });

  final int id;
  final String source;
  final String title;
  final String body;
  final String severity;
  final bool read;
  final String? threadId;
  final String createdAt;

  factory InboxItem.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId') ?? 0;
    return InboxItem(
      id: id,
      source: (json['source'] ?? 'scheduler').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      severity: (json['severity'] ?? 'info').toString(),
      read: json['read'] == true || json['read'] == 1,
      threadId: json['thread_id']?.toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class InboxResponse {
  const InboxResponse({
    this.items = const <InboxItem>[],
    this.unreadCount = 0,
  });

  final List<InboxItem> items;
  final int unreadCount;

  factory InboxResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map<String, dynamic>>()
            .map(InboxItem.fromJson)
            .toList()
        : const <InboxItem>[];
    final rawUnread = json['unread_count'];
    final unread =
        rawUnread is int ? rawUnread : int.tryParse('$rawUnread') ?? 0;
    return InboxResponse(items: items, unreadCount: unread);
  }
}

class ScheduledTask {
  const ScheduledTask({
    required this.id,
    required this.name,
    this.prompt = '',
    this.kind = 'prompt',
    this.intervalMinutes = 60,
    this.nextRunAt,
    this.lastRunAt,
    this.enabled = true,
    this.oneShot = false,
    this.createdAt = '',
  });

  final int id;
  final String name;
  final String prompt;
  final String kind;
  final int intervalMinutes;
  final double? nextRunAt;
  final double? lastRunAt;
  final bool enabled;
  final bool oneShot;
  final String createdAt;

  static int _parseInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? fallback;
  }

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse('$v');
  }

  factory ScheduledTask.fromJson(Map<String, dynamic> json) {
    return ScheduledTask(
      id: _parseInt(json['id'], 0),
      name: (json['name'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
      kind: (json['kind'] ?? 'prompt').toString(),
      intervalMinutes: _parseInt(json['interval_minutes'], 60),
      nextRunAt: _parseDouble(json['next_run_at']),
      lastRunAt: _parseDouble(json['last_run_at']),
      enabled: json['enabled'] == true || json['enabled'] == 1,
      oneShot: json['one_shot'] == true || json['one_shot'] == 1,
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class ScheduleRunResult {
  const ScheduleRunResult({
    this.ok = false,
    this.taskId = 0,
    this.name = '',
    this.suppressed = false,
    this.alreadyRunning = false,
    this.error,
    this.resultPreview = '',
    this.inboxItem,
  });

  final bool ok;
  final int taskId;
  final String name;
  final bool suppressed;
  final bool alreadyRunning;
  final String? error;
  final String resultPreview;
  final InboxItem? inboxItem;

  factory ScheduleRunResult.fromJson(Map<String, dynamic> json) {
    final rawTaskId = json['task_id'];
    final taskId =
        rawTaskId is int ? rawTaskId : int.tryParse('$rawTaskId') ?? 0;
    final rawItem = json['inbox_item'];
    return ScheduleRunResult(
      ok: json['ok'] == true,
      taskId: taskId,
      name: (json['name'] ?? '').toString(),
      suppressed: json['suppressed'] == true,
      alreadyRunning: json['already_running'] == true,
      error: json['error']?.toString(),
      resultPreview: (json['result_preview'] ?? '').toString(),
      inboxItem:
          rawItem is Map<String, dynamic> ? InboxItem.fromJson(rawItem) : null,
    );
  }
}

class MentionItem {
  const MentionItem({
    required this.id,
    required this.label,
    required this.kind,
    this.description = '',
    this.content = '',
  });

  final String id;
  final String label;
  final String kind;
  final String description;
  final String content;

  factory MentionItem.fromJson(Map<String, dynamic> json) {
    return MentionItem(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      kind: (json['kind'] ?? 'tool').toString(),
      description: (json['description'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
    );
  }
}

class MentionsBundle {
  const MentionsBundle({
    this.isOwner = false,
    this.tools = const <MentionItem>[],
    this.files = const <MentionItem>[],
    this.smartHome = const <MentionItem>[],
    this.memories = const <MentionItem>[],
  });

  final bool isOwner;
  final List<MentionItem> tools;
  final List<MentionItem> files;
  final List<MentionItem> smartHome;
  final List<MentionItem> memories;

  factory MentionsBundle.fromJson(Map<String, dynamic> json) {
    List<MentionItem> parseList(dynamic raw) {
      if (raw is! List) return const <MentionItem>[];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MentionItem.fromJson)
          .toList();
    }

    return MentionsBundle(
      isOwner: json['is_owner'] == true,
      tools: parseList(json['tools']),
      files: parseList(json['files']),
      smartHome: parseList(json['smart_home']),
      memories: parseList(json['memories']),
    );
  }
}

class AttachedImage {
  const AttachedImage({required this.bytes, required this.mimeType});

  final Uint8List bytes;
  final String mimeType;

  String toDataUrl() {
    final safeMime = mimeType.startsWith('image/') ? mimeType : 'image/png';
    return 'data:$safeMime;base64,${base64Encode(bytes)}';
  }
}

class AttachedFile {
  const AttachedFile({required this.name, required this.text});

  final String name;
  final String text;
}

class TtsStatus {
  const TtsStatus({
    this.engine = 'browser',
    this.voice = 'default',
    this.voices = const <String>['default'],
    this.available = true,
  });

  final String engine;
  final String voice;
  final List<String> voices;
  final bool available;

  bool get usesBackendAudio => engine == 'kokoro' || engine == 'piper';

  factory TtsStatus.fromJson(Map<String, dynamic> json) {
    final engine = (json['engine'] ?? 'browser').toString().trim();
    final voice = (json['voice'] ?? 'default').toString().trim();
    final rawVoices = json['voices'];
    final voices = rawVoices is List
        ? rawVoices
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    if (voices.isEmpty) {
      voices.add(voice.isNotEmpty ? voice : 'default');
    }
    return TtsStatus(
      engine: engine.isNotEmpty ? engine : 'browser',
      voice: voice.isNotEmpty ? voice : voices.first,
      voices: voices,
      available: json['available'] != false,
    );
  }
}

class UserMemory {
  const UserMemory({
    required this.id,
    this.category = 'general',
    required this.content,
    this.updatedAt = '',
  });

  final int id;
  final String category;
  final String content;
  final String updatedAt;

  factory UserMemory.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    return UserMemory(
      id: rawId is int ? rawId : int.tryParse('$rawId') ?? 0,
      category: (json['category'] ?? 'general').toString(),
      content: (json['content'] ?? '').toString(),
      updatedAt: (json['updated_at'] ?? '').toString(),
    );
  }
}

class MemoryStatus {
  const MemoryStatus({
    this.ok = false,
    this.embeddingModel,
    this.embeddingsCached = 0,
    this.semanticActive = false,
  });

  final bool ok;
  final String? embeddingModel;
  final int embeddingsCached;
  final bool semanticActive;

  String get pillLabel {
    final model = embeddingModel?.trim() ?? '';
    if (model.isEmpty) return 'FTS5 Hybrid';
    final shortName = model.split('/').last;
    final clipped =
        shortName.length > 22 ? shortName.substring(0, 22) : shortName;
    return 'Embeddings: $clipped';
  }

  factory MemoryStatus.fromJson(Map<String, dynamic> json) {
    final rawCached = json['embeddings_cached'];
    final model = json['embedding_model']?.toString();
    return MemoryStatus(
      ok: json['ok'] == true,
      embeddingModel: (model != null && model.trim().isNotEmpty) ? model : null,
      embeddingsCached:
          rawCached is int ? rawCached : int.tryParse('$rawCached') ?? 0,
      semanticActive: json['semantic_active'] == true,
    );
  }
}

class AgentProfile {
  const AgentProfile({
    this.name = 'Local Agent',
    this.persona = '',
    this.boundaries = '',
    this.ongoingProjects = '',
    this.scratchpad = '',
    this.updatedAt = '',
  });

  final String name;
  final String persona;
  final String boundaries;
  final String ongoingProjects;
  final String scratchpad;
  final String updatedAt;

  factory AgentProfile.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? '').toString().trim();
    return AgentProfile(
      name: rawName.isNotEmpty ? rawName : 'Local Agent',
      persona: (json['persona'] ?? '').toString(),
      boundaries: (json['boundaries'] ?? '').toString(),
      ongoingProjects: (json['ongoing_projects'] ?? '').toString(),
      scratchpad: (json['scratchpad'] ?? '').toString(),
      updatedAt: (json['updated_at'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name.trim().isNotEmpty ? name.trim() : 'Local Agent',
        'persona': persona,
        'boundaries': boundaries,
        'ongoing_projects': ongoingProjects,
        'scratchpad': scratchpad,
      };
}

class CommunityMessage {
  const CommunityMessage({
    required this.id,
    this.authorEmail = '',
    this.authorLabel = '',
    this.role = 'user',
    required this.content,
    this.modelName = '',
    this.replyToId,
    this.createdAt = '',
  });

  final int id;
  final String authorEmail;
  final String authorLabel;
  final String role;
  final String content;
  final String modelName;
  final int? replyToId;
  final String createdAt;

  String get displayAuthor {
    if (authorLabel.trim().isNotEmpty) return authorLabel.trim();
    if (authorEmail.contains('@')) return authorEmail.split('@').first;
    return authorEmail.trim().isNotEmpty ? authorEmail.trim() : 'User';
  }

  factory CommunityMessage.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawReply = json['reply_to_id'];
    return CommunityMessage(
      id: rawId is int ? rawId : int.tryParse('$rawId') ?? 0,
      authorEmail: (json['author_email'] ?? '').toString(),
      authorLabel: (json['author_label'] ?? '').toString(),
      role: (json['role'] ?? 'user').toString(),
      content: (json['content'] ?? '').toString(),
      modelName: (json['model_name'] ?? '').toString(),
      replyToId: rawReply is int
          ? rawReply
          : (rawReply != null ? int.tryParse('$rawReply') : null),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class CommunityFeed {
  const CommunityFeed({
    this.messages = const <CommunityMessage>[],
    this.currentUser = '',
    this.isOwner = false,
  });

  final List<CommunityMessage> messages;
  final String currentUser;
  final bool isOwner;
}
