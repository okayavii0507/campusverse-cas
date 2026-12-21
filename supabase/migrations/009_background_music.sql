-- CampusVerse CAS — 009: background music (admin-controlled)
-- Run ONCE in Supabase -> SQL Editor. Safe to run again.
create table if not exists public.site_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.site_settings enable row level security;
grant select on public.site_settings to anon, authenticated;
grant insert, update, delete on public.site_settings to authenticated;

drop policy if exists "settings public read" on public.site_settings;
create policy "settings public read" on public.site_settings for select to anon, authenticated using (true);
drop policy if exists "settings admin manage" on public.site_settings;
create policy "settings admin manage" on public.site_settings for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Public bucket for the song (25 MB limit, audio files only).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('campus-media', 'campus-media', true, 26214400,
  array['audio/mpeg','audio/mp3','audio/ogg','audio/wav','audio/x-wav','audio/aac','audio/mp4','audio/x-m4a','audio/webm'])
on conflict (id) do nothing;

drop policy if exists "media public read" on storage.objects;
create policy "media public read" on storage.objects for select to anon, authenticated using (bucket_id = 'campus-media');
drop policy if exists "media admin insert" on storage.objects;
create policy "media admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'campus-media' and public.is_admin());
drop policy if exists "media admin update" on storage.objects;
create policy "media admin update" on storage.objects for update to authenticated
  using (bucket_id = 'campus-media' and public.is_admin()) with check (bucket_id = 'campus-media' and public.is_admin());
drop policy if exists "media admin delete" on storage.objects;
create policy "media admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'campus-media' and public.is_admin());
