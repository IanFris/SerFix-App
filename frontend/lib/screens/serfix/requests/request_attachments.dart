import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

/// Batas ukuran foto di server (api/enhancements, action=attachment).
const _maxUploadBytes = 5 * 1024 * 1024;

/// Jenis foto yang bisa dipilih sebelum mengirim.
const _photoKinds = {
  'damage': 'Foto kerusakan',
  'repair': 'Foto hasil perbaikan',
  'payment': 'Bukti pembayaran',
  'other': 'Foto lain',
};

String _kindLabel(String kind) =>
    kind == 'signature' ? 'Tanda tangan' : _photoKinds[kind] ?? 'Foto lain';

Future<void> openRequestAttachments(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AttachmentsSheet(provider: provider, request: request),
    );

class _AttachmentsSheet extends StatefulWidget {
  const _AttachmentsSheet({required this.provider, required this.request});

  final SerfixProvider provider;
  final SerfixRequest request;

  @override
  State<_AttachmentsSheet> createState() => _AttachmentsSheetState();
}

class _AttachmentsSheetState extends State<_AttachmentsSheet> {
  late Future<List<RequestAttachment>> _files = _fetch();
  late String _kind = _initialKind;
  bool _uploading = false;

  /// Jenis yang paling mungkin dikirim sesuai peran dan tahap pesanan.
  String get _initialKind => widget.provider.role != SerfixRole.customer
      ? 'repair'
      : widget.request.status == ServiceRequestStatus.completed
          ? 'payment'
          : 'damage';

  Future<List<RequestAttachment>> _fetch() =>
      widget.provider.getAttachments(widget.request.id);

  // Blok, bukan panah: setState menolak closure yang mengembalikan Future.
  void _reload() => setState(() {
        _files = _fetch();
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Foto & bukti', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.x3),
            Flexible(
              child: FutureBuilder<List<RequestAttachment>>(
                future: _files,
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpacing.x5),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(friendlyError(snapshot.error!)),
                        TextButton(
                          onPressed: _reload,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    );
                  }
                  final files = snapshot.data ?? [];
                  if (files.isEmpty) {
                    return const Text('Belum ada foto untuk pesanan ini.');
                  }
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final file in files) _AttachmentTile(file: file),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
            DropdownButtonFormField<String>(
              isExpanded: true,
              style: Theme.of(context).textTheme.bodyLarge,
              initialValue: _kind,
              decoration:
                  const InputDecoration(labelText: 'Foto yang mau dikirim'),
              items: [
                for (final MapEntry(:key, :value) in _photoKinds.entries)
                  DropdownMenuItem(value: key, child: Text(value)),
              ],
              onChanged: (value) => setState(() => _kind = value ?? 'other'),
            ),
            const SizedBox(height: AppSpacing.x3),
            if (_uploading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.x3),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: AppSpacing.x3),
                    Text('Mengirim...'),
                  ],
                ),
              )
            else
              Wrap(
                spacing: AppSpacing.x2,
                runSpacing: AppSpacing.x2,
                children: [
                  FilledButton.icon(
                    onPressed: () => _sendPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Ambil foto'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _sendPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Pilih dari galeri'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _sendSignature,
                    icon: const Icon(Icons.draw_outlined),
                    label: const Text('Tanda tangan'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendPhoto(ImageSource source) => _send(
        kind: _kind,
        success: 'Foto terkirim.',
        pick: () async {
          final picked = await ImagePicker()
              .pickImage(source: source, imageQuality: 85, maxWidth: 1600);
          return picked == null
              ? null
              : (picked.name, await picked.readAsBytes());
        },
      );

  Future<void> _sendSignature() => _send(
        kind: 'signature',
        success: 'Tanda tangan tersimpan.',
        pick: () async {
          final bytes = await _openSignaturePad(context);
          return bytes == null
              ? null
              : ('tanda-tangan-${widget.request.id}.png', bytes);
        },
      );

  /// Mengirim berkas dari [pick]. Bila pengguna batal memilih, tidak terjadi
  /// apa-apa dan tidak ada pesan "terkirim".
  Future<void> _send({
    required String kind,
    required String success,
    required Future<(String, Uint8List)?> Function() pick,
  }) async {
    try {
      final file = await pick();
      if (file == null || !mounted) return;
      final (name, bytes) = file;
      if (bytes.length > _maxUploadBytes) {
        showSerfixMessage(
            context, 'Fotonya lebih dari 5 MB. Pilih foto yang lebih kecil.',
            error: true);
        return;
      }
      setState(() => _uploading = true);
      await widget.provider.uploadAttachment(
        requestId: widget.request.id,
        kind: kind,
        fileName: name,
        base64: base64Encode(bytes),
      );
      if (!mounted) return;
      _reload();
      showSerfixMessage(context, success);
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({required this.file});

  final RequestAttachment file;

  @override
  Widget build(BuildContext context) {
    final createdAt = file.createdAt;
    final hasImage = file.isImage && file.filePath.isNotEmpty;
    final url = '${ApiConstants.baseUrl}/${file.filePath}';
    final label = _kindLabel(file.kind);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: hasImage
          ? ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: Image.network(
                url,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            )
          : Icon(file.isSignature ? Icons.draw_outlined : Icons.attach_file),
      title: Text(label),
      subtitle: Text(joinFacts([
        if (file.uploaderName.isNotEmpty) 'Dari ${file.uploaderName}',
        if (createdAt != null) formatDateTime(createdAt.toLocal()),
      ])),
      trailing: hasImage ? const Icon(Icons.zoom_in) : null,
      onTap:
          hasImage ? () => unawaited(_previewImage(context, url, label)) : null,
    );
  }
}

Future<void> _previewImage(BuildContext context, String url, String title) =>
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  tooltip: 'Tutup',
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
                    padding: EdgeInsets.all(AppSpacing.x8),
                    child: Text('Fotonya tidak bisa dibuka. Cek internet Anda, '
                        'lalu coba lagi.'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

Future<Uint8List?> _openSignaturePad(BuildContext context) async {
  const size = Size(320, 220);
  final strokes = <List<Offset>>[];
  return showDialog<Uint8List>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Tanda tangan serah terima'),
        content: SizedBox.fromSize(
          size: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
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
                size: size,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: strokes.isEmpty ? null : () => setState(strokes.clear),
            child: const Text('Ulangi'),
          ),
          FilledButton(
            onPressed: strokes.isEmpty
                ? null
                : () async {
                    final recorder = ui.PictureRecorder();
                    final canvas = Canvas(recorder, Offset.zero & size);
                    canvas.drawRect(
                        Offset.zero & size, Paint()..color = Colors.white);
                    _SignaturePainter(strokes).paint(canvas, size);
                    final image = await recorder
                        .endRecording()
                        .toImage(size.width.toInt(), size.height.toInt());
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
