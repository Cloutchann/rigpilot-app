import 'package:material_ui/material_ui.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';
import '../../chat/view_models/chat_view_model.dart';

String formatRelativeTime(dynamic ts) {
  if (ts == null) return '';
  DateTime? target;
  if (ts is num) {
    if (ts <= 0) return '';
    target = DateTime.fromMillisecondsSinceEpoch((ts * 1000).round());
  } else {
    final raw = ts.toString().trim();
    if (raw.isEmpty) return '';
    final asNum = double.tryParse(raw);
    if (asNum != null) {
      if (asNum <= 0) return '';
      target = DateTime.fromMillisecondsSinceEpoch((asNum * 1000).round());
    } else {
      // SQLite CURRENT_TIMESTAMP returns 'YYYY-MM-DD HH:MM:SS' in UTC.
      final hasTz = raw.endsWith('Z') ||
          RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(raw);
      final normalized =
          raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
      target = DateTime.tryParse(hasTz ? normalized : '${normalized}Z') ??
          DateTime.tryParse(raw);
    }
  }
  if (target == null) return ts.toString();

  final diffSec =
      ((target.millisecondsSinceEpoch - DateTime.now().millisecondsSinceEpoch) /
              1000)
          .round();
  final abs = diffSec.abs();
  if (abs < 60) {
    return diffSec >= 0 ? 'in ${abs}s' : '${abs}s ago';
  }
  if (abs < 3600) {
    final mins = (abs / 60).round();
    return diffSec >= 0 ? 'in ${mins}m' : '${mins}m ago';
  }
  if (abs < 86400) {
    final hours = (abs / 3600).round();
    return diffSec >= 0 ? 'in ${hours}h' : '${hours}h ago';
  }
  final local = target.toLocal();
  return '${local.month}/${local.day}/${local.year}';
}

