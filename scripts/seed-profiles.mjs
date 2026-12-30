// Populate only the three fictional demo accounts through the normal profile RPC.
const url = process.env.SUPABASE_URL?.replace(/\/$/, '');
const key = process.env.SUPABASE_ANON_KEY;
const password = process.env.DEMO_PASSWORD;
if (!url || !key || !password) throw Error('Set SUPABASE_URL, SUPABASE_ANON_KEY and DEMO_PASSWORD.');
const profiles = [
  { email: 'a@groupup.example.com', name: 'Alya Demo', availability: 'Available', skillsHave: ['Figma', 'UML', 'SQL'], skillsNeed: ['JavaScript', 'Testing'] },
  { email: 'b@groupup.example.com', name: 'Bima Demo', availability: 'Available', skillsHave: ['JavaScript', 'Testing', 'Git'], skillsNeed: ['Figma', 'UML'] },
  { email: 'c@groupup.example.com', name: 'Chia Demo', availability: 'Team full', skillsHave: ['Python', 'SQL', 'Git'], skillsNeed: ['Documentation'] }
];
async function call(path, token, body) {
  const res = await fetch(url + path, { method: 'POST', headers: { apikey: key, 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: JSON.stringify(body) });
  const raw = await res.text();
  if (!res.ok) throw Error('Supabase request failed (' + res.status + '): ' + raw);
  return raw ? JSON.parse(raw) : null;
}
for (const p of profiles) {
  const session = await call('/auth/v1/token?grant_type=password', null, { email: p.email, password });
  const token = session.access_token;
  const own = await call('/rest/v1/rpc/my_profile', token, {});
  const { email, ...fields } = p;
  await call('/rest/v1/rpc/save_profile', token, { p: { ...own, ...fields, yearSem: 'Year 2 / Sem 1' } });
  console.log('Updated fictional profile:', email);
}
