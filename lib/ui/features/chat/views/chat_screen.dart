import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../../data/models/chat_models.dart';
import '../../../../data/services/app_update_service.dart';
import '../../../core/theme.dart';
import '../../community/views/community_drawer.dart';
import '../../memory/views/memory_drawer.dart';
import '../../proactive/views/proactive_drawer.dart';
import '../../settings/views/server_setup_sheet.dart';
import '../view_models/chat_view_model.dart';
import 'composer_bar.dart';

enum _EndDrawerKind { proactive, memory, community }

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollCtrl = ScrollController();
  String _lastScrollSignature = '';
  _EndDrawerKind _endDrawerKind = _EndDrawerKind.proactive;

  void _openEndDrawer(_EndDrawerKind kind) {
    setState(() => _endDrawerKind = kind);
    switch (kind) {
      case _EndDrawerKind.proactive:
        widget.viewModel.refreshProactive(surfaceErrors: true);
      case _EndDrawerKind.memory:
        widget.viewModel.refreshMemoryPanel(surfaceErrors: true);
      case _EndDrawerKind.community:
        widget.viewModel.refreshCommunity(silent: false);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scaffoldKey.currentState?.openEndDrawer();
    });
  }

  Future<void> _openVoiceSheet() async {
    final vm = widget.viewModel;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: vm,
        builder: (ctx, _) {
          final currentVoice =
              vm.ttsVoice.isNotEmpty ? vm.ttsVoice : vm.ttsStatus.voice;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.record_voice_over_outlined,
                        color: RigPilotColors.accentGreen,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Voice (${vm.ttsStatus.engine})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Switch(
                        value: vm.readAloud,
                        onChanged: (_) => vm.toggleReadAloud(),
                      ),
                    ],
                  ),
                  const Divider(height: 16, color: RigPilotColors.border),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: <Widget>[
                        for (final v in vm.ttsStatus.voices)
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            title: Text(v),
                            trailing: v == currentVoice
                                ? const Icon(
                                    Icons.check_circle,
                                    color: RigPilotColors.accentGreen,
                                  )
                                : null,
                            onTap: () {
                              vm.selectTtsVoice(v);
                              Navigator.of(ctx).pop();
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onVmUpdate);
  }

  void _onVmUpdate() {
    if (!mounted) return;
    final vm = widget.viewModel;
    final last = vm.messages.isNotEmpty ? vm.messages.last : null;
    final sig =
        '${vm.activeThreadId}|${vm.messages.length}|${last?.content.length ?? 0}|${last?.toolCalls.length ?? 0}|${last?.plan?.steps.length ?? 0}|${last?.plan?.doneCount ?? 0}|${vm.sending}';
    if (sig == _lastScrollSignature) return;
    _lastScrollSignature = sig;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onVmUpdate);
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ServerSetupSheet(
        initialConfig: widget.viewModel.config,
        onTest: widget.viewModel.testServerConfig,
        onSave: widget.viewModel.updateServerConfig,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        return Scaffold(
          key: _scaffoldKey,
          appBar: AppBar(
            title: Text(
              vm.activeThreadTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            actions: <Widget>[
              IconButton(
                tooltip: 'Auto Read Aloud (${vm.ttsStatus.engine})',
                icon: Icon(
                  vm.readAloud
                      ? Icons.volume_up_outlined
                      : Icons.volume_off_outlined,
                  color: vm.readAloud ? RigPilotColors.accentGreen : null,
                ),
                onPressed: vm.toggleReadAloud,
              ),
              IconButton(
                tooltip: 'Proactive Feed & Schedules',
                icon: Badge(
                  isLabelVisible: vm.unreadInboxCount > 0,
                  backgroundColor: const Color(0xFF06B6D4),
                  textColor: Colors.black,
                  label: Text(
                    vm.unreadInboxCount > 9 ? '9+' : '${vm.unreadInboxCount}',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Icon(Icons.notifications_outlined),
                ),
                onPressed: () => _openEndDrawer(_EndDrawerKind.proactive),
              ),
              IconButton(
                tooltip: 'Server connection settings',
                icon: Icon(
                  Icons.dns_outlined,
                  color: vm.config.isConfigured ? RigPilotColors.accentGreen : RigPilotColors.accentAmber,
                ),
                onPressed: _openSettings,
              ),
              IconButton(
                tooltip: 'New chat',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: vm.config.isConfigured ? vm.createNewThread : _openSettings,
              ),
            ],
          ),
          endDrawer: switch (_endDrawerKind) {
            _EndDrawerKind.proactive => ProactiveDrawer(viewModel: vm),
            _EndDrawerKind.memory => MemoryDrawer(viewModel: vm),
            _EndDrawerKind.community => CommunityDrawer(viewModel: vm),
          },
          drawer: Drawer(
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                    child: Row(
                      children: <Widget>[
                        const Icon(Icons.rocket_launch_outlined, color: RigPilotColors.accentBlue, size: 22),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Local Agent',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          tooltip: 'New chat',
                          icon: const Icon(Icons.add),
                          onPressed: () {
                            Navigator.of(context).pop();
                            vm.createNewThread();
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: RigPilotColors.border),
                  Expanded(
                    child: vm.threads.isEmpty
                        ? const Center(
                            child: Text(
                              'No threads yet',
                              style: TextStyle(color: RigPilotColors.textMuted),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: vm.threads.length,
                            itemBuilder: (_, idx) {
                              final t = vm.threads[idx];
                              final selected = t.id == vm.activeThreadId;
                              return ListTile(
                                selected: selected,
                                selectedTileColor: RigPilotColors.accentBlue.withValues(alpha: 0.16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                title: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 18, color: RigPilotColors.textMuted),
                                  onPressed: () => vm.deleteThread(t.id),
                                ),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  vm.selectThread(t.id);
                                },
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1, color: RigPilotColors.border),
                  ListTile(
                    leading: const Icon(
                      Icons.psychology_outlined,
                      color: Color(0xFFA78BFA),
                    ),
                    title: const Text('Memory & Identity'),
                    onTap: () {
                      Navigator.of(context).pop();
                      _openEndDrawer(_EndDrawerKind.memory);
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.groups_outlined,
                      color: RigPilotColors.accentGreen,
                    ),
                    title: const Text('Community Board'),
                    onTap: () {
                      Navigator.of(context).pop();
                      _openEndDrawer(_EndDrawerKind.community);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.record_voice_over_outlined),
                    title: Text(
                      'Voice (${vm.ttsVoice.isNotEmpty ? vm.ttsVoice : vm.ttsStatus.voice} · ${vm.ttsStatus.engine})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      vm.readAloud ? 'Auto Read Aloud: ON' : 'Auto Read Aloud: OFF',
                      style: const TextStyle(
                        fontSize: 11,
                        color: RigPilotColors.textMuted,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      _openVoiceSheet();
                    },
                  ),
                  const Divider(height: 1, color: RigPilotColors.border),
                  ListTile(
                    leading: const Icon(Icons.system_update_outlined),
                    title: const Text('App Updates'),
                    subtitle: Text(
                      _updateSubtitle(vm),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: vm.availableUpdate != null
                            ? const Color(0xFF67E8F9)
                            : RigPilotColors.textMuted,
                      ),
                    ),
                    trailing: vm.updatePhase == UpdatePhase.checking ||
                            vm.updatePhase == UpdatePhase.downloading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onTap: () {
                      Navigator.of(context).pop();
                      if (vm.availableUpdate != null) {
                        vm.downloadAndInstallUpdate();
                      } else {
                        vm.checkForUpdates(silent: false);
                      }
                    },
                  ),
                  const Divider(height: 1, color: RigPilotColors.border),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Server Connection'),
                    subtitle: Text(
                      vm.config.isConfigured ? vm.config.normalizedBaseUrl : 'Not connected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: RigPilotColors.textMuted),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      _openSettings();
                    },
                  ),
                ],
              ),
            ),
          ),
          body: Column(
            children: <Widget>[
              if (vm.hasAvailableUpdate)
                _UpdateBanner(
                  release: vm.availableUpdate!,
                  phase: vm.updatePhase,
                  progress: vm.updateDownloadProgress,
                  message: vm.updateMessage,
                  onAction: vm.downloadAndInstallUpdate,
                  onDismiss: vm.dismissUpdateBanner,
                ),
              if (vm.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Material(
                    color: RigPilotColors.accentRed.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.error_outline, size: 18, color: RigPilotColors.accentRed),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              vm.error!,
                              style: const TextStyle(fontSize: 12, color: Color(0xFFFCA5A5)),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: vm.clearError,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              Expanded(
                child: !vm.config.isConfigured
                    ? _UnconfiguredEmptyState(onConnect: _openSettings)
                    : vm.messages.isEmpty
                        ? _ReadyEmptyState(model: vm.selectedModel)
                        : ListView.builder(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                            itemCount: vm.messages.length +
                                (vm.sending && !vm.messages.any((m) => m.streaming)
                                    ? 1
                                    : 0),
                            itemBuilder: (_, idx) {
                              if (idx == vm.messages.length) {
                                return const _GeneratingCard();
                              }
                              final msg = vm.messages[idx];
                              final isLastAssistant = msg.role == 'assistant' &&
                                  idx == vm.messages.length - 1;
                              final msgKey = msg.id ?? 'msg-$idx';
                              final isSpeakingThis = vm.speaking &&
                                  vm.speakingMessageKey == msgKey;
                              return _MessageBubble(
                                message: msg,
                                serverConfig: vm.config,
                                isLastAssistant: isLastAssistant,
                                sending: vm.sending,
                                isSpeaking: isSpeakingThis,
                                onSpeak: () => vm.speakMessage(
                                  msg.content,
                                  messageKey: msgKey,
                                ),
                                onQuickReply: (text) => vm.send(text),
                                onApprove: () => vm.send('Approve'),
                                onReject: () => vm.send('Reject'),
                              );
                            },
                          ),
              ),

              ComposerBar(viewModel: vm),
            ],
          ),
        );
      },
    );
  }
}

