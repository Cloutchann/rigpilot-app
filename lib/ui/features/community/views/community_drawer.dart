import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';
import '../../chat/view_models/chat_view_model.dart';

class CommunityDrawer extends StatefulWidget {
  const CommunityDrawer({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<CommunityDrawer> createState() => _CommunityDrawerState();
}

class _CommunityDrawerState extends State<CommunityDrawer> {
  final TextEditingController _msgCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _pollTimer;
  CommunityMessage? _replyingTo;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (mounted && widget.viewModel.config.isConfigured) {
        widget.viewModel.refreshCommunity(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || widget.viewModel.sendingCommunity) return;
    final replyId = _replyingTo?.id;
    final ok = await widget.viewModel.postCommunityMessage(
      text,
      replyToId: replyId,
    );
    if (ok && mounted) {
      _msgCtrl.clear();
      setState(() => _replyingTo = null);
    }
  }

  bool _canDelete(ChatViewModel vm, CommunityMessage msg) {
    if (vm.communityIsOwner) return true;
    final current = vm.communityCurrentUser.trim().toLowerCase();
    final author = msg.authorEmail.trim().toLowerCase();
    return current.isNotEmpty && author.isNotEmpty && current == author;
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final drawerWidth = MediaQuery.of(context).size.width.clamp(280.0, 400.0);

    return Drawer(
      width: drawerWidth,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final messages = vm.communityMessages;
            final byId = <int, CommunityMessage>{
              for (final m in messages) m.id: m,
            };

            return Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color:
                              RigPilotColors.accentGreen.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: RigPilotColors.accentGreen
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Icon(
                          Icons.groups_outlined,
                          size: 18,
                          color: RigPilotColors.accentGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Community Board (${messages.length})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: RigPilotColors.textPrimary,
                              ),
                            ),
                            const Text(
                              'Shared room for owner, guests & AI',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: RigPilotColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh board',
                        icon: vm.loadingCommunity
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh, size: 19),
                        onPressed: vm.config.isConfigured
                            ? () => vm.refreshCommunity(silent: false)
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Close Community Board',
                        icon: const Icon(Icons.close, size: 19),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                Expanded(
                  child: messages.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.groups_outlined,
                                  size: 32,
                                  color: RigPilotColors.textMuted,
                                ),
                                SizedBox(height: 8),
                                Text(
                                  'No community messages yet',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: RigPilotColors.textSecondary,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Mention @gemma or @ai to bring the AI into the chat.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: RigPilotColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: messages.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final msg = messages[idx];
                            final isAssistant = msg.role == 'assistant';
                            final quoted = msg.replyToId != null
                                ? byId[msg.replyToId!]
                                : null;

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isAssistant
                                    ? RigPilotColors.accentGreen
                                        .withValues(alpha: 0.08)
                                    : RigPilotColors.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isAssistant
                                      ? RigPilotColors.accentGreen
                                          .withValues(alpha: 0.28)
                                      : RigPilotColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  if (quoted != null)
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: RigPilotColors.border,
                                        ),
                                      ),
                                      child: Text(
                                        '@${quoted.displayAuthor}: ${quoted.content}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: RigPilotColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  Row(
                                    children: <Widget>[
                                      if (isAssistant)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: RigPilotColors.accentGreen
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: RigPilotColors.accentGreen
                                                  .withValues(alpha: 0.35),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              const Icon(
                                                Icons.smart_toy_outlined,
                                                size: 12,
                                                color:
                                                    RigPilotColors.accentGreen,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                msg.displayAuthor,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Color(0xFF6EE7B7),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      else
                                        Expanded(
                                          child: Text(
                                            msg.displayAuthor,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: RigPilotColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      if (isAssistant) const Spacer(),
                                      IconButton(
                                        tooltip: 'Reply',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.reply,
                                          size: 15,
                                          color: RigPilotColors.textMuted,
                                        ),
                                        onPressed: () {
                                          setState(() => _replyingTo = msg);
                                          _focusNode.requestFocus();
                                        },
                                      ),
                                      if (_canDelete(vm, msg))
                                        IconButton(
                                          tooltip: 'Delete message',
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            size: 15,
                                            color: RigPilotColors.textMuted,
                                          ),
                                          onPressed: () =>
                                              vm.deleteCommunityMessage(msg.id),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  SelectableText(
                                    msg.content,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.4,
                                      color: RigPilotColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    8,
                    12,
                    10 + MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (_replyingTo != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: RigPilotColors.accentGreen
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: RigPilotColors.accentGreen
                                  .withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.reply,
                                size: 13,
                                color: RigPilotColors.accentGreen,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Replying to @${_replyingTo!.displayAuthor}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF6EE7B7),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 14),
                                onPressed: () =>
                                    setState(() => _replyingTo = null),
                              ),
                            ],
                          ),
                        ),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              controller: _msgCtrl,
                              focusNode: _focusNode,
                              enabled: !vm.sendingCommunity,
                              minLines: 1,
                              maxLines: 3,
                              style: const TextStyle(fontSize: 13),
                              decoration: InputDecoration(
                                hintText:
                                    'Share a message... (@gemma or @ai for AI)',
                                isDense: true,
                                filled: true,
                                fillColor: RigPilotColors.background,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            tooltip: 'Send community message',
                            style: IconButton.styleFrom(
                              backgroundColor: RigPilotColors.accentGreen,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: vm.sendingCommunity ? null : _send,
                            icon: vm.sendingCommunity
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
