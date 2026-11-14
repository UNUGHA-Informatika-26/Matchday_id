# MATCHDAY_ID: menjalankan SQL bertahap

## Pilih satu jalur eksekusi

Folder ini berisi salinan terurut dari objek di [`../migrations/20261031000100_initial_schema.sql`](../migrations/20261031000100_initial_schema.sql) agar SQL dapat dijalankan per tahap melalui Supabase SQL Editor. Jalankan **file manual atau migration CLI, jangan keduanya**.

Jika migration initial versi sebelumnya sudah berhasil diterapkan, jangan jalankan file 01–10 atau initial migration yang telah diperbarui. Setelah memastikan seluruh objek utama sudah ada dan bucket privat tersedia, jalankan migration tambahan [`../migrations/20261031000200_hardening_existing_schema.sql`](../migrations/20261031000200_hardening_existing_schema.sql) satu kali. Migration ini memperbaiki akun Auth lama, validasi keberatan/keanggotaan grup, klasemen fase grup, dan pembatasan Storage secara aditif. Untuk instalasi parsial, hentikan dan audit objek yang sudah terbentuk terlebih dahulu.

Migration sumber belum terbukti pernah dijalankan. Katalog database Supabase tidak dapat diakses dari workspace ini, jadi periksa proyek Anda sebelum membuat apa pun. Jika migration sumber sudah dijalankan, gunakan `99_verify_database.sql` saja untuk verifikasi; jangan jalankan ulang tahap manual.

Migration aditif terbaru [`20261031000300_dispute_authority_guard.sql`](../migrations/20261031000300_dispute_authority_guard.sql) mencegah akun yang sekaligus panitia dan manager mengambil keputusan atas keberatannya sendiri. Jika setup SQL manual sudah terpasang, jalankan isi migration guard itu satu kali setelah memastikan tabel dan policy dasarnya ada. Setup baru melalui urutan SQL manual sudah memasang guard tersebut pada stage 09.

Peningkatan pendaftaran ada di file 11. Jalankan sekali setelah schema 01–10 tersedia. Migration ini memakai transaksi dan mengganti trigger tanpa menghapusnya; hanya tim berstatus approved memakai kuota.

Editor formasi memakai migration tambahan [`20261103000500_team_formations.sql`](../migrations/20261103000500_team_formations.sql), salinannya [`12_team_formations.sql`](12_team_formations.sql). Jalankan file 12 satu kali setelah schema dasar dan helper `can_manage_team` tersedia (dan setelah file 11 bila database memakai upgrade pendaftaran). Migration ini hanya menambah tabel, policy, dan fungsi.

Tab verifikasi roster panitia menggunakan fungsi terbatas pada migration [`20261103000600_registration_roster_read.sql`](../migrations/20261103000600_registration_roster_read.sql), salinannya [`14_registration_roster_read.sql`](14_registration_roster_read.sql). Jalankan file 14 satu kali setelah schema turnamen/registrasi/pemain dan fungsi `profiles` tersedia. Fungsi hanya mengembalikan roster untuk pendaftaran pada turnamen milik user yang login.

Jenis akun dan dokumen privat ada di file 15. Jalankan setelah schema dasar dan Storage tersedia; file 14 disarankan agar Panitia dapat membaca roster. Migration 11 diperlukan untuk metadata pendaftaran; migration 12 hanya untuk editor formasi. Policy formasi di file 15 dilewati bila tabel dari migration 12 belum dibuat. Preflight file 15 menyebutkan objek dasar yang belum tersedia, dan satu transaksi membatalkan seluruh perubahan jika terjadi error. File 15 memulihkan jenis akun signup yang valid untuk profil lama yang masih NULL. Jika file 15 sudah pernah berhasil dijalankan, jalankan patch aditif file 18; file ini hanya mengisi nilai NULL dari metadata Auth yang valid dan tidak mengganti role yang sudah ada. File 16 menampilkan akun yang tetap NULL karena metadata signup tidak memiliki role yang valid; pemilik akun tersebut perlu mengonfirmasi jenisnya.

