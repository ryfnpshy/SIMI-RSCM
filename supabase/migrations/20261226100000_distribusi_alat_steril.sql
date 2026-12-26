-- Distribusi hanya untuk alat steril. Jalankan SETELAH 20261226090000.
-- 1) Alat dalam batch baru berstatus "tersedia" bila batch-nya sudah di tahap
--    penyimpanan DAN lulus verifikasi, apa pun urutannya. Sebelum itu alat di
--    CSSD tidak bisa didistribusikan, termasuk lewat ubah status manual atau
--    kiriman gudang ke CSSD.
-- 2) Distribusi ditolak bila masa steril di unit asal sudah lewat menurut tanggal
--    WIB (kedaluwarsa hari ini masih boleh). Alat kedaluwarsa boleh masuk batch
--    baru walau batch lamanya masih di tahap penyimpanan.
-- Idempoten: aman dijalankan ulang. Tidak mengubah data yang sudah ada.

-- ------------------------------------------------------------ fungsi bantu
create or replace function public.hari_ini_wib()
returns date language sql stable set search_path = public as $$
  select (now() at time zone 'Asia/Jakarta')::date;
$$;

-- Status alat hanya mengikuti batch terakhirnya; batch lama yang sudah
-- digantikan batch baru tidak lagi memengaruhi alat itu.
create or replace function public.batch_terakhir_alat(p_alat uuid)
returns uuid language sql stable set search_path = public as $$
  select l.batch_id
    from public.sterilisasi_log l
   where l.alat_id = p_alat
   order by l.id desc
   limit 1;
$$;

-- Batch hanya memproses stok CSSD, jadi stok alat yang sama di gudang/unit tidak
-- ikut tertahan. Batch gagal ikut menahan sampai alat lulus di siklus berikutnya.
create or replace function public.alat_tertahan_batch(p_alat uuid, p_unit uuid)
returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from public.units where id = p_unit and tipe = 'cssd')
     and exists (
       select 1 from public.batch_sterilisasi b
        where b.id = public.batch_terakhir_alat(p_alat)
          and b.tahap <> 'terdistribusi'
          and not (b.tahap = 'penyimpanan' and b.hasil_verifikasi is not distinct from 'lulus')
     );
$$;

create or replace function public.alat_dalam_batch(p_alat uuid)
returns boolean language sql stable set search_path = public as $$
  select exists (
    select 1 from public.batch_sterilisasi b
     where b.id = public.batch_terakhir_alat(p_alat)
       and b.tahap not in ('terdistribusi', 'gagal')
       and not (
         b.tahap = 'penyimpanan'
         and b.hasil_verifikasi is not distinct from 'lulus'
         and exists (
           select 1 from public.stok_unit s
             join public.units u on u.id = s.unit_id
            where s.alat_id = p_alat and u.tipe = 'cssd'
              and s.tanggal_kedaluwarsa < public.hari_ini_wib()
         )
       )
  );
$$;

