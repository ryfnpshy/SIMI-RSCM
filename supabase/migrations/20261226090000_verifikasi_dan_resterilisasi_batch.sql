-- Penjagaan verifikasi mutu dan pencatatan resterilisasi batch:
-- 1) api_verifikasi_batch hanya menerima hasil di tahap pendinginan/penyimpanan,
--    dan mewajibkan catatan bila salah satu uji tidak lulus.
-- 2) api_majukan_batch mengosongkan hasil uji lama saat batch gagal diulang dari
--    pencucian, memindahkan catatan gagalnya ke sterilisasi_log, dan mencatat
--    setiap perpindahan tahap termasuk tahap yang diulang.
-- Idempoten: aman dijalankan ulang. Tidak mengubah data yang sudah ada.

create or replace function public.api_majukan_batch(
  p_batch   uuid,
  p_tahap   text,
  p_catatan text default null
) returns public.batch_sterilisasi
language plpgsql security definer set search_path = public as $$
declare
  v_lama    public.batch_sterilisasi;
  v         public.batch_sterilisasi;
  v_ulang   boolean;
  v_catatan text := nullif(btrim(p_catatan), '');
begin
  if not public.has_role('petugas_sterilisasi', 'admin_inventori') then
    raise exception 'AKSES_DITOLAK|hanya Petugas Sterilisasi/Admin yang memajukan tahap batch'
      using errcode = 'P0001';
  end if;

  -- dikunci supaya dua permintaan bersamaan tidak mencatat tahap yang sama dua kali
  select * into v_lama from public.batch_sterilisasi where id = p_batch for update;
  if not found then
    raise exception 'BATCH_TIDAK_ADA|batch tidak ditemukan' using errcode = 'P0001';
  end if;

  v_ulang := v_lama.tahap = 'gagal' and p_tahap = 'pencucian';

  -- urutan tahap tetap diperiksa trg_batch_before
  if v_ulang then
    update public.batch_sterilisasi
       set tahap                = p_tahap,
           indikator_bowie_dick = null,
           indikator_biologis   = null,
           hasil_verifikasi     = null,
           catatan              = null,
           selesai_at           = null
     where id = p_batch
    returning * into v;

    v_catatan := concat_ws(' ',
      format('Resterilisasi. Gagal sebelumnya: %s',
             coalesce(nullif(btrim(v_lama.catatan), ''), 'tanpa catatan')),
      v_catatan);
  else
    update public.batch_sterilisasi
       set tahap   = p_tahap,
           catatan = coalesce(v_catatan, catatan)
     where id = p_batch
    returning * into v;
  end if;

  if v.tahap is distinct from v_lama.tahap then
    insert into public.sterilisasi_log (batch_id, tahap, petugas_id, catatan)
    values (p_batch, p_tahap, auth.uid(), v_catatan);
  end if;

  return v;
end $$;

create or replace function public.api_verifikasi_batch(
  p_batch     uuid,
  p_bowie     boolean,
  p_biologis  boolean,
  p_catatan   text default null
) returns public.batch_sterilisasi
language plpgsql security definer set search_path = public as $$
declare
  v         public.batch_sterilisasi;
  v_lulus   boolean := coalesce(p_bowie, false) and coalesce(p_biologis, false);
  v_catatan text := nullif(btrim(p_catatan), '');
begin
  if not public.has_role('petugas_sterilisasi', 'admin_inventori') then
    raise exception 'AKSES_DITOLAK|hanya Petugas Sterilisasi/Admin yang memverifikasi mutu'
      using errcode = 'P0001';
  end if;

  select * into v from public.batch_sterilisasi where id = p_batch for update;
  if not found then
    raise exception 'BATCH_TIDAK_ADA|batch tidak ditemukan' using errcode = 'P0001';
  end if;

  if v.tahap = 'terdistribusi' then
    raise exception 'TAHAP_VERIFIKASI|batch sudah terdistribusi, hasil verifikasi tidak dapat diubah'
      using errcode = 'P0001';
  elsif v.tahap = 'gagal' then
    raise exception 'TAHAP_VERIFIKASI|batch gagal harus diresterilisasi sebelum diverifikasi lagi'
      using errcode = 'P0001';
  elsif v.tahap not in ('pendinginan', 'penyimpanan') then
    raise exception 'TAHAP_VERIFIKASI|verifikasi hanya dapat diisi pada tahap pendinginan atau penyimpanan'
      using errcode = 'P0001';
  end if;

  if p_bowie is null or p_biologis is null then
    raise exception 'HASIL_UJI_WAJIB|hasil kedua uji wajib diisi' using errcode = 'P0001';
  end if;

  if not v_lulus and v_catatan is null then
    raise exception 'CATATAN_WAJIB|catatan wajib diisi jika salah satu uji tidak lulus'
      using errcode = 'P0001';
  end if;

  update public.batch_sterilisasi
     set indikator_bowie_dick = p_bowie,
         indikator_biologis   = p_biologis,
         hasil_verifikasi     = case when v_lulus then 'lulus' else 'gagal' end,
         tahap                = case when v_lulus then tahap else 'gagal' end,
         catatan              = coalesce(v_catatan, catatan)
   where id = p_batch
  returning * into v;

  return v;
end $$;
