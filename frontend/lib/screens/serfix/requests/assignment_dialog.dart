import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';

class AssignmentDialog extends StatefulWidget {
  const AssignmentDialog({super.key, required this.request});

  final SerfixRequest request;

  @override
  State<AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<AssignmentDialog> {
  late DateTime _scheduledAt;
  late Future<List<SerfixTechnician>> _technicians;
  int? _technicianId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _scheduledAt = widget.request.scheduledAt;
    _loadTechnicians();
  }

  void _loadTechnicians() {
    _technicians = context
        .read<SerfixProvider>()
        .findAvailableTechnicians(widget.request, _scheduledAt);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Tugaskan teknisi'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.request.service} · ${widget.request.area}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Jadwal'),
                subtitle: Text(formatDateTime(_scheduledAt)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickSchedule,
              ),
              FutureBuilder<List<SerfixTechnician>>(
                future: _technicians,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Column(
                      children: [
                        SerfixSkeleton(height: AppSpacing.serviceIconBox),
                        SizedBox(height: AppSpacing.x2),
                        SerfixSkeleton(height: AppSpacing.serviceIconBox),
                      ],
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Teknisi belum dapat dimuat. Periksa koneksi lalu '
                          'coba lagi.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        TextButton.icon(
                          onPressed: () => setState(_loadTechnicians),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    );
                  }
                  final available = snapshot.data ?? [];
                  if (available.isEmpty) {
                    return const Text(
                      'Tidak ada teknisi sesuai keahlian dan area pada jadwal '
                      'ini. Pilih waktu lain atau hubungi SerFix.',
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: available.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AppSpacing.x2),
                      itemBuilder: (context, index) {
                        final technician = available[index];
                        return _TechnicianOptionCard(
                          technician: technician,
                          selected: _technicianId == technician.id,
                          onTap: () => setState(
                            () => _technicianId = technician.id,
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _saving || _technicianId == null ? null : _assign,
            child: Text(_saving ? 'Menyimpan...' : 'Konfirmasi'),
          ),
        ],
      );

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt.isBefore(now) ? now : _scheduledAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (!mounted || time == null) return;
    setState(() {
      _scheduledAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _technicianId = null;
      _loadTechnicians();
    });
  }

  Future<void> _assign() async {
    setState(() => _saving = true);
    try {
      await context.read<SerfixProvider>().assignRequest(
            requestId: widget.request.id,
            technicianId: _technicianId!,
            scheduledAt: _scheduledAt,
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _TechnicianOptionCard extends StatelessWidget {
  const _TechnicianOptionCard({
    required this.technician,
    required this.selected,
    required this.onTap,
  });

  final SerfixTechnician technician;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final border = theme.brightness == Brightness.light
        ? AppColors.neutral200
        : AppColors.darkBorder;

    return Semantics(
      button: true,
      selected: selected,
      label: '${technician.name}, ${technician.area}, ${technician.skills}',
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.08)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            constraints:
                const BoxConstraints(minHeight: AppSpacing.tapTarget + 8),
            padding: const EdgeInsets.all(AppSpacing.x3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(
                color: selected ? accent : border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: AppSpacing.serviceIconBox,
                  height: AppSpacing.serviceIconBox,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.engineering_outlined,
                    color: accent,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        technician.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        technician.area,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (technician.skills.isNotEmpty)
                        Text(
                          technician.skills,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? accent : AppColors.neutral500,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
