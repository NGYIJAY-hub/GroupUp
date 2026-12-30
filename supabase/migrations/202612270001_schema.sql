-- GroupUp: one course offering per invitation. All writes go through controlled RPCs.
create table public.faculty (
 id uuid primary key default gen_random_uuid(), name text not null unique
);
create table public.student (
 id uuid primary key references auth.users(id) on delete cascade,
 faculty_id uuid references public.faculty(id),
 name text not null default 'Student' check (char_length(name) between 1 and 100),
 year_sem text not null default '', photo text not null default '',
 gender text not null default '', race text not null default '',
 show_gender boolean not null default false, show_race boolean not null default false,
 phone text not null default '', contact_email text not null default '',
 share_phone boolean not null default false, share_email boolean not null default false,
 availability text not null default 'Available' check (availability in ('Available','Team full'))
);
create table public.availability (
 id uuid primary key default gen_random_uuid(), student_id uuid not null references public.student on delete cascade,
 day text not null, time_slot text not null, unique(student_id,day,time_slot)
);
create table public.skill (id uuid primary key default gen_random_uuid(), name text not null unique);
create table public.student_skill (
 student_id uuid references public.student on delete cascade, skill_id uuid references public.skill on delete cascade,
 skill_type text not null check(skill_type in ('have','need')), primary key(student_id,skill_id,skill_type)
);
create table public.course (id uuid primary key default gen_random_uuid(), code text not null unique);
create table public.course_offering (
 id uuid primary key default gen_random_uuid(), course_id uuid not null references public.course,
 academic_session text not null, semester text not null, unique(course_id,academic_session,semester)
);
create table public.enrollment (
 id uuid primary key default gen_random_uuid(), student_id uuid not null references public.student on delete cascade,
 offering_id uuid not null references public.course_offering, occurrence_number text not null,
 verified boolean not null default false, unique(student_id,offering_id,occurrence_number)
);
create table public.verification_log (
 id uuid primary key default gen_random_uuid(), enrollment_id uuid not null references public.enrollment on delete cascade,
 source text not null, result boolean not null, created_at timestamptz not null default now()
);
create table public.team_request (
 id uuid primary key default gen_random_uuid(), sender_id uuid not null references public.student on delete cascade,
 receiver_id uuid not null references public.student on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','declined')),
 created_at timestamptz not null default now(), responded_at timestamptz,
 check(sender_id <> receiver_id)
);
-- Prevent simultaneous invitations in either direction, including concurrent sends.
create unique index one_live_pair on public.team_request
 (least(sender_id,receiver_id),greatest(sender_id,receiver_id)) where status in ('pending','accepted');
create table public.request_course (
 request_id uuid primary key references public.team_request on delete cascade,
 offering_id uuid not null references public.course_offering, occurrence_number text not null
);
create table public.notification (
 id uuid primary key default gen_random_uuid(), student_id uuid not null references public.student on delete cascade,
 request_id uuid not null references public.team_request on delete cascade,
 kind text not null check(kind in ('request','accepted','declined')),
 read_at timestamptz, created_at timestamptz not null default now(), unique(request_id,kind)
);
-- No direct table access from browser roles. RLS remains enabled as defense in depth.
do $$ declare t text; begin
 foreach t in array array['faculty','student','availability','skill','student_skill','course','course_offering','enrollment','verification_log','team_request','request_course','notification'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from anon, authenticated',t);
 end loop;
end $$;
create function public.create_student() returns trigger language plpgsql security definer set search_path = '' as $$
begin
 insert into public.student(id,name) values(new.id,coalesce(nullif(left(new.raw_user_meta_data->>'name',100),''),'Student'));
 return new;
end $$;
create trigger groupup_auth_user after insert on auth.users for each row execute function public.create_student();
revoke all on function public.create_student() from public;

-- Explicit projection only. Gender/race and contact values are never included by default.
create function public.directory() returns jsonb language sql stable security definer set search_path = '' as $$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id',s.id,'name',s.name,'yearSem',s.year_sem,'photo',s.photo,'availability',s.availability,
 'gender',case when s.show_gender then s.gender else '' end,'race',case when s.show_race then s.race else '' end,
 'showGender',s.show_gender,'showRace',s.show_race,
 'skillsHave',coalesce((select jsonb_agg(k.name) from public.student_skill sk join public.skill k on k.id=sk.skill_id where sk.student_id=s.id and sk.skill_type='have'),'[]'::jsonb),
 'skillsNeed',coalesce((select jsonb_agg(k.name) from public.student_skill sk join public.skill k on k.id=sk.skill_id where sk.student_id=s.id and sk.skill_type='need'),'[]'::jsonb),
 'courses',coalesce((select jsonb_agg(jsonb_build_object('courseCode',c.code,'occurrence',e.occurrence_number,'offeringId',o.id,'verified',e.verified))
 from public.enrollment e join public.course_offering o on o.id=e.offering_id join public.course c on c.id=o.course_id where e.student_id=s.id),'[]'::jsonb)
 )),'[]'::jsonb) from public.student s where auth.uid() is not null
$$;
create function public.my_profile() returns jsonb language sql stable security definer set search_path = '' as $$
 select jsonb_build_object('phone',phone,'email',contact_email,'gender',gender,'race',race,
 'sharePhone',share_phone,'shareEmail',share_email) from public.student where id=auth.uid()
$$;
create function public.save_profile(p jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare u uuid:=auth.uid(); typ text; val text;
begin
 if u is null then raise exception 'Authentication required'; end if;
 if coalesce(char_length(trim(p->>'name')),0) not between 1 and 100 then raise exception 'Invalid name'; end if;
 update public.student set name=trim(p->>'name'),year_sem=left(coalesce(p->>'yearSem',''),80),
 photo=case when coalesce(p->>'photo','') ~ '^https://' then left(p->>'photo',1000) else '' end,
 gender=left(coalesce(p->>'gender',''),40),race=left(coalesce(p->>'race',''),60),
 show_gender=coalesce((p->>'showGender')::boolean,false),show_race=coalesce((p->>'showRace')::boolean,false),
 phone=left(coalesce(p->>'phone',''),40),contact_email=left(coalesce(p->>'email',''),254),
 share_phone=coalesce((p->>'sharePhone')::boolean,false),share_email=coalesce((p->>'shareEmail')::boolean,false),
 availability=p->>'availability' where id=u;
 if not found then raise exception 'Profile missing'; end if;
 delete from public.student_skill where student_id=u;
 foreach typ in array array['have','need'] loop
 for val in select distinct trim(x) from jsonb_array_elements_text(coalesce(p->(case when typ='have' then 'skillsHave' else 'skillsNeed' end),'[]'::jsonb)) x
 where char_length(trim(x)) between 1 and 30 limit 30 loop
 insert into public.skill(name) values(val) on conflict(name) do nothing;
 insert into public.student_skill select u,id,typ from public.skill where name=val on conflict do nothing;
 end loop;
 end loop;
end $$;
