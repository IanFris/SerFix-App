import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../serfix_helpers.dart';

/// Pelanggan: tahap pesanan, kabar terakhir teknisi, dan posisinya di peta.
Future<void> showRequestTracking(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  try {
    final tracking = await provider.getTracking(request.id);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TrackingSheet(
        request: request,
        tracking: tracking,
        viewer: provider.role,
      ),
    );
  } catch (error) {
    if (context.mounted) showSerfixError(context, error);
  }
}

class _TrackingSheet extends StatelessWidget {
  const _TrackingSheet({
    required this.request,
    required this.tracking,
    required this.viewer,
  });

  final SerfixRequest request;
  final RequestTracking? tracking;
  final SerfixRole viewer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final technician = request.technicianName ?? 'Teknisi';
    final latitude = tracking?.latitude;
    final longitude = tracking?.longitude;
    final position = latitude != null && longitude != null
        ? LatLng(latitude, longitude)
        : null;
    final departed =
        tracking != null && tracking!.status != 'not_started' ? tracking : null;
    final updatedAt = departed?.updatedAt;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Lacak teknisi', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.x4),
            OrderTimeline(status: orderStatusOf(request, viewer: viewer)),
            const SizedBox(height: AppSpacing.x3),
            if (departed != null && departed.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                child: Text('Pesan $technician: ${departed.note}',
                    style: theme.textTheme.bodyMedium),
              ),
            if (position == null)
              Text(
                departed == null
                    ? '$technician belum berangkat. Posisinya muncul di sini '
                        'setelah dibagikan.'
                    : '$technician belum membagikan posisinya.',
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              SizedBox(
                height: AppSpacing.trackingMapHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: position,
                      initialZoom: 15,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'id.serfix.app',
                      ),
                      MarkerLayer(markers: [
                        Marker(
                          point: position,
                          width: AppSpacing.markerSize,
                          height: AppSpacing.markerSize,
                          child: const Icon(
                            Icons.location_pin,
                            color: AppColors.primary,
                            size: AppSpacing.iconExtraLarge,
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                // Posisi ini kiriman terakhir, bukan siaran langsung.
                joinFacts([
                  updatedAt == null
                      ? 'Posisi terakhir yang dibagikan'
                      : 'Posisi terakhir, '
                          '${friendlySchedule(updatedAt.toLocal())}',
                  'Peta © OpenStreetMap',
                ]),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<Position?> _capturePosition() async {
  try {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 6),
      ),
    );
  } catch (_) {
    return null;
  }
}

/// Teknisi: mengabari pelanggan bahwa ia berangkat atau sudah sampai.
Future<void> updateRequestTracking(BuildContext context,
    SerfixProvider provider, SerfixRequest request) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TrackingForm(provider: provider, request: request),
  );
  if (message != null && context.mounted) showSerfixMessage(context, message);
}

class _TrackingForm extends StatefulWidget {
  const _TrackingForm({required this.provider, required this.request});

  final SerfixProvider provider;
  final SerfixRequest request;

  @override
  State<_TrackingForm> createState() => _TrackingFormState();
}

class _TrackingFormState extends State<_TrackingForm> {
  final _eta = TextEditingController();
  final _note = TextEditingController();
  late bool _arrived = widget.request.trackingStatus == 'heading';
  bool _shareLocation = true;
  bool _sending = false;

  @override
  void dispose() {
    _eta.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppSpacing.x4, 0, AppSpacing.x4,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Kabari pelanggan', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.x3),
          Wrap(
            spacing: AppSpacing.x2,
            children: [
              ChoiceChip(
                label: const Text('Saya berangkat'),
                selected: !_arrived,
                onSelected: (_) => setState(() => _arrived = false),
              ),
              ChoiceChip(
                label: const Text('Saya sudah sampai'),
                selected: _arrived,
                onSelected: (_) => setState(() => _arrived = true),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x4),
          if (!_arrived) ...[
            TextField(
              controller: _eta,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: const InputDecoration(
                labelText: 'Lama perjalanan (opsional)',
                hintText: 'Contoh: 20',
                suffixText: 'menit',
              ),
            ),
            const SizedBox(height: AppSpacing.x4),
          ],
          TextField(
            controller: _note,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Pesan untuk pelanggan (opsional)',
              hintText: _arrived
                  ? 'Contoh: saya di depan pagar'
                  : 'Contoh: mampir beli sparepart dulu',
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.x2),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _shareLocation,
            onChanged: (value) => setState(() => _shareLocation = value),
            title: const Text('Bagikan posisi saya sekarang'),
            subtitle: const Text('Satu kali kirim, bukan dilacak terus.'),
          ),
          const SizedBox(height: AppSpacing.x3),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Mengirim...' : 'Kirim kabar'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      final position = _shareLocation ? await _capturePosition() : null;
      await widget.provider.updateTracking(
        requestId: widget.request.id,
        status: _arrived ? 'arrived' : 'heading',
        latitude: position?.latitude,
        longitude: position?.longitude,
        etaMinutes: _arrived ? null : int.tryParse(_eta.text),
        note: _note.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        position != null
            ? 'Kabar dan posisi Anda terkirim ke pelanggan.'
            : _shareLocation
                ? 'Kabar terkirim, tetapi tanpa posisi. Nyalakan GPS dan '
                    'izinkan SerFix memakai lokasi.'
                : 'Kabar terkirim ke pelanggan.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showSerfixError(context, error);
    }
  }
}