String _updateSubtitle(ChatViewModel vm) {
  switch (vm.updatePhase) {
    case UpdatePhase.checking:
      return 'Checking for updates…';
    case UpdatePhase.downloading:
      final p = vm.updateDownloadProgress;
      if (p != null) {
        return 'Downloading ${(p * 100).round()}%…';
      }
      return 'Downloading update…';
    case UpdatePhase.upToDate:
      return 'Up to date (${vm.installedVersion.displayLabel})';
    case UpdatePhase.available:
    case UpdatePhase.readyToInstall:
    case UpdatePhase.permissionNeeded:
      final rel = vm.availableUpdate;
      if (rel != null) return 'Update available: ${rel.displayLabel}';
      return vm.installedVersion.displayLabel;
    case UpdatePhase.error:
      return vm.updateMessage ?? 'Update check failed';
    case UpdatePhase.idle:
      return vm.installedVersion.displayLabel;
  }
}

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.release,
    required this.phase,
    required this.progress,
    required this.message,
    required this.onAction,
    required this.onDismiss,
  });

  final AppReleaseInfo release;
  final UpdatePhase phase;
  final double? progress;
  final String? message;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDownloading = phase == UpdatePhase.downloading;
    final buttonLabel = switch (phase) {
      UpdatePhase.readyToInstall || UpdatePhase.permissionNeeded => 'Install',
      UpdatePhase.error => 'Retry',
      _ => 'Update',
    };
    final pct = progress != null ? ' ${(progress! * 100).round()}%' : '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Material(
        color: const Color(0xFF0E7490).withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF06B6D4).withValues(alpha: 0.38),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.system_update_outlined,
                    size: 18,
                    color: Color(0xFF67E8F9),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          isDownloading
                              ? 'Downloading ${release.displayLabel}$pct'
                              : 'Update available: ${release.displayLabel}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFCFFAFE),
                          ),
                        ),
                        if (message != null && message!.trim().isNotEmpty)
                          Text(
                            message!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: RigPilotColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (!isDownloading)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0891B2),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: onAction,
                      child: Text(buttonLabel, style: const TextStyle(fontSize: 12)),
                    ),
                  IconButton(
                    tooltip: 'Dismiss update banner',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: onDismiss,
                  ),
                ],
              ),
              if (isDownloading) ...<Widget>[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: Colors.white12,
                    color: const Color(0xFF22D3EE),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UnconfiguredEmptyState extends StatelessWidget {
  const _UnconfiguredEmptyState({required this.onConnect});

  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: RigPilotColors.accentBlue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.rocket_launch_outlined, size: 32, color: RigPilotColors.accentBlue),
            ),
            const SizedBox(height: 18),
            const Text(
              'Welcome to Local Agent',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your home GPU & PC agent, in your pocket.\nConnect your Local Agent server to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(color: RigPilotColors.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: RigPilotColors.accentBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: onConnect,
              icon: const Icon(Icons.link),
              label: const Text('Connect Local Agent'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadyEmptyState extends StatelessWidget {
  const _ReadyEmptyState({required this.model});

  final String model;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.auto_awesome, size: 34, color: RigPilotColors.accentBlue),
            const SizedBox(height: 12),
            Text(
              'Ready on ${formatModelLabel(model)}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Paste screenshots straight from Gboard, attach files, or tap + for agent actions.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: RigPilotColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _GeneratingCard extends StatelessWidget {
  const _GeneratingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RigPilotColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RigPilotColors.border),
      ),
      child: const Row(
        children: <Widget>[
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: RigPilotColors.accentBlue),
          ),
          SizedBox(width: 12),
          Text('Generating response…', style: TextStyle(color: RigPilotColors.textSecondary)),
        ],
      ),
    );
  }
}

