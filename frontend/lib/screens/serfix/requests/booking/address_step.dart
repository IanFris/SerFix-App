import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../providers/serfix_provider.dart';
import 'booking_widgets.dart';

/// Langkah 4: alamat lengkap dan area layanan.
///
/// Bila daftar area tersedia, area dipilih lewat chip (wajib); bila gagal
/// dimuat, area diisi manual.
class BookingAddressStep extends StatelessWidget {
  const BookingAddressStep({
    super.key,
    required this.addressController,
    required this.areaController,
    required this.savedAddresses,
    required this.areas,
    required this.selectedArea,
    required this.onUseAddress,
    required this.onAreaSelected,
  });

  final TextEditingController addressController;
  final TextEditingController areaController;
  final List<CustomerAddress> savedAddresses;
  final List<ServiceArea> areas;
  final ServiceArea? selectedArea;
  final ValueChanged<CustomerAddress> onUseAddress;
  final ValueChanged<ServiceArea> onAreaSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BookingStepHeading(number: 4, title: 'Alamat servis'),
        if (savedAddresses.isNotEmpty)
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              for (final address in savedAddresses.take(4))
                ActionChip(
                  avatar: const Icon(Icons.bookmark_outline, size: 18),
                  label: Text(address.label.isEmpty
                      ? 'Alamat tersimpan'
                      : address.label),
                  onPressed: () => onUseAddress(address),
                ),
            ],
          ),
        BookingTextField(
          controller: addressController,
          label: 'Alamat lengkap',
          hint: 'Nama jalan, nomor rumah, patokan',
          maxLines: 2,
          maxLength: 500,
        ),
        if (areas.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.x3),
          Text('Area', style: theme.textTheme.labelLarge),
          Text('Baru area ini yang kami layani.',
              style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.x2),
          FormField<String>(
            // Area dari alamat tersimpan bisa saja di luar daftar ini.
            validator: (_) =>
                selectedArea == null ? 'Area belum dipilih' : null,
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.x2,
                  runSpacing: AppSpacing.x2,
                  children: [
                    for (final area in areas)
                      ChoiceChip(
                        label: Text(area.name),
                        selected: selectedArea == area,
                        onSelected: (_) {
                          onAreaSelected(area);
                          field.didChange(area.name);
                        },
                      ),
                  ],
                ),
                if (field.hasError && selectedArea == null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.x2),
                    child: Text(
                      field.errorText!,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
        ] else
          BookingTextField(
            controller: areaController,
            label: 'Area',
            hint: 'Contoh: Surabaya',
            maxLength: 120,
          ),
      ],
    );
  }
}
