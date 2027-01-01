import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../../data/models/chat_models.dart';
import '../../../../data/repositories/chat_repository.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../../data/services/tts_service.dart';

class ChatViewModel extends ChangeNotifier {
  ChatViewModel({
    required this.repository,
    AppUpdateService? updateService,
    TtsService? ttsService,
    this.autoCheckUpdates = false,
  })  : _updateService = updateService ?? AppUpdateService(),
        _ttsService = ttsService ?? TtsService();

  final ChatRepository repository;
  final AppUpdateService _updateService;
  final TtsService _ttsService;
  final bool autoCheckUpdates;

  static const int maxImages = 4;

  ServerConfig _config = const ServerConfig();
  ServerConfig get config => _config;

  List<ChatThread> _threads = const <ChatThread>[];
  List<ChatThread> get threads => _threads;

  String _activeThreadId = '';
  String get activeThreadId => _activeThreadId;

  List<ChatMessage> _messages = const <ChatMessage>[];
  List<ChatMessage> get messages => _messages;

  List<InboxItem> _inboxItems = const <InboxItem>[];
  List<InboxItem> get inboxItems => _inboxItems;

  int _unreadInboxCount = 0;
  int get unreadInboxCount => _unreadInboxCount;

  List<ScheduledTask> _schedules = const <ScheduledTask>[];
  List<ScheduledTask> get schedules => _schedules;

  bool _loadingProactive = false;
  bool get loadingProactive => _loadingProactive;

  final Set<int> _runningScheduleIds = <int>{};
  bool isScheduleRunning(int id) => _runningScheduleIds.contains(id);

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

  AppVersionInfo _installedVersion =
      const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
  AppVersionInfo get installedVersion => _installedVersion;

  AppReleaseInfo? _availableUpdate;
  AppReleaseInfo? get availableUpdate => _availableUpdate;

  UpdatePhase _updatePhase = UpdatePhase.idle;
  UpdatePhase get updatePhase => _updatePhase;

  double? _updateDownloadProgress;
  double? get updateDownloadProgress => _updateDownloadProgress;

  String? _updateMessage;
  String? get updateMessage => _updateMessage;

  bool _updateBannerDismissed = false;
  bool get updateBannerDismissed => _updateBannerDismissed;

  String? _downloadedApkPath;
  int? _downloadedApkBuild;

  bool get hasAvailableUpdate =>
      _availableUpdate != null && !_updateBannerDismissed;

  TtsStatus _ttsStatus = const TtsStatus();
  TtsStatus get ttsStatus => _ttsStatus;

  bool _readAloud = false;
  bool get readAloud => _readAloud;

  String _ttsVoice = '';
  String get ttsVoice => _ttsVoice;

  bool _speaking = false;
  bool get speaking => _speaking;

  String? _speakingMessageKey;
  String? get speakingMessageKey => _speakingMessageKey;

  List<UserMemory> _userMemories = const <UserMemory>[];
  List<UserMemory> get userMemories => _userMemories;

  MemoryStatus _memoryStatus = const MemoryStatus();
  MemoryStatus get memoryStatus => _memoryStatus;

  AgentProfile _agentProfile = const AgentProfile();
  AgentProfile get agentProfile => _agentProfile;

  bool _loadingMemory = false;
  bool get loadingMemory => _loadingMemory;

  List<CommunityMessage> _communityMessages = const <CommunityMessage>[];
  List<CommunityMessage> get communityMessages => _communityMessages;

  String _communityCurrentUser = '';
  String get communityCurrentUser => _communityCurrentUser;

  bool _communityIsOwner = false;
  bool get communityIsOwner => _communityIsOwner;

  bool _loadingCommunity = false;
  bool get loadingCommunity => _loadingCommunity;

  bool _sendingCommunity = false;
  bool get sendingCommunity => _sendingCommunity;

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
    _readAloud = await repository.loadReadAloud();
    _ttsVoice = await repository.loadTtsVoice();
    if (autoCheckUpdates) {
      try {
        _installedVersion = await _updateService.getInstalledVersion();
      } catch (_) {
        // Keep default version label if native query is unavailable.
      }
    }
    _initialized = true;
    notifyListeners();

