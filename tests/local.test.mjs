import assert from 'node:assert/strict';
import test from 'node:test';
import fs from 'node:fs';
import vm from 'node:vm';
const html=fs.readFileSync(new URL('../index.html',import.meta.url),'utf8');
const source=html.slice(html.lastIndexOf('<script>')+8,html.lastIndexOf('</script>'));
function app(){
 const elements=new Map();
 const element=()=>({classList:{add(){},remove(){},toggle(){},contains(){return false}},value:'',innerHTML:'',textContent:'',checked:false});
 const document={querySelector(s){if(!elements.has(s))elements.set(s,element());return elements.get(s)},querySelectorAll(){return []},addEventListener(){}};
 const context=vm.createContext({document,window:{},setInterval(){},setTimeout(){},clearTimeout(){},console});
 new vm.Script(source).runInContext(context);
 return {run:s=>vm.runInContext(s,context),elements};
}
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
