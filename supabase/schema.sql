-- Jalankan sekali di Supabase: SQL Editor > New query > Run. Aman dijalankan ulang.

-- 1) Data utama tiap dosen (satu baris per akun)
create table if not exists public.pdte_store (
  user_id uuid primary key references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- 2) Mahasiswa bimbingan proyek akhir: dosen menulis, mahasiswa membaca lewat tautan (token)
create table if not exists public.pdte_siswa (
  dosen_id uuid not null references auth.users(id) on delete cascade,
  mhs_id text not null,
  token text not null unique,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (dosen_id, mhs_id)
);

-- 3) Logbook bimbingan: dosen penuh, mahasiswa hanya lewat fungsi di bawah
create table if not exists public.pdte_logbook (
  dosen_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  mhs_id text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (dosen_id, id)
);

-- 4) Ujian proposal / ujian akhir: dibuat pembimbing, dapat dibaca penguji (berdasarkan email akunnya)
create table if not exists public.pdte_ujian (
  dosen_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  mhs_id text not null,
  penguji text[] not null default '{}',   -- email penguji, huruf kecil
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (dosen_id, id)
);

-- 5) Dokumen mahasiswa (ujian_id kosong = review pembimbing; terisi = dokumen/revisi ujian)
create table if not exists public.pdte_dok (
  dosen_id uuid not null references auth.users(id) on delete cascade,
  id text not null,
  mhs_id text not null,
  ujian_id text,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (dosen_id, id)
);
create index if not exists pdte_dok_path on public.pdte_dok ((data->>'path'));

-- 6) Nilai ujian: satu baris per penguji
create table if not exists public.pdte_nilai_ujian (
  dosen_id uuid not null references auth.users(id) on delete cascade,
  ujian_id text not null,
  penguji_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (dosen_id, ujian_id, penguji_id),
  foreign key (dosen_id, ujian_id) references public.pdte_ujian(dosen_id, id) on delete cascade
);

alter table public.pdte_store enable row level security;
alter table public.pdte_siswa enable row level security;
alter table public.pdte_logbook enable row level security;

drop policy if exists "dosen: data sendiri" on public.pdte_store;
drop policy if exists "dosen: siswa sendiri" on public.pdte_siswa;
drop policy if exists "dosen: logbook sendiri" on public.pdte_logbook;
-- tabel di atas hanya dapat diakses akun dosen yang login, dan hanya barisnya sendiri
create policy "dosen: data sendiri" on public.pdte_store for all to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "dosen: siswa sendiri" on public.pdte_siswa for all to authenticated
  using (auth.uid() = dosen_id) with check (auth.uid() = dosen_id);
create policy "dosen: logbook sendiri" on public.pdte_logbook for all to authenticated
  using (auth.uid() = dosen_id) with check (auth.uid() = dosen_id);

alter table public.pdte_ujian enable row level security;
alter table public.pdte_dok enable row level security;
alter table public.pdte_nilai_ujian enable row level security;

-- Apakah akun yang login terdaftar sebagai penguji pada ujian ini?
create or replace function public.pdte_is_penguji(p_dosen uuid, p_ujian text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.pdte_ujian u
                 where u.dosen_id = p_dosen and u.id = p_ujian
                   and lower(coalesce(auth.jwt()->>'email','')) = any (u.penguji));
$$;
-- Apakah folder unggahan sah? Nama folder = sha256 dari token, sehingga token tidak pernah terlihat di jalur berkas.
create or replace function public.pdte_folder_ok(p_folder text)
returns boolean language sql stable security definer set search_path = public as $$
  select length(coalesce(p_folder,'')) = 64 and exists (
    select 1 from public.pdte_siswa where encode(sha256(convert_to(token,'UTF8')),'hex') = p_folder);