    if (autoCheckUpdates) {
      unawaited(checkForUpdates(silent: true));
    }

    if (_config.isConfigured) {
      await refreshAll();
    }
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (_updatePhase == UpdatePhase.checking ||
        _updatePhase == UpdatePhase.downloading) {
      return;
    }
    if (!silent) {
      _updatePhase = UpdatePhase.checking;
      _updateMessage = null;
      notifyListeners();
    }
    try {
      _installedVersion = await _updateService.getInstalledVersion();
      final latest = await _updateService.fetchLatestRelease();
      if (latest.buildNumber > _installedVersion.buildNumber) {
        if (_downloadedApkBuild != latest.buildNumber) {
          _downloadedApkPath = null;
          _downloadedApkBuild = null;
        }
        _availableUpdate = latest;
        _updatePhase = UpdatePhase.available;
        _updateBannerDismissed = false;
        _updateMessage = latest.notes.isNotEmpty
            ? latest.notes
            : (latest.commit.isNotEmpty ? 'Commit ${latest.commit}' : null);
      } else {
        _availableUpdate = null;
        _downloadedApkPath = null;
        _downloadedApkBuild = null;
        _updatePhase = silent ? UpdatePhase.idle : UpdatePhase.upToDate;
        _updateMessage =
            silent ? null : 'You are on the latest build (${_installedVersion.displayLabel}).';
      }
    } catch (e) {
      if (silent) {
        _updatePhase = UpdatePhase.idle;
      } else {
        _updatePhase = UpdatePhase.error;
        _updateMessage = e.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      notifyListeners();
    }
  }

  Future<void> downloadAndInstallUpdate() async {
    final target = _availableUpdate;
    if (target == null || _updatePhase == UpdatePhase.downloading) return;

    try {
      String? apkPath =
          (_downloadedApkBuild == target.buildNumber) ? _downloadedApkPath : null;
      if (apkPath == null || !File(apkPath).existsSync()) {
        _updatePhase = UpdatePhase.downloading;
        _updateDownloadProgress = null;
        _updateMessage = 'Downloading ${target.displayLabel}…';
        notifyListeners();

        final updatesDir =
            _installedVersion.updatesDir ?? Directory.systemTemp.path;
        apkPath = await _updateService.downloadApk(
          target.apkUrl,
          updatesDir: updatesDir,
          onProgress: (p) {
            _updateDownloadProgress = p;
            notifyListeners();
          },
        );
        _downloadedApkPath = apkPath;
        _downloadedApkBuild = target.buildNumber;
      }

      _updatePhase = UpdatePhase.readyToInstall;
      _updateDownloadProgress = 1.0;
      notifyListeners();

      final status = await _updateService.installApk(apkPath);
      switch (status) {
        case InstallApkStatus.launched:
          _updatePhase = UpdatePhase.readyToInstall;
          _updateMessage = 'Confirm the update in Android installer.';
        case InstallApkStatus.permissionRequired:
          _updatePhase = UpdatePhase.permissionNeeded;
          _updateMessage =
              'Allow "Install unknown apps" for Local Agent, then tap Install.';
        case InstallApkStatus.unsupported:
          _updatePhase = UpdatePhase.readyToInstall;
          _updateMessage = 'Update downloaded to $apkPath.';
      }
    } catch (e) {
      _updatePhase = UpdatePhase.error;
      _updateMessage = e.toString().replaceFirst('Exception: ', '');
    } finally {
      notifyListeners();
    }
  }

  void dismissUpdateBanner() {
    _updateBannerDismissed = true;
    notifyListeners();
  }

  Future<void> toggleReadAloud() async {
    _readAloud = !_readAloud;
    await repository.saveReadAloud(_readAloud);
    if (!_readAloud) {
      await stopSpeaking();
    }
    notifyListeners();
  }

  Future<void> selectTtsVoice(String voice) async {
    _ttsVoice = voice.trim();
    await repository.saveTtsVoice(_ttsVoice);
    notifyListeners();
  }

