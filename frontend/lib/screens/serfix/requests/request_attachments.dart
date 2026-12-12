import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

Future<void> openRequestAttachments(BuildContext context,
    SerfixProvider provider, SerfixRequest request) async {
  String selectedKind =
      provider.role == SerfixRole.customer ? 'damage' : 'repair';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        final files = Future<List<Map<String, dynamic>>>(
            () => provider.getAttachments(request.id));
        Future<void> uploadPickedImage(ImageSource source) async {
          final picked = await ImagePicker()
              .pickImage(source: source, imageQuality: 85, maxWidth: 1600);
          if (picked == null) return;
          final bytes = await picked.readAsBytes();
          await provider.uploadAttachment(
            requestId: request.id,
            kind: selectedKind,
            fileName: picked.name,
            base64: base64Encode(bytes),
          );
          setSheetState(() {});
          if (sheetContext.mounted) {
            showSerfixMessage(sheetContext, 'Lampiran berhasil diunggah.');
          }
        }

        Future<void> uploadSignature() async {
          final bytes = await _openSignaturePad(sheetContext);
          if (bytes == null) return;
          await provider.uploadAttachment(
            requestId: request.id,
            kind: 'signature',
            fileName: 'signature-${request.id}.png',
            base64: base64Encode(bytes),
          );
          setSheetState(() {});
          if (sheetContext.mounted) {
            showSerfixMessage(sheetContext, 'Tanda tangan berhasil disimpan.');
          }
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Lampiran bukti servis',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: files,
                  builder: (_, snapshot) {
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.data!.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Belum ada lampiran.'),
                      );
                    }
                    return SizedBox(
                      height: 220,
                      child: ListView(
                        children: snapshot.data!.map((item) {
                          final path = item['file_path']?.toString() ?? '';
                          final imageUrl = path.isEmpty
                              ? ''
                              : '${ApiConstants.baseUrl}/$path';
                          final isImage = RegExp(r'\.(jpg|jpeg|png|webp|gif)$',
                                  caseSensitive: false)
                              .hasMatch(path);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: isImage && imageUrl.isNotEmpty
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      imageUrl,
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.image_outlined),
                                    ),
                                  )
                                : Icon(item['kind'] == 'signature'
                                    ? Icons.draw_outlined
                                    : Icons.attach_file),
                            title: Text(item['file_name']?.toString() ?? ''),
                            subtitle: Text(
                                '${_attachmentKindLabel(item['kind']?.toString())} · ${item['uploader_name']}'),
                            trailing: isImage && imageUrl.isNotEmpty
                                ? const Icon(Icons.zoom_in)
                                : null,
                            onTap: isImage && imageUrl.isNotEmpty
                                ? () => _previewImage(
                                      sheetContext,
                                      imageUrl,
                                      item['file_name']?.toString() ??
                                          'Lampiran',
                                    )
                                : null,
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selectedKind,
                  decoration: const InputDecoration(labelText: 'Jenis bukti'),
                  items: const [
                    DropdownMenuItem(
                        value: 'damage', child: Text('Foto kerusakan')),
                    DropdownMenuItem(
                        value: 'repair', child: Text('Foto hasil perbaikan')),
                    DropdownMenuItem(
                        value: 'payment', child: Text('Bukti pembayaran')),
                    DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                  ],
                  onChanged: (value) =>
                      setSheetState(() => selectedKind = value ?? 'other'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => runWithFeedback(sheetContext,
                          () => uploadPickedImage(ImageSource.camera)),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Kamera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => runWithFeedback(sheetContext,
                          () => uploadPickedImage(ImageSource.gallery)),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galeri'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          runWithFeedback(sheetContext, uploadSignature),
                      icon: const Icon(Icons.draw_outlined),
                      label: const Text('Tanda tangan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

String _attachmentKindLabel(String? kind) => switch (kind) {
      'damage' => 'Kerusakan',
      'repair' => 'Perbaikan',
      'payment' => 'Bukti bayar',
      'signature' => 'Tanda tangan',
      _ => 'Lainnya',
    };

Future<void> _previewImage(
    BuildContext context, String url, String title) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Gambar tidak dapat dimuat.'),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<Uint8List?> _openSignaturePad(BuildContext context) async {
  final strokes = <List<Offset>>[];
  return showDialog<Uint8List>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Tanda tangan serah-terima'),
        content: SizedBox(
          width: 320,
          height: 220,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.neutral300),
            ),
            child: GestureDetector(
              onPanStart: (details) => setState(() {
                strokes.add([details.localPosition]);
              }),
              onPanUpdate: (details) => setState(() {
                if (strokes.isEmpty) strokes.add([]);
                strokes.last.add(details.localPosition);
              }),
              child: CustomPaint(
                painter: _SignaturePainter(strokes),
                size: const Size(320, 220),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => strokes.clear()),
            child: const Text('Hapus'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: strokes.isEmpty
                ? null
                : () async {
                    final recorder = ui.PictureRecorder();
                    final canvas =
                        Canvas(recorder, const Rect.fromLTWH(0, 0, 320, 220));
                    canvas.drawRect(
                      const Rect.fromLTWH(0, 0, 320, 220),
                      Paint()..color = Colors.white,
                    );
                    _SignaturePainter(strokes)
                        .paint(canvas, const Size(320, 220));
                    final image =
                        await recorder.endRecording().toImage(320, 220);
                    final data =
                        await image.toByteData(format: ui.ImageByteFormat.png);
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, data?.buffer.asUint8List());
                    }
                  },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint);
        continue;
      }
      final path = ui.Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