Migration 15 menyediakan RPC `set_my_account_type(text)`. Pengguna hanya dapat menetapkan jenis akun miliknya yang masih null; pengulangan jenis yang sama aman dan perubahan setelahnya ditolak. Akun lama yang role-nya tersimpan saat registrasi seharusnya terisi oleh backfill, sehingga tidak perlu memilih ulang.

Kebijakan baru MATCHDAY_ID: pendaftaran publik hanya untuk Manager Tim; akun Panitia adalah akun khusus yang sudah ditetapkan pemilik aplikasi. Setelah schema 15 tersedia (dan file 18 bila dipakai untuk backfill), jalankan [`24_manager_only_public_signup.sql`](24_manager_only_public_signup.sql) di SQL Editor. Sumber migration setaranya adalah [`20261114000100_manager_only_public_signup.sql`](../migrations/20261114000100_manager_only_public_signup.sql); pilih salah satu jalur eksekusi, jangan jalankan keduanya. File ini mengubah trigger profil agar selalu membuat akun baru sebagai `team_manager` dan membatasi RPC pemulihan tipe akun ke `team_manager`. Baris profil Panitia yang sudah ada tidak diubah. Perubahan frontend saja tidak cukup untuk keamanan; jalankan file 24 agar metadata yang dimanipulasi dari client tidak dapat memberi akses Panitia.

Jika upload poster, logo tim, atau foto pemain menghasilkan `StorageException` 403, jalankan [`20_repair_storage_upload_policies.sql`](20_repair_storage_upload_policies.sql) satu kali setelah Storage dan file 15 tersedia. File ini hanya mengganti policy tulis Storage MATCHDAY_ID yang bernama tetap; objek/file dan data tabel tidak dihapus. Hak upload tetap dibatasi ke organizer pemilik turnamen atau pemilik/delegasi tim. Setelah berhasil, jalankan `99_verify_database.sql` dan coba upload lagi.

Jika panitia tidak dapat melihat dokumen yang manager sudah unggah untuk pendaftaran berstatus pending, jalankan [`23_fix_pending_identity_document_review.sql`](23_fix_pending_identity_document_review.sql) setelah file 15 dan 21 tersedia. File ini memperbaiki policy baca tabel dokumen dan bucket privat dengan helper `SECURITY DEFINER` yang hanya menghasilkan boolean dan memvalidasi akun, pendaftaran, tim, pemain, serta kepemilikan turnamen. Tidak ada tabel, data, atau berkas yang dihapus.

Setelah itu, jalankan uji terpisah melalui dua client authenticated sesuai [`17_role_identity_acceptance_test.md`](17_role_identity_acceptance_test.md). Uji ini belum dijalankan terhadap project hosted. Dokumen tidak dihapus otomatis; project perlu menetapkan retensi dan menjalankan penghapusan Storage serta metadata dengan proses yang berwenang.

## Urutan dan daftar file

