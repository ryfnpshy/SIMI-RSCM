-- Menetapkan hak panggil fungsi per peran database. Jalankan SETELAH 20261226100000.
-- Fungsi yang tidak tercantum di bagian grant hanya dipakai di dalam database
-- (oleh trigger atau fungsi lain).
-- Idempoten: aman dijalankan ulang. Tidak mengubah isi fungsi maupun data.
-- Jalankan ulang file ini bila migrasi sebelumnya diulang, dan sertakan
-- revoke/grant serupa setiap kali menambah fungsi baru.

begin;

-- ------------------------------------------------- API untuk aplikasi
revoke execute on function
  public.api_buat_batch(text, uuid[], text),
  public.api_buat_laporan(text, date, date, uuid, text, jsonb),
  public.api_catat_alat_masuk(uuid, integer, uuid, date, text, text, text),
  public.api_catat_distribusi(uuid, uuid, integer, date, text, text, uuid),
  public.api_kembalikan_ke_cssd(uuid, integer, uuid, text),
  public.api_konfirmasi_penerimaan(uuid, integer, text, text),
  public.api_majukan_batch(uuid, text, text),
  public.api_perbarui_status(uuid, uuid, text, text),
  public.api_ringkasan_laporan(date, date, uuid),
  public.api_set_alat_aktif(uuid, boolean),
  public.api_set_pengguna(uuid, text, uuid, text, text, text, text),
  public.api_simpan_alat(text, text, text, text, text, text, integer, integer, integer, text, uuid),
  public.api_simpan_alias(uuid, uuid, text, uuid),
  public.api_verifikasi_batch(uuid, boolean, boolean, text)
from public, anon, authenticated;

grant execute on function
  public.api_buat_batch(text, uuid[], text),
  public.api_buat_laporan(text, date, date, uuid, text, jsonb),
  public.api_catat_alat_masuk(uuid, integer, uuid, date, text, text, text),
  public.api_catat_distribusi(uuid, uuid, integer, date, text, text, uuid),
  public.api_kembalikan_ke_cssd(uuid, integer, uuid, text),
  public.api_konfirmasi_penerimaan(uuid, integer, text, text),
  public.api_majukan_batch(uuid, text, text),
  public.api_perbarui_status(uuid, uuid, text, text),
  public.api_ringkasan_laporan(date, date, uuid),
  public.api_set_alat_aktif(uuid, boolean),
  public.api_set_pengguna(uuid, text, uuid, text, text, text, text),
  public.api_simpan_alat(text, text, text, text, text, text, integer, integer, integer, text, uuid),
  public.api_simpan_alias(uuid, uuid, text, uuid),
  public.api_verifikasi_batch(uuid, boolean, boolean, text)
to authenticated;

-- -------------------------------- dipakai kebijakan RLS dan view aplikasi
-- Keduanya berjalan dengan hak pengguna yang login. batch_terakhir_alat dan
-- hari_ini_wib dipanggil dari dalam alat_dalam_batch (view v_stok_ringkas).
revoke execute on function
  public.has_role(text[]),
  public.is_admin(),
  public.current_unit_id(),
  public.nama_pengguna(uuid),
  public.alat_dalam_batch(uuid),
  public.batch_terakhir_alat(uuid),
  public.hari_ini_wib()
from public, anon, authenticated;

grant execute on function
  public.has_role(text[]),
  public.is_admin(),
  public.current_unit_id(),
  public.nama_pengguna(uuid),
  public.alat_dalam_batch(uuid),
  public.batch_terakhir_alat(uuid),
  public.hari_ini_wib()
to authenticated;

-- ------------------------------------------------------ fungsi internal
revoke execute on function
  public.ubah_stok(uuid, uuid, integer),
  public.catat_status(uuid, uuid, text, text, text, uuid, uuid),
  public.current_profile(),
  public.current_role_id(),
  public.alat_tertahan_batch(uuid, uuid),
  public.tahap_urutan(text),
  public.touch_updated_at()
from public, anon, authenticated;

-- ------------------------------------------------------- fungsi trigger
revoke execute on function
  public.trg_batch_after(),
  public.trg_batch_before(),
  public.trg_keluar_after(),
  public.trg_keluar_before(),
  public.trg_konfirmasi_after(),
  public.trg_konfirmasi_before(),
  public.trg_log_after(),
  public.trg_masuk_after(),
  public.trg_masuk_before(),
  public.trg_riwayat_status_after(),
  public.trg_riwayat_status_before(),
  public.trg_users_guard(),
  public.handle_new_user(),
  public.handle_user_confirmed()
from public, anon, authenticated;

commit;
