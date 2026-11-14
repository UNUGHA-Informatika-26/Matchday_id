# Uji role dan dokumen dengan dua akun

Jalankan setelah migration 15 dan mapping akun lama selesai. Gunakan dua akun email biasa melalui client Flutter atau Supabase Auth; jangan memakai SQL Editor sebagai bukti RLS karena SQL Editor berjalan dengan privilege pemilik project.

1. Daftarkan satu akun `organizer` dan satu akun `team_manager` yang berbeda.
2. Dengan akun Panitia, buat turnamen berstatus Draft. Pastikan akun Manager tidak melihatnya di Jelajahi.
3. Publikasikan turnamen dengan membuka pendaftaran. Pastikan Manager melihatnya di Jelajahi dan detail bisa dibaca.
4. Dengan Manager, buat tim, roster, lalu daftar. Pastikan update langsung ke skor/pertandingan atau status turnamen ditolak oleh API.
5. Dengan Panitia pemilik turnamen, pilih dokumen wajib, buka pendaftaran, dan buka detail verifikasi. Pastikan Panitia lain tidak dapat membaca roster atau dokumen.
6. Dengan Manager pemilik tim, setujui dialog persetujuan dan unggah foto dokumen. Pastikan akun Manager lain dan akun Panitia lain tidak dapat meminta signed URL.
7. Verifikasi dokumen sebagai Panitia pemilik turnamen. Pastikan keputusan menyimpan status, reviewer, waktu, dan alasan jika ditolak.
8. Coba menyetujui pendaftaran sebelum semua dokumen wajib seluruh pemain berstatus terverifikasi. Database harus menolak perubahan itu.
9. Dengan masing-masing akun, coba update `profiles.account_type` melalui REST client. Update harus gagal. Akun lama dengan nilai null harus tetap tertahan sampai dipetakan secara eksplisit.

Jangan menyalin NIK atau foto dokumen ke laporan uji, log, screenshot, atau audit note. Migration tidak membuat penghapusan otomatis berdasarkan usia turnamen; tetapkan kebijakan retensi project dan hapus object Storage serta metadata melalui proses backend yang ditinjau.
