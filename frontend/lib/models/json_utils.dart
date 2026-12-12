// Parser nilai JSON dari backend PHP. PDO MySQL dapat mengirim angka sebagai
// string ("12") atau angka (12), dan boolean sebagai 0/1, "0"/"1", atau
// true/false; semua bentuk itu diterima di sini.

/// Angka wajib; melempar [FormatException] bila tidak ada atau tidak valid.
int jsonRequiredInt(Object? value, String field) {
  if (value is num) return value.toInt();
  final parsed = int.tryParse(value?.toString() ?? '');
  if (parsed == null) {
    throw FormatException('Nilai $field dari server tidak valid.');
  }
  return parsed;
}

/// Angka dengan nilai bawaan bila kosong; tetap melempar bila tidak valid.
int jsonIntOr(Object? value, int fallback) =>
    value == null ? fallback : jsonRequiredInt(value, 'angka');

/// Angka opsional: null bila kosong atau tidak dapat dibaca.
int? jsonIntOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

double jsonDoubleOr(Object? value, double fallback) {
  if (value == null) return fallback;
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  if (parsed == null || !parsed.isFinite) {
    throw const FormatException('Nilai biaya dari server tidak valid.');
  }
  return parsed;
}

/// Angka desimal opsional: null bila kosong, tidak valid, atau tak hingga.
double? jsonDoubleOrNull(Object? value) {
  if (value == null) return null;
  final parsed = value is num ? value.toDouble() : double.tryParse('$value');
  return parsed != null && parsed.isFinite ? parsed : null;
}

/// Boolean dari 0/1, "0"/"1", true/false, atau "true"/"false".
bool jsonBool(Object? value, {required bool fallback}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  return switch (value.toString().trim().toLowerCase()) {
    '0' || 'false' || '' => false,
    _ => true,
  };
}

/// Teks; null menjadi [fallback], nilai lain diubah ke String.
String jsonString(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

/// Teks opsional; hanya null yang menjadi null (string kosong dipertahankan).
String? jsonStringOrNull(Object? value) => value?.toString();

/// Tanggal/waktu dari format server ("2026-12-01" atau
/// "2026-12-01 10:00:00"); null bila kosong atau tidak valid.
DateTime? jsonDateOrNull(Object? value) =>
    value == null ? null : DateTime.tryParse(value.toString());

/// Daftar objek JSON; elemen yang bukan objek diabaikan.
List<T> jsonList<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is List
        ? value
            .whereType<Map<dynamic, dynamic>>()
            .map((item) => parse(Map<String, dynamic>.from(item)))
            .toList()
        : <T>[];

/// Format tanggal server untuk dikirim kembali (YYYY-MM-DD).
String toServerDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
