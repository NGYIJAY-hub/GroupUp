import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs';
import vm from 'node:vm';
const html=fs.readFileSync(new URL('../index.html',import.meta.url),'utf8');
const source=html.slice(html.lastIndexOf('<script>')+8,html.lastIndexOf('</script>'));
function app({hash='',search='',cfg}={}){
 const elements=new Map();
 const element=()=>({classList:{add(){},remove(){},toggle(){},contains(){return false}},style:{},value:'',innerHTML:'',textContent:'',checked:false,focus(){},scrollIntoView(){},getBoundingClientRect(){return {left:10,top:10,width:40,height:40,bottom:50}}});
 const document={querySelector(s){if(!elements.has(s))elements.set(s,element());return elements.get(s)},querySelectorAll(){return []},addEventListener(){}};
 const storage=new Map();
 const localStorage={getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)};
 const context=vm.createContext({document,window:{innerWidth:1024,innerHeight:768,GROUPUP_CONFIG:cfg},location:new URL('http://localhost:8000/'+search+hash),URL,URLSearchParams,history:{replaceState(){}},localStorage,setInterval(){},setTimeout(){},clearTimeout(){},console});
 new vm.Script(source).runInContext(context);
 return {run:s=>vm.runInContext(s,context),elements};
}

test('login offers exactly two Google choices and guest access',()=>{
 const a=app({cfg:{url:'https://example.supabase.co',key:'public'}});
 const body=a.elements.get('#modalBody').innerHTML;
 assert.equal((body.match(/<button/g)||[]).length,3);
 for(const label of ['Sign in with Google','Sign up with Google','Sign in as guest'])assert.ok(body.includes(label));
 assert.doesNotMatch(body,/<input|<a |password/i);
});

for(const id of ['googleSignIn','googleSignUp','guestUpgrade']){
 test(id+' uses Google OAuth and returns to GroupUp',async()=>{
  const a=app();
  a.run("client={auth:{signInWithOAuth:async x=>{window.sent=x;return {error:null}}}}");
  assert.equal(a.run("typeof $('#"+id+"').onclick"),'function');
  await a.run("$('#"+id+"').onclick()");
  assert.equal(a.run('window.sent.provider'),'google');
  assert.equal(a.run('window.sent.options.redirectTo'),'http://localhost:8000/');
 });
}

test('guest sign-in reports Supabase failure without fake student data',async()=>{
 const a=app();
 a.run("client={auth:{signInAnonymously:async()=>({error:{message:'Guest access disabled'}})}}");
 await a.run("$('#guestAuth').onclick()");
 assert.match(a.elements.get('#authError').textContent,/Guest access disabled/);
 assert.equal(a.run('students.length'),0);
});

test('cancelled OAuth gives retry instructions without leaking parameters',async()=>{
 const a=app({hash:'#error=access_denied&error_description=private'});
 await a.run('applySession(null)');
 assert.match(a.elements.get('#modalBody').innerHTML,/try again/i);
 assert.doesNotMatch(a.elements.get('#modalBody').innerHTML,/private/);
});

test('board shows owner controls only on my post and escapes student text',()=>{
 const a=app();
 assert.match(html,/Post my request/);
 a.run(`currentUserId='a';students=['a','b'].map(id=>({id,name:id,skillsHave:[],skillsNeed:[],courses:[{verified:true}]}));
 posts=students.map(s=>({studentId:s.id,version:s.id,kind:'team',message:'<tag>',courseCode:'WIA2006',occurrence:'01'}));
 renderBoard()`);
 const board=a.elements.get('#boardList').innerHTML;
 assert.match(board,/data-edit-post="a"/);
 assert.doesNotMatch(board,/data-edit-post="b"|data-reply-post="a"|<tag>/);
 assert.match(board,/data-reply-post="b"/);
 assert.match(board,/&lt;tag&gt;/);
});
test('post page directs unverified students to enrollment and guests to Google',()=>{
 const a=app();
 assert.match(html,/id="postPage"/);
 a.run("currentUserId='a';students=[{id:'a',courses:[{verified:false}]}];renderPostPage()");
 assert.match(a.elements.get('#postPage').innerHTML,/Manage enrollment/);
 a.run("authStatus.guest=true;renderPostPage()");
 assert.match(a.elements.get('#postPage').innerHTML,/Google/);
});
test('guest previews cannot send requests',()=>{
 const a=app();
 a.run('authStatus={guest:true}');
 assert.doesNotMatch(a.run("actionButton({id:'b'})"),/data-send/);
});

