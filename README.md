# SerFix — Layanan Servis AC dan Elektronik Rumah Tangga

SerFix adalah aplikasi mobile multi-role untuk menyatukan pengajuan servis, penugasan teknisi, work order, estimasi biaya, pencatatan sparepart, pembayaran, dan garansi. Pengguna dapat masuk sebagai tamu untuk menjelajahi aplikasi; login atau pendaftaran diperlukan untuk mengajukan servis dan menggunakan fitur akun. Pelanggan dapat memantau progres dan biaya, sementara teknisi dan pengelola menangani pekerjaan serta operasional dari satu platform.

## Peran dan fitur

- **Pelanggan:** daftar/masuk, mengajukan servis dan jadwal, melihat status serta estimasi, menyetujui biaya, mengirim catatan pembayaran, dan mengajukan klaim garansi.
- **Tamu:** membuka aplikasi tanpa akun dengan akses terbatas; sesi tamu hanya berlaku sampai aplikasi ditutup.
- **Teknisi:** melihat penugasan, mencatat diagnosis dan pekerjaan, mengelola sparepart yang dipakai, dan menyelesaikan work order.
- **Admin:** mengelola permintaan dan penugasan, akun staf, stok sparepart, verifikasi pembayaran, dan klaim garansi.
- **Manajer:** memantau ringkasan operasional serta mengelola keputusan pembayaran dan garansi.

Penugasan memeriksa area layanan, keahlian teknisi, ketersediaan, dan tumpang tindih jadwal. Persetujuan pelanggan diperlukan sebelum teknisi memulai pekerjaan setelah estimasi tersedia.

## Struktur proyek

```text
database/schema.sql   Skema MySQL dan katalog layanan awal
api/                  REST API PHP, autentikasi, dan panel operasional admin
frontend/             Aplikasi mobile Flutter
```

## Persiapan backend (PHP, Apache, MySQL)

1. Pasang lingkungan PHP dengan ekstensi PDO MySQL, Apache, dan MySQL (misalnya Laragon).
2. Salin proyek ke direktori web sebagai `serfix` (contoh Laragon: `C:\laragon\www\serfix`).
3. Bila konfigurasi MySQL lokal bukan `localhost`, `serfix_db`, `root`, dan kata sandi kosong, salin `api/config/.env.example` menjadi `api/config/.env` lalu isi `SERFIX_DB_*`. File `.env` tidak ikut di-commit.
4. Impor `database/schema.sql` melalui phpMyAdmin atau MySQL CLI. Skema membuat database `serfix_db`, seluruh tabel, dan katalog layanan/sparepart awal. Impor ini **tidak** mengonversi atau menghapus data AutoLog.
5. Impor migrasi `database/migrations/001_user_sessions.sql` dan `database/migrations/002_serfix_additional_features.sql` secara berurutan agar tabel sesi serta fitur chat, lokasi, lampiran, notifikasi, dan ulasan tersedia.
6. Untuk fitur lanjutan, impor `database/migrations/003_serfix_ten_features.sql`. Migrasi ini menambahkan perangkat push, aset pelanggan, usulan penjadwalan ulang, transaksi payment gateway, antrean sinkronisasi offline, serta indeks pendukung laporan dan pencarian.
7. Impor `database/migrations/004_serfix_security_inventory_areas.sql` untuk OTP/reset password, area layanan, dan transaksi riwayat stok.
8. Impor `database/migrations/005_serfix_production_features.sql` untuk profil dan alamat pelanggan, voucher/referral/loyalty, langganan perawatan, pembatalan/refund, rute dan absensi teknisi, shift, permission, audit, backup, serta rate-limit login.
9. Impor `database/migrations/006_serfix_rate_limits.sql` untuk rate limit registrasi, OTP reset password, dan pembuatan pembayaran.
10. Impor `database/migrations/007_serfix_realtime_notifications.sql` untuk kategori notifikasi dan indeks sinkronisasi real-time.
11. Impor `database/migrations/008_serfix_feature_integrations.sql` untuk menautkan aset pelanggan dan kode voucher/diskon pada pengajuan servis.
12. Buat login untuk panel web admin dari terminal di folder proyek:

   ```powershell
   php api\admin\create_admin.php
   ```

   Skrip meminta email dan kata sandi admin (minimal 12 karakter). Buka `http://localhost/serfix/api/admin/` dan masuk dengan kredensial itu. Dari panel, buat akun staf dengan peran **Admin**, **Manajer**, atau **Teknisi**. Setelah itu, masuk ke aplikasi mobile melalui halaman **Masuk** menggunakan email dan kata sandi akun staf tersebut. Pendaftaran publik di aplikasi hanya membuat akun pelanggan.