class _PlanChecklistCard extends StatelessWidget {
  const _PlanChecklistCard({required this.plan});

  final ExecutionPlan plan;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF312E81).withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.checklist_rounded,
                size: 16,
                color: Color(0xFF818CF8),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  plan.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFC7D2FE),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${plan.doneCount}/${plan.steps.length} done',
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: Color(0xFFA5B4FC),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final step in plan.steps)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: <Widget>[
                  _stepIcon(step.status),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      step.title,
                      style: TextStyle(
                        fontSize: 12,
                        color: step.status == 'done'
                            ? RigPilotColors.textSecondary
                            : RigPilotColors.textPrimary,
                        decoration: step.status == 'done'
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepIcon(String status) {
    switch (status) {
      case 'done':
        return const Icon(
          Icons.check_circle_outline,
          size: 14,
          color: RigPilotColors.accentGreen,
        );
      case 'in_progress':
        return Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF22D3EE),
          ),
        );
      case 'blocked':
        return const Icon(
          Icons.error_outline,
          size: 14,
          color: RigPilotColors.accentAmber,
        );
      default:
        return Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: RigPilotColors.textMuted),
          ),
        );
    }
  }
}

class _AskUserCard extends StatelessWidget {
  const _AskUserCard({
    required this.toolCall,
    required this.isLastAssistant,
    required this.sending,
    required this.onQuickReply,
  });

