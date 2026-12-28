-- Nama petugas untuk semua peran dan tanggal WIB. Jalankan SETELAH
-- 20261226120000 dan SEBELUM deploy aplikasi yang membaca nama_petugas.
-- 1) Nama petugas terbaca di setiap baris yang boleh dibaca akun aktif. Kebijakan
--    tabel users tidak berubah; email, NIP, dan telepon tidak ikut terbuka.
-- 2) Peringatan masa simpan membedakan sudah lewat, hari ini, dan akan datang.
-- 3) Tanggal bawaan transaksi, tahun nomor transaksi dan batch, sisa hari, dan
--    periode laporan memakai WIB. Nomor yang sudah ada tidak berubah.
-- Idempoten: aman dijalankan ulang. Tidak mengubah data maupun zona waktu
-- database. Jalankan ulang file ini bila migrasi sebelumnya diulang.

begin;

-- ---------------------------------------------------------- nama petugas
create or replace function public.nama_pengguna(p_id uuid)
returns text language sql stable security definer set search_path = public as $$
  select nama from public.users where id = p_id and public.akun_aktif();
$$;

-- Dibaca API sebagai kolom nama_petugas di tiap tabel. Tanpa security definer:
-- baris yang terlihat tetap ditentukan RLS tabel asalnya.
create or replace function public.nama_petugas(p_baris public.transaksi_masuk)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.dicatat_oleh);
$$;

create or replace function public.nama_petugas(p_baris public.transaksi_keluar)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.dicatat_oleh);
$$;

create or replace function public.nama_petugas(p_baris public.riwayat_status)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.dicatat_oleh);
$$;

create or replace function public.nama_petugas(p_baris public.konfirmasi_penerimaan)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.dikonfirmasi_oleh);
$$;

create or replace function public.nama_petugas(p_baris public.batch_sterilisasi)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.dibuat_oleh);
$$;

create or replace function public.nama_petugas(p_baris public.sterilisasi_log)
returns text language sql stable set search_path = public as $$
  select public.nama_pengguna(p_baris.petugas_id);
$$;

revoke execute on function
  public.nama_petugas(public.transaksi_masuk),
  public.nama_petugas(public.transaksi_keluar),
  public.nama_petugas(public.riwayat_status),
  public.nama_petugas(public.konfirmasi_penerimaan),
  public.nama_petugas(public.batch_sterilisasi),
  public.nama_petugas(public.sterilisasi_log)
from public, anon, authenticated;

grant execute on function
  public.nama_petugas(public.transaksi_masuk),
  public.nama_petugas(public.transaksi_keluar),
  public.nama_petugas(public.riwayat_status),
  public.nama_petugas(public.konfirmasi_penerimaan),
  public.nama_petugas(public.batch_sterilisasi),
  public.nama_petugas(public.sterilisasi_log)
to authenticated;

-- ----------------------------------------------- tanggal bawaan transaksi
-- Tahun pada nomor TM-/TK- diambil dari tanggal transaksi, jadi ikut WIB.
alter table public.transaksi_masuk  alter column tanggal set default public.hari_ini_wib();
alter table public.transaksi_keluar alter column tanggal set default public.hari_ini_wib();

-- Kedua fungsi mengisi sendiri tanggal yang kosong, jadi default tabel di atas
-- tidak terpakai di sini. Selain tanggal itu isinya tidak berubah.
create or replace function public.api_catat_alat_masuk(
  p_alat          uuid,
  p_jumlah        integer,
  p_unit_tujuan   uuid default null,
  p_tanggal       date default null,
  p_sumber        text default 'pemasok',
  p_nomor_bast    text default null,
  p_catatan       text default null
) returns public.transaksi_masuk
language plpgsql security definer set search_path = public as $$
declare
  v public.transaksi_masuk;
  v_unit uuid;
begin
  if not public.has_role('petugas_inventori', 'admin_inventori') then
    raise exception 'AKSES_DITOLAK|hanya Petugas Inventori/Admin yang mencatat alat masuk'
      using errcode = 'P0001';
  end if;

  v_unit := coalesce(
    p_unit_tujuan,
    (select id from public.units where tipe = 'gudang' and aktif order by kode limit 1)
  );

  if v_unit is null then
    raise exception 'UNIT_WAJIB|unit tujuan penerimaan belum terdaftar' using errcode = 'P0001';
  end if;

  insert into public.transaksi_masuk
    (alat_id, unit_tujuan_id, jumlah, tanggal, sumber, nomor_bast, catatan)
  values (
    p_alat, v_unit, p_jumlah, coalesce(p_tanggal, public.hari_ini_wib()),
    coalesce(nullif(btrim(p_sumber), ''), 'pemasok'), p_nomor_bast, p_catatan
  )
  returning * into v;

  return v;
end $$;

