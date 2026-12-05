# PrepTrack

KIET first-year ESE preparation tracker.

## Stack
- Frontend: HTML, CSS and Vanilla JavaScript
- Hosting: GitHub Pages
- Backend target: Supabase Auth, PostgreSQL and Row Level Security

## Current implementation
- Dashboard refresh with dark glass UI, responsive layout, semester selector, course checklist, progress metrics, calendar, activity log and weekly rhythm.
- Local image/video background selection and JSON export.
- Local-first progress storage retaining the legacy `preptrack_cs_ese_v1` storage key.
- Initial Supabase schema and RLS policies in `supabase/schema.sql`.

## Setup still required
1. Create a Supabase project.
2. Review and run `supabase/schema.sql` in the SQL Editor.
3. Configure email confirmation and redirect URLs.
4. Verify the student email pattern against current KIET-issued addresses before enabling registration. Mailbox verification alone does not prove enrollment, branch or year.
5. Add only the Supabase project URL and public anon/publishable key to frontend configuration. Never expose the service-role key.
6. Seed syllabus data from each official branch booklet and test RLS using two accounts.

## Syllabus scope
First-year Semester I only. Branch-specific course combinations must be checked against the matching 2026–27 course booklet. Where an official course entry presents alternatives, the first-listed course is selected for Semester I as requested. Detailed unit/topic lists and exam date mappings must be verified against the source booklet and official datesheet before treating them as authoritative.

## Deploy
GitHub → Settings → Pages → Deploy from branch → `main` → `/ (root)`.

## Not yet live
Cloud sync, authentication, friends, study circles and leaderboards require a configured Supabase project, seed data, and end-to-end security tests. The schema is a starter, not a security audit or proof of production readiness.


## Competitive platform implementation

The competitive workspace UI is in `social.js` and is loaded by `index.html`.
It includes username discovery, friend requests, private circles, invite-code
join/rotation, circle rosters, four leaderboard scopes, and profile visibility.

### Required database migration

After the existing `supabase/schema.sql` and branch seed have run, execute:

`supabase/migrations/002_competitive_platform.sql`

This migration adds the authenticated RPCs used by the competitive UI and
enforces the agreed KIET email *format*. Email confirmation must still be
enabled in Supabase Auth. The email format is not proof of current enrollment
or branch; branch and semester remain self-reported until an official roster
or college identity integration exists.

### Important current limitations

- The competitive UI and database RPC migration are committed, but the SQL
  migration must be run in your Supabase project before those actions work.
- The current dashboard still contains a hardcoded CS-oriented syllabus. The
  branch selector and full first-year Semester I subject/unit/topic imports
  must be completed from the official 2026–27 booklets before multi-branch
  progress percentages or rankings are meaningful.
- Topic-level progress is still stored in the legacy browser tracker. The new
  `set_topic_progress` RPC is the secure cloud write path, but the frontend
  still needs the syllabus-ID mapping and initial migration/sync workflow.
  Until the official syllabus rows are imported, do not treat cloud topic sync
  or leaderboards as production-ready.
- No fake students or sample leaderboard scores are seeded.
- The old `preptrack_cs_ese_v1` LocalStorage key is preserved.