  final ToolCallItem toolCall;
  final bool isLastAssistant;
  final bool sending;
  final ValueChanged<String> onQuickReply;

  @override
  Widget build(BuildContext context) {
    final question = toolCall.question.isNotEmpty
        ? toolCall.question
        : 'Could you clarify how you would like to proceed?';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF164E63).withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF06B6D4).withValues(alpha: 0.38),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.help_outline, size: 15, color: Color(0xFF67E8F9)),
              SizedBox(width: 6),
              Text(
                'CLARIFICATION NEEDED',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: Color(0xFF67E8F9),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            question,
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: RigPilotColors.textPrimary,
            ),
          ),
          if (isLastAssistant && toolCall.options.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final opt in toolCall.options)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFCFFAFE),
                      backgroundColor:
                          const Color(0xFF06B6D4).withValues(alpha: 0.14),
                      side: BorderSide(
                        color: const Color(0xFF06B6D4).withValues(alpha: 0.45),
                      ),
                      shape: const StadiumBorder(),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                    onPressed: sending ? null : () => onQuickReply(opt),
                    child: Text(opt, style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

final RegExp _kMarkdownImageRe =
    RegExp(r'!\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)');
final RegExp _kArtifactPathRe = RegExp(r'''/api/artifacts/[^\s)\]"'`<>]*''');
final RegExp _kValidArtifactImageRe = RegExp(
  r'''^/api/artifacts/[^\s{}\[\]()<>`"'/]+\.(?:png|jpe?g|webp|gif)$''',
  caseSensitive: false,
);

bool isValidArtifactImagePath(String path) =>
    _kValidArtifactImageRe.hasMatch(path);

String _cleanArtifactPath(String raw) {
  var cleaned = raw.trim();
  while (cleaned.isNotEmpty &&
      (cleaned.endsWith('.') ||
          cleaned.endsWith(',') ||
          cleaned.endsWith(';') ||
          cleaned.endsWith(':') ||
          cleaned.endsWith('!') ||
          cleaned.endsWith('?'))) {
    cleaned = cleaned.substring(0, cleaned.length - 1);
  }
  return cleaned;
}

String resolveServerImageUrl(String rawUrl, ServerConfig config) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty || trimmed.startsWith('data:')) return trimmed;
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final base = config.normalizedBaseUrl;
  if (base.isEmpty) return trimmed;
  return trimmed.startsWith('/') ? '$base$trimmed' : '$base/$trimmed';
}

