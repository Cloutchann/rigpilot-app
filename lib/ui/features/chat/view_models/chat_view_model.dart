import 'package:flutter/foundation.dart';

import '../../../../data/models/chat_models.dart';
import '../../../../data/repositories/chat_repository.dart';

class ChatViewModel extends ChangeNotifier {
  ChatViewModel({required this.repository});

  final ChatRepository repository;

  static const int maxImages = 4;

  ServerConfig _config = const ServerConfig();
  ServerConfig get config => _config;

  List<ChatThread> _threads = const <ChatThread>[];
  List<ChatThread> get threads => _threads;

  String _activeThreadId = '';
  String get activeThreadId => _activeThreadId;

  List<ChatMessage> _messages = const <ChatMessage>[];
  List<ChatMessage> get messages => _messages;

  List<String> _models = const <String>['google/gemma-4-e4b'];
  List<String> get models => _models;

  String _selectedModel = 'google/gemma-4-e4b';
  String get selectedModel => _selectedModel;

  bool _structuredMode = false;
  bool get structuredMode => _structuredMode;

  MentionsBundle _mentions = const MentionsBundle();
  MentionsBundle get mentions => _mentions;

  final List<AttachedImage> _attachedImages = <AttachedImage>[];
  List<AttachedImage> get attachedImages => List<AttachedImage>.unmodifiable(_attachedImages);

  AttachedFile? _attachedFile;
  AttachedFile? get attachedFile => _attachedFile;

  String _attachedUrl = '';
  String get attachedUrl => _attachedUrl;

  bool _initialized = false;
  bool get initialized => _initialized;

  bool _sending = false;
  bool get sending => _sending;

  bool _stopped = false;
  bool get stopped => _stopped;

  String? _error;
  String? get error => _error;

  String get activeThreadTitle {
    for (final t in _threads) {
      if (t.id == _activeThreadId) return t.title;
    }
    return 'Local Agent';
  }

  Future<void> init() async {
    _config = await repository.loadConfig();
    _selectedModel = await repository.loadSelectedModel();
    _structuredMode = await repository.loadStructuredMode();
    _activeThreadId = await repository.loadActiveThreadId();
    _initialized = true;
    notifyListeners();

    if (_config.isConfigured) {
      await refreshAll();
    }
  }

  Future<void> updateServerConfig(ServerConfig nextConfig) async {
    _config = nextConfig;
    await repository.saveConfig(nextConfig);
    _error = null;
    notifyListeners();
    if (_config.isConfigured) {
      await refreshAll();
    }
  }

  Future<void> testServerConfig(ServerConfig candidate) {
    return repository.testConnection(candidate);
  }

