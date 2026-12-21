-- CampusVerse CAS v2: public library + admin-controlled publishing + private communities.
create extension if not exists pgcrypto;

create table if not exists public.branches (
 id uuid primary key default gen_random_uuid(), code text unique not null, name text not null
);
insert into public.branches(code,name) values
('CSE','Computer Science & Engineering'),
('CSE-AIML','CSE — Artificial Intelligence & Machine Learning'),
('MME','Mechanical & Mechatronics Engineering'),
('EE-VLSI','Electronics Engineering, VLSI & Technology')
on conflict(code) do nothing;

create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null,
 display_name text,
 branch_id uuid not null references public.branches(id),
 year_of_study int not null check(year_of_study between 1 and 4),
 role text not null default 'student' check(role in ('student','moderator','administrator')),
 created_at timestamptz not null default now()
);
create table if not exists public.subjects (
 id uuid primary key default gen_random_uuid(),
 branch_id uuid not null references public.branches(id) on delete cascade,
 year_of_study int not null check(year_of_study between 1 and 4),
 semester int not null check(semester between 1 and 8),
 code text, name text not null, unique(branch_id,year_of_study,semester,code)
);
create table if not exists public.units (
 id uuid primary key default gen_random_uuid(),
 subject_id uuid not null references public.subjects(id) on delete cascade,
 unit_number int not null, title text not null, unique(subject_id,unit_number)
);
create table if not exists public.resources (
 id uuid primary key default gen_random_uuid(),
 branch_id uuid not null references public.branches(id),
 subject_id uuid references public.subjects(id) on delete set null,
 unit_id uuid references public.units(id) on delete set null,
 title text not null,
 resource_type text not null check(resource_type in ('notes','pyq','random_exercise','question_bank','practice_sheet','lecture')),
 storage_path text, external_url text, description text,
 year_of_study int check(year_of_study between 1 and 4),
 semester int check(semester between 1 and 8),
 status text not null default 'draft' check(status in ('draft','published','archived')),
 uploaded_by uuid references auth.users(id),
 published_by uuid references auth.users(id),
 created_at timestamptz not null default now(), published_at timestamptz
);
create table if not exists public.community_posts (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references public.profiles(id),
 branch_id uuid not null references public.branches(id),
 title text not null, body text not null,
 created_at timestamptz not null default now(), edited_at timestamptz,
 status text not null default 'visible' check(status in ('visible','hidden','removed'))
);
create table if not exists public.community_comments (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references public.community_posts(id) on delete cascade,
 author_id uuid not null references public.profiles(id),
 body text not null,
 created_at timestamptz not null default now(), edited_at timestamptz,
 status text not null default 'visible' check(status in ('visible','hidden','removed'))
);
create table if not exists public.community_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references public.profiles(id),
 post_id uuid references public.community_posts(id) on delete cascade,
 comment_id uuid references public.community_comments(id) on delete cascade,
 reason text not null, details text,
 status text not null default 'open' check(status in ('open','reviewing','resolved','dismissed')),
 created_at timestamptz not null default now()
);
create table if not exists public.audit_log (
 id bigint generated always as identity primary key,
 actor_id uuid references auth.users(id),
 action text not null, entity_type text not null, entity_id uuid,
 metadata jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);

create or replace function public.current_role()
returns text language sql stable security definer set search_path=public
as $$ select role from public.profiles where id=auth.uid() $$;
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path=public
as $$ select coalesce(public.current_role()='administrator',false) $$;
create or replace function public.is_moderator()
returns boolean language sql stable security definer set search_path=public
as $$ select coalesce(public.current_role() in ('moderator','administrator'),false) $$;

-- Prevent ordinary users from changing their own branch, year, name or role.
alter table public.branches enable row level security;
alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.units enable row level security;
alter table public.resources enable row level security;
alter table public.community_posts enable row level security;
alter table public.community_comments enable row level security;
alter table public.community_reports enable row level security;
alter table public.audit_log enable row level security;

create policy "branch directory public" on public.branches for select to anon,authenticated using(true);
create policy "profile self read" on public.profiles for select to authenticated using(id=auth.uid() or public.is_moderator());
create policy "admin manages profiles" on public.profiles for all to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "public subject directory" on public.subjects for select to anon,authenticated using(true);
create policy "public unit directory" on public.units for select to anon,authenticated using(true);

-- Remove permissive v1 resource policies before applying the strict v2 model.
drop policy if exists "published resources branch scoped" on public.resources;
drop policy if exists "eligible users submit resources" on public.resources;
drop policy if exists "moderators review resources" on public.resources;

-- Published resources are publicly readable without login, across all branches.
create policy "public can read published resources" on public.resources
 for select to anon,authenticated using(status='published');
-- Only administrator accounts may insert, edit, publish, archive or delete resources.
create policy "administrators manage resources" on public.resources
 for all to authenticated using(public.is_admin()) with check(public.is_admin());

-- Community data is intentionally not granted to anon. All community operations require auth.
create policy "members read visible posts" on public.community_posts for select to authenticated
 using(status='visible' or public.is_moderator() or author_id=auth.uid());
create policy "members create own posts" on public.community_posts for insert to authenticated
 with check(author_id=auth.uid() and exists(select 1 from public.profiles p where p.id=auth.uid() and p.branch_id=branch_id));
create policy "authors edit own posts" on public.community_posts for update to authenticated
 using(author_id=auth.uid() or public.is_moderator())
 with check(author_id=auth.uid() or public.is_moderator());
create policy "members read visible comments" on public.community_comments for select to authenticated
 using(status='visible' or public.is_moderator() or author_id=auth.uid());
create policy "members create own comments" on public.community_comments for insert to authenticated
 with check(author_id=auth.uid() and exists(select 1 from public.community_posts p where p.id=post_id and p.status='visible'));
create policy "authors and moderators edit comments" on public.community_comments for update to authenticated
 using(author_id=auth.uid() or public.is_moderator())
 with check(author_id=auth.uid() or public.is_moderator());
create policy "members submit reports" on public.community_reports for insert to authenticated
 with check(reporter_id=auth.uid());
create policy "reporter or moderator reads reports" on public.community_reports for select to authenticated
 using(reporter_id=auth.uid() or public.is_moderator());
create policy "moderators manage reports" on public.community_reports for update to authenticated
 using(public.is_moderator()) with check(public.is_moderator());
create policy "admins read audit log" on public.audit_log for select to authenticated using(public.is_admin());

-- IMPORTANT DEPLOYMENT NOTES:
-- 1) Create a PRIVATE Storage bucket `campus-resources`.
-- 2) Storage upload/update/delete policies must require public.is_admin().
-- 3) Public download policy should allow only objects whose linked resource row is published.
-- 4) Never expose the Supabase service-role key in the browser.
-- 5) Provision the first administrator out-of-band; never let users self-select their role.
-- 6) Profile creation/branch assignment must be performed by trusted onboarding/admin workflow.
-- 7) Add database triggers or trusted server functions to write immutable audit events for
--    resource uploads/publications, profile changes, and community moderation actions.
-- 8) Public library must only query status='published'; communities must query after auth.
