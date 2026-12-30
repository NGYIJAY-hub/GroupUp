-- Administrator only. Fictional directory fixtures for the prototype.
-- These passwordless placeholders cannot sign in or respond to invitations.
-- Simulated academic verification. Re-running preserves existing fixture profiles.
begin;
create temporary table demo_directory_seed (
  id uuid, email text, name text, have text[], need text[], occurrence text
) on commit drop;
insert into demo_directory_seed
select md5('groupup-directory-v1:' || email)::uuid, email, name, have, need, occurrence
from (values
 ('groupup-seed-01@example.com','Nadia Demo',array['Python','SQL'],array['Figma'],'01'),
 ('groupup-seed-02@example.com','Arjun Demo',array['JavaScript','Git'],array['Testing'],'01'),
 ('groupup-seed-03@example.com','Mei Demo',array['Figma','UML'],array['SQL'],'01'),
 ('groupup-seed-04@example.com','Hafiz Demo',array['Testing','Java'],array['Documentation'],'01'),
 ('groupup-seed-05@example.com','Sara Demo',array['Documentation','UML'],array['Python'],'02'),
 ('groupup-seed-06@example.com','Daniel Demo',array['Java','SQL'],array['Git'],'02')
) v(email,name,have,need,occurrence);
-- Insert directory-only Auth identities without passwords or login identities.
insert into auth.users(id,instance_id,aud,role,email,raw_user_meta_data)
select id,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',email,
 jsonb_build_object('name',name) from demo_directory_seed
on conflict do nothing;
insert into public.student(id,name)
select d.id,d.name from demo_directory_seed d join auth.users u on u.id=d.id and u.email=d.email
on conflict(id) do nothing;
update public.student s set year_sem='Year 2 / Sem 1'
from demo_directory_seed d join auth.users u on u.id=d.id and u.email=d.email
where s.id=d.id and s.year_sem='';
insert into public.skill(name)
select distinct unnest(d.have || d.need) from demo_directory_seed d
on conflict(name) do nothing;
insert into public.student_skill(student_id,skill_id,skill_type)
select d.id,k.id, v.kind from demo_directory_seed d
join auth.users u on u.id=d.id and u.email=d.email
cross join lateral (values ('have',d.have),('need',d.need)) v(kind,skills)
cross join lateral unnest(v.skills) x(name)
join public.skill k on k.name=x.name
on conflict do nothing;
insert into public.enrollment(student_id,offering_id,occurrence_number,verified)
select d.id,o.id,d.occurrence,true from demo_directory_seed d
join auth.users u on u.id=d.id and u.email=d.email
cross join public.course_offering o join public.course c on c.id=o.course_id
where c.code='WIA2006' and o.academic_session='2026/2027' and o.semester='1'
on conflict(student_id,offering_id,occurrence_number) do nothing;
insert into public.verification_log(enrollment_id,source,result)
select e.id,'fictional directory fixture',true from public.enrollment e
join demo_directory_seed d on d.id=e.student_id and d.occurrence=e.occurrence_number
join auth.users u on u.id=d.id and u.email=d.email
join public.course_offering o on o.id=e.offering_id join public.course c on c.id=o.course_id
where c.code='WIA2006' and o.academic_session='2026/2027' and o.semester='1'
and not exists(select 1 from public.verification_log l where l.enrollment_id=e.id and l.source='fictional directory fixture');
commit;