create or replace function public.api_catat_distribusi(
  p_alat        uuid,
  p_unit_tujuan uuid,
  p_jumlah      integer,
  p_tanggal     date default null,
  p_nomor_bast  text default null,
  p_catatan     text default null,
  p_unit_asal   uuid default null
) returns public.transaksi_keluar
language plpgsql security definer set search_path = public as $$
declare
  v public.transaksi_keluar;
  v_asal uuid;
  v_tipe text;
begin
  if not public.has_role('petugas_inventori', 'admin_inventori') then
    raise exception 'AKSES_DITOLAK|hanya Petugas Inventori/Admin yang mencatat distribusi'
      using errcode = 'P0001';
  end if;

  -- Sumber default = gudang (UC-07). Bila diminta, sumber boleh salah satu
  -- tempat penyimpanan: gudang atau CSSD (penyimpanan steril).
  v_asal := coalesce(
    p_unit_asal,
    (select id from public.units where tipe = 'gudang' and aktif order by kode limit 1)
  );
  if v_asal is null then
    raise exception 'UNIT_WAJIB|unit gudang belum terdaftar' using errcode = 'P0001';
  end if;

  select tipe into v_tipe from public.units where id = v_asal and aktif;
  if v_tipe is null then
    raise exception 'ASAL_TIDAK_VALID|unit asal tidak dikenal atau nonaktif'
      using errcode = 'P0001';
  end if;
  if v_tipe not in ('gudang', 'cssd') then
    raise exception 'ASAL_TIDAK_VALID|distribusi hanya boleh berasal dari gudang atau CSSD'
      using errcode = 'P0001';
  end if;

  insert into public.transaksi_keluar
    (alat_id, unit_asal_id, unit_tujuan_id, jumlah, tanggal, nomor_bast, catatan)
  values (p_alat, v_asal, p_unit_tujuan, p_jumlah, coalesce(p_tanggal, public.hari_ini_wib()),
          p_nomor_bast, p_catatan)
  returning * into v;

  return v;
end $$;

-- ----------------------------------------------------------- nomor batch
-- Selain tahun pada nomor, isinya tidak berubah.
create or replace function public.trg_batch_before()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_lama integer;
  v_baru integer;
begin
  if tg_op = 'INSERT' then
    if new.tahap <> 'penerimaan_kotor' then
      raise exception 'TAHAP_AWAL|batch baru harus dimulai dari penerimaan_kotor'
        using errcode = 'P0001';
    end if;
    if coalesce(btrim(new.nomor), '') = '' then
      new.nomor := 'BATCH-' || to_char(public.hari_ini_wib(), 'YYYY') || '-' ||
                   lpad(nextval('public.batch_nomor_seq')::text, 4, '0');
    end if;
    new.dibuat_oleh := coalesce(new.dibuat_oleh, auth.uid());
    return new;
  end if;

  if new.tahap is distinct from old.tahap then
    if new.tahap = 'gagal' then
      if new.hasil_verifikasi is distinct from 'gagal' then
        raise exception 'VERIFIKASI_WAJIB|batch hanya ditandai gagal melalui verifikasi mutu'
          using errcode = 'P0001';
      end if;
    elsif old.tahap = 'gagal' then
      if new.tahap <> 'pencucian' then
        raise exception 'ALUR_BATCH|batch gagal harus diulang dari tahap pencucian'
          using errcode = 'P0001';
      end if;
    elsif new.tahap = 'terdistribusi' then
      if new.hasil_verifikasi is distinct from 'lulus' then
        raise exception 'BATCH_BELUM_LULUS|batch belum lulus verifikasi mutu'
          using errcode = 'P0001';
      end if;
      if old.tahap <> 'penyimpanan' then
        raise exception 'ALUR_BATCH|distribusi hanya setelah tahap penyimpanan'
          using errcode = 'P0001';
      end if;
    else
      v_lama := public.tahap_urutan(old.tahap);
      v_baru := public.tahap_urutan(new.tahap);
      if v_lama is null or v_baru is null or v_baru <> v_lama + 1 then
        raise exception 'ALUR_BATCH|tahap % tidak boleh langsung ke %', old.tahap, new.tahap
          using errcode = 'P0001';
      end if;
    end if;

    if new.tahap in ('penyimpanan', 'terdistribusi') then
      new.selesai_at := coalesce(new.selesai_at, now());
    end if;
  end if;

  return new;
end $$;

-- ------------------------------------------------------------ peringatan
create or replace view public.v_alert_kedaluwarsa with (security_invoker = true) as
select
  s.id,
  a.kode_unik,
  a.nama,
  u.nama as unit,
  u.id   as unit_id,
  s.jumlah,
  s.tanggal_kedaluwarsa,
  (s.tanggal_kedaluwarsa - public.hari_ini_wib()) as sisa_hari