| Urutan | File | Isi | Status |
| --- | --- | --- | --- |
| 1 | `01_extensions_and_helpers.sql` | Preflight aman, `pgcrypto`, enum, helper `set_updated_at`. | Wajib |
| 2 | `02_profiles_and_auth.sql` | `profiles`, relasi ke `auth.users`, indeks username, trigger profil Auth, dan backfill aman untuk akun Auth yang sudah ada. | Wajib |
| 3 | `03_teams_and_players.sql` | `teams`, `team_members`, `players`, constraint dan indeks. Helper izin tim ditempatkan di sini karena bergantung pada `teams` dan `team_members`. | Wajib |
| 4 | `04_tournaments_and_registrations.sql` | `tournaments`, `registrations`, constraint dan indeks. | Wajib |
| 5 | `05_groups_and_matches.sql` | Grup, penempatan tim, pertandingan, dan kejadian pertandingan. | Wajib |
| 6 | `06_announcements_and_notifications.sql` | Pengumuman dan notifikasi. | Wajib |
| 7 | `07_disputes_and_audit_logs.sql` | Keberatan hasil dan audit log. | Wajib |
| 8 | `08_functions_views_and_triggers.sql` | Validasi kuota/peserta, timestamp, audit triggers, standings function dan view. | Wajib |
| 9 | `09_rls_policies.sql` | RLS, policy per operasi, serta grant/revoke database. | Wajib |
| 10 | `10_storage_configuration.sql` | Lima bucket privat dan policy Storage. Jalankan sebelum memakai upload atau download aplikasi. | Wajib untuk Storage |
| 11 | `11_registration_workflow_upgrade.sql` | Tambah catatan manager, jejak keputusan/pembatalan, indeks antrean; kuota hanya dihitung pada status approved. | Upgrade opsional untuk database yang sudah terbentuk |
| 12 | `12_team_formations.sql` | Penyimpanan susunan tim, validasi pemain satu tim, RLS, dan simpan atomik. | Wajib untuk editor formasi |
| 14 | `14_registration_roster_read.sql` | Akses baca roster untuk organizer yang memverifikasi pendaftaran. | Wajib untuk roster pada tab Pendaftaran |
| 15 | `15_account_types_and_identity.sql` | Jenis akun immutable, policy role, bucket dan tabel dokumen identitas privat, serta validasi dokumen saat persetujuan. | Wajib untuk role dan alur dokumen |
| 18 | `18_backfill_signup_account_types.sql` | Memulihkan jenis akun dari pilihan saat signup untuk profil lama yang masih NULL. | Wajib satu kali jika file 15 sudah diterapkan sebelum backfill ini ditambahkan |
| 16 | `16_assign_legacy_account_types.sql` | Daftar akun yang tetap tanpa jenis setelah backfill; konfirmasi dengan pemilik akun. | Hanya jika masih ada akun NULL |
| 24 | `24_manager_only_public_signup.sql` | Memaksa seluruh signup publik baru menjadi Manager Tim dan menutup self-assignment Panitia melalui RPC; profil Panitia yang sudah ada tetap dipertahankan. | Wajib untuk kebijakan satu akun Panitia khusus |
| 25 | `25_fill_matchday_nusantara_cup.sql` | Mengisi placeholder lama dengan 16 klub Super League, 176 nama roster rekaan, 15 hasil pertandingan knockout, dan pengumuman juara. Tidak membuat akun Auth atau dokumen identitas. | Opsional; hanya jalankan jika placeholder lama masih ada |
| — | `99_verify_database.sql` | Pemeriksaan katalog yang hanya membaca metadata. | Opsional, disarankan sebelum dan sesudah |

Urutan: **01 → 02 → 03 → 04 → 05 → 06 → 07 → 08 → 09**, lalu **10** sebelum memakai Supabase Storage. Jalankan `99_verify_database.sql` sebelum memulai untuk memeriksa objek yang mungkin sudah ada, lalu jalankan lagi setelah tahap terakhir.

## Ringkasan file 11–18

| File | Jenis | Fungsi |
| --- | --- | --- |
| 11 | SQL | Metadata keputusan pendaftaran dan hitung kuota tim disetujui. |
| 12 | SQL | Penyimpanan formasi dan validasi pemain satu tim. |
| 13 | Panduan uji | Pemeriksaan RLS dengan dua akun biasa. |
| 14 | SQL | Baca roster terbatas untuk Panitia pemilik turnamen. |
| 15 | SQL | Jenis akun, aturan dokumen, tabel verifikasi, dan bucket privat. |
| 16 | Query baca saja | Daftar akun yang tidak memiliki jenis valid pada metadata signup. |
| 17 | Panduan uji | Uji penerimaan role dan dokumen dengan dua akun. |
| 18 | SQL | Backfill aman jenis akun dari metadata registrasi untuk database yang sudah menjalankan file 15. |
| 19 | SQL | Memperbaiki cakupan SELECT policy persyaratan dokumen agar manager hanya membaca persyaratan dari turnamen yang terkait dengan tim yang dikelolanya. |
| 20 | SQL | Memperbarui policy upload Storage yang dapat tertinggal dari versi sebelumnya; validasi kepemilikan tetap berlaku. |
| 21 | SQL | Menambahkan NIK 16 digit per pemain dan mewajibkan kartu identitas terverifikasi sebelum panitia menyetujui pendaftaran. |
| 22 | SQL | Memperbaiki policy Storage gambar dan membuat pendaftaran manager bisa dilanjutkan tanpa duplikasi. |
| 23 | SQL | Memperbaiki akses panitia ke dokumen privat yang dikirim untuk pendaftaran pending. |

