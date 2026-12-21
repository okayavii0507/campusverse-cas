-- CampusVerse CAS: enable administrator-managed subject catalogue.
-- Public users may read subjects so published resources can be grouped by subject.
-- Only verified administrators may create, edit, or delete subjects.

GRANT SELECT ON TABLE public.subjects TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.subjects TO authenticated;

DROP POLICY IF EXISTS "administrators manage subjects" ON public.subjects;
CREATE POLICY "administrators manage subjects"
ON public.subjects
FOR ALL
TO authenticated
USING (public.is_admin())
WITH CHECK (public.is_admin());

-- Keep the public subject directory readable without exposing write access.
DROP POLICY IF EXISTS "public subject directory" ON public.subjects;
CREATE POLICY "public subject directory"
ON public.subjects
FOR SELECT
TO anon, authenticated
USING (true);
