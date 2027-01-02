-- One current post per enrollment. A new version invalidates stale edits and replies.
alter table public.enrollment
 add column post_version uuid,
 add column post_kind text,
 add column post_slots integer,
 add column post_message text,
 add column posted_at timestamptz;
create unique index enrollment_post_version on public.enrollment(post_version) where post_version is not null;

create function public.request_board() returns jsonb
language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object(
   'version',e.post_version,'studentId',e.student_id,'offeringId',o.id,
   'courseCode',c.code,'semester',o.semester,'session',o.academic_session,
   'occurrence',e.occurrence_number,'kind',e.post_kind,'slots',e.post_slots,
   'message',e.post_message,'postedAt',e.posted_at)
   order by e.posted_at desc),'[]'::jsonb)
 from public.enrollment e
 join public.course_offering o on o.id=e.offering_id
 join public.course c on c.id=o.course_id
 join public.enrollment viewer on viewer.student_id=auth.uid() and viewer.verified
  and viewer.offering_id=e.offering_id and viewer.occurrence_number=e.occurrence_number
 where e.verified and e.post_version is not null and not public.groupup_is_guest()
$$;

create function public.publish_post(offering uuid, occurrence text, kind text,
 slots integer, message text, expected uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare e public.enrollment%rowtype; v uuid:=gen_random_uuid();
begin
 if auth.uid() is null or public.groupup_is_guest() then raise exception 'Member account required'; end if;
 select * into e from public.enrollment where student_id=auth.uid() and verified
  and offering_id=offering and occurrence_number=occurrence for update;
 if not found then raise exception 'Choose a verified enrollment'; end if;
 if expected is distinct from e.post_version then raise exception 'Post changed or already exists. Refresh the board.'; end if;
 if kind is null or kind not in ('team','members') or slots is null or slots not between 1 and 20
    or (kind='team' and slots<>1) then raise exception 'Invalid request type or team size'; end if;
 if message is null or char_length(message)>400 or message !~ '[^[:space:]]' then
  raise exception 'Write a message of up to 400 characters'; end if;
 if message ~* '(@|https?://|www[.]|wa[.]me/|t[.]me/|([0-9][ .()+-]*){7})' then
  raise exception 'Leave contact details and links out of your post'; end if;
 update public.enrollment set post_version=v, post_kind=kind, post_slots=slots,
  post_message=btrim(message),posted_at=now() where id=e.id;
 return v;
end $$;

create function public.close_post(version uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
 if public.groupup_is_guest() then raise exception 'Member account required'; end if;
 update public.enrollment set post_version=null,post_kind=null,post_slots=null,post_message=null,posted_at=null
 where student_id=auth.uid() and post_version=version;
 if not found then raise exception 'Post changed or is not your own. Refresh the board.'; end if;
end $$;

create function public.reply_to_post(version uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare e public.enrollment%rowtype;
begin
 if auth.uid() is null or public.groupup_is_guest() then raise exception 'Member account required'; end if;
 select * into e from public.enrollment where post_version=version and verified for share;
 if not found then raise exception 'Post changed or closed. Refresh the board.'; end if;
 return public.send_request(e.student_id,e.offering_id,e.occurrence_number);
end $$;

revoke all on function public.request_board(), public.publish_post(uuid,text,text,integer,text,uuid),
 public.close_post(uuid), public.reply_to_post(uuid) from public,anon,authenticated;
grant execute on function public.request_board(), public.publish_post(uuid,text,text,integer,text,uuid),
 public.close_post(uuid), public.reply_to_post(uuid) to authenticated;
