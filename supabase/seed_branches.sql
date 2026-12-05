-- Seed the 13 first-year programmes represented by the supplied KIET 2026-27 booklets.
-- IDs intentionally match the branch selector values in index.html.
insert into public.branches(id,name) values
('AMIA','Applied Mathematics and Intelligent Automation'),
('CS','Computer Science'),
('CSE','Computer Science and Engineering'),
('CSE-AI-AIML','Computer Science and Engineering (AI/AIML)'),
('CSE-CS','Computer Science and Engineering (Cyber Security)'),
('CSE-DS','Computer Science and Engineering (Data Science)'),
('CSIT','Computer Science and Information Technology'),
('ECE','Electronics and Communication Engineering'),
('ECE-VLSI','Electronics and Communication Engineering (VLSI)'),
('EEE','Electrical and Electronics Engineering'),
('ELCE','Electronics and Computer Engineering'),
('IT','Information Technology'),
('ME','Mechanical Engineering')
on conflict(id) do update set name=excluded.name;
