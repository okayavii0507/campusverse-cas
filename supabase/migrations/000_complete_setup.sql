-- CampusVerse CAS — COMPLETE SETUP (v13)
-- Run this ONCE in Supabase -> SQL Editor -> New query -> Run.
-- It is safe to run again: it only creates what is missing.
-- It creates: branches, profiles (admin roles), subjects, resources (with syllabus + tips),
-- announcements, the is_admin() function, security rules (RLS) and the two storage buckets.
-- You do NOT need to run migrations 001-008 after this.

create extension if not exists pgcrypto;

-- ---------- branches ----------
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  name text not null
);
insert into public.branches (code, name) values
  ('CSE',      'Computer Science & Engineering'),
  ('CSE-AIML', 'CSE — Artificial Intelligence & Machine Learning'),
  ('MME',      'Mechanical & Mechatronics Engineering'),
  ('EE-VLSI',  'Electronics Engineering, VLSI & Technology')
on conflict (code) do nothing;

-- ---------- profiles (only used to mark administrators) ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'student' check (role in ('student','administrator')),
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'administrator');
$$;
grant execute on function public.is_admin() to anon, authenticated;

-- ---------- subjects ----------
create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id) on delete cascade,
  year_of_study int not null check (year_of_study between 1 and 4),
  semester int not null check (semester between 1 and 8),
  code text,
  name text not null,
  created_at timestamptz not null default now(),
  unique (branch_id, year_of_study, semester, code)
);

-- ---------- resources (notes, papers, syllabus, tips ...) ----------
create table if not exists public.resources (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid not null references public.branches(id),
  subject_id uuid references public.subjects(id) on delete set null,
  title text not null,
  resource_type text not null check (resource_type in
    ('notes','pyq','random_exercise','question_bank','practice_sheet','lecture','syllabus','tips')),
  storage_path text,
  external_url text,
  description text,
  year_of_study int check (year_of_study between 1 and 4),
  semester int check (semester between 1 and 8),
  status text not null default 'pending' check (status in ('pending','published','archived')),
  uploaded_by uuid references auth.users(id),
  verified_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

-- ---------- announcements ----------
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  category text not null default 'General'
    check (category in ('General','Academics','Examinations','Admissions','Clubs & Events','Opportunities')),
  audience text not null default 'Everyone',
  attachment_url text,
  attachment_path text,
  published_at timestamptz,
  expires_at timestamptz,
  status text not null default 'draft' check (status in ('draft','published','archived')),
  created_by uuid references auth.users(id),
  updated_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- security rules (RLS) ----------
alter table public.branches      enable row level security;
alter table public.profiles      enable row level security;
alter table public.subjects      enable row level security;
alter table public.resources     enable row level security;
alter table public.announcements enable row level security;

grant select on public.branches, public.subjects, public.resources, public.announcements to anon, authenticated;
grant insert, update, delete on public.subjects, public.resources, public.announcements to authenticated;
grant select on public.profiles to authenticated;

drop policy if exists "branches public read" on public.branches;
create policy "branches public read" on public.branches for select to anon, authenticated using (true);

drop policy if exists "profile reads own row" on public.profiles;
create policy "profile reads own row" on public.profiles for select to authenticated using (id = auth.uid());
-- No insert/update policy on profiles: nobody can make themselves an admin from the website.

drop policy if exists "subjects public read" on public.subjects;
create policy "subjects public read" on public.subjects for select to anon, authenticated using (true);
drop policy if exists "subjects admin manage" on public.subjects;
create policy "subjects admin manage" on public.subjects for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "resources public read published" on public.resources;
create policy "resources public read published" on public.resources for select to anon using (status = 'published');
drop policy if exists "resources admin manage" on public.resources;
create policy "resources admin manage" on public.resources for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists "resources authenticated read published" on public.resources;
create policy "resources authenticated read published" on public.resources for select to authenticated
  using (status = 'published' or public.is_admin());

drop policy if exists "announcements public read" on public.announcements;
create policy "announcements public read" on public.announcements for select to anon, authenticated
  using (status = 'published' and (expires_at is null or expires_at >= now()));
drop policy if exists "announcements admin manage" on public.announcements;
create policy "announcements admin manage" on public.announcements for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- storage buckets ----------
insert into storage.buckets (id, name, public) values ('campus-resources', 'campus-resources', false)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('campus-announcements', 'campus-announcements', true, 15728640,
        array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict (id) do nothing;

-- Private bucket: only admins write. Students download through the resource-download function.
drop policy if exists "admins insert campus resources" on storage.objects;
create policy "admins insert campus resources" on storage.objects for insert to authenticated
  with check (bucket_id = 'campus-resources' and public.is_admin());
drop policy if exists "admins update campus resources" on storage.objects;
create policy "admins update campus resources" on storage.objects for update to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin())
  with check (bucket_id = 'campus-resources' and public.is_admin());
drop policy if exists "admins delete campus resources" on storage.objects;
create policy "admins delete campus resources" on storage.objects for delete to authenticated
  using (bucket_id = 'campus-resources' and public.is_admin());

-- Notice attachments: public read, admin write.
drop policy if exists "public read announcement files" on storage.objects;
create policy "public read announcement files" on storage.objects for select to anon, authenticated
  using (bucket_id = 'campus-announcements');
drop policy if exists "admins insert announcement files" on storage.objects;
create policy "admins insert announcement files" on storage.objects for insert to authenticated
  with check (bucket_id = 'campus-announcements' and public.is_admin());
drop policy if exists "admins update announcement files" on storage.objects;
create policy "admins update announcement files" on storage.objects for update to authenticated
  using (bucket_id = 'campus-announcements' and public.is_admin())
  with check (bucket_id = 'campus-announcements' and public.is_admin());
drop policy if exists "admins delete announcement files" on storage.objects;
create policy "admins delete announcement files" on storage.objects for delete to authenticated
  using (bucket_id = 'campus-announcements' and public.is_admin());
