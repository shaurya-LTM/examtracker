# PrepTrack

KIET's branch-aware ESE preparation workspace.

## Stack
- Frontend: HTML, CSS and Vanilla JavaScript
- Backend: Supabase Auth and PostgreSQL with Row Level Security
- Hosting: GitHub Pages

## Current implementation
- Screen-based workspace navigation: Dashboard, My Courses, Planner, Notes and competitive areas.
- One-time account onboarding collects KIET email, password, username, display name, enrolled branch and semester.
- Enrolled branch and semester are stored on the profile and protected by migration 004 from normal profile edits.
- Course browsing has independent branch and semester selectors; browsing another course does not change enrolled identity or leaderboard grouping.
- The course browser reads subjects, units, topics and the signed-in user's progress from Supabase.
- Topic status changes use the `set_topic_progress` RPC for cloud persistence.
- Friends, private study circles, invite codes and leaderboard scopes are implemented in `social.js`.
- The legacy `preptrack_cs_ese_v1` LocalStorage data is retained; it is not silently deleted.

## Supabase setup

Run these in order in the Supabase SQL Editor:

1. `supabase/schema.sql` (new project foundation).
2. `supabase/seed_branches.sql` (13 KIET branch IDs).
3. `supabase/migrations/002_competitive_platform.sql`.
4. `supabase/migrations/003_runtime_hotfix.sql`.
5. `supabase/migrations/004_signup_academic_profile.sql`.
6. `supabase/migrations/005_authenticated_table_grants.sql`.
7. `supabase/migrations/006_leaderboard_username_ambiguity.sql`.
8. The generated Semester I syllabus seed SQL supplied with this update.

Do not rerun the foundation schema on an existing populated project. Migrations 003 and 004 are safe to rerun. Do not expose a service-role key or database password in frontend code.

The frontend accepts the agreed KIET email format `2630btech####@kiet.edu`. Email confirmation verifies mailbox access, not current enrollment or the self-reported branch/semester.

## Syllabus scope

The generated seed is based on the 13 uploaded KIET B.Tech 2026–27 course booklets. It imports first-year Semester I courses that have unit-level syllabus detail. For slash-paired alternatives, the first-listed course is treated as Semester I. Practical-only courses without unit-level topic detail and optional language choices are not represented as topic checklists.

The seed uses upserts so subject, unit and topic UUIDs remain stable and existing `topic_progress` rows are not deleted. It does not invent syllabus entries.

## Important limitations

- Run the SQL migrations and syllabus seed before expecting the course browser to show imported subjects.
- Existing legacy local progress remains preserved, but a reviewed mapping from legacy local keys to the official Supabase topic UUIDs is still required before importing that old progress into cloud storage.
- Exam dates are not yet mapped by branch; the app shows an honest unavailable state rather than reusing another branch's datesheet.
- Rankings depend on real imported syllabus rows and real student progress. No dummy students or fabricated scores are seeded.
- This is an active implementation, not yet a production security audit or end-to-end verified release.

## Deploy

GitHub → Settings → Pages → Deploy from branch → `main` → `/ (root)`.
