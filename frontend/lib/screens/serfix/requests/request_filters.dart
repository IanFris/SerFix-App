import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../serfix_helpers.dart';

/// Saringan di atas daftar pesanan: kolom cari, lalu satu baris chip untuk
/// status, layanan, dan tanggal.
///
/// Chip yang belum dipakai hanya menyebut namanya. Chip yang aktif
/// menampilkan nilainya ("Selesai", "1–14 Des") dan punya tanda silang,
/// sehingga selalu terlihat apa yang sedang disaring.
class RequestFilterBar extends StatelessWidget {
  const RequestFilterBar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    required this.status,
    required this.onStatusChanged,
    required this.categories,
    required this.categoryId,
    required this.onCategoryChanged,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.onClearAll,
  });

  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;

  /// Kunci pada [orderStatusFilters]; null berarti semua status.
  final String? status;
  final ValueChanged<String?> onStatusChanged;
  final List<ServiceCategory> categories;
  final int? categoryId;
  final ValueChanged<int?> onCategoryChanged;
  final DateTimeRange? dateRange;
  final ValueChanged<DateTimeRange?> onDateRangeChanged;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final dateRange = this.dateRange;
    final categoryNames = {
      for (final category in categories) category.id: category.name,
    };
    final activeChips =
        [status, categoryId, dateRange].where((value) => value != null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: searchController,
          builder: (_, value, __) => TextField(
            controller: searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: searchHint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                    ),
            ),
            onChanged: onSearchChanged,
          ),
        ),
        const SizedBox(height: AppSpacing.x2),
        Wrap(
          spacing: AppSpacing.x2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _FilterChip(
              name: 'Status',
              value: orderStatusFilters[status],
              onTap: () => _choose<String>(
                context,
                title: 'Status pesanan',
                allLabel: 'Semua status',
                options: orderStatusFilters,
                selected: status,
                onChosen: onStatusChanged,
              ),
              onClear: () => onStatusChanged(null),
            ),
            if (categories.isNotEmpty)
              _FilterChip(
                name: 'Layanan',
                value: categoryNames[categoryId],
                onTap: () => _choose<int>(
                  context,
                  title: 'Layanan',
                  allLabel: 'Semua layanan',
                  options: categoryNames,
                  selected: categoryId,
                  onChosen: onCategoryChanged,
                ),
                onClear: () => onCategoryChanged(null),
              ),
            _FilterChip(
              name: 'Tanggal',
              value: dateRange == null ? null : formatDateRange(dateRange),
              onTap: () => _chooseDates(context),
              onClear: () => onDateRangeChanged(null),
            ),
            // Satu saringan cukup dihapus lewat tanda silangnya sendiri.
            if (activeChips > 1)
              TextButton(
                onPressed: onClearAll,
                child: const Text('Hapus filter'),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _chooseDates(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      initialDateRange: dateRange,
      helpText: 'Tanggal servis',
      saveText: 'Pakai',
    );
    if (picked != null) onDateRangeChanged(picked);
  }

  /// Pilihan dalam lembar bawah. [onChosen] menerima null untuk [allLabel];
  /// menutup lembar tanpa memilih tidak mengubah apa pun.
  Future<void> _choose<T extends Object>(
    BuildContext context, {
    required String title,
    required String allLabel,
    required Map<T, String> options,
    required T? selected,
    required ValueChanged<T?> onChosen,
  }) async {
    // Dibungkus record supaya "semua" (null) berbeda dari "ditutup" (null).
    final chosen = await showModalBottomSheet<(T?,)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        Widget option(T? value, String label) => ListTile(
              title: Text(label),
              selected: value == selected,
              trailing: value == selected
                  ? Icon(Icons.check, color: theme.colorScheme.primary)
                  : null,
              onTap: () => Navigator.pop(sheetContext, (value,)),
            );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: AppSpacing.x4),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x2),
                child: Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ),
              option(null, allLabel),
              for (final entry in options.entries)
                option(entry.key, entry.value),
            ],
          ),
        );
      },
    );
    if (chosen != null) onChosen(chosen.$1);
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.name,
    required this.value,
    required this.onTap,
    required this.onClear,
  });

  final String name;

  /// Nilai yang sedang disaring; null bila chip belum dipakai.
  final String? value;
  final FutureOr<void> Function() onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return InputChip(
      label: value == null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name, semanticsLabel: 'Saring menurut $name'),
                const SizedBox(width: AppSpacing.x1),
                const Icon(Icons.expand_more, size: AppSpacing.iconSmall),
              ],
            )
          : Text(value, semanticsLabel: '$name: $value'),
      selected: value != null,
      showCheckmark: false,
      onPressed: onTap,
      onDeleted: value == null ? null : onClear,
      deleteIcon: const Icon(Icons.close, size: AppSpacing.iconSmall),
      deleteButtonTooltipMessage: 'Hapus filter ${name.toLowerCase()}',
    );
  }
}