int _effectivePort(Uri uri) {
  if (uri.hasPort) return uri.port;
  return uri.scheme.toLowerCase() == 'https' ? 443 : 80;
}

Map<String, String>? resolveImageHeaders(
  String resolvedUrl,
  ServerConfig config,
) {
  if (!config.isConfigured) return null;
  final target = Uri.tryParse(resolvedUrl);
  final base = Uri.tryParse(config.normalizedBaseUrl);
  if (target == null || base == null) return null;
  final tScheme = target.scheme.toLowerCase();
  final bScheme = base.scheme.toLowerCase();
  if ((tScheme != 'http' && tScheme != 'https') || tScheme != bScheme) {
    return null;
  }
  if (target.host.toLowerCase() != base.host.toLowerCase() ||
      _effectivePort(target) != _effectivePort(base)) {
    return null;
  }
  final headers = config.authHeaders();
  return headers.isEmpty ? null : headers;
}

Uint8List? _decodeDataUrl(String dataUrl) {
  final idx = dataUrl.indexOf('base64,');
  if (idx == -1) return null;
  try {
    return base64Decode(dataUrl.substring(idx + 7));
  } catch (_) {
    return null;
  }
}

List<String> extractStandaloneArtifactUrls(ChatMessage message) {
  final alreadyInMarkdown = <String>{};
  for (final match in _kMarkdownImageRe.allMatches(message.content)) {
    final dest = (match.group(1) ?? '').trim();
    if (dest.isEmpty) continue;
    alreadyInMarkdown.add(dest);
    final artMatch = _kArtifactPathRe.firstMatch(dest);
    if (artMatch != null) {
      alreadyInMarkdown.add(_cleanArtifactPath(artMatch.group(0)!));
    }
  }

  final found = <String>[];
  final seen = <String>{};

  void scanText(String text) {
    if (!text.contains('/api/artifacts/')) return;
    for (final match in _kArtifactPathRe.allMatches(text)) {
      final path = _cleanArtifactPath(match.group(0)!);
      if (path.isEmpty ||
          !isValidArtifactImagePath(path) ||
          alreadyInMarkdown.contains(path) ||
          !seen.add(path)) {
        continue;
      }
      found.add(path);
    }
  }

  scanText(message.content);
  if (message.role == 'assistant') {
    for (final tc in message.toolCalls) {
      scanText(tc.result);
    }
  }
  return found;
}

