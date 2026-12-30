create or replace function public.directory() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id',s.id,'name',s.name,'yearSem',s.year_sem,'photo',s.photo,'availability',s.availability,
 'gender',case when s.show_gender then s.gender else '' end,'race',case when s.show_race then s.race else '' end,
 'showGender',s.show_gender,'showRace',s.show_race,
 'skillsHave',coalesce((select jsonb_agg(k.name) from public.student_skill sk join public.skill k on k.id=sk.skill_id where sk.student_id=s.id and sk.skill_type='have'),'[]'::jsonb),
 'skillsNeed',coalesce((select jsonb_agg(k.name) from public.student_skill sk join public.skill k on k.id=sk.skill_id where sk.student_id=s.id and sk.skill_type='need'),'[]'::jsonb),
 'courses',coalesce((select jsonb_agg(jsonb_build_object('courseCode',c.code,'occurrence',e.occurrence_number,'offeringId',o.id,'verified',e.verified))
 from public.enrollment e join public.course_offering o on o.id=e.offering_id join public.course c on c.id=o.course_id where e.student_id=s.id),'[]'::jsonb)
 )),'[]'::jsonb) from public.student s where auth.uid() is not null and (s.id=auth.uid() or exists(select 1 from public.enrollment e where e.student_id=s.id and e.verified))
$$;
