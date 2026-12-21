-- CampusVerse CAS — 010: working downloads, admin delete rights, music playlist + album covers
-- Run ONCE in Supabase -> SQL Editor. Safe to run again.

-- 1) DOWNLOADS ---------------------------------------------------------------
-- The website now creates a short-lived download link straight from storage, so it no longer
-- depends on the "resource-download" Edge Function (that function was returning a non-2xx code).
-- Visitors can only get links for files whose resource is PUBLISHED. The bucket stays private.
drop policy if exists "public read published resource files" on storage.objects;
create policy "public read published resource files" on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'campus-resources'
    and exists (
      select 1 from public.resources r
      where r.storage_path = objects.name and r.status = 'published'
    )
  );

-- Administrators can open any file (including drafts) from the admin console.
drop policy if exists "admins read campus resources" on storage.objects;
create policy "admins read campus resources" on storage.objects
  for select to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin());

-- 2) DELETE RIGHTS ------------------------------------------------------------
-- (Row-level security still limits every delete to administrators.)
grant delete on table public.resources     to authenticated;
grant delete on table public.subjects      to authenticated;
grant delete on table public.announcements to authenticated;

-- 3) MUSIC PLAYLIST -----------------------------------------------------------
-- Songs AND their album-cover images live in the public campus-media bucket.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('campus-media', 'campus-media', true, 26214400, array[
  'audio/mpeg','audio/mp3','audio/ogg','audio/wav','audio/x-wav','audio/aac',
  'audio/mp4','audio/x-m4a','audio/m4a','audio/webm','audio/flac','audio/x-flac',
  'image/jpeg','image/png','image/webp'
])
on conflict (id) do update set
  public = true,
  file_size_limit = 26214400,
  allowed_mime_types = array[
    'audio/mpeg','audio/mp3','audio/ogg','audio/wav','audio/x-wav','audio/aac',
    'audio/mp4','audio/x-m4a','audio/m4a','audio/webm','audio/flac','audio/x-flac',
    'image/jpeg','image/png','image/webp'
  ];
