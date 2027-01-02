import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

test('guest isolation and confirmed UM email claim approval', async () => {
 const db=new PGlite();
 try {
  await db.exec(`
   create role anon; create role authenticated;
   create schema auth;
   create table auth.users(id uuid primary key, instance_id uuid, aud text, role text,
    email text unique, email_confirmed_at timestamptz, is_anonymous boolean default false,
    raw_user_meta_data jsonb default '{}');
   create function auth.jwt() returns jsonb language sql stable as
    $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
   create function auth.uid() returns uuid language sql stable as
    $$ select nullif(auth.jwt()->>'sub','')::uuid $$;
   grant usage on schema auth to authenticated,anon;
  `);
  const dir=new URL('../supabase/migrations/',import.meta.url);
  for(const f of fs.readdirSync(dir).filter(f=>f.endsWith('.sql')).sort())
   await db.exec(fs.readFileSync(new URL(f,dir),'utf8'));
  await db.exec(`
   insert into auth.users(id,email,email_confirmed_at,is_anonymous) values
   ('00000000-0000-0000-0000-000000000001','student@siswa.um.edu.my',now(),false),
   ('00000000-0000-0000-0000-000000000002','other@example.com',now(),false),
   ('00000000-0000-0000-0000-000000000003',null,null,true),
   ('00000000-0000-0000-0000-000000000004','unconfirmed@siswa.um.edu.my',null,false);
   insert into public.course(code) values('WIA2006');
   insert into public.course_offering(id,course_id,academic_session,semester)
   select '00000000-0000-0000-0000-000000000010',id,'2026/2027','1' from public.course;
   update public.student set name='Private member',phone='private' where id='00000000-0000-0000-0000-000000000002';
   insert into public.enrollment(student_id,offering_id,occurrence_number,verified)
   values('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000010','02',true);
  `);
  await db.exec(fs.readFileSync(new URL('../scripts/seed-directory.sql',import.meta.url),'utf8'));
  await db.exec('set role authenticated');
  const as=async(n,guest=false)=>db.query("select set_config('request.jwt.claims',$1,false)",
   [JSON.stringify({sub:'00000000-0000-0000-0000-00000000000'+n,is_anonymous:guest})]);
  const val=async(sql)=> (await db.query(sql)).rows[0].v;
  const claim="select public.claim_enrollment('00000000-0000-0000-0000-000000000010','01')";
  await as(1);
  assert.equal((await val('select public.student_auth_status() v')).umEmailVerified,true);
  await db.exec(claim);
  await as(2);
  assert.equal((await val('select public.student_auth_status() v')).umEmailVerified,false);
  await db.exec(claim);
  await as(4);
  assert.equal((await val('select public.student_auth_status() v')).umEmailVerified,false);
  await db.exec(claim);
  await as(3,true);
  assert.equal((await val('select public.student_auth_status() v')).guest,true);
  await assert.rejects(()=>db.exec(claim),/Member account required/);
  await assert.rejects(()=>db.exec('select public.member_directory()'),/permission denied/);
  const directory=await val('select public.directory() v');
  assert.equal(directory.length,7);
  assert.ok(!JSON.stringify(directory).includes('Private member'));
  assert.ok(directory.every(s=>!('phone' in s)&&!('email' in s)&&!s.showGender&&!s.showRace));
  await db.exec('reset role');
  const rows=(await db.query("select student_id::text,verified from public.enrollment where occurrence_number='01' and student_id in ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000004')")).rows;
  assert.equal(rows.find(r=>r.student_id.endsWith('1')).verified,true);
  assert.equal(rows.find(r=>r.student_id.endsWith('2')).verified,false);
  assert.equal(rows.find(r=>r.student_id.endsWith('4')).verified,false);
  await db.exec("update public.enrollment set verified=true where student_id='00000000-0000-0000-0000-000000000004';set role authenticated");
  const board=()=>val("select public.request_board() v");
  const post="select public.publish_post('00000000-0000-0000-0000-000000000010','01','team',1,'I can build the UI',null) v";
  await as(3,true);
  await assert.rejects(()=>db.exec(post),/Member account/);
  await as(2);
  await assert.rejects(()=>db.exec(post),/verified/i);
  await as(1);
  await assert.rejects(()=>db.exec(post.replace('I can build the UI','  ')),/message/i);
  await assert.rejects(()=>db.exec(post.replace('I can build the UI','call me at 012-3456789')),/contact/i);
  const first=await val(post);
  await assert.rejects(()=>db.exec(post),/already|changed/i);
  const edit=post.replace('I can build the UI','I can test').replace('null',"'"+first+"'");
  const version=await val(edit);
  await assert.rejects(()=>db.exec(edit),/changed/i);
  assert.equal((await board()).length,1);
  await as(2);
  assert.deepEqual(await board(),[]);
  await as(3,true);
  assert.deepEqual(await board(),[]);
  await as(4);
  const [entry]=await board();
  assert.equal(entry.message,'I can test');
  assert.equal(entry.occurrence,'01');
  assert.ok(!('phone' in entry||'email' in entry));
  const close="select public.close_post('"+version+"')";
  await assert.rejects(()=>db.exec(close),/own|changed/i);
  await assert.rejects(()=>db.exec(edit.replace(first,version)),/changed/i);
  await assert.rejects(()=>db.exec("select post_message from public.enrollment"),/permission denied/i);
  const reply="select public.reply_to_post('"+version+"')";
  await db.exec(reply);
  assert.equal((await val('select public.request_history() v')).length,1);
  await as(1);
  assert.equal((await val('select public.my_notifications() v')).length,1);
  await db.exec(close);
  await as(4);
  assert.deepEqual(await board(),[]);
  await assert.rejects(()=>db.exec(reply),/changed/i);
 } finally { await db.close(); }
});
