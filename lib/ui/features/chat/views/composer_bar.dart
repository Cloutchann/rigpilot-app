import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';
import '../view_models/chat_view_model.dart';

String formatModelLabel(String modelId) {
  if (modelId.isEmpty) return 'Local Model';
  final raw = modelId.split('/').last;
  final words = raw.split(RegExp(r'[-_]+')).where((w) => w.isNotEmpty);
  final formatted = words
      .map((w) => w[0].toUpperCase() + (w.length > 1 ? w.substring(1) : ''))
      .join(' ');
  return formatted.length > 22 ? '${formatted.substring(0, 22)}…' : formatted;
}

class _QuickAction {
  const _QuickAction({
    required this.label,
    required this.desc,
    required this.icon,
    required this.prompt,
    this.prefill = false,
    this.ownerOnly = false,
  });

  final String label;
  final String desc;
  final IconData icon;
  final String prompt;
  final bool prefill;
  final bool ownerOnly;
}

const List<_QuickAction> _kQuickActions = <_QuickAction>[
  _QuickAction(
    label: '/plan',
    desc: 'Structured plan, execute & verify',
    icon: Icons.bolt,
    prompt: 'Plan, execute (using tools directly where needed), verify, and answer: ',
    prefill: true,
    ownerOnly: true,
  ),
  _QuickAction(
    label: '/stats',
    desc: 'Live CPU, RAM, disk & GPU telemetry',
    icon: Icons.memory,
    prompt: 'get pc stats',
    ownerOnly: true,
  ),
  _QuickAction(
    label: '/screen',
    desc: 'Capture PC desktop screenshot',
    icon: Icons.desktop_windows_outlined,
    prompt: 'capture desktop',
    ownerOnly: true,
  ),
  _QuickAction(
    label: '/checks',
    desc: 'Run workspace health checks',
    icon: Icons.verified_user_outlined,
    prompt: 'run checks',
    ownerOnly: true,
  ),
  _QuickAction(
    label: '/backup',
    desc: 'Snapshot memory database now',
    icon: Icons.storage_outlined,
    prompt: 'Use backup_memory with action="now" to snapshot the database and report the result.',
    ownerOnly: true,
  ),
  _QuickAction(
    label: '/home',
    desc: 'Trigger a configured smart-home action',
    icon: Icons.home_outlined,
    prompt: 'Use smart_home to run: ',
    prefill: true,
    ownerOnly: true,
  ),
  _QuickAction(
    label: 'Global News',
    desc: "Today's top world headlines",
    icon: Icons.newspaper,
    prompt: "What's the latest global news?",
  ),
  _QuickAction(
    label: 'Weather',
    desc: 'Current weather forecast',
    icon: Icons.wb_sunny_outlined,
    prompt: "What's the weather like right now?",
  ),
];