-- ----------------------------------------------------------- status alat
create or replace function public.catat_status(
  p_alat       uuid,
  p_unit       uuid,
  p_status     text,
  p_keterangan text default null,
  p_sumber     text default 'manual',
  p_transaksi  uuid default null,
  p_oleh       uuid default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_lama text;
begin
  select status into v_lama
    from public.stok_unit
   where alat_id = p_alat and unit_id = p_unit;

  if v_lama is not distinct from p_status then
    return;
  end if;

  -- mis. kiriman gudang ke CSSD saat alat yang sama masih diproses: stok tetap
  -- bertambah, tetapi status tidak boleh melompat ke tersedia
  if p_status = 'tersedia' and public.alat_tertahan_batch(p_alat, p_unit) then
    return;
  end if;

  insert into public.riwayat_status
    (alat_id, unit_id, status_baru, keterangan, sumber, transaksi_id, dicatat_oleh)
  values
    (p_alat, p_unit, p_status, p_keterangan, p_sumber, p_transaksi,
     coalesce(p_oleh, auth.uid()));
end $$;

create or replace function public.trg_riwayat_status_before()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_aktual text;
  v_lama   text;
begin
  select status into v_aktual
    from public.stok_unit
   where alat_id = new.alat_id and unit_id = new.unit_id
   for update;

  v_lama := coalesce(v_aktual, 'tersedia');
  new.status_lama := v_aktual;

  if new.status_baru = v_lama then
    raise exception 'STATUS_SAMA|status alat sudah %', v_lama using errcode = 'P0001';
  end if;

  if not exists (
    select 1 from public.transisi_status
     where dari = v_lama and ke = new.status_baru
  ) then
    raise exception 'TRANSISI_TIDAK_SAH|% tidak dapat langsung menjadi %',
      v_lama, new.status_baru using errcode = 'P0001';
  end if;

  if new.status_baru = 'tersedia'
     and public.alat_tertahan_batch(new.alat_id, new.unit_id) then
    raise exception 'ALAT_BELUM_LULUS|alat baru bisa tersedia setelah batch sterilisasinya lulus verifikasi dan masuk penyimpanan'
      using errcode = 'P0001';
  end if;

  if new.status_baru in ('rusak', 'dalam_perbaikan')
     and coalesce(btrim(new.keterangan), '') = '' then
    raise exception 'KETERANGAN_WAJIB|status % wajib disertai keterangan',
      new.status_baru using errcode = 'P0001';
  end if;

  new.dicatat_oleh := coalesce(new.dicatat_oleh, auth.uid());
  return new;
end $$;

-- ------------------------------------------------------------- distribusi
create or replace function public.trg_keluar_before()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_stok        integer;
  v_tipe        text;
  v_kedaluwarsa date;
begin
  if coalesce(btrim(new.nomor), '') = '' then
    new.nomor := 'TK-' || to_char(coalesce(new.tanggal, current_date), 'YYYY') || '-' ||
                 lpad(nextval('public.transaksi_keluar_nomor_seq')::text, 4, '0');
  end if;

  if not exists (select 1 from public.alat where id = new.alat_id and aktif) then
    raise exception 'ALAT_TIDAK_AKTIF|alat tidak ditemukan atau sudah nonaktif'
      using errcode = 'P0001';
  end if;

  select tipe into v_tipe from public.units where id = new.unit_tujuan_id;
  if v_tipe is null then
    raise exception 'UNIT_WAJIB|unit tujuan tidak dikenal' using errcode = 'P0001';
  end if;

  -- diperiksa dari batch-nya, bukan hanya dari status, supaya status lama yang
  -- telanjur "tersedia" tidak meloloskan alat
  if public.alat_tertahan_batch(new.alat_id, new.unit_asal_id) then
    raise exception 'ALAT_BELUM_LULUS|alat belum bisa didistribusikan karena batch sterilisasinya belum lulus verifikasi dan masuk penyimpanan'
      using errcode = 'P0001';
  end if;

  -- S-3: alat tidak dapat didistribusikan
  if exists (
    select 1 from public.stok_unit
     where alat_id = new.alat_id and unit_id = new.unit_asal_id
       and status in ('rusak', 'dalam_perbaikan',
                      'dalam_proses_sterilisasi', 'perlu_resterilisasi')
  ) then
    raise exception 'ALAT_TIDAK_DAPAT_DIDISTRIBUSIKAN|status alat saat ini tidak memungkinkan distribusi'
      using errcode = 'P0001';
  end if;

  select coalesce(jumlah, 0), tanggal_kedaluwarsa into v_stok, v_kedaluwarsa
    from public.stok_unit
   where alat_id = new.alat_id and unit_id = new.unit_asal_id;

  -- memakai tanggal sebenarnya, bukan new.tanggal yang bisa diisi mundur;
  -- pengiriman ke CSSD dikecualikan supaya alat bisa disteril ulang
  if v_tipe <> 'cssd' and v_kedaluwarsa < public.hari_ini_wib() then
    raise exception 'ALAT_KEDALUWARSA|masa steril alat sudah lewat sejak %, sterilkan ulang sebelum didistribusikan',
      to_char(v_kedaluwarsa, 'DD-MM-YYYY') using errcode = 'P0001';
  end if;

  -- S-2: stok tidak mencukupi
  if coalesce(v_stok, 0) < new.jumlah then
    raise exception 'STOK_TIDAK_CUKUP|stok gudang tersedia %, diminta %',
      coalesce(v_stok, 0), new.jumlah using errcode = 'P0001';
  end if;

  new.dicatat_oleh := coalesce(new.dicatat_oleh, auth.uid());
  return new;
end $$;

-- ------------------------------------------------------- batch sterilisasi
create or replace function public.trg_batch_after()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_cssd  uuid;
  v_item  record;
  v_rilis boolean;
begin
  if tg_op <> 'UPDATE' then
    return new;
  end if;

  -- benar tepat satu kali, saat syarat terakhir (tahap atau hasil uji) terpenuhi
  v_rilis := (new.tahap = 'penyimpanan' and new.hasil_verifikasi is not distinct from 'lulus')
         and not (old.tahap = 'penyimpanan' and old.hasil_verifikasi is not distinct from 'lulus');

  if new.tahap is not distinct from old.tahap and not v_rilis then
    return new;
  end if;

  select id into v_cssd from public.units
   where tipe = 'cssd' and aktif order by kode limit 1;

  if new.tahap = 'sterilisasi' then
    -- satu siklus per alat dalam batch (dasar limit siklus/maintenance)
    update public.alat a
       set jumlah_siklus = a.jumlah_siklus + 1
     where a.id in (
       select distinct l.alat_id from public.sterilisasi_log l
        where l.batch_id = new.id and l.alat_id is not null
     );

  elsif v_rilis then
    if v_cssd is null then
      raise exception 'UNIT_CSSD_TIDAK_ADA|unit CSSD belum terdaftar' using errcode = 'P0001';
    end if;
    for v_item in
      select distinct l.alat_id from public.sterilisasi_log l
       where l.batch_id = new.id and l.alat_id is not null
         and public.batch_terakhir_alat(l.alat_id) = new.id
    loop
      perform public.ubah_stok(v_item.alat_id, v_cssd, 0);
      -- dihitung sejak masuk penyimpanan, jadi verifikasi yang terlambat tidak
      -- memperpanjang masa steril
      update public.stok_unit
         set tanggal_kedaluwarsa =
               (coalesce(new.selesai_at, now()) at time zone 'Asia/Jakarta')::date +
               (select masa_simpan_hari from public.alat where id = v_item.alat_id)
       where alat_id = v_item.alat_id and unit_id = v_cssd;

      perform public.catat_status(
        v_item.alat_id, v_cssd, 'tersedia',
        format('Batch %s lulus sterilisasi', new.nomor),
        'sterilisasi', null, null);
    end loop;

  elsif new.tahap = 'gagal' then
    if v_cssd is null then
      raise exception 'UNIT_CSSD_TIDAK_ADA|unit CSSD belum terdaftar' using errcode = 'P0001';
    end if;
    for v_item in
      select distinct l.alat_id from public.sterilisasi_log l
       where l.batch_id = new.id and l.alat_id is not null
         and public.batch_terakhir_alat(l.alat_id) = new.id
    loop
      update public.stok_unit
         set tanggal_kedaluwarsa = null
       where alat_id = v_item.alat_id and unit_id = v_cssd;

      perform public.catat_status(
        v_item.alat_id, v_cssd, 'perlu_resterilisasi',
        format('Batch %s tidak lulus uji mutu: %s', new.nomor, coalesce(new.catatan, '-')),
        'sterilisasi', null, null);
    end loop;
  end if;

  return new;
end $$;

create or replace function public.trg_log_after()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_batch public.batch_sterilisasi;
  v_cssd  uuid;
begin
  select * into v_batch from public.batch_sterilisasi where id = new.batch_id;

  if v_batch.tahap <> new.tahap then
    raise exception 'TAHAP_LOG|log tahap % tidak sesuai tahap batch %', new.tahap, v_batch.tahap
      using errcode = 'P0001';
  end if;

  if new.tahap = 'penerimaan_kotor' and new.alat_id is not null then
    select id into v_cssd from public.units
     where tipe = 'cssd' and aktif order by kode limit 1;
    if v_cssd is not null then
      perform public.ubah_stok(new.alat_id, v_cssd, 0);
      -- kemasan lama dibuka; tanggal baru diisi saat batch ini lulus
      update public.stok_unit
         set tanggal_kedaluwarsa = null
       where alat_id = new.alat_id and unit_id = v_cssd;
      perform public.catat_status(
        new.alat_id, v_cssd, 'dalam_proses_sterilisasi',
        format('Masuk batch %s', v_batch.nomor),
        'sterilisasi', null, new.petugas_id);
    end if;
  end if;

  return new;
end $$;

create or replace function public.api_buat_batch(
  p_mesin    text,
  p_alat_ids uuid[] default '{}',
  p_catatan  text default null
) returns public.batch_sterilisasi
language plpgsql security definer set search_path = public as $$
declare
  v public.batch_sterilisasi;
  v_alat uuid;
begin
  if not public.has_role('petugas_sterilisasi', 'admin_inventori') then
    raise exception 'AKSES_DITOLAK|hanya Petugas Sterilisasi/Admin yang membentuk batch'
      using errcode = 'P0001';
  end if;

  foreach v_alat in array coalesce(p_alat_ids, '{}') loop
    if public.alat_dalam_batch(v_alat) then
      raise exception 'ALAT_DI_BATCH|ada alat yang masih berada di batch sterilisasi berjalan'
        using errcode = 'P0001';
    end if;
  end loop;

  insert into public.batch_sterilisasi (mesin, catatan)
  values (btrim(p_mesin), p_catatan)
  returning * into v;

  foreach v_alat in array coalesce(p_alat_ids, '{}') loop
    insert into public.sterilisasi_log (batch_id, alat_id, tahap, petugas_id)
    values (v.id, v_alat, 'penerimaan_kotor', auth.uid());
  end loop;

  return v;
end $$;

-- Kolom sama persis dengan versi 20261124090000; hanya definisi dalam_batch
-- yang kini memakai aturan yang sama dengan api_buat_batch.
create or replace view public.v_stok_ringkas with (security_invoker = true) as
select
  a.id,
  a.kode_unik,
  a.nama,
  a.kategori,
  a.jenis,
  a.satuan,
  a.aktif,
  a.jumlah_minimum_stok,
  a.limit_siklus,
  a.jumlah_siklus,
  a.perlu_maintenance,
  coalesce(sum(s.jumlah), 0)::int as total_stok,
  coalesce(sum(s.jumlah) filter (where u.tipe = 'gudang'), 0)::int as stok_gudang,
  coalesce(sum(s.jumlah) filter (where u.tipe = 'cssd'), 0)::int as stok_cssd,
  coalesce(sum(s.jumlah) filter (where u.tipe = 'unit_medis'), 0)::int as stok_unit_medis,
  min(s.tanggal_kedaluwarsa) as kedaluwarsa_terdekat,
  public.alat_dalam_batch(a.id) as dalam_batch
from public.alat a
left join public.stok_unit s on s.alat_id = a.id
left join public.units u on u.id = s.unit_id
group by a.id;
