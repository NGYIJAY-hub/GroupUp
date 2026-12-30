import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
const files={'/':['index.html','text/html; charset=utf-8'],'/index.html':['index.html','text/html; charset=utf-8'],'/config.js':['config.js','text/javascript; charset=utf-8']};
createServer(async(req,res)=>{
 const path=new URL(req.url,'http://localhost').pathname;
 const entry=files[path];
 if(!entry||!['GET','HEAD'].includes(req.method)){res.writeHead(404).end();return}
 try{const data=await readFile(new URL('../'+entry[0],import.meta.url));res.writeHead(200,{'Content-Type':entry[1],'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(req.method==='HEAD'?undefined:data)}
 catch{res.writeHead(500).end('File unavailable')}
}).listen(Number(process.env.PORT||8000),'127.0.0.1',()=>console.log('GroupUp at http://localhost:'+(process.env.PORT||8000)));
