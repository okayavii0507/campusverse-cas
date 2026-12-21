-- CampusVerse CAS — 011: make sure published notices are visible on the public Notices page
-- Run ONCE in Supabase -> SQL Editor. Safe to run again.
alter table public.announcements add column if not exists audience text not null default 'Everyone';
alter table public.announcements add column if not exists attachment_url text;
alter table public.announcements add column if not exists attachment_path text;
alter table public.announcements add column if not exists published_at timestamptz;
alter table public.announcements add column if not exists expires_at timestamptz;

-- Old notices that were saved without an audience must still show.
update public.announcements set audience = 'Everyone' where audience is null;

grant select on table public.announcements to anon, authenticated;
grant select, insert, update, delete on table public.announcements to authenticated;

-- One clean public-read rule (published and not past its expiry date).
drop policy if exists "public can read active announcements" on public.announcements;
drop policy if exists "announcements public read" on public.announcements;
create policy "announcements public read" on public.announcements
  for select to anon, authenticated
  using (status = 'published' and (expires_at is null or expires_at >= now()));

-- Make the API pick up any column changes immediately.
notify pgrst, 'reload schema';
