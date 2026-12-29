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

-- Mahasiswa (tanpa akun) membuka data lewat token pribadi, hanya melalui dua fungsi ini.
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
                      from public.pdte_logbook l where l.dosen_id = s.dosen_id and l.mhs_id = s.mhs_id), '[]'::jsonb));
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