class ProactiveDrawer extends StatefulWidget {
  const ProactiveDrawer({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  State<ProactiveDrawer> createState() => _ProactiveDrawerState();
}

class _ProactiveDrawerState extends State<ProactiveDrawer> {
  String _tab = 'inbox';
  bool _adding = false;
  bool _submitting = false;
  String _kind = 'prompt';
  bool _oneShot = false;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _intervalCtrl = TextEditingController(text: '60');
  final TextEditingController _promptCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _intervalCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitCreate() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _submitting) return;
    final parsedInterval = int.tryParse(_intervalCtrl.text.trim()) ?? 60;
    setState(() => _submitting = true);
    try {
      final ok = await widget.viewModel.createSchedule(
        name: name,
        kind: _kind,
        intervalMinutes: parsedInterval < 1 ? 1 : parsedInterval,
        oneShot: _oneShot,
        prompt: _promptCtrl.text.trim(),
      );
      if (ok && mounted) {
        _nameCtrl.clear();
        _intervalCtrl.text = '60';
        _promptCtrl.clear();
        setState(() {
          _kind = 'prompt';
          _oneShot = false;
          _adding = false;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _runNow(ScheduledTask task) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final res = await widget.viewModel.runScheduleNow(task.id);
    if (!mounted || messenger == null) return;
    if (res == null) {
      final err = widget.viewModel.error;
      if (err != null && err.isNotEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(err)));
      }
      return;
    }
    final msg = res.alreadyRunning
        ? '${task.name} is already running.'
        : res.error != null && res.error!.isNotEmpty
            ? 'Run failed: ${res.error}'
            : res.suppressed
                ? 'Ran ${task.name} (SILENT_OK — no alert needed).'
                : 'Ran ${task.name} — check Inbox.';
    messenger.showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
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
            return Column(
              children: <Widget>[
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFF06B6D4).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFF06B6D4).withValues(alpha: 0.28),
                          ),
                        ),
                        child: const Icon(
                          Icons.notifications_outlined,
                          size: 18,
                          color: Color(0xFF22D3EE),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                const Text(
                                  'Proactive Feed',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: RigPilotColors.textPrimary,
                                  ),
                                ),
                                if (vm.unreadInboxCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF06B6D4)
                                          .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: const Color(0xFF06B6D4)
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Text(
                                      '${vm.unreadInboxCount} new',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontFamily: 'monospace',
                                        color: Color(0xFFA5F3FC),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const Text(
                              'Autonomous checks, reminders & alerts',
                              style: TextStyle(
                                fontSize: 11,
                                color: RigPilotColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh proactive feed',
                        icon: vm.loadingProactive
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh, size: 19),
                        onPressed: vm.config.isConfigured
                            ? () => vm.refreshProactive(surfaceErrors: true)
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Close Proactive Feed',
                        icon: const Icon(Icons.close, size: 19),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                // Tabs
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _TabPill(
                          label: 'Inbox (${vm.inboxItems.length})',
                          selected: _tab == 'inbox',
                          onTap: () => setState(() => _tab = 'inbox'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _TabPill(
                          label: 'Schedules (${vm.schedules.length})',
                          selected: _tab == 'schedules',
                          onTap: () => setState(() => _tab = 'schedules'),
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1, color: RigPilotColors.border),

                Expanded(
                  child: _tab == 'inbox'
                      ? _buildInboxTab(vm)
                      : _buildSchedulesTab(vm),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildInboxTab(ChatViewModel vm) {
    return Column(
      children: <Widget>[
        if (vm.unreadInboxCount > 0)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: RigPilotColors.border)),
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: RigPilotColors.textSecondary,
                ),
                onPressed: vm.markAllInboxItemsRead,
                icon: const Icon(Icons.done_all, size: 15),
                label: const Text('Mark all read', style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
        Expanded(
          child: vm.inboxItems.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.notifications_none,
                          size: 32,
                          color: RigPilotColors.textMuted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Your proactive feed is quiet.',
                          style: TextStyle(
                            fontSize: 13,
                            color: RigPilotColors.textSecondary,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Add a heartbeat schedule or reminder in the Schedules tab.',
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
                  itemCount: vm.inboxItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final item = vm.inboxItems[idx];
                    return _InboxItemCard(
                      item: item,
                      onMarkRead: () => vm.markInboxItemRead(item.id),
                      onDiscuss: () {
                        Navigator.of(context).pop();
                        vm.discussInboxItem(item);
                      },
                      onDelete: () => vm.deleteInboxItem(item.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSchedulesTab(ChatViewModel vm) {
    return Column(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: RigPilotColors.border)),
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.schedule, size: 14, color: Color(0xFF22D3EE)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Background heartbeat tasks',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: RigPilotColors.textMuted),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  side: const BorderSide(color: RigPilotColors.borderStrong),
                ),
                onPressed: () => setState(() => _adding = !_adding),
                icon: Icon(_adding ? Icons.close : Icons.add, size: 15),
                label: Text(
                  _adding ? 'Cancel' : 'New Schedule',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        if (_adding)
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
                  controller: _nameCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Schedule name (e.g. Morning Briefing)',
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
                        initialValue: _kind,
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
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: const <DropdownMenuItem<String>>[
                          DropdownMenuItem<String>(
                            value: 'prompt',
                            child: Text('Agent Prompt Check'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'morning_briefing',
                            child: Text('Morning Briefing'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'pc_health',
                            child: Text('PC Health Check'),
                          ),
                          DropdownMenuItem<String>(
                            value: 'reminder',
                            child: Text('Simple Reminder'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _kind = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 86,
                      child: TextField(
                        controller: _intervalCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          labelText: 'Min',
                          isDense: true,
                          filled: true,
                          fillColor: RigPilotColors.surfaceElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _promptCtrl,
                  minLines: 2,
                  maxLines: 3,
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    hintText:
                        'Instructions or reminder text (optional; use alert_only for quiet pc_health)',
                    isDense: true,
                    filled: true,
                    fillColor: RigPilotColors.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Checkbox(
                      value: _oneShot,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) => setState(() => _oneShot = v ?? false),
                    ),
                    const Expanded(
                      child: Text(
                        'One-shot (minutes from now)',
                        style: TextStyle(
                          fontSize: 11,
                          color: RigPilotColors.textSecondary,
                        ),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0891B2),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed:
                          _nameCtrl.text.trim().isEmpty || _submitting
                              ? null
                              : _submitCreate,
                      child: Text(_submitting ? 'Saving...' : 'Create'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: vm.schedules.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.schedule,
                          size: 32,
                          color: RigPilotColors.textMuted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'No proactive schedules yet.',
                          style: TextStyle(
                            fontSize: 13,
                            color: RigPilotColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: vm.schedules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final sch = vm.schedules[idx];
                    final isRunning = vm.isScheduleRunning(sch.id);
                    return _ScheduleCard(
                      schedule: sch,
                      running: isRunning,
                      onToggle: () => vm.toggleSchedule(sch.id, !sch.enabled),
                      onRunNow: () => _runNow(sch),
                      onDelete: () => vm.deleteSchedule(sch.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
              ? const Color(0xFF06B6D4).withValues(alpha: 0.18)
              : RigPilotColors.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? const Color(0xFF06B6D4).withValues(alpha: 0.45)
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
                ? const Color(0xFFA5F3FC)
                : RigPilotColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _InboxItemCard extends StatelessWidget {
  const _InboxItemCard({
    required this.item,
    required this.onMarkRead,
    required this.onDiscuss,
    required this.onDelete,
  });

  final InboxItem item;
  final VoidCallback onMarkRead;
  final VoidCallback onDiscuss;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final (Color border, Color bg, IconData icon, Color iconColor) =
        switch (item.severity) {
      'alert' => (
          RigPilotColors.accentRed.withValues(alpha: 0.38),
          RigPilotColors.accentRed.withValues(alpha: 0.10),
          Icons.warning_amber_rounded,
          RigPilotColors.accentRed,
        ),
      'warning' => (
          RigPilotColors.accentAmber.withValues(alpha: 0.38),
          RigPilotColors.accentAmber.withValues(alpha: 0.10),
          Icons.warning_amber_rounded,
          RigPilotColors.accentAmber,
        ),
      'success' => (
          RigPilotColors.accentGreen.withValues(alpha: 0.34),
          RigPilotColors.accentGreen.withValues(alpha: 0.08),
          Icons.auto_awesome,
          RigPilotColors.accentGreen,
        ),
      _ => (
          item.read
              ? RigPilotColors.border
              : const Color(0xFF06B6D4).withValues(alpha: 0.38),
          RigPilotColors.background,
          Icons.info_outline,
          const Color(0xFF22D3EE),
        ),
    };

    return Opacity(
      opacity: item.read ? 0.78 : 1.0,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RigPilotColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  formatRelativeTime(item.createdAt),
                  style: const TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: RigPilotColors.textMuted,
                  ),
                ),
              ],
            ),
            if (item.body.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                item.body,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: RigPilotColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Divider(height: 1, color: RigPilotColors.border),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: RigPilotColors.border),
                  ),
                  child: Text(
                    item.source,
                    style: const TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: RigPilotColors.textMuted,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (!item.read)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: const Color(0xFF67E8F9),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: onMarkRead,
                        child: const Text('Read', style: TextStyle(fontSize: 11)),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: RigPilotColors.textPrimary,
                        backgroundColor: Colors.white.withValues(alpha: 0.06),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: onDiscuss,
                      icon: const Icon(Icons.chat_bubble_outline, size: 12),
                      label:
                          const Text('Discuss', style: TextStyle(fontSize: 11)),
                    ),
                    IconButton(
                      tooltip: 'Delete inbox item',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: RigPilotColors.textMuted,
                      ),
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.running,
    required this.onToggle,
    required this.onRunNow,
    required this.onDelete,
  });

  final ScheduledTask schedule;
  final bool running;
  final VoidCallback onToggle;
  final VoidCallback onRunNow;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final nextText = schedule.nextRunAt != null
        ? ' · next ${formatRelativeTime(schedule.nextRunAt)}'
        : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: RigPilotColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RigPilotColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      schedule.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: RigPilotColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${schedule.kind} · every ${schedule.intervalMinutes}m$nextText',
                      style: const TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: RigPilotColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: onToggle,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: schedule.enabled
                        ? RigPilotColors.accentGreen.withValues(alpha: 0.16)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: schedule.enabled
                          ? RigPilotColors.accentGreen.withValues(alpha: 0.4)
                          : RigPilotColors.borderStrong,
                    ),
                  ),
                  child: Text(
                    schedule.enabled ? 'On' : 'Paused',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: schedule.enabled
                          ? RigPilotColors.accentGreen
                          : RigPilotColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (schedule.prompt.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              schedule.prompt,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: RigPilotColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Divider(height: 1, color: RigPilotColors.border),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: const Color(0xFF67E8F9),
                  backgroundColor:
                      const Color(0xFF06B6D4).withValues(alpha: 0.12),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: running ? null : onRunNow,
                icon: running
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF67E8F9),
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 15),
                label: Text(
                  running ? 'Running...' : 'Run Now',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              IconButton(
                tooltip: 'Delete schedule',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: RigPilotColors.textMuted,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
