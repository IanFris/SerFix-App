# Database SerFix

Untuk pemasangan baru, impor **`schema.sql`** saja. Berkas itu membuat database `serfix_db`, semua tabel (48), serta katalog layanan dan sparepart awal.

## Cara impor

Databasenya tidak perlu dibuat dulu. Pilih salah satu:

- **phpMyAdmin:** buka tab **Import**, pilih `schema.sql`, lalu jalankan.
- **HeidiSQL:** menu **File → Run SQL file…**, pilih `schema.sql`.
- **Terminal** yang mengenali perintah `mysql` (misalnya Terminal di Laragon), dari folder proyek. Tambahkan `-p` bila akun MySQL memakai kata sandi:

  ```powershell
  mysql -u root -e "source database/schema.sql"
  ```

Berkas ini tidak menghapus apa pun, jadi aman bila terimpor dua kali.

## Sudah punya database SerFix versi lama?

`schema.sql` tidak menambah kolom baru ke tabel yang sudah ada, jadi pilih salah satu:

- **Datanya tidak dipakai lagi:** hapus database `serfix_db`, lalu impor `schema.sql`.
- **Datanya masih dipakai:** impor berkas di folder `migrations/` yang belum pernah dijalankan, urut dari nomor terkecil.

Setelah `schema.sql` terbaru diimpor, folder `migrations/` tidak diperlukan. Bila tetap dijalankan, sebagian berkasnya berhenti dengan pesan "Duplicate column name" karena kolomnya memang sudah ada.

## Saat mengubah struktur database

Tulis perubahannya di dua tempat: di `schema.sql` untuk pemasangan baru, dan sebagai berkas bernomor berikutnya di `migrations/` untuk database yang sudah berjalan.
