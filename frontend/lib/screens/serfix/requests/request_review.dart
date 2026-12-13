import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

Future<void> openRequestReview(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReviewSheet(provider: provider, request: request),
  );
  if (message != null && context.mounted) showSerfixMessage(context, message);
}

/// Arti tiap bintang, supaya pelanggan tidak menebak bedanya.
const _ratingWords = [
  'Mengecewakan',
  'Kurang',
  'Cukup',
  'Bagus',
  'Sangat bagus',
];

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.provider, required this.request});

  final SerfixProvider provider;
  final SerfixRequest request;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  final _review = TextEditingController();

  /// 0 = belum memilih. Tidak diisi 5 lebih dulu supaya nilainya benar-benar
  /// pilihan pelanggan.
  int _rating = 0;
  bool _sending = false;

  /// Ulasan yang pernah dikirim untuk pesanan ini; null bila belum ada.
  ServiceReview? _previous;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPrevious());
  }

  /// Mengisi lembar dengan ulasan sebelumnya, supaya pelanggan mengubahnya
  /// dan tidak menimpanya tanpa sadar.
  Future<void> _loadPrevious() async {
    final ServiceReview? previous;
    try {
      previous = await widget.provider.getReview(widget.request.id);
    } catch (_) {
      // Ulasan baru tetap bisa dikirim walau yang lama tidak termuat.
      return;
    }
    if (!mounted || previous == null) return;
    setState(() {
      _previous = previous;
      // Yang sudah mulai diisi pelanggan tidak diganti.
      if (_rating == 0) _rating = previous!.rating;
      if (_review.text.isEmpty) _review.text = previous!.review;
    });
  }

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final technician = widget.request.technicianName ?? 'teknisinya';
    final previous = _previous;
    final reviewedAt = previous?.createdAt;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.x4, 0, AppSpacing.x4,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bagaimana kerja $technician?',
                style: theme.textTheme.titleLarge),
            if (previous != null) ...[
              const SizedBox(height: AppSpacing.x1),
              Text(
                reviewedAt == null
                    ? 'Anda sudah menilai. Ubah di sini kalau perlu.'
                    : 'Anda menilai pada ${formatDate(reviewedAt)}. Ubah di '
                        'sini kalau perlu.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: AppSpacing.x2),
            Row(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    tooltip: '$star bintang: ${_ratingWords[star - 1]}',
                    onPressed: () => setState(() => _rating = star),
                    color: theme.colorScheme.primary,
                    icon:
                        Icon(star <= _rating ? Icons.star : Icons.star_border),
                  ),
              ],
            ),
            Text(
              _rating == 0
                  ? 'Ketuk bintangnya dulu.'
                  : _ratingWords[_rating - 1],
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x4),
            TextField(
              controller: _review,
              maxLines: 3,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Ceritakan pengalamannya (opsional)',
                hintText: 'Contoh: datang tepat waktu dan menjelaskan '
                    'kerusakannya',
                hintMaxLines: 2,
                counterText: '',
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _rating == 0 || _sending ? null : _send,
                child: Text(_sending
                    ? 'Mengirim...'
                    : previous == null
                        ? 'Kirim ulasan'
                        : 'Simpan perubahan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await widget.provider
          .saveReview(widget.request.id, _rating, _review.text.trim());
      if (!mounted) return;
      Navigator.pop(
        context,
        _previous == null
            ? 'Terima kasih, ulasan Anda tersimpan.'
            : 'Ulasan Anda diperbarui.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showSerfixError(context, error);
    }
  }
}