12. Aplikasi memakai endpoint `/serfix/api`; jika nama folder atau host berbeda, ubah Base URL pada halaman login atau **Pengaturan** setelah masuk.

Akun admin awal yang dibuat oleh skrip hanya digunakan untuk masuk ke panel web. Sesi panel terpisah dari autentikasi aplikasi mobile; untuk memakai aplikasi sebagai admin, manajer, atau teknisi, buat akun staf dengan peran yang sesuai dari panel, lalu masuk ke aplikasi menggunakan akun staf itu.

## Menjalankan aplikasi Flutter

```powershell
cd frontend
flutter pub get
flutter test
flutter run
```

Alamat API default:

- Windows atau web: `http://localhost/serfix/api`
- iOS Simulator: `http://localhost/serfix/api`
- Android Emulator: `http://10.0.2.2/serfix/api`
- Perangkat Android fisik: atur Base URL ke alamat IP LAN komputer yang menjalankan Apache, misalnya `http://192.168.1.10/serfix/api`.

Pastikan perangkat dan komputer berada di jaringan yang dapat saling menjangkau, Apache menerima koneksi dari jaringan tersebut, dan firewall mengizinkan akses. Gunakan HTTPS dan konfigurasi server yang sesuai sebelum pemakaian di luar lingkungan pengembangan.

## Alur operasional dan batasan

- Pelanggan mengirim permintaan; admin/manajer menugaskan teknisi yang memenuhi keahlian, area, serta jadwal.
- Teknisi mencatat diagnosis dan estimasi pada work order. Pelanggan harus menyetujui estimasi sebelum pekerjaan dimulai; perubahan estimasi saat pekerjaan berlangsung memerlukan persetujuan ulang.
- Pemakaian sparepart memperbarui stok. Servis selesai mengunci nilai akhir dan menerbitkan garansi bila kategori layanan memiliki masa garansi.
- Pembayaran saat ini **belum** terhubung ke payment gateway. Pelanggan mencatat metode dan referensi pembayaran; admin/manajer wajib memeriksa dana secara terpisah sebelum memverifikasinya di sistem.
- Pengujian end-to-end memerlukan server PHP dan MySQL yang berjalan serta skema SerFix sudah diimpor. Kredensial database dan server lokal adalah konfigurasi pengembangan, bukan konfigurasi produksi.

## Konfigurasi integrasi produksi

Atur environment variable PHP/Apache (`SetEnv`) atau file `api/config/.env` (contoh lengkap di `api/config/.env.example`). Environment variable server lebih diutamakan daripada file `.env`.

- `SERFIX_ENV=production`: menolak kredensial database `root`/kosong, menolak callback payment tanpa verifikasi, dan menonaktifkan CORS localhost.
- `SERFIX_DB_HOST`, `SERFIX_DB_PORT`, `SERFIX_DB_NAME`, `SERFIX_DB_USER`, `SERFIX_DB_PASSWORD`: koneksi database.
- `SERFIX_ALLOWED_ORIGINS`: daftar origin browser yang boleh memanggil API, dipisah koma (mis. `https://app.contoh.com`). Aplikasi mobile/desktop tidak terpengaruh.
- `SERFIX_MIDTRANS_SERVER_KEY` dan `SERFIX_MIDTRANS_PRODUCTION=true|false`: transaksi Snap Midtrans. Notifikasi Midtrans diverifikasi dengan `signature_key` (SHA512).
- `SERFIX_XENDIT_SECRET_KEY` dan `SERFIX_XENDIT_CALLBACK_TOKEN`: invoice Xendit; callback diverifikasi lewat header `x-callback-token`.
- `SERFIX_PAYMENT_WEBHOOK_SECRET`: callback generik `{"gateway_reference","status"}` wajib membawa header `X-SerFix-Signature` = HMAC-SHA256 raw body.
- `SERFIX_FCM_SERVICE_ACCOUNT`: path file JSON service account Firebase untuk push notification (FCM HTTP v1). Simpan di luar folder web. Tanpa variabel ini notifikasi tetap tersimpan dan tampil di aplikasi melalui sinkronisasi berkala, hanya push ke perangkat yang nonaktif. (API legacy `SERFIX_FCM_SERVER_KEY` sudah dimatikan Google dan tidak dipakai lagi.)

### Notifikasi push (Firebase Cloud Messaging)

