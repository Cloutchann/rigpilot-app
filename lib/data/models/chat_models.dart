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

class ToolCallItem {
  const ToolCallItem({
    required this.name,
    this.status = 'pass',
    this.args = '',
    this.result = '',
    this.pendingApproval = false,
    this.reason = '',
    this.command = '',
  });

  final String name;
  final String status;
  final String args;
  final String result;
  final bool pendingApproval;
  final String reason;
  final String command;

  factory ToolCallItem.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? 'pass').toString();
    final isPending = statusStr == 'pending_approval' || json['pending_approval'] == true;
    return ToolCallItem(
      name: (json['name'] ?? json['tool'] ?? 'tool').toString(),
      status: statusStr,
      args: json['args'] is String ? json['args'] as String : jsonEncode(json['args'] ?? ''),
      result: (json['result'] ?? json['error'] ?? '').toString(),
      pendingApproval: isPending,
      reason: (json['reason'] ?? '').toString(),
      command: (json['command'] ?? '').toString(),
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.images = const <String>[],
    this.toolCalls = const <ToolCallItem>[],
    this.thinking = '',
    this.pendingApproval = false,
  });

  final String role;
  final String content;
  final List<String> images;
  final List<ToolCallItem> toolCalls;
  final String thinking;
  final bool pendingApproval;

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

    return ChatMessage(
      role: (json['role'] ?? 'assistant').toString(),
      content: (json['content'] ?? '').toString(),
      images: imgs,
      toolCalls: parsedTools,
      thinking: (json['thinking'] ?? '').toString(),
      pendingApproval: json['pending_approval'] == true ||
          parsedTools.any((t) => t.pendingApproval),
    );
  }
}

class ChatReply {
  const ChatReply({
    required this.reply,
    this.toolCalls = const <ToolCallItem>[],
    this.thinking = '',
    this.pendingApproval = false,
  });

  final String reply;
  final List<ToolCallItem> toolCalls;
  final String thinking;
  final bool pendingApproval;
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
