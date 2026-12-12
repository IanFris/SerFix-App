import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

Future<void> openRequestReschedule(BuildContext context,
    SerfixProvider provider, SerfixRequest request) async {
  final currentUserId = context.read<AuthProvider>().currentUser?.id;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        final future = provider.getReschedules(request.id);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Penjadwalan ulang #${request.id}',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await _proposeNewSchedule(
                            sheetContext, provider, request);
                        setSheetState(() {});
                      },
                      icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                      label: const Text('Usulkan baru'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x3),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: future,
                  builder: (_, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final items = snapshot.data ?? [];
                    if (items.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                            'Belum ada usulan perubahan jadwal untuk pesanan ini.'),
                      );
                    }
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 340),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(),
                        itemBuilder: (_, index) {
                          final item = items[index];
                          final id = int.tryParse('${item['id']}') ?? 0;
                          final proposedBy =
                              int.tryParse('${item['proposed_by']}') ?? 0;
                          final status =
                              item['status']?.toString() ?? 'pending';
                          final canRespond = status == 'pending' &&
                              currentUserId != null &&
                              proposedBy != currentUserId;
                          final when = DateTime.tryParse(
                              item['proposed_at']?.toString() ?? '');
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.schedule_outlined),
                                title: Text(when == null
                                    ? '${item['proposed_at']}'
                                    : formatDateTime(when.toLocal())),
                                subtitle: Text(
                                  'Pengusul: ${item['proposer_name'] ?? 'Pengguna'} · Status: $status'
                                  '${(item['reason']?.toString().isNotEmpty ?? false) ? '\nAlasan: ${item['reason']}' : ''}',
                                ),
                              ),
                              if (canRespond && id > 0)
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () async {
                                        await runWithFeedback(sheetContext,
                                            () async {
                                          await provider.respondReschedule(
                                            requestId: request.id,
                                            proposalId: id,
                                            decision: 'approved',
                                          );
                                          await provider.refresh();
                                        });
                                        setSheetState(() {});
                                      },
                                      icon: const Icon(Icons.check, size: 16),
                                      label: const Text('Setujui'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () async {
                                        await runWithFeedback(sheetContext,
                                            () async {
                                          await provider.respondReschedule(
                                            requestId: request.id,
                                            proposalId: id,
                                            decision: 'rejected',
                                          );
                                        });
                                        setSheetState(() {});
                                      },
                                      icon: const Icon(Icons.close, size: 16),
                                      label: const Text('Tolak'),
                                    ),
                                  ],
                                ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> _proposeNewSchedule(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  final now = DateTime.now();
  final firstAvailableTime = now.add(const Duration(minutes: 5));
  final firstDate = DateTime(now.year, now.month, now.day);
  final initialDate = request.scheduledAt.isAfter(firstAvailableTime)
      ? request.scheduledAt
      : firstAvailableTime;
  final date = await showDatePicker(
    context: context,
    initialDate: DateTime(initialDate.year, initialDate.month, initialDate.day),
    firstDate: firstDate,
    lastDate: firstDate.add(const Duration(days: 365)),
  );
  if (date == null || !context.mounted) return;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initialDate),
  );
  if (time == null || !context.mounted) return;
  final scheduled =
      DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (!scheduled.isAfter(DateTime.now())) {
    showSerfixMessage(context, 'Pilih waktu setelah waktu saat ini.',
        error: true);
    return;
  }
  final reasonCtrl = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Alasan perubahan jadwal'),
      content: TextField(
        controller: reasonCtrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Alasan (opsional)',
          hintText: 'Contoh: Ada keperluan mendadak di jam sebelumnya',
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal')),
        FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kirim usulan')),
      ],
    ),
  );
  if (confirmed == true && context.mounted) {
    try {
      await provider.proposeReschedule(
        requestId: request.id,
        scheduledAt: scheduled,
        reason: reasonCtrl.text.trim(),
      );
      if (context.mounted) {
        showSerfixMessage(context, 'Usulan jadwal dikirim untuk persetujuan.');
      }
    } catch (error) {
      if (context.mounted) {
        showSerfixMessage(context, error.toString(), error: true);
      }
    }
  }
  reasonCtrl.dispose();
}
