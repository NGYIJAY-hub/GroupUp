const url=process.env.SUPABASE_URL?.replace(/\/$/,'');
const key=process.env.SUPABASE_SERVICE_ROLE_KEY;
const password=process.env.DEMO_PASSWORD;
if(!url||!key||!password||password.length<8)throw Error('Set SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and DEMO_PASSWORD (8+ characters).');
const headers={apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'};
async function admin(path,opts={}){
 const r=await fetch(url+'/auth/v1/admin/'+path,{...opts,headers});
 const data=await r.json();if(!r.ok)throw Error(data.msg||data.message||r.status);return data;
}
const emails=['a@groupup.example.com','b@groupup.example.com','c@groupup.example.com'];
const existing=[];
for(let page=1;;page++){
 const d=await admin('users?page='+page+'&per_page=1000');existing.push(...d.users);
 if(d.users.length<1000)break;
}
for(let i=0;i<emails.length;i++){
 const found=existing.find(u=>u.email===emails[i]);
 if(found){console.log('Already exists:',emails[i]);continue}
 await admin('users',{method:'POST',body:JSON.stringify({email:emails[i],password,email_confirm:true,user_metadata:{name:['Alya Demo','Bima Demo','Chia Demo'][i]}})});
 console.log('Created:',emails[i]);
}
console.log('Run scripts/seed-demo.sql in the SQL editor to seed verified enrollments.');