Jalankan SQL 11, 12, 14, lalu 15 sesuai fitur yang dipakai. Jika file 15 sudah pernah dijalankan sebelum backfill ini ditambahkan, jalankan file 18 satu kali. Jalankan file 20 satu kali jika upload Storage mendapat 403. File 13 dan 17 adalah panduan uji, bukan migration. File 16 hanya query untuk memeriksa akun yang metadata signup-nya memang tidak memiliki jenis valid.

Untuk alur identitas pendaftaran yang baru, jalankan **21_registration_identity_number.sql** setelah file 15. File ini aman untuk database yang sudah berisi data: hanya menambah kolom, constraint, aturan dokumen wajib, dan mengganti fungsi validasi persetujuan. Tidak ada tabel, baris, atau berkas Storage yang dihapus. Jalankan satu kali sebelum memakai versi aplikasi yang meminta NIK.

Jika upload gambar masih mendapat 403 atau manager gagal membuka/mengajukan ulang pendaftaran, jalankan **22_fix_manager_registration_and_image_uploads.sql** setelah file 10, 11, 15, dan 21. File ini memperbarui policy Storage bernama MATCHDAY_ID dengan ownership tetap ketat, memastikan bucket gambar tetap private, mencegah pendaftaran tanpa roster, serta menyediakan RPC aman untuk mengajukan ulang pendaftaran ditolak/dibatalkan. File ini tidak menghapus gambar maupun data pendaftaran.

### Perbaikan policy dari audit database aktif

Export `pg_policies` yang diterima pada 2026-11-06 menunjukkan `document_requirements_read_related` membandingkan `r.tournament_id = r.tournament_id`. Kondisi itu selalu benar untuk setiap registration yang cocok dengan manager dan dapat membuka metadata persyaratan turnamen lain. Jalankan file 19 satu kali setelah file 15 dan tabel `tournament_document_requirements` tersedia. File 19 hanya mengganti policy SELECT tersebut dalam transaksi; tidak menghapus tabel atau data. Setelah itu, verifikasi ulang policy dan uji dengan manager yang hanya terkait dengan satu turnamen.

## Sebelum menjalankan

1. Buka proyek Supabase yang benar dan **Database > Table Editor**.
2. Jalankan `99_verify_database.sql` di SQL Editor. Query ini tidak membuat atau mengubah objek.
3. Jika tabel, enum, atau view MATCHDAY_ID sudah ada, **jangan jalankan urutan 01–10 sebagai setup baru**. Bandingkan struktur yang ada dengan migration sumber dan siapkan migration tambahan khusus untuk objek yang belum ada.
4. Jika database kosong untuk skema MATCHDAY_ID, jalankan file 01 sampai 09 satu per satu. Jalankan 10 jika aplikasi akan memakai bucket Storage. Tunggu hasil sukses setiap file sebelum lanjut.

Stage 01 memiliki preflight yang berhenti jika mendeteksi tabel/view sasaran, enum sasaran, atau bucket media yang sudah bersifat publik. Preflight sengaja gagal dengan aman; jangan hapus guard untuk memaksakan eksekusi. File memakai `CREATE FUNCTION`/`CREATE TRIGGER` dan policy bernama eksplisit; setelah error jangan mengulang file secara membabi buta karena SQL Editor mungkin sudah menyimpan sebagian statement. Gunakan hasil error dan `99_verify_database.sql` untuk melihat apa yang berhasil, lalu perbaiki hanya objek yang belum ada.

