-- Administrator only. Remove the old suffix from the named fictional fixtures.
update public.student s
set name = regexp_replace(s.name, ' Demo$', '')
from auth.users u
where s.id = u.id
  and u.email in (
    'a@groupup.example.com','b@groupup.example.com','c@groupup.example.com',
    'groupup-seed-01@example.com','groupup-seed-02@example.com',
    'groupup-seed-03@example.com','groupup-seed-04@example.com',
    'groupup-seed-05@example.com','groupup-seed-06@example.com'
  )
  and s.name in ('Alya Demo','Bima Demo','Chia Demo','Nadia Demo','Arjun Demo',
                 'Mei Demo','Hafiz Demo','Sara Demo','Daniel Demo');