$$;
-- Apakah akun yang login boleh membuka berkas ini? (pembimbing pemilik atau penguji ujian terkait)
create or replace function public.pdte_file_ok(p_path text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.pdte_dok d
                 where d.data->>'path' = p_path
                   and (d.dosen_id = auth.uid()
                        or (d.ujian_id is not null and public.pdte_is_penguji(d.dosen_id, d.ujian_id))));
$$;

drop policy if exists "ujian: pembimbing" on public.pdte_ujian;
drop policy if exists "ujian: penguji membaca" on public.pdte_ujian;
create policy "ujian: pembimbing" on public.pdte_ujian for all to authenticated
  using (auth.uid() = dosen_id) with check (auth.uid() = dosen_id);
create policy "ujian: penguji membaca" on public.pdte_ujian for select to authenticated
  using (lower(coalesce(auth.jwt()->>'email','')) = any (penguji));

drop policy if exists "dok: pembimbing" on public.pdte_dok;
drop policy if exists "dok: penguji membaca" on public.pdte_dok;
create policy "dok: pembimbing" on public.pdte_dok for all to authenticated
  using (auth.uid() = dosen_id) with check (auth.uid() = dosen_id);
create policy "dok: penguji membaca" on public.pdte_dok for select to authenticated
  using (ujian_id is not null and public.pdte_is_penguji(dosen_id, ujian_id));

-- Izin tabel untuk akun dosen yang login (aturan RLS tetap membatasi ke data miliknya)
grant usage on schema public to anon, authenticated;
revoke all on public.pdte_store, public.pdte_siswa, public.pdte_logbook,
              public.pdte_ujian, public.pdte_dok, public.pdte_nilai_ujian from anon;
grant select, insert, update, delete on public.pdte_store, public.pdte_siswa, public.pdte_logbook,
              public.pdte_ujian, public.pdte_nilai_ujian to authenticated;
-- Baris dokumen hanya dibuat/diubah lewat fungsi (jalur berkas tidak dapat dipalsukan);
-- dosen hanya dapat membaca, menghapus, dan melepas dokumen dari ujian.
revoke all on public.pdte_dok from authenticated;
grant select, delete on public.pdte_dok to authenticated;
grant update (ujian_id) on public.pdte_dok to authenticated;

drop policy if exists "nilai: penguji" on public.pdte_nilai_ujian;
drop policy if exists "nilai: pembimbing membaca" on public.pdte_nilai_ujian;
create policy "nilai: penguji" on public.pdte_nilai_ujian for all to authenticated
  using (auth.uid() = penguji_id and public.pdte_is_penguji(dosen_id, ujian_id))
  with check (auth.uid() = penguji_id and public.pdte_is_penguji(dosen_id, ujian_id)
              and lower(email) = lower(coalesce(auth.jwt()->>'email','')));
create policy "nilai: pembimbing membaca" on public.pdte_nilai_ujian for select to authenticated
  using (auth.uid() = dosen_id);

