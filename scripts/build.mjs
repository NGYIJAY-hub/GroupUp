import {mkdir,copyFile,writeFile} from 'node:fs/promises';
const url=process.env.SUPABASE_URL, key=process.env.SUPABASE_ANON_KEY;
if(!url||!key)throw Error('Set SUPABASE_URL and SUPABASE_ANON_KEY (publishable or anon key).');
const parsed=new URL(url);
if(parsed.protocol!=='https:'&&!['localhost','127.0.0.1'].includes(parsed.hostname))throw Error('Use HTTPS for hosted Supabase.');
let role='';
try{role=JSON.parse(Buffer.from(key.split('.')[1],'base64url').toString()).role}catch{}
if(key.startsWith('sb_secret_')||role==='service_role'||( !key.startsWith('sb_publishable_')&&role!=='anon'))throw Error('Only a publishable or anon key is allowed.');
await mkdir('dist',{recursive:true});
await copyFile('index.html','dist/index.html');
await writeFile('dist/config.js','window.GROUPUP_CONFIG = '+JSON.stringify({url:url.replace(/\/$/,''),key})+';\n');
console.log('Built dist/');
