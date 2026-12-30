import assert from 'node:assert/strict';
const url=process.env.SUPABASE_URL?.replace(/\/$/,'');
const key=process.env.SUPABASE_ANON_KEY;
const password=process.env.DEMO_PASSWORD;
if(!url||!key||!password){console.error('Set SUPABASE_URL, SUPABASE_ANON_KEY and DEMO_PASSWORD.');process.exit(1)}
async function call(path,token,body,method='POST'){
 const r=await fetch(url+path,{method,headers:{apikey:key,'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},...(body===undefined?{}:{body:JSON.stringify(body)})});
 const raw=await r.text();let data;try{data=raw?JSON.parse(raw):null}catch{data=raw}
 return {ok:r.ok,status:r.status,data};
}
async function login(letter){
 const r=await call('/auth/v1/token?grant_type=password',null,{email:letter+'@groupup.example.com',password});
 assert.ok(r.ok,'Login failed for '+letter+': '+JSON.stringify(r.data));return {token:r.data.access_token,id:r.data.user.id};
}
const rpc=(s,n,p={})=>call('/rest/v1/rpc/'+n,s.token,p);
async function good(s,n,p={}){const r=await rpc(s,n,p);assert.ok(r.ok,n+': '+JSON.stringify(r.data));return r.data}
async function denied(s,n,p){const r=await rpc(s,n,p);assert.ok(!r.ok,n+' unexpectedly succeeded')}
const a=await login('a'),b=await login('b'),c=await login('c');
const directory=await good(a,'directory');
for(const s of directory)for(const k of ['phone','email','contact_email','sharePhone','shareEmail'])assert.ok(!(k in s),'Directory leaked '+k);
const me=directory.find(x=>x.id===a.id),bp=directory.find(x=>x.id===b.id),cp=directory.find(x=>x.id===c.id);
assert.ok(me&&bp&&cp,'Seed demo first');
const bc=bp.courses.find(x=>x.courseCode==='WIA2006'&&x.occurrence==='01'&&x.verified);
const cc=cp.courses.find(x=>x.courseCode==='WIA2006'&&x.occurrence==='02'&&x.verified);
assert.ok(bc&&cc,'Seed verified enrollments first');
const original=await good(a,'my_profile');
const profile={...me,...original};
try{
 await good(a,'save_profile',{p:{...profile,name:'Alya Persistence Test'}});
 const again=await login('a');
 assert.equal((await good(again,'directory')).find(x=>x.id===a.id).name,'Alya Persistence Test');
 console.log('PASS profile persistence across fresh login');
}finally{await good(a,'save_profile',{p:profile})}
await denied(a,'send_request',{target:a.id,offering:bc.offeringId,occurrence:'01'});
await denied(a,'send_request',{target:c.id,offering:cc.offeringId,occurrence:'02'});
await denied(a,'send_request',{target:c.id,offering:bc.offeringId,occurrence:'01'});
await denied(c,'shared_contact',{target:a.id});
await denied(c,'shared_contact',{target:b.id});
for(const s of [a,b,c]){
 const direct=await call('/rest/v1/student?select=*',s.token,undefined,'GET');
 assert.ok(!direct.ok,'Direct student access unexpectedly allowed');
 const verify=await call('/rest/v1/enrollment?verified=eq.false',s.token,{verified:true},'PATCH');
 assert.ok(!verify.ok,'Direct enrollment update unexpectedly allowed');
}
console.log('PASS self, occurrence, private API and verification restrictions');
const params={target:b.id,offering:bc.offeringId,occurrence:'01'};
const first=await good(a,'send_request',params);
await denied(a,'send_request',params);
await denied(a,'respond_request',{request:first,accept:true});
await denied(c,'respond_request',{request:first,accept:true});
assert.ok((await good(b,'my_notifications')).some(n=>n.requestId===first&&n.type==='request'));
const pending=await good(b,'request_history');
for(const r of pending)for(const k of ['phone','email','contact_email'])assert.ok(!(k in r));
await denied(b,'shared_contact',{target:a.id});
await good(b,'respond_request',{request:first,accept:false});
await denied(b,'respond_request',{request:first,accept:true});
assert.equal((await good(await login('a'),'request_history')).find(r=>r.id===first).status,'declined');
console.log('PASS notification, receiver authorization, decline and refreshed history');
const second=await good(a,'send_request',params);
await good(b,'respond_request',{request:second,accept:true});
assert.equal((await good(await login('a'),'request_history')).find(r=>r.id===second).status,'accepted');
const ac=await good(b,'shared_contact',{target:a.id});
const bcShared=await good(a,'shared_contact',{target:b.id});
assert.ok(Object.keys(ac).every(k=>['phone','email'].includes(k)));
assert.ok(Object.keys(bcShared).every(k=>['phone','email'].includes(k)));
assert.equal(ac.email,'a@groupup.example.com');assert.equal(bcShared.email,'b@groupup.example.com');
await denied(c,'shared_contact',{target:a.id});await denied(c,'shared_contact',{target:b.id});
assert.ok(!(await good(c,'request_history')).some(r=>r.id===first||r.id===second));
const bPublic=(await good(b,'directory')).find(x=>x.id===b.id);
const bProfile={...bPublic,...await good(b,'my_profile')};
try{
 await good(b,'save_profile',{p:{...bProfile,shareEmail:false,sharePhone:false}});
 assert.deepEqual(await good(a,'shared_contact',{target:b.id}),{});
}finally{await good(b,'save_profile',{p:bProfile})}
console.log('PASS acceptance, shared contact projection and third-party denial');