-- Tanggapan dokumen oleh pembimbing atau penguji: hanya menambah komentar
-- (boleh disertai berkas hasil review) dan mengubah status.
drop function if exists public.pdte_dok_review(uuid, text, text, text);
create or replace function public.pdte_dok_review(p_dosen uuid, p_id text, p_text text, p_status text, p_file jsonb default null)
returns void language plpgsql security definer set search_path = public as $$
declare d public.pdte_dok; peran text; nama text;
begin
  select * into d from public.pdte_dok where dosen_id = p_dosen and id = p_id;
  if not found then raise exception 'Dokumen tidak ditemukan'; end if;
  if auth.uid() = d.dosen_id then peran := 'dosen';
  elsif d.ujian_id is not null and public.pdte_is_penguji(d.dosen_id, d.ujian_id) then peran := 'penguji';
  else raise exception 'Tidak berhak menanggapi dokumen ini'; end if;
  if p_file is not null and (coalesce(p_file->>'path','') not like 'review/' || auth.uid() || '/%' or length(p_file->>'path') > 400
     or coalesce(p_file->>'url','') not like '/object/sign/pdte-docs/review/' || auth.uid() || '/%' or length(p_file->>'url') > 2000) then
    raise exception 'Berkas review tidak valid'; end if;
  if coalesce(p_status,'') not in ('','disetujui','revisi') then raise exception 'Status tidak valid'; end if;
  -- nama penguji diambil dari jadwal ujian; email tidak pernah ditulis ke dokumen
  if peran = 'penguji' then
    select u.data->'pn'->(array_position(u.penguji, lower(auth.jwt()->>'email')) - 1)->>'nama' into nama
      from public.pdte_ujian u where u.dosen_id = d.dosen_id and u.id = d.ujian_id;
  end if;
  update public.pdte_dok set
    data = data
      || case when length(coalesce(p_text,'')) > 0 or p_file is not null then jsonb_build_object('thread',
           coalesce(data->'thread','[]'::jsonb) || jsonb_build_array(jsonb_build_object(
             'by', peran, 'nama', coalesce(nama,''), 'text', left(coalesce(p_text,''), 4000), 'at', (extract(epoch from now())*1000)::bigint)
             || case when p_file is not null then jsonb_build_object('file', jsonb_build_object('nama', left(coalesce(p_file->>'nama','berkas'), 200),
                  'path', p_file->>'path', 'url', p_file->>'url', 'size', coalesce((p_file->>'size')::bigint, 0))) else '{}'::jsonb end))
         else '{}'::jsonb end
      || case when coalesce(p_status,'') <> '' then jsonb_build_object('status', p_status, 'statusOleh', peran) else '{}'::jsonb end,
    updated_at = now()
  where dosen_id = p_dosen and id = p_id;
end $$;
revoke all on function public.pdte_dok_review(uuid, text, text, text, jsonb) from public, anon;
grant execute on function public.pdte_dok_review(uuid, text, text, text, jsonb) to authenticated;
revoke all on function public.pdte_is_penguji(uuid, text) from public, anon;
grant execute on function public.pdte_is_penguji(uuid, text) to authenticated;
revoke all on function public.pdte_file_ok(text) from public, anon;
grant execute on function public.pdte_file_ok(text) to authenticated;
revoke all on function public.pdte_folder_ok(text) from public;
grant execute on function public.pdte_folder_ok(text) to anon, authenticated;

-- Mahasiswa (tanpa akun) membuka data lewat token pribadi, hanya melalui fungsi-fungsi di bawah.
create or replace function public.pdte_mhs_get(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s public.pdte_siswa;
begin
  if p_token is null or length(p_token) < 24 then return null; end if;
  select * into s from public.pdte_siswa where token = p_token;
  if not found then return null; end if;
  return jsonb_build_object(
    'mhs', s.data || jsonb_build_object('id', s.mhs_id),
    'logs', coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'data', l.data) order by l.updated_at)
                      from public.pdte_logbook l where l.dosen_id = s.dosen_id and l.mhs_id = s.mhs_id), '[]'::jsonb),
    -- email penguji (kolom penguji) sengaja tidak dikirim ke mahasiswa
    'ujian', coalesce((select jsonb_agg(jsonb_build_object('id', u.id, 'data', u.data - 'mhs'))
                      from public.pdte_ujian u where u.dosen_id = s.dosen_id and u.mhs_id = s.mhs_id), '[]'::jsonb),
    'dok', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'ujian_id', d.ujian_id, 'data', d.data) order by d.updated_at)
                      from public.pdte_dok d where d.dosen_id = s.dosen_id and d.mhs_id = s.mhs_id), '[]'::jsonb));
end $$;

