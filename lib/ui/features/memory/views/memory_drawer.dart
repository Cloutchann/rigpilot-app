import 'package:material_ui/material_ui.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';
import '../../chat/view_models/chat_view_model.dart';

const List<String> _kMemoryCategories = <String>[
  'all',
  'preference',
  'project_rule',
  'workflow',
  'general',
];

class MemoryDrawer extends StatefulWidget {
  const MemoryDrawer({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<MemoryDrawer> createState() => _MemoryDrawerState();
}

class _MemoryDrawerState extends State<MemoryDrawer> {
  String _tab = 'memories';
  String _selectedCat = 'all';
  String _filterText = '';
  bool _isAdding = false;
  bool _submitting = false;
  bool _deduping = false;
  bool _reindexing = false;
  String _newCategory = 'general';
  String _notice = '';

  final TextEditingController _filterCtrl = TextEditingController();
  final TextEditingController _newContentCtrl = TextEditingController();

  @override
  void dispose() {
    _filterCtrl.dispose();
    _newContentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitMemory() async {
    final text = _newContentCtrl.text.trim();
    if (text.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      final ok = await widget.viewModel.saveUserMemory(
        content: text,
        category: _newCategory,
      );
      if (ok && mounted) {
        _newContentCtrl.clear();
        setState(() {
          _isAdding = false;
          _newCategory = 'general';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _handleDedupe() async {
    if (_deduping) return;
    setState(() {
      _deduping = true;
      _notice = '';
    });
    try {
      final removed = await widget.viewModel.consolidateMemories();
      if (!mounted) return;
      setState(() {
        if (removed == null) {
          _notice = 'Deduplicate failed';
        } else if (removed > 0) {
          _notice = 'Merged $removed duplicate${removed == 1 ? '' : 's'}';
        } else {
          _notice = 'No duplicates found';
        }
      });
    } finally {
      if (mounted) setState(() => _deduping = false);
    }
  }

  Future<void> _handleReindex() async {
    if (_reindexing) return;
    setState(() {
      _reindexing = true;
      _notice = '';
    });
    try {
      final computed = await widget.viewModel.reindexMemories();
      if (!mounted) return;
      setState(() {
        if (computed == null) {
          _notice = 'Reindex failed';
        } else if (computed > 0) {
          _notice = 'Reindexed ($computed new vec)';
        } else {
          _notice = 'Index refreshed';
        }
      });
    } finally {
      if (mounted) setState(() => _reindexing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final drawerWidth = MediaQuery.of(context).size.width.clamp(280.0, 380.0);

    return Drawer(
      width: drawerWidth,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) {
            final isMemories = _tab == 'memories';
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
                          color: RigPilotColors.accentViolet
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: RigPilotColors.accentViolet
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Icon(
                          isMemories
                              ? Icons.psychology_outlined
                              : Icons.badge_outlined,
                          size: 18,
                          color: const Color(0xFFA78BFA),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              isMemories
                                  ? 'Persistent Memory (${vm.userMemories.length})'
                                  : 'Identity & Goals',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: RigPilotColors.textPrimary,
                              ),
                            ),
                            Text(
                              isMemories
                                  ? 'Hybrid-recalled facts & preferences'
                                  : 'Persona, boundaries & active scratchpad',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: RigPilotColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh memory & profile',
                        icon: vm.loadingMemory
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh, size: 19),
                        onPressed: vm.config.isConfigured
                            ? () => vm.refreshMemoryPanel(surfaceErrors: true)
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Close Memory Drawer',
                        icon: const Icon(Icons.close, size: 19),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _MemoryTabPill(
                          label: 'Memories',
                          selected: isMemories,
                          onTap: () => setState(() => _tab = 'memories'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _MemoryTabPill(
                          label: 'Identity & Goals',
                          selected: !isMemories,
                          onTap: () => setState(() => _tab = 'profile'),
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                Expanded(
                  child: isMemories
                      ? _buildMemoriesTab(vm)
                      : _ProfileForm(
                          key: ValueKey<String>(
                            '${vm.agentProfile.updatedAt}|${vm.agentProfile.name}',
                          ),
                          profile: vm.agentProfile,
                          onSave: vm.saveAgentProfile,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMemoriesTab(ChatViewModel vm) {
    final q = _filterText.trim().toLowerCase();
    final filtered = vm.userMemories.where((m) {
      final catOk =
          _selectedCat == 'all' || m.category.toLowerCase() == _selectedCat;
      if (!catOk) return false;
      if (q.isEmpty) return true;
      return m.content.toLowerCase().contains(q) ||
          m.category.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TextField(
            controller: _filterCtrl,
            onChanged: (v) => setState(() => _filterText = v),
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 16),
              hintText: 'Filter memories...',
              isDense: true,
              filled: true,
              fillColor: RigPilotColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            itemCount: _kMemoryCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, idx) {
              final cat = _kMemoryCategories[idx];
              final selected = cat == _selectedCat;
              return ChoiceChip(
                label: Text(
                  cat,
                  style: TextStyle(
                    fontSize: 11,
                    color: selected
                        ? const Color(0xFFDDD6FE)
                        : RigPilotColors.textSecondary,
                  ),
                ),
                selected: selected,
                selectedColor:
                    RigPilotColors.accentViolet.withValues(alpha: 0.28),
                backgroundColor: RigPilotColors.background,
                side: BorderSide(
                  color: selected
                      ? RigPilotColors.accentViolet.withValues(alpha: 0.55)
                      : RigPilotColors.border,
                ),
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _selectedCat = cat),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: RigPilotColors.border),
              bottom: BorderSide(color: RigPilotColors.border),
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              Text(
                _notice.isNotEmpty ? _notice : vm.memoryStatus.pillLabel,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF67E8F9),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: RigPilotColors.textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _reindexing ? null : _handleReindex,
                    child: Text(
                      _reindexing ? '...' : 'Reindex',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: RigPilotColors.textSecondary,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _deduping ? null : _handleDedupe,
                    child: Text(
                      _deduping ? '...' : 'Deduplicate',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    onPressed: () => setState(() => _isAdding = !_isAdding),
                    icon: Icon(_isAdding ? Icons.close : Icons.add, size: 14),
                    label: Text(
                      _isAdding ? 'Cancel' : 'Add',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_isAdding)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: RigPilotColors.background,
              border: Border(bottom: BorderSide(color: RigPilotColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: _newContentCtrl,
                  onChanged: (_) => setState(() {}),
                  minLines: 2,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    hintText:
                        'e.g. Always write concise Dart code with tests.',
                    isDense: true,
                    filled: true,
                    fillColor: RigPilotColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _newCategory,
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 12,
                          color: RigPilotColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: RigPilotColors.surfaceElevated,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: const <DropdownMenuItem<String>>[
                          DropdownMenuItem<String>(
                            value: 'preference',
                            child: Text('preference'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'project_rule',
                            child: Text('project_rule'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'workflow',
                            child: Text('workflow'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'general',
                            child: Text('general'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _newCategory = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: RigPilotColors.accentViolet,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed:
                          _newContentCtrl.text.trim().isEmpty || _submitting
                              ? null
                              : _submitMemory,
                      child: Text(_submitting ? 'Saving...' : 'Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.psychology_outlined,
                          size: 32,
                          color: RigPilotColors.textMuted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'No memories match this view.',
                          style: TextStyle(
                            fontSize: 12,
                            color: RigPilotColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final m = filtered[idx];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: RigPilotColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: RigPilotColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: RigPilotColors.accentViolet
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: RigPilotColors.accentViolet
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  m.category,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    color: Color(0xFFC4B5FD),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m.updatedAt.length >= 10
                                      ? m.updatedAt.substring(0, 10)
                                      : m.updatedAt,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: RigPilotColors.textMuted,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete memory',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                  color: RigPilotColors.textMuted,
                                ),
                                onPressed: () => vm.deleteUserMemory(m.id),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            m.content,
                            style: const TextStyle(
                              fontSize: 12,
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
      ],
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({
    super.key,
    required this.profile,
    required this.onSave,
  });

  final AgentProfile profile;
  final Future<bool> Function(AgentProfile profile) onSave;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _personaCtrl;
  late final TextEditingController _boundariesCtrl;
  late final TextEditingController _projectsCtrl;
  late final TextEditingController _scratchpadCtrl;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.name);
    _personaCtrl = TextEditingController(text: widget.profile.persona);
    _boundariesCtrl = TextEditingController(text: widget.profile.boundaries);
    _projectsCtrl =
        TextEditingController(text: widget.profile.ongoingProjects);
    _scratchpadCtrl = TextEditingController(text: widget.profile.scratchpad);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _personaCtrl.dispose();
    _boundariesCtrl.dispose();
    _projectsCtrl.dispose();
    _scratchpadCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saved = false;
    });
    try {
      final ok = await widget.onSave(
        AgentProfile(
          name: _nameCtrl.text.trim(),
          persona: _personaCtrl.text.trim(),
          boundaries: _boundariesCtrl.text.trim(),
          ongoingProjects: _projectsCtrl.text.trim(),
          scratchpad: _scratchpadCtrl.text.trim(),
        ),
      );
      if (ok && mounted) {
        setState(() => _saved = true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: RigPilotColors.background,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
        const Text(
          'Assistant Name',
          style: TextStyle(fontSize: 11, color: RigPilotColors.textSecondary),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _nameCtrl,
          style: const TextStyle(fontSize: 13),
          decoration: _dec('Local Agent'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Persona & Tone',
          style: TextStyle(fontSize: 11, color: RigPilotColors.textSecondary),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _personaCtrl,
          minLines: 2,
          maxLines: 4,
          style: const TextStyle(fontSize: 12),
          decoration: _dec(
            'Direct, thoughtful engineering partner. Concise by default.',
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Boundaries & Guardrails',
          style: TextStyle(fontSize: 11, color: RigPilotColors.textSecondary),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _boundariesCtrl,
          minLines: 2,
          maxLines: 3,
          style: const TextStyle(fontSize: 12),
          decoration: _dec('Never push to main or touch .env without asking.'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Ongoing Projects',
          style: TextStyle(fontSize: 11, color: RigPilotColors.textSecondary),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _projectsCtrl,
          minLines: 2,
          maxLines: 4,
          style: const TextStyle(fontSize: 12),
          decoration: _dec('Current repos, goals, milestones...'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Working Scratchpad / Active Goals',
          style: TextStyle(fontSize: 11, color: RigPilotColors.textSecondary),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _scratchpadCtrl,
          minLines: 3,
          maxLines: 6,
          style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
          decoration: _dec('- Active notes shared across sessions'),
        ),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                _saved ? 'Saved to identity profile' : '',
                style: const TextStyle(
                  fontSize: 11,
                  color: RigPilotColors.accentGreen,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: RigPilotColors.accentViolet,
                foregroundColor: Colors.white,
              ),
              onPressed: _saving ? null : _submit,
              child: Text(_saving ? 'Saving...' : 'Save Identity'),
            ),
          ],
        ),
        ],
      ),
    );
  }
}

class _MemoryTabPill extends StatelessWidget {
  const _MemoryTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? RigPilotColors.accentViolet.withValues(alpha: 0.24)
              : RigPilotColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? RigPilotColors.accentViolet.withValues(alpha: 0.5)
                : RigPilotColors.border,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected
                ? const Color(0xFFDDD6FE)
                : RigPilotColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