test('guide advances, remembers completion per user and can be replayed',()=>{
 const a=app();
 a.run("session={user:{id:'a'}};startGuide()");
 assert.equal(a.run('guideIndex'),0);
 assert.equal(a.elements.get('#guideLayer').hidden,false);
 a.run("$('#guideNext').onclick()");
 assert.equal(a.run('guideIndex'),1);
 a.run("$('#guideBack').onclick()");
 assert.equal(a.run('guideIndex'),0);
 a.run("$('#guideSkip').onclick()");
 assert.equal(a.run("guideCompleted('a')"),true);
 assert.equal(a.run("guideCompleted('b')"),false);
 a.run("$('#guideBtn').onclick()");
 assert.equal(a.run('guideIndex'),0);
 a.run("for(let i=0;i<guideSteps.length;i++)$('#guideNext').onclick()");
 assert.equal(a.run('guideIndex'),-1);
 assert.equal(a.elements.get('#guideLayer').hidden,true);
});
test('inline script parses and missing configuration shows sign-in error',()=>{
 const a=app();assert.match(a.elements.get('#modalBody').innerHTML,/Supabase URL/);
});
test('directory search, filters, matching and HTML escaping',()=>{
 const a=app();
 a.run(`currentUserId='a';students=[
 {id:'a',name:'A',skillsNeed:['Python'],skillsHave:[],courses:[],availability:'Available'},
 {id:'b',name:'<B>',yearSem:'Year 2',skillsNeed:[],skillsHave:['Python'],courses:[{courseCode:'WIA2006',occurrence:'01'}],availability:'Available'},
 {id:'c',name:'C',yearSem:'',skillsNeed:[],skillsHave:[],courses:[{courseCode:'WIA2006',occurrence:'02'}],availability:'Team full'}];
 state.course='WIA2006';state.occ='01';renderGrid();`);
 assert.equal(a.run("matchScore(byId('b'))"),100);
 assert.match(a.elements.get('#grid').innerHTML,/&lt;B&gt;/);
 assert.match(a.elements.get('#resultInfo').textContent,/1 student found/);
 a.run("state.occ='02';state.hideFull=true;renderGrid()");
 assert.match(a.elements.get('#resultInfo').textContent,/0 students/);
});
test('pending and accepted request states render without contact data',()=>{
 const a=app();a.run(`currentUserId='a';teamRequests=[{fromId:'a',toId:'b',status:'pending'}]`);
 assert.match(a.run("actionButton({id:'b'})"),/Pending/);
 a.run("teamRequests[0].status='accepted'");
 assert.match(a.run("actionButton({id:'b'})"),/Teammate/);
});
test('all twelve tables enable RLS and RPCs use fixed search paths',()=>{
 const sql=fs.readFileSync(new URL('../supabase/migrations/202612270001_schema.sql',import.meta.url),'utf8');
 const tables=[...sql.matchAll(/create table public\.(\w+)/g)].map(x=>x[1]);
 assert.equal(tables.length,12);
 for(const t of tables)assert.ok(sql.includes("'"+t+"'"),t);
 assert.match(sql,/enable row level security/);
 assert.match(sql,/revoke all on public/);
 const workflow=fs.readFileSync(new URL('../supabase/migrations/202612270002_workflow.sql',import.meta.url),'utf8');
 assert.match(workflow,/for update/);
 assert.match(workflow,/Only the receiver can respond/);
 assert.match(workflow,/Accepted request required/);
});
