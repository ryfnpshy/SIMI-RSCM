-- Aktivasi akun oleh Admin Inventori. Jalankan SETELAH 20261226110000 dan SEBELUM
-- deploy. Pengelolaan pengguna ditunda sampai deploy selesai, karena form aplikasi
-- versi sebelumnya belum mengenal akun tanpa peran.
-- 1) Akun baru berstatus menunggu_aktivasi tanpa peran dan unit. Admin yang
--    menetapkan peran dan mengaktifkannya setelah email dikonfirmasi.
-- 2) Peran dan unit hanya berlaku untuk akun berstatus aktif, termasuk di RLS.
--    Akun lain tetap dapat membaca profilnya sendiri.
-- Idempoten: aman dijalankan ulang. Tidak mengubah data yang sudah ada.

begin;

-- ------------------------------------------------------------ data akun
-- role_id kosong berarti peran belum ditetapkan Admin.
alter table public.users alter column role_id drop not null;
alter table public.users drop constraint if exists users_aktif_berperan;
alter table public.users add constraint users_aktif_berperan
  check (status <> 'aktif' or role_id is not null);

-- ---------------------------------------------------------- pendaftaran
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.users (id, nama, email, role_id, unit_id, status, nip, telepon)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data ->> 'nama', ''), split_part(new.email, '@', 1)),
    new.email,
    null,
    null,
    'menunggu_aktivasi',
    nullif(new.raw_user_meta_data ->> 'nip', ''),
    nullif(new.raw_user_meta_data ->> 'telepon', '')
  )
  on conflict (id) do nothing;

  return new;
end $$;

-- Konfirmasi email dicatat Supabase Auth; status akun tetap keputusan Admin.
create or replace function public.handle_user_confirmed()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  return new;
end $$;

-- ------------------------------------------------- konteks akun aktif
-- has_role, is_admin, fungsi api_*, dan RLS mengikuti dua fungsi pertama.
create or replace function public.current_role_id()
returns text
language sql stable security definer set search_path = public as $$
  select role_id from public.users where id = auth.uid() and status = 'aktif';
$$;

create or replace function public.current_unit_id()
returns uuid
language sql stable security definer set search_path = public as $$
  select unit_id from public.users where id = auth.uid() and status = 'aktif';
$$;

create or replace function public.akun_aktif()
returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.users where id = auth.uid() and status = 'aktif');
$$;

revoke execute on function public.akun_aktif() from public, anon, authenticated;
grant execute on function public.akun_aktif() to authenticated;

-- ------------------------------------------------------- kebijakan RLS
-- users_baca tidak berubah: setiap akun dapat membaca profilnya sendiri.
drop policy if exists users_ubah on public.users;
create policy users_ubah on public.users
  for update to authenticated
  using ((id = auth.uid() and public.akun_aktif()) or public.is_admin())
  with check ((id = auth.uid() and public.akun_aktif()) or public.is_admin());

drop policy if exists roles_baca on public.roles;
create policy roles_baca on public.roles
  for select to authenticated using (public.akun_aktif());

drop policy if exists units_baca on public.units;
create policy units_baca on public.units
  for select to authenticated using (public.akun_aktif());

drop policy if exists transisi_baca on public.transisi_status;
create policy transisi_baca on public.transisi_status
  for select to authenticated using (public.akun_aktif());

drop policy if exists alat_baca on public.alat;
create policy alat_baca on public.alat
  for select to authenticated using (public.akun_aktif());

drop policy if exists alias_baca on public.alias_alat;
create policy alias_baca on public.alias_alat
  for select to authenticated using (public.akun_aktif());

drop policy if exists laporan_baca on public.laporan;
create policy laporan_baca on public.laporan
  for select to authenticated
  using (public.is_admin() or (dibuat_oleh = auth.uid() and public.akun_aktif()));

-- -------------------------------------------------- pengelolaan pengguna
create or replace function public.trg_users_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role_id is distinct from old.role_id
       or new.status is distinct from old.status
       or new.unit_id is distinct from old.unit_id
       or new.email  is distinct from old.email then
      raise exception 'AKSES_DITOLAK|peran, status, unit, dan email hanya boleh diubah Admin Inventori'
        using errcode = 'P0001';
    end if;
  end if;

  -- aplikasi harus selalu punya satu Admin aktif
  if auth.uid() is not null
     and old.role_id = 'admin_inventori' and old.status = 'aktif'
     and (new.role_id is distinct from 'admin_inventori' or new.status <> 'aktif') then
    -- dikunci supaya dua perubahan bersamaan tidak saling melewatkan
    perform pg_advisory_xact_lock(hashtext('users_admin_aktif'));
    if not exists (
      select 1 from public.users
       where id <> old.id and role_id = 'admin_inventori' and status = 'aktif'
    ) then
      raise exception 'ADMIN_TERAKHIR|harus ada minimal satu Admin Inventori yang aktif'
        using errcode = 'P0001';
    end if;
  end if;

  return new;
end $$;

create or replace function public.api_set_pengguna(
  p_id      uuid,
  p_role    text default null,
  p_unit    uuid default null,
  p_status  text default null,
  p_nama    text default null,
  p_nip     text default null,
  p_telepon text default null
) returns public.users
language plpgsql security definer set search_path = public as $$
declare
  v_lama public.users;
  v      public.users;
begin
  if not public.is_admin() then
    raise exception 'AKSES_DITOLAK|hanya Admin Inventori yang dapat mengelola pengguna'
      using errcode = 'P0001';
  end if;

  if p_role is not null and not exists (select 1 from public.roles where id = p_role) then
    raise exception 'ROLE_TIDAK_VALID|peran % tidak dikenal', p_role using errcode = 'P0001';
  end if;

  if p_status is not null and p_status not in ('menunggu_aktivasi', 'aktif', 'nonaktif') then
    raise exception 'STATUS_TIDAK_VALID|status % tidak dikenal', p_status using errcode = 'P0001';
  end if;

  select * into v_lama from public.users where id = p_id for update;
  if not found then
    raise exception 'PENGGUNA_TIDAK_ADA|pengguna tidak ditemukan' using errcode = 'P0001';
  end if;

  -- peran akun baru harus dipilih Admin saat mengaktifkan
  if p_status = 'aktif' and p_role is null
     and (v_lama.status = 'menunggu_aktivasi' or v_lama.role_id is null) then
    raise exception 'PERAN_WAJIB|pilih peran pengguna sebelum mengaktifkan akun'
      using errcode = 'P0001';
  end if;

  update public.users
     set role_id = coalesce(p_role, role_id),
         unit_id = coalesce(p_unit, unit_id),
         status  = coalesce(p_status, status),
         nama    = coalesce(nullif(btrim(p_nama), ''), nama),
         nip     = coalesce(p_nip, nip),
         telepon = coalesce(p_telepon, telepon)
   where id = p_id
  returning * into v;

  return v;
end $$;

commit;
