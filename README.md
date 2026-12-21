# CampusVerse CAS — Academic Resource Portal (v20.2)

v20.2 = v20 + **Admin → Traffic & controls** + a public **Music** section (see the end of this file).

A focused study-material website for the Centre for Advanced Studies, Lucknow.
Public, no sign-up: students browse and download **syllabus, subject-wise notes, previous year papers,
question banks, practice sheets, lectures and important tips**. Only administrators upload.

## What changed in v13
- New institutional design (navy / white / gold, serif headings, top navigation bar).
- Removed: student sign-up / sign-in, community, Spotify, Instagram, campus-life and events pages.
- Public pages: Home, Syllabus, Library (subjects → notes, papers, banks…), Important tips, Notices.
- Admin console rebuilt around **subjects**: create a subject, open it, upload into it.
- Syllabus can be uploaded per branch and year (first year, second year, …) or per subject.
- Important tips are optional, text-based, and can be general or attached to a subject.
- v13.1: admin-controlled background music (Admin → Background music). (superseded by v15 setup).
- v15 (final): **run `supabase/migrations/010_final_setup.sql` once** (it replaces any separate 009/010/011 steps).
  - Downloads work without the Edge Function (View + Download buttons on every file).
  - Admin can View / Download / Delete uploads and notices; delete confirms it really happened.
  - Notices: PDFs/images can be uploaded; visitors can Preview, View and Download them.
  - Background music: a playlist of up to 10 songs that loops, with skip buttons and album cover + title shown.
  - About page (opens inside the site) reached from the footer credit "Created by Aviral Abhyuday and team".
  - Admin → Overview → **Run setup check** tells you exactly what the public site can and cannot see.

## What changed in v16
- Background music: up to **40 songs** (25 MB each).
- Admin → **Home background**: upload a picture, choose where it shows, set how faded it is, or remove it.

- Background music: up to **35 songs**, 25 MB each.

- Music player: time bar, shuffle, loop all or one, and a full-screen view with the song list. It can be dragged anywhere on screen.

- Student features: exam countdown, CGPA/attendance calculators, new this week, saved items, WhatsApp share, dark mode, study timer. Controlled in Admin → Student features.

## Admin workflow
1. **Subjects → Create a subject** (name, code, branch, year, semester).
2. Click **Open & upload** on the subject → **Upload to this subject** (notes, previous year paper, question bank,
   practice sheet, random exercise, lecture). Choose **Publish** or **Save as draft**.
3. **Syllabus → Upload syllabus** for each branch and year.
4. **Important tips → Add a tip** (optional).
5. **Notices** for short announcements.

## Setup
1. Upload this folder to the GitHub repository (replace the old files). Vercel: build `npm run build`, output `dist`.
2. In Supabase → SQL Editor run **`supabase/migrations/000_complete_setup.sql`** once (creates everything, including syllabus and tips). Then create your admin user and promote it (see the SQL comment at the end of the instructions).
3. Supabase → Authentication → Sign In / Providers → turn **off "Allow new users to sign up"**
   (the site no longer has sign-up; the admin account already exists).
4. `src/supabase-config.js` already holds the project URL and publishable key.
5. The `resource-download` Edge Function is now optional (kept only as a fallback). If you redeploy it, use `supabase functions deploy resource-download --no-verify-jwt`.
6. Run `supabase/migrations/010_final_setup.sql` once in the SQL Editor (after 000).

## Notes
- Existing uploads keep working. Old resource types are unchanged.
- Resources without a subject (uploaded before v12) are still listed under *Library → type tabs* under “Other”.
- Never put the `service_role` key in browser code.

## v20.1 — Traffic & controls
Run `supabase/migrations/011_traffic_controls.sql` once in Supabase → SQL Editor (after 000 and 010), then redeploy the site.
Admin → **Traffic & controls** gives you:
- **Emergency switches**: Downloads and file viewing, Background music, WhatsApp sharing. The Downloads switch is enforced by Supabase itself (students cannot get file links while it is off); music and WhatsApp are hidden on open pages within about a minute. You, as admin, can still open files.
- **Live usage** (refreshes every 30 s): file storage and database size from Supabase, plus estimated bandwidth, per-hour chart, biggest files, surge warnings.
- **Auto-protect** (optional): turns Downloads off by itself if too many files are opened within 10 minutes.
- **Music light mode** (on by default): songs are fetched only when a visitor starts the music, instead of on every page load.
Bandwidth is an estimate from what the site serves; Supabase's usage page is the billing truth. Notice attachments, songs and the home background sit in public storage, so those are hidden by the site when paused rather than blocked by the database.

## v20.2 — Music section
- New **Music** link in the top menu (shown only when the playlist is switched on and has songs). Nothing plays by itself.
- The Music page lists the songs ("Songs change every month. This month's top N songs."), with Play all, Stop music and a volume slider. Admin → Background music has an optional message box for this page.
- While music plays, a small player follows visitors to other pages (never on the home page before they start music). It has a × to hide it (music keeps playing), and a volume slider. They stop the music from the Music page.
- A "Now playing" note appears at the top right whenever a new song starts.


- v20.3: music player is a resizable window (drag any edge/corner; double-click the top-left corner to reset), has minimise / maximise / close buttons, sits bottom-right, comes back when the Music tab is opened, and the Now-playing popup is larger. Only `index.html` changed.
