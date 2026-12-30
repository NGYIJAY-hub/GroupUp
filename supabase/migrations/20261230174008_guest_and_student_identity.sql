-- Guest previews are limited to fictional fixtures. UM email ownership is
-- verified by Auth; course membership remains self-declared in this prototype.
create function public.groupup_is_guest() returns boolean
language sql stable security definer set search_path = '' as $$
 select coalesce((auth.jwt()->>'is_anonymous')::boolean,false)
   or exists(select 1 from auth.users where id=auth.uid() and is_anonymous)
$$;
create function public.groupup_um_email_verified() returns boolean
language sql stable security definer set search_path = '' as $$
 select auth.uid() is not null and not public.groupup_is_guest() and exists(
   select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null
   and lower(email) ~ '^[^@]+@siswa[.]um[.]edu[.]my$'
 )
$$;
revoke all on function public.groupup_is_guest(), public.groupup_um_email_verified()
 from public, anon, authenticated;

create function public.student_auth_status() returns jsonb
language sql stable security definer set search_path = '' as $$
 select jsonb_build_object('guest',public.groupup_is_guest(),
   'umEmailVerified',public.groupup_um_email_verified())
 where auth.uid() is not null
$$;
revoke all on function public.student_auth_status() from public, anon;
grant execute on function public.student_auth_status() to authenticated;

-- Preserve the existing member projection behind a non-callable function.
alter function public.directory() rename to member_directory;
revoke all on function public.member_directory() from public, anon, authenticated;
create function public.directory() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare result jsonb;
begin
 if auth.uid() is null then return '[]'::jsonb; end if;
 if not public.groupup_is_guest() then return public.member_directory(); end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'id',x->'id','name',case when x->>'id'=auth.uid()::text then 'Guest' else x->>'name' end,
   'yearSem',x->'yearSem','photo','','availability',x->'availability',
   'gender','','race','','showGender',false,'showRace',false,
   'skillsHave',x->'skillsHave','skillsNeed',x->'skillsNeed','courses',x->'courses'
  )),'[]'::jsonb) into result
 from jsonb_array_elements(public.member_directory()) x
 where x->>'id'=auth.uid()::text or x->>'id' in (
   select md5('groupup-directory-v1:groupup-seed-'||lpad(n::text,2,'0')||'@example.com')::uuid::text
   from generate_series(1,6) n
 );
 return result;
end $$;
revoke all on function public.directory() from public, anon;
grant execute on function public.directory() to authenticated;

create function public.verify_my_claims() returns void
language plpgsql security definer set search_path = '' as $$
begin
 if not public.groupup_um_email_verified() then return; end if;
 with approved as (
   update public.enrollment set verified=true
   where student_id=auth.uid() and not verified returning id
 )
 insert into public.verification_log(enrollment_id,source,result)
 select id,'confirmed UM email; course self-declared',true from approved;
end $$;
revoke all on function public.verify_my_claims() from public, anon;
grant execute on function public.verify_my_claims() to authenticated;

create or replace function public.claim_enrollment(offering uuid, occurrence text) returns void
language plpgsql security definer set search_path = '' as $$
begin
 if auth.uid() is null or public.groupup_is_guest() then raise exception 'Member account required'; end if;
 if occurrence is null or occurrence !~ '^[A-Z0-9]{1,4}$' then raise exception 'Invalid occurrence'; end if;
 if not exists(select 1 from public.course_offering where id=offering) then raise exception 'Unknown offering'; end if;
 insert into public.enrollment(student_id,offering_id,occurrence_number,verified)
 values(auth.uid(),offering,occurrence,false) on conflict(student_id,offering_id,occurrence_number) do nothing;
 perform public.verify_my_claims();
end $$;
