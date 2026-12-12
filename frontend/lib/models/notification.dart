import 'json_utils.dart';

/// Notifikasi in-app (tabel service_notifications).
class SerfixNotification {
  const SerfixNotification({
    required this.id,
    this.requestId,
    this.type = '',
    this.title = '',
    this.message = '',
    this.isRead = true,
    this.createdAt,
  });

  /// 0 bila tidak diketahui (mis. dari push tanpa notification_id).
  final int id;
  final int? requestId;

  /// Kategori untuk ikon dan navigasi: request, estimate, payment, warranty,
  /// message, schedule, cancellation, general.
  final String type;
  final String title;
  final String message;
  final bool isRead;
  final DateTime? createdAt;

  factory SerfixNotification.fromJson(Map<String, dynamic> json) =>
      SerfixNotification(
        id: jsonIntOrNull(json['id']) ?? 0,
        requestId: jsonIntOrNull(json['service_request_id']),
        type: jsonString(json['type']),
        title: jsonString(json['title']),
        message: jsonString(json['message']),
        // Kolom is_read: 0 = belum dibaca. Nilai kosong dianggap sudah dibaca.
        isRead: jsonBool(json['is_read'], fallback: true),
        createdAt: jsonDateOrNull(json['created_at']),
      );

  /// Dari `data` pesan FCM (lihat api/helpers/notifications.php): hanya
  /// berisi id, tipe, dan pengajuan terkait.
  factory SerfixNotification.fromPushData(Map<String, dynamic> data) {
    String? nonEmpty(Object? value) {
      final text = value?.toString().trim() ?? '';
      return text.isEmpty ? null : text;
    }

    return SerfixNotification(
      id: jsonIntOrNull(nonEmpty(data['notification_id'])) ?? 0,
      requestId: jsonIntOrNull(nonEmpty(data['service_request_id'])),
      type: nonEmpty(data['type']) ?? 'general',
      isRead: false,
    );
  }

  SerfixNotification copyWith({bool? isRead}) => SerfixNotification(
        id: id,
        requestId: requestId,
        type: type,
        title: title,
        message: message,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'service_request_id': requestId,
        'type': type,
        'title': title,
        'message': message,
        'is_read': isRead ? 1 : 0,
        'created_at': createdAt?.toIso8601String(),
      };
}
