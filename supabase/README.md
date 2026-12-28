# Lapisan Data SIMI-RSCM (Supabase / PostgreSQL)

Skema ini mengikuti laporan capstone (ERD 12 entitas, 10 use case, 12 modul
pengujian) dengan satu perubahan: **identifikasi alat memakai `kode_unik`,
tanpa barcode/QR**.

## Urutan migrasi

| File | Isi |
| --- | --- |
| `20261123085900_bersihkan_sisa_laravel.sql` | buang tabel default Laravel yang tertinggal di `public` |
| `20261123090000_schema.sql` | tabel, constraint, index, helper, view alert |
| `20261123090100_logic.sql` | aturan bisnis (trigger) + API RPC untuk aplikasi |
| `20261123090200_rls.sql` | kebijakan baca per peran (Row Level Security) |
| `20261123090300_seed.sql` | data referensi + data demo (4 akun, 10 alat, transaksi, 3 batch) |

Seluruh file di atas sudah diterapkan pada project `oqreerobkshuhjhfkuve`
(14 tabel, 4 view, 13 RPC `api_*`). Isi repo adalah sumber kebenaran; riwayat
`supabase_migrations.schema_migrations` belum mencatatnya karena DDL dijalankan
lewat `execute_sql`, jadi `supabase db push` perlu dijalankan sekali dengan
baseline bila nanti memakai CLI.

### Migrasi 20261226

Kelima file dijalankan berurutan **sebelum** deploy, lalu aplikasi langsung
di-deploy:

| Urutan | File | Isi |
| --- | --- | --- |
| 1 | `20261226090000_verifikasi_dan_resterilisasi_batch.sql` | syarat verifikasi mutu dan pencatatan resterilisasi |
| 2 | `20261226100000_distribusi_alat_steril.sql` | distribusi hanya untuk alat steril yang lulus dan belum kedaluwarsa |
| 3 | `20261226110000_hak_akses_fungsi.sql` | hak panggil fungsi per peran |
| 4 | `20261226120000_aktivasi_akun.sql` | aktivasi akun oleh Admin dan pemeriksaan akun aktif |
| 5 | `20261226130000_nama_petugas_dan_tanggal_wib.sql` | nama petugas, teks kedaluwarsa, dan tanggal WIB |

- Aplikasi versi sebelumnya tetap berjalan sesudah kelima migrasi, sedangkan
  aplikasi baru membutuhkan migrasi kelima.
- Dari migrasi keempat sampai deploy selesai, Admin tidak mengelola pengguna:
  form versi sebelumnya belum mengenal akun tanpa peran. Akun yang mendaftar pada
  jeda itu menunggu dan diaktifkan sesudah deploy.

## Menerapkan

Lewat Supabase CLI:

```bash
supabase link --project-ref <REF>
supabase db push
```

Atau Supabase SQL Editor: jalankan file migrasi satu per satu sesuai urutan namanya.

## Akun demo

| Peran | Email | Kata sandi |
| --- | --- | --- |
| Admin Inventori | `admin@rscm.local` | `Admin123!` |
| Petugas Inventori | `inventori@rscm.local` | `Inventori123!` |
| Petugas Unit Medis | `unit@rscm.local` | `Unit123!` |
| Petugas Sterilisasi | `cssd@rscm.local` | `Cssd123!` |

## Aktivasi akun

1. Pengguna mendaftar di `/daftar` dan mengonfirmasi email (Supabase Auth).
   Akunnya berstatus `menunggu_aktivasi`, tanpa peran dan unit.
2. Admin Inventori memilih peran dan unit di Kelola Pengguna, lalu mengubah
   status menjadi `aktif`.

Hanya akun `aktif` yang diakui oleh fungsi `api_*` dan RLS. Akun lain hanya dapat
membaca profilnya sendiri.

Pada database tanpa Admin, daftarkan akun seperti biasa, lalu tetapkan Admin
pertama lewat SQL Editor:

```sql
update public.users
   set role_id = 'admin_inventori', status = 'aktif'
 where email = '<email admin>';
```

## Aturan bisnis yang ditegakkan