void _showFullscreenImage(
  BuildContext context, {
  required Widget image,
  String? caption,
}) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.94),
    useSafeArea: false,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 5.0,
              child: Center(child: image),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                color: Colors.black.withValues(alpha: 0.55),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          caption ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close image viewer',
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _InlineNetworkImage extends StatelessWidget {
  const _InlineNetworkImage({
    required this.rawUrl,
    required this.serverConfig,
    this.alt,
    this.maxHeight = 260,
  });

  final String rawUrl;
  final ServerConfig serverConfig;
  final String? alt;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('data:')) {
      final bytes = _decodeDataUrl(trimmed);
      if (bytes == null) return const SizedBox.shrink();
      return GestureDetector(
        onTap: () => _showFullscreenImage(
          context,
          image: Image.memory(bytes, fit: BoxFit.contain),
          caption: alt,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
        ),
      );
    }

    if (trimmed.startsWith('/api/artifacts/') &&
        !isValidArtifactImagePath(trimmed)) {
      return const SizedBox.shrink();
    }

    final resolvedUrl = resolveServerImageUrl(trimmed, serverConfig);
    final headers = resolveImageHeaders(resolvedUrl, serverConfig);
    final label = (alt != null && alt!.trim().isNotEmpty) ? alt!.trim() : trimmed;
    final caption = (alt != null && alt!.trim().isNotEmpty)
        ? alt!.trim()
        : (Uri.tryParse(resolvedUrl)?.pathSegments.isNotEmpty == true
            ? Uri.parse(resolvedUrl).pathSegments.last
            : resolvedUrl);

    return GestureDetector(
      onTap: () => _showFullscreenImage(
        context,
        image: Image.network(
          resolvedUrl,
          headers: headers,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: 42,
              color: Colors.white54,
            ),
          ),
        ),
        caption: caption,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.32),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: RigPilotColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Image.network(
            resolvedUrl,
            headers: headers,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const SizedBox(
                width: 180,
                height: 120,
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF22D3EE),
                    ),
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.broken_image_outlined,
                      size: 18,
                      color: RigPilotColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: RigPilotColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.serverConfig,
    required this.isLastAssistant,
    required this.sending,
    required this.isSpeaking,
    required this.onSpeak,
    required this.onQuickReply,
    required this.onApprove,
    required this.onReject,
  });

  final ChatMessage message;
  final ServerConfig serverConfig;
  final bool isLastAssistant;
  final bool sending;
  final bool isSpeaking;
  final VoidCallback onSpeak;
  final ValueChanged<String> onQuickReply;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final askUserCalls = message.toolCalls
        .where((tc) => tc.needsUserInput)
        .toList(growable: false);
    final telemetry = message.telemetry;
    final showTelemetry =
        !isUser && !message.streaming && telemetry != null && telemetry.hasDisplayData;
    final showFooter = !isUser &&
        !message.streaming &&
        (message.content.isNotEmpty || showTelemetry);
    final standaloneArtifacts =
        isUser ? const <String>[] : extractStandaloneArtifactUrls(message);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUser ? RigPilotColors.userBubble : RigPilotColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: RigPilotColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (!isUser)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: message.streaming
                            ? const Color(0xFF22D3EE)
                            : RigPilotColors.accentGreen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Local Agent',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: RigPilotColors.textSecondary),
                    ),
                    if (message.streaming) ...<Widget>[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          message.statusText.isNotEmpty
                              ? message.statusText
                              : (message.thinking.isNotEmpty && message.content.isEmpty
                                  ? 'Thinking…'
                                  : 'Streaming…'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF67E8F9),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            if (!isUser && message.plan != null && message.plan!.steps.isNotEmpty)
              _PlanChecklistCard(plan: message.plan!),

            if (message.toolCalls.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final tc in message.toolCalls)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: RigPilotColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            tc.pendingApproval
                                ? Icons.shield_outlined
                                : (tc.needsUserInput
                                    ? Icons.help_outline
                                    : (tc.status == 'running'
                                        ? Icons.autorenew
                                        : Icons.check_circle_outline)),
                            size: 14,
                            color: tc.pendingApproval
                                ? RigPilotColors.accentAmber
                                : (tc.needsUserInput || tc.status == 'running'
                                    ? const Color(0xFF22D3EE)
                                    : RigPilotColors.accentGreen),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tc.name,
                            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],

            if (!isUser && askUserCalls.isNotEmpty)
              for (final tc in askUserCalls)
                _AskUserCard(
                  toolCall: tc,
                  isLastAssistant: isLastAssistant,
                  sending: sending,
                  onQuickReply: onQuickReply,
                ),

            if (message.images.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final imgUrl in message.images)
                    if (imgUrl.trim().startsWith('data:')) ...<Widget>[
                      if (_decodeDataUrl(imgUrl) case final Uint8List bytes)
                        GestureDetector(
                          onTap: () => _showFullscreenImage(
                            context,
                            image: Image.memory(bytes, fit: BoxFit.contain),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.memory(
                              bytes,
                              height: 180,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                    ] else
                      _InlineNetworkImage(
                        rawUrl: imgUrl,
                        serverConfig: serverConfig,
                        maxHeight: 180,
                      ),
                ],
              ),
              if (message.content.isNotEmpty) const SizedBox(height: 10),
            ],

            if (message.streaming &&
                message.content.isEmpty &&
                message.thinking.isEmpty &&
                message.plan == null &&
                message.toolCalls.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF22D3EE),
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Generating response…',
                      style: TextStyle(
                        fontSize: 13,
                        color: RigPilotColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),

            if (message.content.isNotEmpty)
              isUser
                  ? SelectableText(
                      message.content,
                      style: const TextStyle(fontSize: 15, height: 1.45),
                    )
                  : MarkdownBody(
                      data: message.content,
                      selectable: true,
                      imageBuilder: (Uri uri, String? title, String? alt) =>
                          Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: _InlineNetworkImage(
                          rawUrl: uri.toString(),
                          serverConfig: serverConfig,
                          alt: (alt != null && alt.trim().isNotEmpty)
                              ? alt
                              : title,
                        ),
                      ),
                      styleSheet: MarkdownStyleSheet(
                        p: const TextStyle(fontSize: 15, height: 1.5, color: RigPilotColors.textPrimary),
                        code: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: RigPilotColors.textPrimary,
                          backgroundColor: Color(0xFF1F2430),
                        ),
                        codeblockDecoration: BoxDecoration(
                          color: const Color(0xFF11141B),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),

            if (standaloneArtifacts.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              for (var i = 0; i < standaloneArtifacts.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 8),
                _InlineNetworkImage(
                  rawUrl: standaloneArtifacts[i],
                  serverConfig: serverConfig,
                ),
              ],
            ],

            if (message.pendingApproval) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RigPilotColors.accentGreen,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: sending ? null : onApprove,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: sending ? null : onReject,
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Reject'),
                  ),
                ],
              ),
            ],

            if (showFooter) ...<Widget>[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    if (message.content.isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: RigPilotColors.textSecondary,
                            ),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: message.content));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Copied reply'), duration: Duration(seconds: 1)),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 14),
                            label: const Text('Copy', style: TextStyle(fontSize: 12)),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              foregroundColor: isSpeaking
                                  ? RigPilotColors.accentGreen
                                  : RigPilotColors.textSecondary,
                            ),
                            onPressed: onSpeak,
                            icon: Icon(
                              isSpeaking
                                  ? Icons.stop_circle_outlined
                                  : Icons.volume_up_outlined,
                              size: 14,
                            ),
                            label: Text(
                              isSpeaking ? 'Stop' : 'Speak',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    if (showTelemetry)
                      Tooltip(
                        message: telemetry.tooltipText(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: RigPilotColors.border),
                          ),
                          child: Text(
                            telemetry.formatBadge(),
                            style: const TextStyle(
                              fontSize: 10,
                              fontFamily: 'monospace',
                              color: RigPilotColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
