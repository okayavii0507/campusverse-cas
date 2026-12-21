-- CampusVerse CAS — 006: announcement media attachments
-- Apply once in Supabase SQL Editor. Does not alter the private campus-resources bucket.

ALTER TABLE public.announcements
  ADD COLUMN IF NOT EXISTS attachment_path text;

GRANT SELECT ON TABLE public.announcements TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.announcements TO authenticated;

-- A dedicated public-read bucket for notices only. The academic resources bucket
-- remains private and is not modified by this migration.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'campus-announcements',
  'campus-announcements',
  true,
  15728640,
  ARRAY['image/jpeg','image/png','image/webp','application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 15728640,
  allowed_mime_types = ARRAY['image/jpeg','image/png','image/webp','application/pdf'];

DROP POLICY IF EXISTS "public can view announcement attachments" ON storage.objects;
CREATE POLICY "public can view announcement attachments"
  ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'campus-announcements');

DROP POLICY IF EXISTS "admins upload announcement attachments" ON storage.objects;
CREATE POLICY "admins upload announcement attachments"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'campus-announcements' AND public.is_admin());

DROP POLICY IF EXISTS "admins update announcement attachments" ON storage.objects;
CREATE POLICY "admins update announcement attachments"
  ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'campus-announcements' AND public.is_admin())
  WITH CHECK (bucket_id = 'campus-announcements' AND public.is_admin());

DROP POLICY IF EXISTS "admins delete announcement attachments" ON storage.objects;
CREATE POLICY "admins delete announcement attachments"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'campus-announcements' AND public.is_admin());