  Future<void> speakMessage(String text, {String? messageKey}) async {
    if (_speaking &&
        messageKey != null &&
        _speakingMessageKey == messageKey) {
      await stopSpeaking();
      return;
    }
    final cleanCheck = stripMarkdownForSpeech(text);
    if (cleanCheck.isEmpty) return;
    _speaking = true;
    _speakingMessageKey = messageKey;
    notifyListeners();
    try {
      await _ttsService.speakText(
        _config,
        text,
        status: _ttsStatus,
        voice: _ttsVoice.isNotEmpty ? _ttsVoice : _ttsStatus.voice,
      );
    } finally {
      if (_speakingMessageKey == messageKey) {
        _speaking = false;
        _speakingMessageKey = null;
        notifyListeners();
      }
    }
  }

  Future<void> stopSpeaking() async {
    _speaking = false;
    _speakingMessageKey = null;
    notifyListeners();
    await _ttsService.stop();
  }

  Future<void> refreshMemoryPanel({bool surfaceErrors = false}) async {
    if (!_config.isConfigured) return;
    _loadingMemory = true;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        repository.fetchUserMemories(_config),
        repository.fetchMemoryStatus(_config).catchError((_) => const MemoryStatus()),
        repository.fetchAgentProfile(_config).catchError((_) => const AgentProfile()),
      ]);
      _userMemories = results[0] as List<UserMemory>;
      _memoryStatus = results[1] as MemoryStatus;
      _agentProfile = results[2] as AgentProfile;
    } catch (e) {
      if (surfaceErrors) _error = e.toString();
    } finally {
      _loadingMemory = false;
      notifyListeners();
    }
  }

  Future<bool> saveUserMemory({
    required String content,
    String category = 'general',
  }) async {
    if (!_config.isConfigured) return false;
    try {
      final saved = await repository.saveUserMemory(
        _config,
        content: content,
        category: category,
      );
      _userMemories = <UserMemory>[
        saved,
        ..._userMemories.where((m) => m.id != saved.id),
      ];
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> deleteUserMemory(int id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.deleteUserMemory(_config, id);
      _userMemories = _userMemories.where((m) => m.id != id).toList();
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<int?> consolidateMemories() async {
    if (!_config.isConfigured) return null;
    try {
      final removed = await repository.consolidateMemories(_config);
      _userMemories = await repository.fetchUserMemories(_config);
      _memoryStatus = await repository
          .fetchMemoryStatus(_config)
          .catchError((_) => _memoryStatus);
      return removed;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      notifyListeners();
    }
  }

  Future<int?> reindexMemories() async {
    if (!_config.isConfigured) return null;
    try {
      final computed = await repository.reindexMemories(_config);
      _memoryStatus = await repository
          .fetchMemoryStatus(_config)
          .catchError((_) => _memoryStatus);
      return computed;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      notifyListeners();
    }
  }

  Future<bool> saveAgentProfile(AgentProfile profile) async {
    if (!_config.isConfigured) return false;
    try {
      _agentProfile = await repository.saveAgentProfile(_config, profile);
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> refreshCommunity({bool silent = false}) async {
    if (!_config.isConfigured) return;
    if (!silent) {
      _loadingCommunity = true;
      notifyListeners();
    }
    try {
      final feed = await repository.fetchCommunityMessages(_config);
      _communityMessages = feed.messages;
      _communityCurrentUser = feed.currentUser;
      _communityIsOwner = feed.isOwner;
    } catch (e) {
      if (!silent) _error = e.toString();
    } finally {
      if (!silent) {
        _loadingCommunity = false;
      }
      notifyListeners();
    }
  }

  Future<bool> postCommunityMessage(
    String content, {
    int? replyToId,
  }) async {
    if (!_config.isConfigured || _sendingCommunity) return false;
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    _sendingCommunity = true;
    notifyListeners();
    try {
      await repository.postCommunityMessage(
        _config,
        content: trimmed,
        replyToId: replyToId,
      );
      final feed = await repository.fetchCommunityMessages(_config);
      _communityMessages = feed.messages;
      _communityCurrentUser = feed.currentUser;
      _communityIsOwner = feed.isOwner;
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _sendingCommunity = false;
      notifyListeners();
    }
  }

  Future<void> deleteCommunityMessage(int id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.deleteCommunityMessage(_config, id);
      _communityMessages = _communityMessages.where((m) => m.id != id).toList();
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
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
        repository.fetchInbox(_config).catchError((_) => const InboxResponse()),
        repository.fetchSchedules(_config).catchError((_) => const <ScheduledTask>[]),
        _ttsService.fetchStatus(_config).catchError((_) => const TtsStatus()),
      ]);
      _threads = results[0] as List<ChatThread>;
      final fetchedModels = results[1] as List<String>;
      _mentions = results[2] as MentionsBundle;
      final inboxResp = results[3] as InboxResponse;
      _inboxItems = inboxResp.items;
      _unreadInboxCount = inboxResp.unreadCount;
      _schedules = results[4] as List<ScheduledTask>;
      _ttsStatus = results[5] as TtsStatus;
      if (_ttsVoice.isEmpty || !_ttsStatus.voices.contains(_ttsVoice)) {
        _ttsVoice = _ttsStatus.voice;
      }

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

  Future<void> refreshProactive({bool surfaceErrors = false}) async {
    if (!_config.isConfigured) return;
    _loadingProactive = true;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        repository.fetchInbox(_config),
        repository.fetchSchedules(_config),
      ]);
      final inboxResp = results[0] as InboxResponse;
      _inboxItems = inboxResp.items;
      _unreadInboxCount = inboxResp.unreadCount;
      _schedules = results[1] as List<ScheduledTask>;
    } catch (e) {
      if (surfaceErrors) _error = e.toString();
    } finally {
      _loadingProactive = false;
      notifyListeners();
    }
  }

  Future<void> markInboxItemRead(int id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.markInboxRead(_config, id);
      final inboxResp = await repository.fetchInbox(_config);
      _inboxItems = inboxResp.items;
      _unreadInboxCount = inboxResp.unreadCount;
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> markAllInboxItemsRead() async {
    if (!_config.isConfigured) return;
    try {
      await repository.markAllInboxRead(_config);
      final inboxResp = await repository.fetchInbox(_config);
      _inboxItems = inboxResp.items;
      _unreadInboxCount = inboxResp.unreadCount;
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> deleteInboxItem(int id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.deleteInboxItem(_config, id);
      final inboxResp = await repository.fetchInbox(_config);
      _inboxItems = inboxResp.items;
      _unreadInboxCount = inboxResp.unreadCount;
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<bool> discussInboxItem(InboxItem item) async {
    if (!item.read && _config.isConfigured) {
      repository.markInboxRead(_config, item.id).then((_) async {
        final inboxResp = await repository.fetchInbox(_config);
        _inboxItems = inboxResp.items;
        _unreadInboxCount = inboxResp.unreadCount;
        notifyListeners();
      }).catchError((_) {});
    }
    final snippet =
        item.body.length > 800 ? item.body.substring(0, 800) : item.body;
    final prompt =
        'Regarding this proactive update ("${item.title}"):\n\n$snippet\n\nLet\'s discuss what to do next.';
    return send(prompt);
  }

  Future<bool> createSchedule({
    required String name,
    required String kind,
    required int intervalMinutes,
    required bool oneShot,
    required String prompt,
  }) async {
    if (!_config.isConfigured) return false;
    final safeInterval = intervalMinutes < 1 ? 1 : intervalMinutes;
    try {
      await repository.createSchedule(
        _config,
        name: name,
        kind: kind,
        intervalMinutes: safeInterval,
        delayMinutes: oneShot ? safeInterval : null,
        oneShot: oneShot,
        prompt: prompt,
      );
      _schedules = await repository.fetchSchedules(_config);
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<void> toggleSchedule(int id, bool enabled) async {
    if (!_config.isConfigured) return;
    try {
      await repository.updateSchedule(_config, id, enabled: enabled);
      _schedules = await repository.fetchSchedules(_config);
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<void> deleteSchedule(int id) async {
    if (!_config.isConfigured) return;
    try {
      await repository.deleteSchedule(_config, id);
      _schedules = await repository.fetchSchedules(_config);
    } catch (e) {
      _error = e.toString();
    } finally {
      notifyListeners();
    }
  }

  Future<ScheduleRunResult?> runScheduleNow(int id) async {
    if (!_config.isConfigured || _runningScheduleIds.contains(id)) return null;
    _runningScheduleIds.add(id);
    notifyListeners();
    try {
      final result = await repository.runScheduleNow(_config, id);
      return result;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      _runningScheduleIds.remove(id);
      try {
        final results = await Future.wait<dynamic>(<Future<dynamic>>[
          repository.fetchInbox(_config),
          repository.fetchSchedules(_config),
        ]);
        final inboxResp = results[0] as InboxResponse;
        _inboxItems = inboxResp.items;
        _unreadInboxCount = inboxResp.unreadCount;
        _schedules = results[1] as List<ScheduledTask>;
      } catch (_) {
        // Keep previous proactive snapshot if refresh fails
      }
      notifyListeners();
    }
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

  void _applyStreamEvent(String streamMsgId, ChatStreamEvent evt) {
    final idx = _messages.indexWhere((m) => m.id == streamMsgId);
    if (idx == -1) return;
    final current = _messages[idx];
    ChatMessage next = current;

    switch (evt.type) {
      case 'snapshot':
        next = current.copyWith(
          streaming: true,
          content: evt.content ?? current.content,
          thinking: evt.thinking ?? current.thinking,
          toolCalls: evt.toolCalls ?? current.toolCalls,
          pendingApproval: evt.pendingApproval ?? current.pendingApproval,
          awaitingUserInput: evt.awaitingUserInput ?? current.awaitingUserInput,
          plan: evt.plan ?? current.plan,
          statusText: evt.text ?? '',
        );
      case 'plan_updated':
        if (evt.plan != null) {
          next = current.copyWith(plan: evt.plan);
        }
      case 'thinking':
        if (evt.delta != null) {
          next = current.copyWith(thinking: '${current.thinking}${evt.delta!}');
        }
      case 'content':
        if (evt.delta != null) {
          next = current.copyWith(
            content: '${current.content}${evt.delta!}',
            statusText: '',
          );
        }
      case 'status':
        next = current.copyWith(
          statusText: evt.text ?? '',
          toolCalls: evt.toolCall != null
              ? _upsertToolCall(current.toolCalls, evt.toolCall!)
              : current.toolCalls,
        );
      case 'tool_result':
        next = current.copyWith(
          statusText: '',
          toolCalls: evt.toolCall != null
              ? _upsertToolCall(current.toolCalls, evt.toolCall!)
              : current.toolCalls,
        );
      case 'user_input_required':
        final tools = evt.toolCalls ??
            (evt.toolCall != null
                ? _upsertToolCall(current.toolCalls, evt.toolCall!)
                : current.toolCalls);
        next = current.copyWith(
          statusText: '',
          awaitingUserInput: true,
          toolCalls: tools,
        );
      case 'approval_required':
        final tools = evt.toolCalls ??
            (evt.toolCall != null
                ? _upsertToolCall(current.toolCalls, evt.toolCall!)
                : current.toolCalls);
        next = current.copyWith(
          statusText: '',
          pendingApproval: true,
          toolCalls: tools,
        );
      case 'error':
        if (evt.error != null && evt.error!.isNotEmpty) {
          next = current.copyWith(
            statusText: '',
            content: '${current.content}\nError: ${evt.error}',
          );
        }
      case 'cancelled':
        final cleanedTools = current.toolCalls
            .map((tc) => tc.status == 'running'
                ? ToolCallItem(
                    id: tc.id,
                    name: tc.name,
                    status: 'cancelled',
                    args: tc.args,
                    result: tc.result,
                    pendingApproval: tc.pendingApproval,
                    needsUserInput: tc.needsUserInput,
                    question: tc.question,
                    options: tc.options,
                    reason: tc.reason,
                    command: tc.command,
                  )
                : tc)
            .toList();
        next = current.copyWith(
          streaming: false,
          statusText: '',
          content: (evt.reply != null && evt.reply!.isNotEmpty)
              ? evt.reply!
              : (current.content.isNotEmpty
                  ? current.content
                  : 'Generation stopped by user.'),
          thinking: (evt.thinking != null && evt.thinking!.isNotEmpty)
              ? evt.thinking!
              : current.thinking,
          toolCalls: evt.toolCalls ?? cleanedTools,
        );
      case 'done':
        next = current.copyWith(
          streaming: false,
          statusText: '',
          content: (evt.reply != null && evt.reply!.isNotEmpty)
              ? evt.reply!
              : current.content,
          thinking: (evt.thinking != null && evt.thinking!.isNotEmpty)
              ? evt.thinking!
              : current.thinking,
          toolCalls: evt.toolCalls ?? current.toolCalls,
          pendingApproval: evt.pendingApproval ?? current.pendingApproval,
          awaitingUserInput: evt.awaitingUserInput ?? current.awaitingUserInput,
          plan: evt.plan ?? current.plan,
          telemetry: evt.telemetry ?? current.telemetry,
        );
      default:
        return;
    }

    final updated = List<ChatMessage>.from(_messages);
    updated[idx] = next;
    _messages = updated;
    notifyListeners();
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

    final streamMsgId = 'stream-${DateTime.now().microsecondsSinceEpoch}';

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
        ChatMessage(
          id: streamMsgId,
          role: 'assistant',
          content: '',
          streaming: true,
        ),
      ];
      notifyListeners();

      final reply = await repository.streamMessage(
        _config,
        threadId: targetThread,
        message: prompt,
        imageDataUrls: imageUrls,
        model: _selectedModel,
        structuredMode: _structuredMode,
        fileText: savedFile?.text,
        fileName: savedFile?.name,
        onEvent: (evt) => _applyStreamEvent(streamMsgId, evt),
      );

      final idx = _messages.indexWhere((m) => m.id == streamMsgId);
      if (idx != -1) {
        final current = _messages[idx];
        final updated = List<ChatMessage>.from(_messages);
        updated[idx] = current.copyWith(
          streaming: false,
          statusText: '',
          content: reply.reply.isNotEmpty ? reply.reply : current.content,
          toolCalls:
              reply.toolCalls.isNotEmpty ? reply.toolCalls : current.toolCalls,
          thinking:
              reply.thinking.isNotEmpty ? reply.thinking : current.thinking,
          pendingApproval: reply.pendingApproval || current.pendingApproval,
          awaitingUserInput:
              reply.awaitingUserInput || current.awaitingUserInput,
          plan: reply.plan ?? current.plan,
          telemetry: reply.telemetry ?? current.telemetry,
        );
        _messages = updated;
      } else {
        _messages = <ChatMessage>[
          ..._messages,
          ChatMessage(
            role: 'assistant',
            content: reply.reply,
            toolCalls: reply.toolCalls,
            thinking: reply.thinking,
            pendingApproval: reply.pendingApproval,
            awaitingUserInput: reply.awaitingUserInput,
            plan: reply.plan,
            telemetry: reply.telemetry,
          ),
        ];
      }
      notifyListeners();

      // Sync canonical server messages + updated thread titles
      final synced = await repository.fetchMessages(_config, targetThread);
      if (synced.isNotEmpty) {
        final lastIdx = synced.lastIndexWhere((m) => m.role == 'assistant');
        if (lastIdx != -1) {
          final last = synced[lastIdx];
          if ((last.telemetry == null && reply.telemetry != null) ||
              (last.plan == null && reply.plan != null)) {
            final merged = List<ChatMessage>.from(synced);
            merged[lastIdx] = last.copyWith(
              telemetry: last.telemetry ?? reply.telemetry,
              plan: last.plan ?? reply.plan,
            );
            _messages = merged;
          } else {
            _messages = synced;
          }
        } else {
          _messages = synced;
        }
      }
      _threads = await repository.fetchThreads(_config);
      if (_readAloud && !reply.cancelled && reply.reply.trim().isNotEmpty) {
        unawaited(speakMessage(reply.reply, messageKey: 'auto-$streamMsgId'));
      }
      return true;
    } catch (e) {
      // Drop empty streaming placeholder on error and restore attachments
      final idx = _messages.indexWhere((m) => m.id == streamMsgId);
      if (idx != -1) {
        final placeholder = _messages[idx];
        if (placeholder.content.isEmpty &&
            placeholder.plan == null &&
            placeholder.toolCalls.isEmpty) {
          _messages = <ChatMessage>[
            ..._messages.sublist(0, idx),
            ..._messages.sublist(idx + 1),
          ];
        } else {
          final updated = List<ChatMessage>.from(_messages);
          updated[idx] = placeholder.copyWith(streaming: false, statusText: '');
          _messages = updated;
        }
      }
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
