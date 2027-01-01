import 'dart:typed_data';

import '../models/chat_models.dart';
import '../services/rigpilot_api.dart';
import '../services/settings_store.dart';

class ChatRepository {
  ChatRepository({
    required this.api,
    required this.store,
  });

  final RigPilotApi api;
  final SettingsStore store;

  Future<ServerConfig> loadConfig() => store.loadConfig();
  Future<void> saveConfig(ServerConfig config) => store.saveConfig(config);
  Future<void> testConnection(ServerConfig config) => api.testConnection(config);

  Future<String> loadSelectedModel() => store.loadSelectedModel();
  Future<void> saveSelectedModel(String model) => store.saveSelectedModel(model);
  Future<bool> loadStructuredMode() => store.loadStructuredMode();
  Future<void> saveStructuredMode(bool enabled) => store.saveStructuredMode(enabled);
  Future<String> loadActiveThreadId() => store.loadActiveThreadId();
  Future<void> saveActiveThreadId(String id) => store.saveActiveThreadId(id);

  Future<List<String>> fetchModels(ServerConfig config) => api.fetchModels(config);
  Future<MentionsBundle> fetchMentions(ServerConfig config) => api.fetchMentions(config);
  Future<List<ChatThread>> fetchThreads(ServerConfig config) => api.fetchThreads(config);
  Future<ChatThread> createThread(ServerConfig config, {String title = 'New Chat'}) =>
      api.createThread(config, title: title);
  Future<void> deleteThread(ServerConfig config, String id) => api.deleteThread(config, id);
  Future<List<ChatMessage>> fetchMessages(ServerConfig config, String threadId) =>
      api.fetchMessages(config, threadId);
  Future<String> extractFile(ServerConfig config, String filename, Uint8List bytes) =>
      api.extractFile(config, filename, bytes);
  Future<bool> toggleStop(ServerConfig config, {required bool currentlyStopped}) =>
      api.toggleStop(config, currentlyStopped: currentlyStopped);

  Future<ChatReply> sendMessage(
    ServerConfig config, {
    required String threadId,
    required String message,
    List<String> imageDataUrls = const <String>[],
    String? model,
    bool structuredMode = false,
    String? fileText,
    String? fileName,
  }) =>
      api.sendMessage(
        config,
        threadId: threadId,
        message: message,
        imageDataUrls: imageDataUrls,
        model: model,
        structuredMode: structuredMode,
        fileText: fileText,
        fileName: fileName,
      );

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
  }) =>
      api.streamMessage(
        config,
        threadId: threadId,
        message: message,
        imageDataUrls: imageDataUrls,
        model: model,
        structuredMode: structuredMode,
        fileText: fileText,
        fileName: fileName,
        onEvent: onEvent,
      );

  Future<InboxResponse> fetchInbox(
    ServerConfig config, {
    bool unreadOnly = false,
    int limit = 50,
  }) =>
      api.fetchInbox(config, unreadOnly: unreadOnly, limit: limit);

  Future<void> markInboxRead(ServerConfig config, int itemId) =>
      api.markInboxRead(config, itemId);

  Future<void> markAllInboxRead(ServerConfig config) =>
      api.markAllInboxRead(config);

  Future<void> deleteInboxItem(ServerConfig config, int itemId) =>
      api.deleteInboxItem(config, itemId);

  Future<List<ScheduledTask>> fetchSchedules(ServerConfig config) =>
      api.fetchSchedules(config);

  Future<ScheduledTask> createSchedule(
    ServerConfig config, {
    required String name,
    String kind = 'prompt',
    int intervalMinutes = 60,
    int? delayMinutes,
    bool oneShot = false,
    String prompt = '',
  }) =>
      api.createSchedule(
        config,
        name: name,
        kind: kind,
        intervalMinutes: intervalMinutes,
        delayMinutes: delayMinutes,
        oneShot: oneShot,
        prompt: prompt,
      );

  Future<ScheduledTask> updateSchedule(
    ServerConfig config,
    int taskId, {
    bool? enabled,
  }) =>
      api.updateSchedule(config, taskId, enabled: enabled);

  Future<void> deleteSchedule(ServerConfig config, int taskId) =>
      api.deleteSchedule(config, taskId);

  Future<ScheduleRunResult> runScheduleNow(ServerConfig config, int taskId) =>
      api.runScheduleNow(config, taskId);

  Future<bool> loadReadAloud() => store.loadReadAloud();
  Future<void> saveReadAloud(bool enabled) => store.saveReadAloud(enabled);
  Future<String> loadTtsVoice() => store.loadTtsVoice();
  Future<void> saveTtsVoice(String voice) => store.saveTtsVoice(voice);

  Future<List<UserMemory>> fetchUserMemories(
    ServerConfig config, {
    String category = '',
  }) =>
      api.fetchUserMemories(config, category: category);

  Future<UserMemory> saveUserMemory(
    ServerConfig config, {
    required String content,
    String category = 'general',
    int? memoryId,
  }) =>
      api.saveUserMemory(
        config,
        content: content,
        category: category,
        memoryId: memoryId,
      );

  Future<void> deleteUserMemory(ServerConfig config, int memoryId) =>
      api.deleteUserMemory(config, memoryId);

  Future<int> consolidateMemories(ServerConfig config) =>
      api.consolidateMemories(config);

  Future<MemoryStatus> fetchMemoryStatus(ServerConfig config) =>
      api.fetchMemoryStatus(config);

  Future<int> reindexMemories(ServerConfig config) =>
      api.reindexMemories(config);

  Future<AgentProfile> fetchAgentProfile(ServerConfig config) =>
      api.fetchAgentProfile(config);

  Future<AgentProfile> saveAgentProfile(
    ServerConfig config,
    AgentProfile profile,
  ) =>
      api.saveAgentProfile(config, profile);

  Future<CommunityFeed> fetchCommunityMessages(ServerConfig config) =>
      api.fetchCommunityMessages(config);

  Future<CommunityMessage> postCommunityMessage(
    ServerConfig config, {
    required String content,
    int? replyToId,
  }) =>
      api.postCommunityMessage(
        config,
        content: content,
        replyToId: replyToId,
      );

  Future<void> deleteCommunityMessage(ServerConfig config, int id) =>
      api.deleteCommunityMessage(config, id);
}
