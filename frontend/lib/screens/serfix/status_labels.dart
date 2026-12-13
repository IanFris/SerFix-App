/// Istilah Indonesia untuk kode status dari server.
///
/// Kode mentah seperti `bank_transfer` atau `pending` tidak pernah tampil ke
/// pengguna. Kode yang belum dikenal aplikasi (server lebih baru) memakai
/// istilah umum, bukan kodenya.
library;

/// Kode `qr` dipakai server untuk QRIS, Midtrans, dan Xendit sekaligus.
String paymentMethodLabel(String code) => switch (code) {
      'cash' => 'Tunai',
      'bank_transfer' => 'Transfer bank',
      'qr' => 'Bayar online',
      _ => 'Cara bayar lain',
    };

String paymentStatusLabel(String code) => switch (code) {
      'unpaid' => 'Belum dibayar',
      'pending' => 'Menunggu dicek admin',
      'paid' => 'Lunas',
      'rejected' => 'Ditolak',
      'refunded' => 'Dana dikembalikan',
      _ => 'Belum jelas',
    };

/// Permintaan batal: menunggu jawaban admin, lalu diputuskan.
String decisionStatusLabel(String code) => switch (code) {
      'pending' => 'Menunggu jawaban',
      'approved' => 'Disetujui',
      'rejected' => 'Ditolak',
      _ => 'Belum jelas',
    };

/// Usulan jadwal. Server menandai usulan lama `cancelled` begitu ada usulan
/// yang lebih baru.
String rescheduleStatusLabel(String code) => switch (code) {
      'cancelled' => 'Diganti usulan lain',
      _ => decisionStatusLabel(code),
    };

String refundStatusLabel(String code) => switch (code) {
      'pending' => 'Belum dikirim',
      'processed' => 'Sudah dikirim',
      'rejected' => 'Ditolak',
      _ => 'Belum jelas',
    };

String warrantyStatusLabel(String code) => switch (code) {
      'active' => 'Berlaku',
      'expired' => 'Sudah lewat',
      'claimed' => 'Sudah diklaim',
      'void' => 'Tidak berlaku',
      _ => 'Belum jelas',
    };

String warrantyClaimLabel(String code) => switch (code) {
      'pending' => 'Sedang ditinjau',
      'approved' => 'Disetujui',
      'rejected' => 'Ditolak',
      'resolved' => 'Sudah ditangani',
      _ => 'Belum jelas',
    };

String shiftStatusLabel(String code) => switch (code) {
      'scheduled' => 'Terjadwal',
      'leave' => 'Cuti',
      'cancelled' => 'Dibatalkan',
      'completed' => 'Selesai',
      _ => 'Belum jelas',
    };

String backupStatusLabel(String code) => switch (code) {
      'pending' => 'Sedang dibuat',
      'completed' => 'Tersimpan',
      'failed' => 'Gagal',
      _ => 'Belum jelas',
    };

String stockMovementLabel(String code) => switch (code) {
      'in' => 'Barang masuk',
      'out' => 'Barang keluar',
      'adjustment' => 'Koreksi stok',
      'return' => 'Retur',
      _ => 'Perubahan stok',
    };

String planLabel(String code) => switch (code) {
      'monthly' => 'Tiap bulan',
      'quarterly' => 'Tiap 3 bulan',
      'yearly' => 'Tiap tahun',
      _ => 'Jadwal lain',
    };

String planStatusLabel(String code) => switch (code) {
      'active' => 'Berjalan',
      'paused' => 'Dijeda',
      'cancelled' => 'Dihentikan',
      _ => 'Belum jelas',
    };
