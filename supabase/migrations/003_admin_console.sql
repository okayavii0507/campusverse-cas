-- CampusVerse CAS — 003: Admin console content and access controls
-- Apply after migrations 001 and 002 in a staging project first.
-- Never expose the Supabase service_role key in browser code.

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  category text not null default 'General'
    check (category in ('General','Academics','Examinations','Admissions','Clubs & Events','Opportunities')),
  audience text not null default 'Everyone',
  attachment_url text,
  published_at timestamptz,
  expires_at timestamptz,
  status text not null default 'draft'
    check (status in ('draft','published','archived')),
  created_by uuid not null references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists announcements_public_idx
  on public.announcements(status, published_at desc);

alter table public.announcements enable row level security;

-- Public website can read only published and non-expired notices.
drop policy if exists "public can read active announcements" on public.announcements;
create policy "public can read active announcements"
  on public.announcements for select to anon, authenticated
  using (status = 'published' and (expires_at is null or expires_at >= current_date));

-- Only trusted administrator profiles can manage announcement content.
drop policy if exists "administrators manage announcements" on public.announcements;
create policy "administrators manage announcements"
  on public.announcements for all to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Ensure updated_at is maintained by the database.
create or replace function public.set_updated_at()
returns trigger language plpgsql set search_path = public
as $$ begin new.updated_at = now(); return new; end; $$;
drop trigger if exists announcements_set_updated_at on public.announcements;
create trigger announcements_set_updated_at
  before update on public.announcements
  for each row execute function public.set_updated_at();

-- Storage write access: administrators only, for the private campus-resources bucket.
-- This policy is intentionally scoped to that bucket. Downloads should be issued
-- as short-lived signed URLs by a trusted server function after checking publication.
drop policy if exists "admins upload campus resources" on storage.objects;
create policy "admins upload campus resources"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'campus-resources' and public.is_admin());

drop policy if exists "admins update campus resources" on storage.objects;
create policy "admins update campus resources"
  on storage.objects for update to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin())
  with check (bucket_id = 'campus-resources' and public.is_admin());

drop policy if exists "admins delete campus resources" on storage.objects;
create policy "admins delete campus resources"
  on storage.objects for delete to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin());

-- Do not add an anonymous SELECT policy to storage.objects. Use a trusted
-- Edge Function to verify resources.status='published' and return signed URLs.

-- Optional admin bootstrap (run manually in SQL editor only after creating the
-- intended Auth user; replace the UUID with that user's auth.users.id):
-- update public.profiles set role = 'administrator' where id = '<AUTH_USER_UUID>';
-- Never expose this bootstrap operation in the public frontend.