## Menjalankan setiap file melalui SQL Editor

Untuk setiap tahap:

1. Buka **SQL Editor > New query**.
2. Buka file bernomor di `supabase/sql_manual/`, salin seluruh isinya ke query.
3. Jalankan satu file saja.
4. Pastikan hasilnya sukses sebelum menjalankan file berikutnya.
5. Periksa objek tahap tersebut di **Database > Table Editor** atau gunakan query katalog di `99_verify_database.sql`.

Jangan menjalankan isi folder sekaligus atau mencampur urutan. Semua tahap menggunakan skema Supabase `auth` dan `storage` yang tersedia pada proyek Supabase. Tidak ada credential atau `service_role` key di file ini.

## Checklist

- [ ] `99_verify_database.sql` awal selesai dibaca; skema lama sudah diperiksa.
- [ ] `01_extensions_and_helpers.sql`
- [ ] `02_profiles_and_auth.sql`
- [ ] `03_teams_and_players.sql`
- [ ] `04_tournaments_and_registrations.sql`
- [ ] `05_groups_and_matches.sql`
- [ ] `06_announcements_and_notifications.sql`
- [ ] `07_disputes_and_audit_logs.sql`
- [ ] `08_functions_views_and_triggers.sql`
- [ ] `09_rls_policies.sql`
- [ ] `10_storage_configuration.sql` (jika fitur Storage dipakai)
- [ ] `11_registration_workflow_upgrade.sql` (opsional; jalankan setelah tahap 01–10 tersedia)
- [ ] `12_team_formations.sql` (jika editor formasi belum dipasang)
- [ ] `14_registration_roster_read.sql` (jika tab verifikasi roster belum dipasang)
- [ ] `20_repair_storage_upload_policies.sql` (jika upload Storage ditolak dengan 403)
- [ ] `21_registration_identity_number.sql` (wajib sebelum menggunakan input NIK dan verifikasi kartu identitas)
- [ ] `22_fix_manager_registration_and_image_uploads.sql` (wajib untuk perbaikan upload gambar dan alur pendaftaran terbaru)
- [ ] `23_fix_pending_identity_document_review.sql` (agar panitia dapat membaca dokumen pemain yang menunggu verifikasi)
- [ ] `24_manager_only_public_signup.sql` (wajib jika hanya akun Panitia yang sudah ditetapkan boleh mengelola turnamen)
- [ ] `25_fill_matchday_nusantara_cup.sql` (opsional; mengubah placeholder lama menjadi turnamen dengan klub dan roster terisi)
- [ ] `99_verify_database.sql` akhir selesai tanpa objek wajib yang hilang.
- [ ] Trigger profil diuji dengan membuat akun Auth percobaan.
- [ ] RLS diuji memakai dua akun biasa dari authenticated client, bukan service key.

## Pemeriksaan per tahap

- **01:** tidak ada error pada ekstensi, enum, helper, atau preflight.
- **02:** `profiles` muncul di Table Editor; akun Auth lama dan baru memiliki profil, serta `profiles.id` cocok dengan Auth user ID.
- **03:** `teams`, `team_members`, dan `players` beserta foreign key muncul.
- **04:** `tournaments` dan `registrations` beserta indeks unik muncul.
- **05:** tabel grup dan pertandingan muncul dengan foreign key ke peserta turnamen.
- **06–07:** tabel pengumuman, notifikasi, keberatan, serta audit log muncul.
- **08:** fungsi/trigger muncul di katalog dan view `tournament_standings` tersedia. View memakai `security_invoker`, tersedia di PostgreSQL 15 ke atas.
- **09:** seluruh 14 tabel menunjukkan RLS aktif di Table Editor; policy terlihat di **Database > Policies**.
- **10:** lima bucket terlihat di **Storage** dan semuanya private; empat guard role authenticated dan empat guard anon terpasang sebagai `RESTRICTIVE`.
- **20:** `99_verify_database.sql` menunjukkan policy Storage `matchday_*` tersedia; uji upload dengan organizer pemilik turnamen dan manager pemilik/delegasi tim.
- **11:** kolom `manager_note`, `reviewed_by`, `reviewed_at`, `cancelled_by`, `cancelled_at` dan dua indeks antrean tersedia. Aplikasi pending tidak mengurangi kuota; approval tetap dikunci dan dicek ulang terhadap `max_teams`.
- **Akhir:** jalankan `99_verify_database.sql` dan tinjau seluruh hasil.

