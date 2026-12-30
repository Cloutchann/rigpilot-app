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
}
