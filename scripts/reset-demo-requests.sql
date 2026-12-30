-- Optional: clear only demo invitation history before repeating integration tests.
-- Run as administrator. This permanently deletes demo requests and their dependent records.
begin;
delete from public.team_request where sender_id in
 (select id from auth.users where email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com'))
 and receiver_id in (select id from auth.users where email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com'));
commit;