| Aturan | Ditegakkan oleh |
| --- | --- |
| Kode unik alat wajib unik & berformat | `alat.kode_unik` UNIQUE + CHECK |
| Keluar ditolak bila stok gudang kurang | `trg_keluar_before` |
| Total stok lintas lokasi tetap saat distribusi | `trg_keluar_after` + `trg_konfirmasi_after` |
| Selisih jumlah diterima dikembalikan ke asal, status jadi `perlu_tindak_lanjut` | `trg_konfirmasi_before/after` |
| Jumlah diterima tidak boleh 0, kosong, atau melebihi jumlah dikirim | `trg_konfirmasi_before` |
| Status hanya boleh pindah sesuai matriks `transisi_status` | `trg_riwayat_status_before` |
| Status `rusak`/`dalam_perbaikan` wajib keterangan | CHECK + `trg_riwayat_status_before` |
| Perubahan status otomatis oleh transaksi tidak dicatat dua kali | `catat_status` (lewati bila sama) |
| Tahap batch harus berurutan | `trg_batch_before` |
| Verifikasi mutu hanya pada tahap `pendinginan`/`penyimpanan`; catatan wajib bila ada uji tidak lulus | `api_verifikasi_batch` |
| Resterilisasi mengosongkan hasil uji lama; tiap pengulangan tahap tercatat di `sterilisasi_log` | `api_majukan_batch` |
| Batch gagal tidak boleh didistribusikan | `trg_batch_before` + CHECK indikator |
| Batch lulus menambah `jumlah_siklus`, gagal menandai `perlu_resterilisasi` | `trg_batch_after` |
| Kedaluwarsa kemasan dihitung dari `masa_simpan_hari` sejak masuk penyimpanan (tanggal WIB) | `trg_batch_after` |
| Alat di batch baru `tersedia` setelah tahap `penyimpanan` dan verifikasi lulus, urutannya bebas | `trg_batch_after` |
| Alat CSSD yang batch terakhirnya belum lulus tidak bisa didistribusikan atau diubah manual ke `tersedia` | `trg_keluar_before` + `catat_status` + `trg_riwayat_status_before` |
| Alat yang masa sterilnya sudah lewat (tanggal WIB) tidak bisa didistribusikan, kecuali dikirim ke CSSD | `trg_keluar_before` |
| Alat kedaluwarsa boleh masuk batch baru walau batch lamanya masih di `penyimpanan` | `alat_dalam_batch` |
| Peran/status/unit hanya boleh diubah Admin | `trg_users_guard` |
| Akun baru `menunggu_aktivasi` tanpa peran dan unit | `handle_new_user` |
| Akun `aktif` wajib punya peran; peran akun baru dipilih Admin saat aktivasi | CHECK `users_aktif_berperan` + `api_set_pengguna` |
| Peran dan unit hanya berlaku untuk akun `aktif` | `current_role_id`, `current_unit_id`, `akun_aktif` |
| Selalu ada minimal satu Admin Inventori aktif | `trg_users_guard` |
| Nama petugas terbaca akun `aktif` di setiap baris yang boleh dibacanya; email, NIP, dan telepon hanya untuk pemilik akun dan Admin | `nama_petugas` + `nama_pengguna` + RLS `users_baca` |
| Tanggal transaksi yang dikosongkan, tahun pada nomor transaksi dan batch, sisa hari masa simpan, dan periode batch di laporan memakai tanggal WIB | `hari_ini_wib` + `trg_batch_before` + `api_ringkasan_laporan` |

## Hak panggil fungsi

Diatur di `20261226110000_hak_akses_fungsi.sql`, dan di migrasi yang menambah fungsi baru:

| Kelompok | Dapat dipanggil oleh |
| --- | --- |
| `api_*` | `authenticated` |
| Fungsi yang dipakai kebijakan RLS dan view (`has_role`, `is_admin`, `current_unit_id`, `nama_pengguna`, `nama_petugas`, `alat_dalam_batch`, `batch_terakhir_alat`, `hari_ini_wib`, `akun_aktif`) | `authenticated` |
| Fungsi internal dan fungsi trigger | hanya di dalam database |

- Setiap migrasi yang menambah fungsi perlu menyertakan `revoke execute ... from
  public, anon, authenticated`, lalu `grant execute ... to authenticated` bila
  fungsinya dipakai aplikasi, RLS, atau view.
- Bila migrasi lama dijalankan ulang, jalankan lagi file di atas sesudahnya, lalu
  `20261226120000_aktivasi_akun.sql` dan
  `20261226130000_nama_petugas_dan_tanggal_wib.sql`.
- `nama_petugas` dibaca aplikasi sebagai kolom, misalnya
  `.select("nomor, petugas:nama_petugas")`.

## Kode error dari database

Pesan exception diawali kode + `|`, misalnya `STOK_TIDAK_CUKUP|stok gudang tersedia 12, diminta 20`.

`KODE_DUPLIKAT`, `KODE_WAJIB`, `ALAT_TIDAK_AKTIF`, `ALAT_TIDAK_DAPAT_DIDISTRIBUSIKAN`,
`ALAT_BELUM_LULUS`, `ALAT_KEDALUWARSA`, `ALAT_DI_BATCH`,
`STOK_TIDAK_CUKUP`, `UNIT_WAJIB`, `UNIT_CSSD_TIDAK_ADA`, `TRANSAKSI_TIDAK_ADA`,
`SUDAH_DIKONFIRMASI`, `JUMLAH_TIDAK_VALID`, `JUMLAH_MELEBIHI`, `KETERANGAN_WAJIB`,
`STATUS_SAMA`, `TRANSISI_TIDAK_SAH`, `TAHAP_AWAL`, `ALUR_BATCH`, `VERIFIKASI_WAJIB`,
`BATCH_BELUM_LULUS`, `BATCH_TIDAK_ADA`, `TAHAP_LOG`, `TAHAP_VERIFIKASI`,
`HASIL_UJI_WAJIB`, `CATATAN_WAJIB`, `AKSES_DITOLAK`,
`ROLE_TIDAK_VALID`, `STATUS_TIDAK_VALID`, `PENGGUNA_TIDAK_ADA`, `ALIAS_DUPLIKAT`,
`PERAN_WAJIB`, `ADMIN_TERAKHIR`.

## Memeriksa logika

```bash
node --env-file=.env.local scripts/db-check.mjs
```

Skrip itu menguji invarian stok, selisih penerimaan, tahap batch, transisi
status, dan pembatasan peran langsung ke database.

## Menyambung aplikasi

`.env.local` hanya butuh dua nilai (lihat `.env.example`):

```
NEXT_PUBLIC_SUPABASE_URL=...
NEXT_PUBLIC_SUPABASE_ANON_KEY=...
```

Aplikasi memakai `@supabase/ssr` dengan cookie sesi dan **tidak** memakai
`service_role`: semua penulisan lewat RPC `api_*` `SECURITY DEFINER`, sedangkan
pembacaan dibatasi RLS. Jenis laporan divalidasi ganda — `laporan_jenis_check`
di database dan `src/lib/laporan.ts` di aplikasi; ubah keduanya bersamaan.
