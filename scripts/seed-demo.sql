-- Run as project administrator after creating the three Auth users.
-- Re-running preserves existing profiles and requests.
begin;
do $$ begin
 if (select count(*) from auth.users where email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com'))<>3
 then raise exception 'Create all three demo Auth users first'; end if;
end $$;
-- Also support demo users created before the profile trigger was installed.
insert into public.student(id,name)
 select id,case email when 'a@groupup.example.com' then 'Alya Demo'
 when 'b@groupup.example.com' then 'Bima Demo' else 'Chia Demo' end
 from auth.users where email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com')
 on conflict(id) do nothing;
insert into public.faculty(name) values('FCSIT') on conflict do nothing;
update public.student s set faculty_id=f.id,
 name=case u.email when 'a@groupup.example.com' then 'Alya Demo'
 when 'b@groupup.example.com' then 'Bima Demo' else 'Chia Demo' end
 from public.faculty f,auth.users u
 where s.id=u.id and f.name='FCSIT' and u.email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com');
insert into public.course(code) values('WIA2006') on conflict do nothing;
insert into public.course_offering(course_id,academic_session,semester)
 select id,'2026/2027','1' from public.course where code='WIA2006' on conflict do nothing;
insert into public.enrollment(student_id,offering_id,occurrence_number,verified)
 select u.id,o.id,case when u.email='c@groupup.example.com' then '02' else '01' end,true
 from auth.users u cross join public.course_offering o join public.course c on c.id=o.course_id
 where c.code='WIA2006' and o.academic_session='2026/2027' and o.semester='1'
 and u.email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com')
 on conflict(student_id,offering_id,occurrence_number) do update set verified=true;
insert into public.verification_log(enrollment_id,source,result)
 select e.id,'admin simulated academic verification',true from public.enrollment e join auth.users u on u.id=e.student_id
 where u.email in ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com')
 and e.offering_id in (select o.id from public.course_offering o join public.course c on c.id=o.course_id
 where c.code='WIA2006' and o.academic_session='2026/2027' and o.semester='1')
 and not exists(select 1 from public.verification_log v where v.enrollment_id=e.id and v.source='admin simulated academic verification');
commit;
-- Populate fictional contact values without exposing them in directory responses.
update public.student s set contact_email=u.email, share_email=true,
 year_sem='Year 2 / Sem 1'
 from auth.users u where s.id=u.id and u.email in
 ('a@groupup.example.com','b@groupup.example.com','c@groupup.example.com')
 and s.contact_email='';
