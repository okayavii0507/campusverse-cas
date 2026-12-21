-- CampusVerse CAS — 010: FINAL SETUP (run this ONE file once in Supabase -> SQL Editor)
-- It is safe to run again. It covers: working downloads, admin delete rights, notices visible on the
-- public site, and the music playlist (so you do NOT need to run 009 / 011 separately).
-- Requires the base setup (000_complete_setup.sql) to have been run before.

-- 1) DOWNLOADS --------------------------------------------------------------
-- Visitors get a short-lived download link straight from storage, only for PUBLISHED files.
drop policy if exists "public read published resource files" on storage.objects;
create policy "public read published resource files" on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'campus-resources'
    and exists (select 1 from public.resources r where r.storage_path = objects.name and r.status = 'published')
  );
drop policy if exists "admins read campus resources" on storage.objects;
create policy "admins read campus resources" on storage.objects
  for select to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin());

-- 2) DELETE RIGHTS (row-level security still limits deletes to administrators) --
grant delete on table public.resources     to authenticated;
grant delete on table public.subjects      to authenticated;
grant delete on table public.announcements to authenticated;

-- 3) NOTICES visible on the public site -------------------------------------
alter table public.announcements add column if not exists audience text not null default 'Everyone';
alter table public.announcements add column if not exists attachment_url text;
alter table public.announcements add column if not exists attachment_path text;
alter table public.announcements add column if not exists published_at timestamptz;
alter table public.announcements add column if not exists expires_at timestamptz;
update public.announcements set audience = 'Everyone' where audience is null;
grant select on table public.announcements to anon, authenticated;
grant select, insert, update, delete on table public.announcements to authenticated;
drop policy if exists "public can read active announcements" on public.announcements;
drop policy if exists "announcements public read" on public.announcements;
create policy "announcements public read" on public.announcements
  for select to anon, authenticated
  using (status = 'published' and (expires_at is null or expires_at >= now()));

-- 4) MUSIC PLAYLIST ---------------------------------------------------------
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

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('campus-media', 'campus-media', true, 26214400, array[
  'audio/mpeg','audio/mp3','audio/ogg','audio/wav','audio/x-wav','audio/aac',
  'audio/mp4','audio/x-m4a','audio/m4a','audio/webm','audio/flac','audio/x-flac',
  'image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 26214400,
  allowed_mime_types = array[
  'audio/mpeg','audio/mp3','audio/ogg','audio/wav','audio/x-wav','audio/aac',
  'audio/mp4','audio/x-m4a','audio/m4a','audio/webm','audio/flac','audio/x-flac',
  'image/jpeg','image/png','image/webp'];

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

-- make the API pick up the changes immediately
notify pgrst, 'reload schema';