from public.stok_unit s
join public.alat a on a.id = s.alat_id
join public.units u on u.id = s.unit_id
where s.tanggal_kedaluwarsa is not null
  and s.jumlah > 0;

create or replace view public.v_notifikasi with (security_invoker = true) as
select 'kedaluwarsa' as jenis, s.kode_unik, s.nama,
       case
         when s.sisa_hari < 0 then
           format('Kemasan steril sudah kedaluwarsa %s hari yang lalu di %s', -s.sisa_hari, s.unit)
         when s.sisa_hari = 0 then
           format('Kemasan steril kedaluwarsa hari ini di %s', s.unit)
         else
           format('Kemasan steril kedaluwarsa dalam %s hari di %s', s.sisa_hari, s.unit)
       end as pesan,
       case when s.sisa_hari <= 0 then 'tinggi' when s.sisa_hari <= 7 then 'sedang' else 'rendah' end as prioritas,
       s.tanggal_kedaluwarsa as tanggal
from public.v_alert_kedaluwarsa s
where s.sisa_hari <= 30
union all
select 'stok_minimum' as jenis, a.kode_unik, a.nama,
       format('Stok %s di bawah ambang minimum %s', a.total_stok, a.jumlah_minimum_stok) as pesan,
       'sedang' as prioritas, null::date as tanggal
from public.v_stok_minimum a
union all
select 'konfirmasi_tertunda' as jenis, a.kode_unik, a.nama,
       format('Distribusi %s menunggu konfirmasi unit %s', t.jumlah, u.nama) as pesan,
       'sedang' as prioritas, t.tanggal as tanggal
from public.transaksi_keluar t
join public.alat a on a.id = t.alat_id
join public.units u on u.id = t.unit_tujuan_id
where t.status = 'menunggu_konfirmasi'
union all
select 'batch_gagal' as jenis, null as kode_unik, b.nomor as nama,
       format('Batch %s tidak lulus uji mutu', b.nomor) as pesan,
       'tinggi' as prioritas, (b.created_at at time zone 'Asia/Jakarta')::date as tanggal
from public.batch_sterilisasi b
where b.hasil_verifikasi = 'gagal';

-- --------------------------------------------------------------- laporan
create or replace function public.api_ringkasan_laporan(
  p_mulai   date,
  p_selesai date,
  p_unit    uuid default null
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_hasil jsonb;
begin
  if not public.has_role('admin_inventori', 'petugas_inventori', 'petugas_sterilisasi') then
    raise exception 'AKSES_DITOLAK|tidak berwenang melihat laporan inventori'
      using errcode = 'P0001';
  end if;

  select jsonb_build_object(
    'periode', jsonb_build_object('mulai', p_mulai, 'selesai', p_selesai),
    'masuk', (
      select jsonb_build_object('transaksi', count(*), 'jumlah', coalesce(sum(jumlah), 0))
        from public.transaksi_masuk
       where tanggal between p_mulai and p_selesai
         and (p_unit is null or unit_tujuan_id = p_unit)
    ),
    'keluar', (
      select jsonb_build_object(
               'transaksi', count(*),
               'jumlah', coalesce(sum(jumlah), 0),
               'menunggu_konfirmasi', count(*) filter (where status = 'menunggu_konfirmasi'))
        from public.transaksi_keluar
       where tanggal between p_mulai and p_selesai
         and (p_unit is null or unit_tujuan_id = p_unit)
    ),
    'selisih_penerimaan', (
      select jsonb_build_object('transaksi', count(*), 'jumlah', coalesce(sum(jumlah_selisih), 0))
        from public.konfirmasi_penerimaan k
        join public.transaksi_keluar t on t.id = k.transaksi_keluar_id
       where t.tanggal between p_mulai and p_selesai
         and (p_unit is null or t.unit_tujuan_id = p_unit)
         and k.jumlah_selisih > 0
    ),
    'sterilisasi', (
      select jsonb_build_object(
               'batch', count(*),
               'lulus', count(*) filter (where hasil_verifikasi = 'lulus'),
               'gagal', count(*) filter (where hasil_verifikasi = 'gagal'))
        from public.batch_sterilisasi
       where (created_at at time zone 'Asia/Jakarta')::date between p_mulai and p_selesai
    ),
    'per_unit', (
      select coalesce(jsonb_agg(baris), '[]'::jsonb) from (
        select u.nama as unit,
               coalesce(sum(s.jumlah), 0)::int as jumlah,
               count(distinct s.alat_id)::int as jenis_alat
          from public.units u
          left join public.stok_unit s on s.unit_id = u.id
         where p_unit is null or u.id = p_unit
         group by u.nama
         order by u.nama
      ) baris
    )
  ) into v_hasil;

  return v_hasil;
end $$;

commit;

-- API memuat ulang daftar kolom dan fungsi
notify pgrst, 'reload schema';
