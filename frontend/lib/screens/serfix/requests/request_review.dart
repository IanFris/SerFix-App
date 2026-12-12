import 'dart:async';

import 'package:flutter/material.dart';

import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

Future<void> openRequestReview(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  int rating = 5;
  final review = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, setSheetState) => Padding(
        padding: EdgeInsets.fromLTRB(
            18, 18, 18, MediaQuery.viewInsetsOf(sheetContext).bottom + 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Rating teknisi',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(
              children: List.generate(
                5,
                (index) => IconButton(
                  onPressed: () => setSheetState(() => rating = index + 1),
                  icon: Icon(index < rating ? Icons.star : Icons.star_border),
                  color: Colors.amber,
                ),
              ),
            ),
            TextField(
              controller: review,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Ulasan (opsional)'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await provider.saveReview(
                      request.id, rating, review.text.trim());
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (context.mounted) {
                    showSerfixMessage(
                        context, 'Terima kasih atas ulasan Anda.');
                  }
                },
                child: const Text('Kirim rating'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  review.dispose();
}
