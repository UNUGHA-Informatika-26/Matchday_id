# Uji RLS dengan dua akun biasa

Lakukan pada project staging atau data percobaan. Buat dua akun Auth terverifikasi melalui UI aplikasi, tanpa memakai `service_role` atau menonaktifkan RLS. Siapkan akun A sebagai pemilik turnamen dan tim A, serta akun B sebagai pemilik tim B. Pastikan masing-masing akun mempunyai setidaknya satu turnamen/tim.

## Pemeriksaan yang diharapkan

1. Masuk sebagai A. A dapat mengubah status turnamen A dan memutus pendaftaran turnamen A.
2. Masuk sebagai B. B dapat melihat turnamen yang dipublikasikan dan membuat/mengubah tim B, tetapi update turnamen A menghasilkan nol baris terubah atau error izin.
3. Daftarkan tim B ke turnamen A yang sedang membuka pendaftaran. Pendaftaran pending boleh dibuat; menutup pendaftaran atau melewati deadline harus membuat request baru ditolak.
4. Sebagai B, coba mengubah skor/jadwal pertandingan turnamen A. Request harus ditolak oleh RLS.
5. Sebagai A, verifikasi roster tim B pada pendaftaran. A hanya boleh membaca roster yang terdaftar di turnamen A; A tidak boleh mengedit pemain B.
6. Sebagai B, buat susunan berisi 11 pemain dari tim B. Pembacaan, perubahan, dan penghapusan susunan milik tim A harus ditolak/tidak mengembalikan baris.
7. Ulangi percobaan setelah mengubah aktivitas Panitia/Manager di Profil. Hasil otorisasi harus tetap sama.

## Verifikasi request

Gunakan Supabase client/REST dari aplikasi saat login pada tiap akun, agar request membawa access token akun itu dan menjalani RLS seperti pengguna sebenarnya. Rekam hasil request dan status HTTP. Untuk operasi update, pastikan client meminta representasi baris (`select`) agar hasil kosong tidak disalahartikan sebagai sukses. Jangan menyalin access token ke issue, log publik, atau commit.

Setelah migration formasi dipasang, jalankan query baca [`99_verify_database.sql`](99_verify_database.sql) dan pastikan dua tabel serta kedua RPC muncul. Query katalog hanya memverifikasi struktur, bukan menggantikan percobaan akses dua akun di atas.