SQL Editor biasanya berjalan dengan hak database tinggi dan dapat melewati RLS. Keberhasilan query di SQL Editor bukan bukti bahwa policy benar untuk client. Uji akses dengan dua akun authenticated: masing-masing harus gagal mengubah turnamen/tim pihak lain; manager tidak dapat mengubah jadwal/skor; notifikasi hanya terbaca pemiliknya; audit log tidak dapat ditulis client.

## Jika terjadi error

- Baca statement dan nama objek pada pesan error; jangan lanjut ke file berikutnya.
- Jalankan ulang `99_verify_database.sql` untuk melihat objek mana yang sudah terbentuk.
- Jika `01` berhenti karena objek lama, bandingkan dahulu skema di Table Editor. Jangan drop tabel atau menimpa konfigurasi.
- Jika file berhenti di tengah, jangan rerun penuh. Beberapa tabel/indeks menggunakan `IF NOT EXISTS`, tetapi policy, function, dan trigger sengaja tidak menimpa objek bernama sama.
- Untuk tabel lama/parsial, buat migration tambahan yang hanya menambahkan atau memperbaiki bagian yang hilang setelah meninjau data dan dependency.
- Jangan menonaktifkan RLS untuk mengatasi error policy dan jangan menaruh `service_role` key di Flutter.

## Catatan dependency dan konfigurasi

- `profiles` bergantung pada `auth.users`; trigger profil berada bersama tabelnya di tahap 02.
- `can_manage_team` dibuat setelah tabel tim tersedia. Fungsi kompetisi dan trigger yang merujuk tabel dibuat pada tahap 08 setelah tahap 02–07.
- View `tournament_standings` memakai opsi `security_invoker` dari PostgreSQL 15 atau lebih baru; verifikasi versi server sebelum tahap 08.
- Policy tabel dibuat pada tahap 09 setelah seluruh tabel dan fungsi siap.
- Bucket dibuat sebelum policy `storage.objects` pada file 10. Jika bucket privat dengan ID sama sudah ada, pengaturannya tidak ditimpa; jika bucket tersebut publik, preflight tahap 01 menghentikan proses. Periksa limit MIME/ukuran bucket lama melalui Storage settings.
- Path file harus memakai UUID folder: `tournament-posters/<tournament UUID>/<file>`, `tournament-logos/<tournament UUID>/<file>`, `team-logos/<team UUID>/<file>`, `player-photos/<team UUID>/<file>`, `dispute-evidence/<match UUID>/<uploader UUID>/<file>`.
- Bucket bersifat private; Flutter menyimpan object path pada kolom URL terkait dan membuat signed URL untuk menampilkan file.
- Policy `RESTRICTIVE` pada Storage membatasi akses ke lima bucket MATCHDAY_ID sekalipun ada policy `PERMISSIVE` lama yang lebih luas di `storage.objects`. Policy standar tetap memberi hak sesuai kepemilikan dan relasi.

## Audit objek dari migration sumber

Migration sumber berisi `CREATE EXTENSION`, enum, 14 `CREATE TABLE`, constraint inline (PK/FK/UNIQUE/CHECK), indeks, function, trigger, view klasemen, RLS, policy, bucket Storage, Storage policy, grant, dan revoke. Tidak ada `ALTER TABLE` untuk menambah constraint secara terpisah; `ALTER TABLE` di sumber hanya mengaktifkan RLS. Tidak ada objek `VIEW` selain `tournament_standings`. Semua statement tetap tersedia di migration CLI dan tersebar satu kali di rangkaian manual ini; jalur eksekusi migration CLI dan SQL manual bersifat alternatif.