  Future<void> refreshAll() async {
    if (!_config.isConfigured) return;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        repository.fetchThreads(_config),
        repository.fetchModels(_config),
        repository.fetchMentions(_config).catchError((_) => const MentionsBundle()),
      ]);
      _threads = results[0] as List<ChatThread>;
      final fetchedModels = results[1] as List<String>;
      _mentions = results[2] as MentionsBundle;

      if (fetchedModels.isNotEmpty) {
        _models = fetchedModels;
        if (!_models.contains(_selectedModel)) {
          _selectedModel = _models.first;
          await repository.saveSelectedModel(_selectedModel);
        }
      }

      if (_activeThreadId.isEmpty || !_threads.any((t) => t.id == _activeThreadId)) {
        _activeThreadId = _threads.isNotEmpty ? _threads.first.id : '';
        await repository.saveActiveThreadId(_activeThreadId);
      }

      if (_activeThreadId.isNotEmpty) {
        _messages = await repository.fetchMessages(_config, _activeThreadId);
      } else {
        _messages = const <ChatMessage>[];
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> refreshModels() async {
    if (!_config.isConfigured) return;
    try {
      final fetched = await repository.fetchModels(_config);
      if (fetched.isNotEmpty) {
        _models = fetched;
        if (!_models.contains(_selectedModel)) {
          _selectedModel = _models.first;
          await repository.saveSelectedModel(_selectedModel);
        }
        notifyListeners();
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> selectModel(String model) async {
    _selectedModel = model;
    await repository.saveSelectedModel(model);
    notifyListeners();
  }

  Future<void> toggleStructuredMode() async {
    _structuredMode = !_structuredMode;
    await repository.saveStructuredMode(_structuredMode);
    notifyListeners();
  }

  Future<void> selectThread(String threadId) async {
    _activeThreadId = threadId;
    await repository.saveActiveThreadId(threadId);
    _error = null;
    notifyListeners();
    if (!_config.isConfigured) return;
    try {
      _messages = await repository.fetchMessages(_config, threadId);
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> createNewThread() async {
    if (!_config.isConfigured) return;
    _error = null;
    try {
      final created = await repository.createThread(_config);
      _threads = await repository.fetchThreads(_config);
      _activeThreadId = created.id;
      await repository.saveActiveThreadId(_activeThreadId);
      _messages = const <ChatMessage>[];
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> deleteThread(String id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.deleteThread(_config, id);
      _threads = await repository.fetchThreads(_config);
      if (_activeThreadId == id) {
        _activeThreadId = _threads.isNotEmpty ? _threads.first.id : '';
        await repository.saveActiveThreadId(_activeThreadId);
        _messages = _activeThreadId.isNotEmpty
            ? await repository.fetchMessages(_config, _activeThreadId)
            : const <ChatMessage>[];
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  void addImageBytes(Uint8List bytes, {String mimeType = 'image/png'}) {
    if (bytes.isEmpty) return;
    if (_attachedImages.length >= maxImages) {
      _error = 'You can attach up to $maxImages images per message.';
      notifyListeners();
      return;
    }
    _attachedImages.add(AttachedImage(bytes: bytes, mimeType: mimeType));
    _error = null;
    notifyListeners();
  }

  void removeImageAt(int index) {
    if (index < 0 || index >= _attachedImages.length) return;
    _attachedImages.removeAt(index);
    notifyListeners();
  }

  Future<void> attachFileBytes(String filename, Uint8List bytes) async {
    if (!_config.isConfigured) {
      _error = 'Connect a Local Agent server in Settings before attaching files.';
      notifyListeners();
      return;
    }
    _error = null;
    try {
      final extracted = await repository.extractFile(_config, filename, bytes);
      if (extracted.trim().isEmpty) {
        _error = 'Could not extract readable text from $filename.';
      } else {
        _attachedFile = AttachedFile(name: filename, text: extracted);
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  void clearAttachedFile() {
    _attachedFile = null;
    notifyListeners();
  }

  void setAttachedUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      _attachedUrl = '';
    } else {
      _attachedUrl = trimmed.startsWith('http://') || trimmed.startsWith('https://')
          ? trimmed
          : 'https://$trimmed';
    }
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> toggleStop() async {
    if (!_config.isConfigured) return;
    try {
      _stopped = await repository.toggleStop(_config, currentlyStopped: _stopped);
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> send(String rawText) async {
    if (_sending) return false;
    if (!_config.isConfigured) {
      _error = 'Tap the settings icon to connect your Local Agent server first.';
      notifyListeners();
      return false;
    }

    final trimmed = rawText.trim();
    final hasImgs = _attachedImages.isNotEmpty;
    final hasFile = _attachedFile != null;
    final hasUrl = _attachedUrl.isNotEmpty;
    if (trimmed.isEmpty && !hasImgs && !hasFile && !hasUrl) return false;

    var prompt = trimmed;
    if (hasUrl) {
      prompt = prompt.isEmpty
          ? 'Browse and summarize this URL: $_attachedUrl'
          : 'Inspect this URL ($_attachedUrl) and answer: $prompt';
    }

    final savedImgs = List<AttachedImage>.from(_attachedImages);
    final savedFile = _attachedFile;
    final savedUrl = _attachedUrl;

    final imageUrls = savedImgs.map((e) => e.toDataUrl()).toList();
    final displayText = prompt.isNotEmpty
        ? prompt
        : (savedFile != null ? '[Attached file: ${savedFile.name}]' : '');

    _sending = true;
    _error = null;
    _attachedImages.clear();
    _attachedFile = null;
    _attachedUrl = '';

    try {
      var targetThread = _activeThreadId;
      if (targetThread.isEmpty) {
        final created = await repository.createThread(_config);
        targetThread = created.id;
        _activeThreadId = targetThread;
        await repository.saveActiveThreadId(targetThread);
      }

      _messages = <ChatMessage>[
        ..._messages,
        ChatMessage(role: 'user', content: displayText, images: imageUrls),
      ];
      notifyListeners();

      final reply = await repository.sendMessage(
        _config,
        threadId: targetThread,
        message: prompt,
        imageDataUrls: imageUrls,
        model: _selectedModel,
        structuredMode: _structuredMode,
        fileText: savedFile?.text,
        fileName: savedFile?.name,
      );

      _messages = <ChatMessage>[
        ..._messages,
        ChatMessage(
          role: 'assistant',
          content: reply.reply,
          toolCalls: reply.toolCalls,
          thinking: reply.thinking,
          pendingApproval: reply.pendingApproval,
        ),
      ];
      notifyListeners();

      // Sync canonical server messages + updated thread titles
      final synced = await repository.fetchMessages(_config, targetThread);
      if (synced.isNotEmpty) _messages = synced;
      _threads = await repository.fetchThreads(_config);
      return true;
    } catch (e) {
      // Restore attachments so user does not lose their work on error
      _attachedImages.addAll(savedImgs);
      _attachedFile = savedFile;
      _attachedUrl = savedUrl;
      _error = e.toString();
      return false;
    } finally {
      _sending = false;
      notifyListeners();
    }
  }
}
