// Placeholder sampai Firebase dikonfigurasi.
//
// Jalankan dari folder `frontend`:
//   dart pub global activate flutterfire_cli
//   flutterfire configure --platforms=android,ios
//
// Perintah itu MENIMPA file ini dengan opsi Firebase project Anda (dan
// menambahkan google-services.json untuk Android), tanpa perlu mengubah kode
// lain. Selama file ini belum ditimpa, aplikasi tetap berjalan normal; hanya
// notifikasi push yang nonaktif (notifikasi in-app lewat sinkronisasi tetap
// jalan).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Firebase belum dikonfigurasi. Jalankan `flutterfire configure`.',
      );
}
