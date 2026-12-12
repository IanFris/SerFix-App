import 'dart:async';

import 'package:flutter/material.dart';

import '../../providers/serfix_provider.dart';

Future<void> runWithFeedback(
    BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    if (context.mounted) {
      showSerfixMessage(context, 'Perubahan berhasil disimpan.');
    }
  } catch (error) {
    if (context.mounted) {
      showSerfixMessage(context, error.toString(), error: true);
    }
  }
}

IconData roleIcon(SerfixRole role) => switch (role) {
      SerfixRole.customer => Icons.person_outline,
      SerfixRole.technician => Icons.engineering_outlined,
      SerfixRole.admin => Icons.manage_accounts_outlined,
      SerfixRole.manager => Icons.analytics_outlined,
    };

IconData categoryIcon(String name) {
  final value = name.toLowerCase();
  if (RegExp(r'\bac\b').hasMatch(value) || value.contains('pendingin')) {
    return Icons.ac_unit_outlined;
  }
  if (value.contains('cuci') || value.contains('washing')) {
    return Icons.local_laundry_service_outlined;
  }
  if (value.contains('kulkas') || value.contains('refriger')) {
    return Icons.kitchen_outlined;
  }
  return Icons.handyman_outlined;
}

IconData serviceIcon(String service) => service.toLowerCase().contains('ac')
    ? Icons.ac_unit_outlined
    : Icons.handyman_outlined;

String formatRupiah(num amount) {
  final value = amount.round().toString();
  final grouped = StringBuffer();
  for (var index = 0; index < value.length; index++) {
    if (index > 0 && (value.length - index) % 3 == 0) grouped.write('.');
    grouped.write(value[index]);
  }
  return 'Rp $grouped';
}

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String formatDateTime(DateTime date) =>
    '${formatDate(date)} · ${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';

void showSerfixMessage(BuildContext context, String message,
    {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFFB4232D) : null,
    ),
  );
}