class ComposerBar extends StatefulWidget {
  const ComposerBar({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<ComposerBar> {
  final TextEditingController _textCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _textCtrl.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _textCtrl.removeListener(_onTextChanged);
    _textCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final picked = await _imagePicker.pickMultiImage(
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 86,
      limit: ChatViewModel.maxImages,
    );
    for (final file in picked) {
      final bytes = await file.readAsBytes();
      final mime = file.mimeType ?? 'image/jpeg';
      widget.viewModel.addImageBytes(bytes, mimeType: mime);
    }
  }

  Future<void> _takePhoto() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 86,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    widget.viewModel.addImageBytes(bytes, mimeType: picked.mimeType ?? 'image/jpeg');
  }

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>[
        'pdf', 'txt', 'md', 'py', 'js', 'jsx', 'ts', 'tsx', 'json', 'csv', 'html', 'css', 'yml', 'yaml', 'log', 'dart',
      ],
    );
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.isEmpty) return;
    if (f.name.toLowerCase().endsWith('.pdf')) {
      await widget.viewModel.attachFileBytes(f.name, bytes);
    } else {
      final decoded = utf8.decode(bytes, allowMalformed: true);
      final trimmed = decoded.length > 12000 ? decoded.substring(0, 12000) : decoded;
      if (trimmed.trim().isNotEmpty) {
        await widget.viewModel.attachFileBytes(f.name, utf8.encode(trimmed));
      }
    }
  }

  Future<void> _openBrowserSheet() async {
    final urlCtrl = TextEditingController(text: widget.viewModel.attachedUrl);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Row(
                children: <Widget>[
                  Icon(Icons.language, color: RigPilotColors.accentBlue, size: 20),
                  SizedBox(width: 10),
                  Text('Attach webpage URL', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  hintText: 'https://example.com/article',
                  filled: true,
                  fillColor: RigPilotColors.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onSubmitted: (v) {
                  widget.viewModel.setAttachedUrl(v);
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: RigPilotColors.accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    widget.viewModel.setAttachedUrl(urlCtrl.text);
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Attach URL'),
                ),
              ),
            ],
          ),
        );
      },
    );
    urlCtrl.dispose();
  }

  Future<void> _openMentionsSheet() async {
    final bundle = widget.viewModel.mentions;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            List<MentionItem> filter(List<MentionItem> list) {
              final q = query.trim().toLowerCase();
              if (q.isEmpty) return list;
              return list
                  .where((i) =>
                      i.label.toLowerCase().contains(q) ||
                      i.description.toLowerCase().contains(q))
                  .toList();
            }

            final sections = <(String, List<MentionItem>)>[
              ('Tools', filter(bundle.tools)),
              ('Workspace Files', filter(bundle.files)),
              ('Smart Home', filter(bundle.smartHome)),
              ('Memories', filter(bundle.memories)),
            ].where((s) => s.$2.isNotEmpty).toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              maxChildSize: 0.85,
              builder: (_, scrollCtrl) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  children: <Widget>[
                    TextField(
                      onChanged: (v) => setSheetState(() => query = v),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.alternate_email, size: 18),
                        hintText: 'Filter tools, files, memories…',
                        filled: true,
                        fillColor: RigPilotColors.background,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: sections.isEmpty
                          ? const Center(
                              child: Text('No mentions available.', style: TextStyle(color: RigPilotColors.textMuted)),
                            )
                          : ListView(
                              controller: scrollCtrl,
                              children: <Widget>[
                                for (final section in sections) ...<Widget>[
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                                    child: Text(
                                      section.$1.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.8,
                                        color: RigPilotColors.textMuted,
                                      ),
                                    ),
                                  ),
                                  for (final item in section.$2)
                                    ListTile(
                                      dense: true,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      title: Text(item.label, style: const TextStyle(fontSize: 14)),
                                      subtitle: item.description.isNotEmpty
                                          ? Text(item.description, maxLines: 1, overflow: TextOverflow.ellipsis)
                                          : null,
                                      onTap: () {
                                        final insert = item.kind == 'memory'
                                            ? item.content
                                            : item.kind == 'file'
                                                ? '@${item.id}'
                                                : 'Use ${item.id}';
                                        final existing = _textCtrl.text;
                                        final spacer = existing.isNotEmpty && !existing.endsWith(' ') ? ' ' : '';
                                        _textCtrl.text = '$existing$spacer$insert ';
                                        _textCtrl.selection = TextSelection.collapsed(offset: _textCtrl.text.length);
                                        Navigator.of(ctx).pop();
                                        _focusNode.requestFocus();
                                      },
                                    ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openActionsSheet() async {
    final isOwner = widget.viewModel.mentions.isOwner;
    final items = _kQuickActions.where((a) => !a.ownerOnly || isOwner).toList();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  'AGENT ACTIONS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: RigPilotColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (_, idx) {
                    final action = items[idx];
                    return ListTile(
                      leading: Icon(action.icon, color: RigPilotColors.textPrimary, size: 20),
                      title: Text(action.label, style: const TextStyle(fontWeight: FontWeight.w500)),
                      subtitle: Text(action.desc, style: const TextStyle(fontSize: 12, color: RigPilotColors.textSecondary)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        if (action.prefill) {
                          _textCtrl.text = action.prompt;
                          _textCtrl.selection = TextSelection.collapsed(offset: _textCtrl.text.length);
                          _focusNode.requestFocus();
                        } else {
                          widget.viewModel.send(action.prompt);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openModelsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.viewModel,
        builder: (ctx, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'LM Studio Models',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 20),
                      tooltip: 'Refresh models',
                      onPressed: widget.viewModel.refreshModels,
                    ),
                  ],
                ),
                const Divider(height: 16, color: RigPilotColors.border),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      for (final model in widget.viewModel.models)
                        ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          title: Text(formatModelLabel(model)),
                          subtitle: Text(
                            model,
                            style: const TextStyle(fontSize: 11, color: RigPilotColors.textMuted),
                          ),
                          trailing: model == widget.viewModel.selectedModel
                              ? const Icon(Icons.check_circle, color: RigPilotColors.accentBlue)
                              : null,
                          onTap: () {
                            widget.viewModel.selectModel(model);
                            Navigator.of(ctx).pop();
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final text = _textCtrl.text;
    _textCtrl.clear();
    final ok = await widget.viewModel.send(text);
    if (!ok && mounted) {
      _textCtrl.text = text;
      _textCtrl.selection = TextSelection.collapsed(offset: _textCtrl.text.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final hasAttachments =
        vm.attachedImages.isNotEmpty || vm.attachedFile != null || vm.attachedUrl.isNotEmpty;
    final canSend = !vm.sending && (_textCtrl.text.trim().isNotEmpty || hasAttachments);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Container(
          decoration: BoxDecoration(
            color: RigPilotColors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: RigPilotColors.border),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 28,
                offset: Offset(0, 10),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (hasAttachments) ...<Widget>[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (var i = 0; i < vm.attachedImages.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Stack(
                            children: <Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.memory(
                                  vm.attachedImages[i].bytes,
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () => vm.removeImageAt(i),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.78),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: const Icon(Icons.close, size: 13, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (vm.attachedFile != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InputChip(
                            avatar: const Icon(Icons.description_outlined, size: 16, color: RigPilotColors.accentBlue),
                            label: Text(vm.attachedFile!.name, overflow: TextOverflow.ellipsis),
                            onDeleted: vm.clearAttachedFile,
                            backgroundColor: RigPilotColors.surfaceElevated,
                          ),
                        ),
                      if (vm.attachedUrl.isNotEmpty)
                        InputChip(
                          avatar: const Icon(Icons.language, size: 16, color: RigPilotColors.accentBlue),
                          label: Text(
                            vm.attachedUrl.replaceFirst(RegExp(r'^https?://'), ''),
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () => vm.setAttachedUrl(''),
                          backgroundColor: RigPilotColors.accentBlue.withValues(alpha: 0.16),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Native Flutter TextField: TRUE Gboard clipboard image paste + Enter inserts newline!
              TextField(
                controller: _textCtrl,
                focusNode: _focusNode,
                enabled: !vm.sending,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                style: const TextStyle(fontSize: 15, height: 1.45, color: RigPilotColors.textPrimary),
                decoration: const InputDecoration(
                  hintText: 'Steer or ask Local Agent…',
                  hintStyle: TextStyle(color: RigPilotColors.textMuted),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                ),
                contentInsertionConfiguration: ContentInsertionConfiguration(
                  allowedMimeTypes: const <String>[
                    'image/png',
                    'image/jpeg',
                    'image/webp',
                    'image/gif',
                  ],
                  onContentInserted: (KeyboardInsertedContent data) {
                    if (data.hasData && data.data != null) {
                      vm.addImageBytes(data.data!, mimeType: data.mimeType);
                    }
                  },
                ),
              ),

              const SizedBox(height: 8),

              // Bottom Toolbar: [+] [Model Pill] [Shield] ... [Blue ↑ / Stop]
              Row(
                children: <Widget>[
                  PopupMenuButton<String>(
                    tooltip: 'Add attachment or action',
                    color: RigPilotColors.surfaceElevated,
                    elevation: 16,
                    offset: const Offset(0, -300),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: RigPilotColors.borderStrong),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'photos':
                          _pickPhotos();
                        case 'camera':
                          _takePhoto();
                        case 'files':
                          _pickFile();
                        case 'browser':
                          _openBrowserSheet();
                        case 'mentions':
                          _openMentionsSheet();
                        case 'actions':
                          _openActionsSheet();
                      }
                    },
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'photos',
                        child: _MenuRow(icon: Icons.photo_outlined, label: 'Photos'),
                      ),
                      PopupMenuItem<String>(
                        value: 'camera',
                        child: _MenuRow(icon: Icons.camera_alt_outlined, label: 'Camera'),
                      ),
                      PopupMenuItem<String>(
                        value: 'files',
                        child: _MenuRow(icon: Icons.attach_file, label: 'Files'),
                      ),
                      PopupMenuItem<String>(
                        value: 'browser',
                        child: _MenuRow(icon: Icons.language, label: 'Browser'),
                      ),
                      PopupMenuItem<String>(
                        value: 'mentions',
                        child: _MenuRow(icon: Icons.alternate_email, label: 'Mentions'),
                      ),
                      PopupMenuItem<String>(
                        value: 'actions',
                        child: _MenuRow(icon: Icons.terminal, label: 'Actions'),
                      ),
                    ],
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(shape: BoxShape.circle),
                      child: const Icon(Icons.add, color: RigPilotColors.textPrimary, size: 22),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Model Picker Pill
                  Flexible(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: vm.sending ? null : _openModelsSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: RigPilotColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(Icons.auto_awesome, size: 15, color: RigPilotColors.accentAmber),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                formatModelLabel(vm.selectedModel),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: RigPilotColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.keyboard_arrow_down, size: 16, color: RigPilotColors.textSecondary),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Guard / Structured Mode Shield Toggle
                  IconButton(
                    tooltip: vm.structuredMode ? 'Structured & Guarded Mode: ON' : 'Structured & Guarded Mode: OFF',
                    onPressed: vm.sending ? null : vm.toggleStructuredMode,
                    style: IconButton.styleFrom(
                      backgroundColor: vm.structuredMode
                          ? RigPilotColors.accentViolet.withValues(alpha: 0.22)
                          : Colors.transparent,
                      side: vm.structuredMode
                          ? BorderSide(color: RigPilotColors.accentViolet.withValues(alpha: 0.5))
                          : BorderSide.none,
                    ),
                    icon: Icon(
                      vm.structuredMode ? Icons.verified_user_outlined : Icons.shield_outlined,
                      size: 19,
                      color: vm.structuredMode ? const Color(0xFFC4B5FD) : RigPilotColors.textSecondary,
                    ),
                  ),

                  const Spacer(),

                  // Circular Blue ↑ Send Button (or Stop/Resume)
                  if (vm.sending || vm.stopped)
                    InkWell(
                      onTap: vm.toggleStop,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: (vm.stopped ? RigPilotColors.accentGreen : RigPilotColors.accentRed)
                              .withValues(alpha: 0.2),
                          border: Border.all(
                            color: (vm.stopped ? RigPilotColors.accentGreen : RigPilotColors.accentRed)
                                .withValues(alpha: 0.5),
                          ),
                        ),
                        child: Icon(
                          vm.stopped ? Icons.play_arrow_rounded : Icons.stop_rounded,
                          color: vm.stopped ? RigPilotColors.accentGreen : RigPilotColors.accentRed,
                          size: 20,
                        ),
                      ),
                    )
                  else
                    InkWell(
                      onTap: canSend ? _submit : null,
                      customBorder: const CircleBorder(),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: canSend
                              ? RigPilotColors.accentBlue
                              : Colors.white.withValues(alpha: 0.08),
                        ),
                        child: Icon(
                          Icons.arrow_upward_rounded,
                          color: canSend ? Colors.white : RigPilotColors.textMuted,
                          size: 22,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: RigPilotColors.textPrimary),
          const SizedBox(width: 14),
          Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: RigPilotColors.textPrimary),
          ),
        ],
      ),
    );
  }
}
