import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../serfix_helpers.dart';

Future<void> showRequestTracking(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  try {
    final tracking = await provider.getTracking(request.id);
    if (!context.mounted) return;
    final status = orderStatusOf(request, viewer: provider.role);
    final eta = int.tryParse('${tracking?['eta_minutes']}');
    final heading = tracking?['status'] == 'heading';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Builder(builder: (sheetContext) {
            final latitude = double.tryParse('${tracking?['latitude']}');
            final longitude = double.tryParse('${tracking?['longitude']}');
            final position = latitude != null && longitude != null
                ? LatLng(latitude, longitude)
                : null;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Lacak pesanan #${request.id}',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    if (heading && eta != null && eta > 0)
                      Semantics(
                        label: 'Perkiraan tiba $eta menit lagi',
                        excludeSemantics: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: AppSpacing.iconSmall,
                              color: Theme.of(sheetContext).colorScheme.primary,
                            ),
                            const SizedBox(width: AppSpacing.x1),
                            Text(
                              'Tiba ± $eta menit',
                              style:
                                  Theme.of(sheetContext).textTheme.labelLarge,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x4),
                OrderTimeline(status: status),
                if (tracking?['note']?.toString().isNotEmpty == true) ...[
                  const SizedBox(height: AppSpacing.x3),
                  Text(
                    tracking!['note'].toString(),
                    style: Theme.of(sheetContext).textTheme.bodyMedium,
                  ),
                ],
                if (position != null) ...[
                  const SizedBox(height: AppSpacing.x4),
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
                ],
              ],
            );
          }),
        ),
      ),
    );
  } catch (error) {
    if (context.mounted) {
      showSerfixMessage(context, error.toString(), error: true);
    }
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

Future<void> updateRequestTracking(BuildContext context,
    SerfixProvider provider, SerfixRequest request) async {
  String status = 'heading';
  bool includeGps = true;
  bool submitting = false;
  final etaController = TextEditingController(text: '30');
  final noteController = TextEditingController();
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
            const Text('Update status perjalanan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: status,
              items: const [
                DropdownMenuItem(
                    value: 'heading', child: Text('Menuju lokasi')),
                DropdownMenuItem(value: 'arrived', child: Text('Sudah tiba')),
                DropdownMenuItem(
                    value: 'working', child: Text('Sedang bekerja')),
                DropdownMenuItem(value: 'completed', child: Text('Selesai')),
              ],
              onChanged: (value) =>
                  setSheetState(() => status = value ?? 'heading'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: etaController,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Estimasi tiba (menit)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                  labelText: 'Catatan perjalanan (opsional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: includeGps,
              onChanged: (value) => setSheetState(() => includeGps = value),
              title: const Text('Sertakan koordinat GPS saat ini'),
              subtitle: const Text('Menampilkan posisi Anda di peta pelanggan'),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        setSheetState(() => submitting = true);
                        try {
                          final position =
                              includeGps ? await _capturePosition() : null;
                          final customNote = noteController.text.trim();
                          await provider.updateTracking(
                            requestId: request.id,
                            status: status,
                            latitude: position?.latitude,
                            longitude: position?.longitude,
                            etaMinutes: int.tryParse(etaController.text),
                            note: customNote.isNotEmpty
                                ? customNote
                                : (status == 'arrived'
                                    ? 'Teknisi sudah tiba di lokasi.'
                                    : 'Teknisi memperbarui status perjalanan.'),
                          );
                          if (sheetContext.mounted) {
                            Navigator.pop(sheetContext);
                          }
                          if (context.mounted) {
                            showSerfixMessage(
                              context,
                              position != null
                                  ? 'Status & lokasi GPS diperbarui.'
                                  : includeGps
                                      ? 'Status diperbarui (GPS tidak tersedia).'
                                      : 'Status lokasi diperbarui.',
                            );
                          }
                        } catch (error) {
                          if (sheetContext.mounted) {
                            setSheetState(() => submitting = false);
                            showSerfixMessage(sheetContext, error.toString(),
                                error: true);
                          }
                        }
                      },
                child: Text(submitting ? 'Mengirim...' : 'Simpan status'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  etaController.dispose();
  noteController.dispose();
}
