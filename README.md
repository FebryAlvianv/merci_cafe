# Merci Monitor (Flutter)

1. Pasang Flutter SDK 3.x, lalu di folder ini jalankan: `flutter create . --org id.merci --project-name merci_monitor`
   (perintah ini hanya menambah folder android/ios/web; file lib/ dan pubspec.yaml milik Anda tetap dipakai, jika ditanya timpa, pilih pertahankan).
2. `flutter pub get` lalu `flutter run`.
3. Login mode demo: pengguna `staff` / `owner` / `admin`, sandi `demo`.
4. Backend nyata: matikan "Mode demo", isi URL backend. Android + HTTP biasa: tambahkan `android:usesCleartextTraffic="true"` di AndroidManifest.xml
   dan izin `<uses-permission android:name="android.permission.INTERNET"/>` (sudah ada di mode debug).

