-- CampusVerse CAS: foundational schema for Supabase (PostgreSQL)
-- Apply through Supabase migrations. Enable RLS on every exposed table.
create extension if not exists pgcrypto;

create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  name text not null,
  created_at timestamptz not null default now()
);
insert into public.branches(code,name) values
 ('CSE','Computer Science & Engineering'),
 ('CSE-AIML','CSE — Artificial Intelligence & Machine Learning'),
 ('MME','Mechanical & Mechatronics Engineering'),
 ('EE-VLSI','Electronics Engineering, VLSI & Technology')
on conflict(code) do nothing;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  role text not null default 'student' check (role in ('student','faculty_contributor','club_representative','moderator','administrator')),
  branch_id uuid references public.branches(id),
  year_of_study int check (year_of_study between 1 and 4),
  created_at timestamptz not null default now()
);

create table if not exists public.academic_sessions (
 id uuid primary key default gen_random_uuid(),
 label text not null unique,
 is_current boolean not null default false
);
create table if not exists public.subjects (
 id uuid primary key default gen_random_uuid(),
 branch_id uuid not null references public.branches(id) on delete cascade,
 session_id uuid references public.academic_sessions(id),
 year_of_study int not null check(year_of_study between 1 and 4),
 semester int not null check(semester between 1 and 8),
 code text,
 name text not null,
 syllabus_version text,
 created_at timestamptz not null default now(),
 unique(branch_id,year_of_study,semester,code)
);
create table if not exists public.units (
 id uuid primary key default gen_random_uuid(),
 subject_id uuid not null references public.subjects(id) on delete cascade,
 unit_number int not null,
 title text not null,
 syllabus_topics jsonb not null default '[]'::jsonb,
 unique(subject_id,unit_number)
);
create table if not exists public.resources (
 id uuid primary key default gen_random_uuid(),
 branch_id uuid not null references public.branches(id),
 subject_id uuid references public.subjects(id) on delete set null,
 unit_id uuid references public.units(id) on delete set null,
 title text not null,
 resource_type text not null check(resource_type in ('notes','pyq','random_exercise','question_bank','practice_sheet','lecture')),
 storage_path text,
 external_url text,
 description text,
 year_of_study int check(year_of_study between 1 and 4),
 semester int check(semester between 1 and 8),
 status text not null default 'pending' check(status in ('pending','published','rejected','archived')),
 uploaded_by uuid not null references auth.users(id),
 verified_by uuid references auth.users(id),
 created_at timestamptz not null default now()
);
create table if not exists public.bookmarks (
 user_id uuid not null references auth.users(id) on delete cascade,
 resource_id uuid not null references public.resources(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(user_id,resource_id)
);
create table if not exists public.study_tasks (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 title text not null,
 due_date date,
 priority text not null default 'should' check(priority in ('must','should','optional')),
 is_completed boolean not null default false,
 created_at timestamptz not null default now()
);
create table if not exists public.practice_questions (
 id uuid primary key default gen_random_uuid(),
 branch_id uuid not null references public.branches(id),
 subject_id uuid references public.subjects(id) on delete cascade,
 unit_id uuid references public.units(id) on delete set null,
 question_type text not null check(question_type in ('mcq','numerical','short_answer')),
 prompt text not null,
 options jsonb,
 answer jsonb,
 explanation text,
 difficulty text check(difficulty in ('easy','medium','hard')),
 status text not null default 'pending' check(status in ('pending','published','rejected')),
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
create table if not exists public.practice_attempts (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 question_id uuid not null references public.practice_questions(id) on delete cascade,
 response jsonb,
 is_correct boolean,
 time_spent_seconds int,
 attempted_at timestamptz not null default now()
);
create table if not exists public.clubs (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 description text,
 category text,
 created_at timestamptz not null default now()
);
create table if not exists public.events (
 id uuid primary key default gen_random_uuid(),
 club_id uuid references public.clubs(id) on delete set null,
 title text not null,
 description text,
 starts_at timestamptz not null,
 venue text,
 status text not null default 'pending' check(status in ('pending','published','cancelled')),
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
create table if not exists public.opportunities (
 id uuid primary key default gen_random_uuid(),
 title text not null,
 opportunity_type text not null check(opportunity_type in ('internship','competition','scholarship','job','other')),
 description text,
 eligibility text,
 application_url text,
 deadline date,
 status text not null default 'pending' check(status in ('pending','published','archived')),
 created_at timestamptz not null default now()
);

-- Helper functions. SECURITY DEFINER avoids recursive profile RLS checks.
create or replace function public.current_user_role()
returns text language sql stable security definer set search_path=public
as $$ select role from public.profiles where id=auth.uid() $$;
create or replace function public.current_user_branch()
returns uuid language sql stable security definer set search_path=public
as $$ select branch_id from public.profiles where id=auth.uid() $$;

alter table public.branches enable row level security;
alter table public.profiles enable row level security;
alter table public.academic_sessions enable row level security;
alter table public.subjects enable row level security;
alter table public.units enable row level security;
alter table public.resources enable row level security;
alter table public.bookmarks enable row level security;
alter table public.study_tasks enable row level security;
alter table public.practice_questions enable row level security;
alter table public.practice_attempts enable row level security;
alter table public.clubs enable row level security;
alter table public.events enable row level security;
alter table public.opportunities enable row level security;

create policy "branches readable by authenticated" on public.branches for select to authenticated using(true);
create policy "profile read self or staff" on public.profiles for select to authenticated
 using(id=auth.uid() or public.current_user_role() in ('moderator','administrator'));
-- Deliberately no self-service UPDATE policy on profiles: allowing users to update
-- their own row would let them change role or branch_id. Add a narrowly scoped
-- SECURITY DEFINER profile-edit function for safe fields, and admin-only policies
-- for role/branch assignment in the production onboarding workflow.
create policy "sessions readable" on public.academic_sessions for select to authenticated using(true);
create policy "subjects branch scoped" on public.subjects for select to authenticated
 using(branch_id=public.current_user_branch() or public.current_user_role() in ('moderator','administrator'));
create policy "units follow subject branch" on public.units for select to authenticated using(
 exists(select 1 from public.subjects s where s.id=subject_id and
 (s.branch_id=public.current_user_branch() or public.current_user_role() in ('moderator','administrator'))));
create policy "published resources branch scoped" on public.resources for select to authenticated using(
 (status='published' and branch_id=public.current_user_branch()) or uploaded_by=auth.uid()
 or public.current_user_role() in ('moderator','administrator'));
create policy "eligible users submit resources" on public.resources for insert to authenticated
 with check(branch_id=public.current_user_branch() and uploaded_by=auth.uid());
create policy "moderators review resources" on public.resources for update to authenticated
 using(public.current_user_role() in ('moderator','administrator','faculty_contributor'))
 with check(public.current_user_role() in ('moderator','administrator','faculty_contributor'));
create policy "bookmarks own rows" on public.bookmarks for all to authenticated
 using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "tasks own rows" on public.study_tasks for all to authenticated
 using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "published questions branch scoped" on public.practice_questions for select to authenticated
 using((status='published' and branch_id=public.current_user_branch()) or created_by=auth.uid()
 or public.current_user_role() in ('moderator','administrator'));
create policy "submit questions in own branch" on public.practice_questions for insert to authenticated
 with check(branch_id=public.current_user_branch() and created_by=auth.uid());
create policy "attempts own rows" on public.practice_attempts for all to authenticated
 using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "clubs visible" on public.clubs for select to authenticated using(true);
create policy "published events visible" on public.events for select to authenticated using(status='published' or created_by=auth.uid() or public.current_user_role() in ('moderator','administrator'));
create policy "opportunities published visible" on public.opportunities for select to authenticated using(status='published' or public.current_user_role() in ('moderator','administrator'));

-- Storage bucket: create a private bucket named `campus-resources` in Supabase.
-- Storage object policies should validate first path segment = branch UUID and uploader ownership;
-- serve downloads using short-lived signed URLs, never a public bucket.
