import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_spacing.dart';
import '../../providers/settings_provider.dart';
import '../serfix/serfix_helpers.dart';
import '../serfix/widgets/form_dialog.dart';

/// Mengganti alamat API. Hanya untuk pengembang: di aplikasi produksi
/// alamatnya dikunci (lihat [SettingsProvider.canEditApiBaseUrl]).
Future<void> changeServerAddress(BuildContext context) async {
  final settings = context.read<SettingsProvider>();
  final address = await showDialog<String>(
    context: context,
    builder: (_) => _ServerAddressDialog(current: settings.apiBaseUrl),
  );
  if (address == null || !context.mounted) return;
  final saved = await settings.setApiBaseUrl(address);
  if (!context.mounted) return;
  _report(context, settings, saved, 'Alamat server diganti.');
}

Future<void> restoreServerAddress(BuildContext context) async {
  final settings = context.read<SettingsProvider>();
  final saved = await settings.resetApiBaseUrl();
  if (!context.mounted) return;
  _report(context, settings, saved, 'Alamat server kembali ke bawaan.');
}

void _report(BuildContext context, SettingsProvider settings, bool saved,
        String success) =>
    showSerfixMessage(
      context,
      saved ? success : settings.errorMessage ?? 'Alamat server tidak berubah.',
      error: !saved,
    );

class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog({required this.current});

  final String current;

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  static const _shortcuts = {
    'Komputer ini': 'http://localhost/serfix/api',
    'Emulator Android': 'http://10.0.2.2/serfix/api',
  };

  late final _address = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Alamat server'),
        content: SizedBox(
          width: dialogFieldWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Untuk pengembang. Isi alamat API SerFix yang sedang '
                  'berjalan, termasuk http://.'),
              const SizedBox(height: AppSpacing.x4),
              TextField(
                controller: _address,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Alamat API'),
              ),
              const SizedBox(height: AppSpacing.x3),
              Wrap(
                spacing: AppSpacing.x2,
                children: [
                  for (final MapEntry(key: name, value: address)
                      in _shortcuts.entries)
                    ActionChip(
                      label: Text(name),
                      onPressed: () => _address.text = address,
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _address.text),
            child: const Text('Simpan'),
          ),
        ],
      );
}
