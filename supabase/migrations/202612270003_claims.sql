-- Students may submit enrollment claims. Only administrators can verify them.
create function public.claim_enrollment(offering uuid, occurrence text) returns void
language plpgsql security definer set search_path = '' as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if occurrence is null or occurrence !~ '^[A-Z0-9]{1,4}$' then raise exception 'Invalid occurrence'; end if;
 if not exists(select 1 from public.course_offering where id=offering) then raise exception 'Unknown offering'; end if;
 insert into public.enrollment(student_id,offering_id,occurrence_number,verified)
 values(auth.uid(),offering,occurrence,false) on conflict(student_id,offering_id,occurrence_number) do nothing;
end $$;
create function public.withdraw_claim(offering uuid, occurrence text) returns void
language sql security definer set search_path = '' as $$
 delete from public.enrollment where student_id=auth.uid() and offering_id=offering
 and occurrence_number=occurrence and not verified
$$;
create function public.offering_catalog() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object('offeringId',o.id,'courseCode',c.code,
 'session',o.academic_session,'semester',o.semester)),'[]'::jsonb)
 from public.course_offering o join public.course c on c.id=o.course_id where auth.uid() is not null
$$;
alter table public.notification add column dismissed_at timestamptz;
create function public.dismiss_notification(notification_id uuid) returns void
language sql security definer set search_path = '' as $$
 update public.notification set dismissed_at=now(),read_at=coalesce(read_at,now())
 where id=notification_id and student_id=auth.uid()
 and not (kind='request' and exists(select 1 from public.team_request r where r.id=notification.request_id and r.status='pending'))
$$;
create or replace function public.my_notifications() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',n.id,'requestId',n.request_id,'type',n.kind,
 'fromId',case when r.sender_id=n.student_id then r.receiver_id else r.sender_id end,'read',n.read_at is not null)
 order by n.created_at desc),'[]'::jsonb)
 from public.notification n join public.team_request r on r.id=n.request_id
 where n.student_id=auth.uid() and n.dismissed_at is null
$$;
do $$ declare f text; begin
 foreach f in array array['claim_enrollment(uuid,text)','withdraw_claim(uuid,text)','offering_catalog()','dismiss_notification(uuid)'] loop
 execute 'revoke all on function public.'||f||' from public, anon, authenticated';
 execute 'grant execute on function public.'||f||' to authenticated';
 end loop;
end $$;
