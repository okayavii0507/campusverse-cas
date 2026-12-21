-- CampusVerse CAS — 005: Allow verified administrators to delete published notes.
-- The existing "administrators manage resources" RLS policy already limits
-- resource-row deletion to public.is_admin(). The existing Storage DELETE policy
-- limits file deletion to administrators in the campus-resources bucket.
-- This grant supplies the SQL privilege required for that RLS-protected action.
GRANT DELETE ON TABLE public.resources TO authenticated;
