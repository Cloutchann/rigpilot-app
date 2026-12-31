import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';
import '../../settings/views/server_setup_sheet.dart';
import '../view_models/chat_view_model.dart';
import 'composer_bar.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onVmUpdate);
  }

  void _onVmUpdate() {
    if (!mounted) return;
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
          appBar: AppBar(
            title: Text(
              vm.activeThreadTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            actions: <Widget>[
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
                            itemCount: vm.messages.length + (vm.sending ? 1 : 0),
                            itemBuilder: (_, idx) {
                              if (idx == vm.messages.length) {
                                return const _GeneratingCard();
                              }
                              return _MessageBubble(
                                message: vm.messages[idx],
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

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.onApprove,
    required this.onReject,
  });

  final ChatMessage message;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  Uint8List? _decodeDataUrl(String dataUrl) {
    final idx = dataUrl.indexOf('base64,');
    if (idx == -1) return null;
    try {
      return base64Decode(dataUrl.substring(idx + 7));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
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
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: RigPilotColors.accentGreen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Local Agent',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: RigPilotColors.textSecondary),
                    ),
                  ],
                ),
              ),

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
                            tc.pendingApproval ? Icons.shield_outlined : Icons.check_circle_outline,
                            size: 14,
                            color: tc.pendingApproval ? RigPilotColors.accentAmber : RigPilotColors.accentGreen,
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

            if (message.images.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final imgUrl in message.images)
                    if (_decodeDataUrl(imgUrl) case final Uint8List bytes)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(bytes, height: 180, fit: BoxFit.cover),
                      ),
                ],
              ),
              if (message.content.isNotEmpty) const SizedBox(height: 10),
            ],

            if (message.content.isNotEmpty)
              isUser
                  ? SelectableText(
                      message.content,
                      style: const TextStyle(fontSize: 15, height: 1.45),
                    )
                  : MarkdownBody(
                      data: message.content,
                      selectable: true,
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

            if (message.pendingApproval) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RigPilotColors.accentGreen,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: onApprove,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: onReject,
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Reject'),
                  ),
                ],
              ),
            ],

            if (!isUser && message.content.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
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
              ),
            ],
          ],
        ),
      ),
    );
  }
}