-- Mahasiswa hanya dapat: menambah entri baru (by=mhs) dan menambah balasan pada entri miliknya.
create or replace function public.pdte_log_put(p_token text, p_id text, p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare s public.pdte_siswa; old jsonb; oldthr jsonb; newthr jsonb; add jsonb;
begin
  if p_token is null or length(p_token) < 24 then raise exception 'Tautan tidak valid'; end if;
  select * into s from public.pdte_siswa where token = p_token;
  if not found then raise exception 'Tautan tidak valid'; end if;
  if p_id is null or p_id !~ '^[A-Za-z0-9_-]{4,64}$' then raise exception 'ID tidak valid'; end if;
  if p_data is null or length(p_data::text) > 30000 then raise exception 'Data terlalu panjang'; end if;

  select data into old from public.pdte_logbook where dosen_id = s.dosen_id and id = p_id and mhs_id = s.mhs_id;
  if old is null then
    if exists (select 1 from public.pdte_logbook where dosen_id = s.dosen_id and id = p_id) then
      raise exception 'ID sudah dipakai';
    end if;
    insert into public.pdte_logbook(dosen_id, id, mhs_id, data) values (
      s.dosen_id, p_id, s.mhs_id,
      jsonb_build_object('mhsId', s.mhs_id, 'tgl', left(coalesce(p_data->>'tgl',''), 10),
        'topik', left(coalesce(p_data->>'topik',''), 200), 'uraian', left(coalesce(p_data->>'uraian',''), 5000),
        'rencana', left(coalesce(p_data->>'rencana',''), 1000), 'by', 'mhs', 'status', 'menunggu',
        'thread', '[]'::jsonb, 'at', (extract(epoch from now()) * 1000)::bigint));
  else
    oldthr := coalesce(old->'thread', '[]'::jsonb);
    newthr := coalesce(p_data->'thread', '[]'::jsonb);
    if jsonb_typeof(newthr) <> 'array' then raise exception 'Balasan tidak valid'; end if;
    select coalesce(jsonb_agg(jsonb_build_object('by', 'mhs', 'text', left(coalesce(e->>'text',''), 2000),
             'at', (extract(epoch from now()) * 1000)::bigint)), '[]'::jsonb)
      into add
      from jsonb_array_elements(newthr) with ordinality t(e, i)
     where i > jsonb_array_length(oldthr) and length(coalesce(e->>'text','')) > 0;
    update public.pdte_logbook
       set data = jsonb_set(old, '{thread}', oldthr || add)
                  || case when old->>'status' = 'revisi' and jsonb_array_length(add) > 0
                          then jsonb_build_object('status', 'menunggu') else '{}'::jsonb end,
           updated_at = now()
     where dosen_id = s.dosen_id and id = p_id;
  end if;
end $$;

revoke all on function public.pdte_mhs_get(text) from public;
revoke all on function public.pdte_log_put(text, text, jsonb) from public;
grant execute on function public.pdte_mhs_get(text) to anon, authenticated;
grant execute on function public.pdte_log_put(text, text, jsonb) to anon, authenticated;

-- Mahasiswa mengajukan dokumen (berkas sudah diunggah ke Storage) atau membalas tanggapan.
create or replace function public.pdte_dok_put(p_token text, p_id text, p_data jsonb, p_ujian text default null)
returns void language plpgsql security definer set search_path = public as $$
declare s public.pdte_siswa; old jsonb; txt text;
begin
  if p_token is null or length(p_token) < 24 then raise exception 'Tautan tidak valid'; end if;
  select * into s from public.pdte_siswa where token = p_token;
  if not found then raise exception 'Tautan tidak valid'; end if;
  if p_id is null or p_id !~ '^[A-Za-z0-9_-]{4,64}$' then raise exception 'ID tidak valid'; end if;
  select data into old from public.pdte_dok where dosen_id = s.dosen_id and id = p_id;
  if found then
    if not exists (select 1 from public.pdte_dok where dosen_id = s.dosen_id and id = p_id and mhs_id = s.mhs_id) then
      raise exception 'ID sudah dipakai'; end if;
    txt := left(coalesce(p_data->>'balas',''), 4000);
    if length(txt) = 0 then raise exception 'Balasan kosong'; end if;
    update public.pdte_dok set data = jsonb_set(old, '{thread}', coalesce(old->'thread','[]'::jsonb) ||
      jsonb_build_array(jsonb_build_object('by','mhs','text',txt,'at',(extract(epoch from now())*1000)::bigint))),
      updated_at = now() where dosen_id = s.dosen_id and id = p_id;
    return;
  end if;
  if p_ujian is not null and not exists (select 1 from public.pdte_ujian
       where dosen_id = s.dosen_id and id = p_ujian and mhs_id = s.mhs_id) then raise exception 'Ujian tidak ditemukan'; end if;
  if coalesce(p_data->>'path','') not like encode(sha256(convert_to(p_token,'UTF8')),'hex') || '/%' or length(p_data->>'path') > 400 then raise exception 'Berkas tidak valid'; end if;
  if (select count(*) from public.pdte_dok where dosen_id = s.dosen_id and mhs_id = s.mhs_id) >= 200 then
    raise exception 'Jumlah dokumen melebihi batas'; end if;
  insert into public.pdte_dok(dosen_id, id, mhs_id, ujian_id, data) values (s.dosen_id, p_id, s.mhs_id, p_ujian,
    jsonb_build_object('jenis', left(coalesce(p_data->>'jenis','lain'), 30), 'nama', left(coalesce(p_data->>'nama','dokumen'), 200),
      'path', p_data->>'path', 'size', coalesce((p_data->>'size')::bigint, 0), 'catatan', left(coalesce(p_data->>'catatan',''), 2000),
      'rev', left(coalesce(p_data->>'rev',''), 64), 'by', 'mhs', 'status', 'menunggu', 'thread', '[]'::jsonb,
      'at', (extract(epoch from now())*1000)::bigint));
end $$;
revoke all on function public.pdte_dok_put(text, text, jsonb, text) from public;
grant execute on function public.pdte_dok_put(text, text, jsonb, text) to anon, authenticated;

-- 7) Penyimpanan berkas (privat, maksimal 10 MB per berkas). Folder pertama = sha256(token mahasiswa).
-- Mahasiswa hanya dapat mengunggah; membaca/mendaftar isi folder sengaja tidak diizinkan tanpa login.
insert into storage.buckets (id, name, public, file_size_limit)
values ('pdte-docs', 'pdte-docs', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

drop policy if exists "pdte: mahasiswa unggah" on storage.objects;
drop policy if exists "pdte: mahasiswa baca" on storage.objects;
drop policy if exists "pdte: dosen baca" on storage.objects;
create policy "pdte: mahasiswa unggah" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'pdte-docs' and public.pdte_folder_ok((storage.foldername(name))[1]));
create policy "pdte: dosen baca" on storage.objects for select to authenticated
  using (bucket_id = 'pdte-docs' and public.pdte_file_ok(name));
drop policy if exists "pdte: pembimbing hapus" on storage.objects;
create policy "pdte: pembimbing hapus" on storage.objects for delete to authenticated
  using (bucket_id = 'pdte-docs' and exists (select 1 from public.pdte_dok d where d.dosen_id = auth.uid() and d.data->>'path' = name));

-- Berkas hasil review dosen: folder review/<id akun dosen>/. Mahasiswa mengunduh lewat tautan bertanda tangan yang tercatat pada dokumennya.
drop policy if exists "pdte: dosen berkas review" on storage.objects;
create policy "pdte: dosen berkas review" on storage.objects for all to authenticated
  using (bucket_id = 'pdte-docs' and (storage.foldername(name))[1] = 'review' and (storage.foldername(name))[2] = auth.uid()::text)
  with check (bucket_id = 'pdte-docs' and (storage.foldername(name))[1] = 'review' and (storage.foldername(name))[2] = auth.uid()::text);

-- Minta API Supabase memuat ulang daftar tabel dan fungsi
notify pgrst, 'reload schema';
