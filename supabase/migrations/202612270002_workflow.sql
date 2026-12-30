create function public.send_request(target uuid, offering uuid, occurrence text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); r uuid;
begin
 if u is null or target=u then raise exception 'Cannot invite yourself or send without a session'; end if;
 if not exists(select 1 from public.enrollment a join public.enrollment b
 on a.offering_id=b.offering_id and a.occurrence_number=b.occurrence_number
 where a.student_id=u and b.student_id=target and a.verified and b.verified
 and a.offering_id=offering and a.occurrence_number=occurrence) then
 raise exception 'Both students need verified enrollment in the same offering and occurrence'; end if;
 insert into public.team_request(sender_id,receiver_id) values(u,target) returning id into r;
 insert into public.request_course values(r,offering,occurrence);
 insert into public.notification(student_id,request_id,kind) values(target,r,'request');
 return r;
end $$;
create function public.respond_request(request uuid, accept boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); r public.team_request%rowtype; new_status text;
begin
 select * into r from public.team_request where id=request for update;
 if not found or u is null or r.receiver_id<>u then raise exception 'Only the receiver can respond'; end if;
 if r.status<>'pending' then raise exception 'Request already answered'; end if;
 if accept is null then raise exception 'Decision required'; end if;
 if accept and not exists(select 1 from public.request_course c
 join public.enrollment a on a.offering_id=c.offering_id and a.occurrence_number=c.occurrence_number
 join public.enrollment b on b.offering_id=c.offering_id and b.occurrence_number=c.occurrence_number
 where c.request_id=request and a.student_id=r.sender_id and b.student_id=r.receiver_id and a.verified and b.verified)
 then raise exception 'Enrollment is no longer verified'; end if;
 new_status:=case when accept then 'accepted' else 'declined' end;
 update public.team_request set status=new_status,responded_at=now() where id=request;
 update public.notification set read_at=coalesce(read_at,now()) where request_id=request and student_id=u;
 insert into public.notification(student_id,request_id,kind) values(r.sender_id,request,new_status);
end $$;
create function public.request_history() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'fromId',r.sender_id,'toId',r.receiver_id,
 'status',r.status,'createdAt',r.created_at,'courses',jsonb_build_array(jsonb_build_object(
 'courseCode',c.code,'occurrence',rc.occurrence_number))) order by r.created_at desc),'[]'::jsonb)
 from public.team_request r join public.request_course rc on rc.request_id=r.id
 join public.course_offering o on o.id=rc.offering_id join public.course c on c.id=o.course_id
 where auth.uid() in (r.sender_id,r.receiver_id)
$$;
create function public.my_notifications() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',n.id,'requestId',n.request_id,'type',n.kind,
 'fromId',case when r.sender_id=n.student_id then r.receiver_id else r.sender_id end,'read',n.read_at is not null)
 order by n.created_at desc),'[]'::jsonb)
 from public.notification n join public.team_request r on r.id=n.request_id where n.student_id=auth.uid()
$$;
create function public.read_notification(notification_id uuid) returns void language sql security definer set search_path = '' as $$
 update public.notification set read_at=coalesce(read_at,now()) where id=notification_id and student_id=auth.uid()
$$;
create function public.shared_contact(target uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u uuid:=auth.uid(); result jsonb;
begin
 if u is null or not exists(select 1 from public.team_request where status='accepted'
 and ((sender_id=u and receiver_id=target) or (receiver_id=u and sender_id=target))) then
 raise exception 'Accepted request required'; end if;
 select jsonb_strip_nulls(jsonb_build_object('phone',case when share_phone then nullif(phone,'') end,
 'email',case when share_email then nullif(contact_email,'') end)) into result from public.student where id=target;
 return coalesce(result,'{}'::jsonb);
end $$;
-- PostgreSQL grants EXECUTE to PUBLIC by default. Remove it for every exposed RPC.
do $$ declare f text; begin
 foreach f in array array['directory()','my_profile()','save_profile(jsonb)','send_request(uuid,uuid,text)',
 'respond_request(uuid,boolean)','request_history()','my_notifications()','read_notification(uuid)','shared_contact(uuid)'] loop
 execute 'revoke all on function public.'||f||' from public, anon, authenticated';
 execute 'grant execute on function public.'||f||' to authenticated';
 end loop;
end $$;