Aplikasi mendaftarkan perangkat ke server secara otomatis setelah login (Android dan iOS). Tanpa konfigurasi Firebase, aplikasi tetap berjalan normal dan pembaruan tampil di dalam aplikasi lewat sinkronisasi; hanya push yang nonaktif. Pengguna dapat mematikan push di **Pengaturan → Notifikasi push**.

1. Buat project di [Firebase Console](https://console.firebase.google.com/). Aplikasi Android dan iOS didaftarkan dengan ID `id.serfix.app` (Android `applicationId` dan iOS bundle ID). Jika ID ini diganti, ulangi langkah 2.
2. Dari folder `frontend`, jalankan:

   ```powershell
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android,ios
   ```

   Perintah ini menimpa `lib/firebase_options.dart` (saat ini placeholder) dan menambahkan `android/app/google-services.json`. Tidak ada kode lain yang perlu diubah.
3. Backend: di Firebase Console → Project settings → Service accounts, buat private key lalu isi path file JSON-nya ke `SERFIX_FCM_SERVICE_ACCOUNT` (lihat di atas).
4. iOS saja: di Xcode, tambahkan capability **Push Notifications** dan **Background Modes → Remote notifications** pada target Runner, lalu unggah APNs Authentication Key (.p8) di Firebase Console → Project settings → Cloud Messaging.

Push memakai channel Android `serfix_updates` ("Pembaruan servis"). Saat aplikasi terbuka, push tidak ditampilkan sistem; aplikasi langsung menyinkronkan data dan menampilkan pemberitahuan in-app. Mengetuk notifikasi membuka tab yang sesuai (pesanan, pesan, atau garansi).

Arahkan URL notifikasi Midtrans/Xendit ke `https://<host>/serfix/api/payments/callback.php`. Callback yang tidak dapat diverifikasi selalu ditolak (HTTP 401); untuk uji lokal tanpa secret, set `SERFIX_ALLOW_UNSIGNED_CALLBACKS=true` (diabaikan pada mode production).

Build aplikasi untuk server produksi dengan HTTPS:

```powershell
flutter build apk --dart-define=SERFIX_API_URL=https://api.contoh.com/serfix/api
```

### Menandatangani build release Android

ID aplikasi adalah `id.serfix.app`. Play Store hanya menerima build yang ditandatangani dengan upload key milik Anda sendiri. Buat sekali saja, dari folder `frontend/android` (`keytool` tersedia di folder `jbr\bin` Android Studio):

```powershell
keytool -genkeypair -v -keystore upload-keystore.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Lalu buat `frontend/android/key.properties`:

```properties
storePassword=<password keystore>
keyPassword=<password key>
keyAlias=upload
storeFile=../upload-keystore.jks
```

`storeFile` relatif terhadap folder `android/app`. File `key.properties` dan `*.jks` diabaikan git: **jangan pernah meng-commit atau membagikannya**, dan simpan cadangan keystore beserta password-nya di tempat aman. Kehilangan upload key berarti harus meminta reset ke Google (bila memakai Play App Signing). Selama `key.properties` belum ada, build release ditandatangani dengan debug key: bisa dipasang untuk uji, tetapi ditolak Play Store.

Build release yang memakai `SERFIX_API_URL` **mengunci alamat server**: menu Base URL di halaman login dan Pengaturan disembunyikan, agar aplikasi tidak dapat diarahkan ke server palsu. Build debug, atau build release tanpa `SERFIX_API_URL` (misalnya uji di HP lewat IP LAN), tetap dapat mengubahnya. Untuk build staging yang perlu bisa diubah, tambahkan `--dart-define=SERFIX_ALLOW_CUSTOM_API=true`.

Aturan yang sama berlaku untuk HTTP tanpa enkripsi (cleartext) di Android: build release dengan `SERFIX_API_URL` HTTPS **melarang** koneksi `http://`, sehingga token dan password selalu terenkripsi. Build debug/profile, build release tanpa `SERFIX_API_URL`, atau dengan `SERFIX_ALLOW_CUSTOM_API=true` tetap mengizinkannya untuk server lokal. Build dengan `SERFIX_API_URL` berawalan `http://` tetap berjalan, tetapi Gradle menampilkan peringatan.

Token sesi login disimpan di penyimpanan aman perangkat (Android Keystore / iOS & macOS Keychain) melalui `flutter_secure_storage`, bukan di SharedPreferences. Build Linux memerlukan paket `libsecret-1-dev`.

Aktifkan HTTPS pada server produksi, batasi akses folder `backups/`, dan ganti seluruh secret bawaan sebelum deployment.
