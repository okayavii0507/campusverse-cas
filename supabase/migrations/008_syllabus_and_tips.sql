-- CampusVerse CAS — 008: syllabus and important tips
-- Run ONCE in the Supabase SQL Editor.
-- Allows two new resource types ('syllabus' and 'tips') in public.resources.
-- Nothing else changes: existing rows, RLS policies and storage buckets are untouched.
-- A syllabus can belong to a whole branch/year (subject_id is null) or to one subject.
-- A tip stores its text in the existing "description" column and needs no file.

DO $$
DECLARE c record;
BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'public.resources'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%resource_type%'
  LOOP
    EXECUTE format('ALTER TABLE public.resources DROP CONSTRAINT %I', c.conname);
  END LOOP;
END $$;

ALTER TABLE public.resources
  ADD CONSTRAINT resources_resource_type_check
  CHECK (resource_type IN (
    'notes','pyq','random_exercise','question_bank','practice_sheet','lecture',
    'syllabus','tips'
  ));

-- Public reads of announcements and subjects are already granted by 006 and 007.
-- Make sure the public site can read the branch list too (safe to re-run).
GRANT SELECT ON TABLE public.branches TO anon, authenticated;
DROP POLICY IF EXISTS "branch directory public" ON public.branches;
CREATE POLICY "branch directory public" ON public.branches
  FOR SELECT TO anon, authenticated USING (true);
