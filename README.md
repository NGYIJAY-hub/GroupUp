# GroupUp

WIA2006 prototype for Universiti Malaya. The SPA uses Supabase Auth and Postgres RPCs. There is no mock-data fallback. The Week 8 ERD maps to the 12 tables in the first migration. One invitation links to one offering and occurrence.

Live prototype: [GroupUp on Cloudflare Pages](https://groupup-wia2006.pages.dev/).
The current entry point is `index.html`. The older `groupup (2).html` is retained as the original prototype.

The hosted prototype is connected to the GroupUp Supabase project. Demo accounts are
`a@groupup.example.com`, `b@groupup.example.com`, and `c@groupup.example.com`.
Obtain the demo password from the project administrator. Keep passwords and service-role keys out of Git.

## Sign-in help

- Students open [GroupUp](https://groupup-wia2006.pages.dev/) and use their GroupUp email and password. Invited students open the newest invitation and choose a password. For a confirmed account with no known password, use **Forgot password?**. Signed-in members can also open **My Profile → Set or change password**.
- Admins choose **Admin dashboard** on the sign-in screen or in My Profile. Sign in with an existing Supabase project member account to open **Authentication → Users**. The link grants no permissions. Check confirmation status before sending a fresh invite or password reset. Never ask for another person's password or link.
- Old links pointing to localhost may be expired or already consumed. Request a fresh link. Do not forward the old URL. If email fails, check **Authentication → Emails → SMTP Settings**. Supabase's [built-in sender](https://supabase.com/docs/guides/auth/auth-smtp) restricts recipients to organization team members and limits email volume. Configure custom SMTP for classmates. Keep confirmation enabled because UM verification relies on it.

## Hosted Supabase

1. Create a Supabase project. Install the Supabase CLI and Node.js 20.6 or newer. From this directory run:

   ```sh
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   supabase db push
   ```

2. Copy .env.example to .env. Fill in the project URL, publishable (or legacy anon) key, legacy service-role key and a strong demo password. Keep .env private. The service-role key is only used by the local admin script. Never put it in config.js, Pages variables or Git.
3. Run `npm run demo`. This creates confirmed fictional Auth accounts a@groupup.example.com, b@groupup.example.com and c@groupup.example.com. Existing accounts are preserved, including passwords.
4. In the Supabase SQL Editor run the contents of scripts/seed-demo.sql as an administrator. A and B get WIA2006 / OCC 01, C gets OCC 02. This is simulated academic verification.
5. Copy the URL and publishable/anon key into config.js. Enable email/password Auth in the project if disabled.
6. Optionally run `npm run demo:profiles` to populate the three fictional accounts with sample skills, needs and availability. This overwrites those demo profiles' listed fields. It requires the demo password and publishable key in .env and uses ordinary signed-in profile updates.

For six additional fictional directory entries, run `scripts/seed-directory.sql` in the Supabase SQL Editor as an administrator. These passwordless fixtures cannot sign in or respond to invitations. Their WIA2006 enrollments are simulated for the prototype. Use the A/B/C accounts for interactive testing. Re-running the seed avoids duplicate entries.

## Guest and UM account setup

1. Apply all migrations with `supabase db push` before deploying the frontend.
2. In the hosted Supabase project, enable anonymous sign-ins and manual identity linking under Authentication → Providers. Keep email confirmation enabled. Configure rate limits and abuse protection before public use.
3. For Google, create a Google OAuth web client in Google Cloud. Use the callback URL shown in Supabase's Google provider settings as an authorized redirect URI. Enter the client ID and secret in the Supabase Google provider settings. Keep the secret out of Git and frontend code.
4. Under Authentication → URL Configuration, set the site URL to `https://groupup-wia2006.pages.dev/`. Allow `https://groupup-wia2006.pages.dev/` and `https://groupup-wia2006.pages.dev/?finishAccount=1`. For a separate development project, use the matching local URLs on port 8000. The Google option appears once the Supabase Google provider is enabled.
5. Sign in with Google or create an account and confirm the email. A confirmed `@siswa.um.edu.my` address automatically approves the user's self-declared course claims in this prototype. Other addresses require admin approval. Google’s domain hint is only a convenience; the database checks the confirmed Auth email.

Email ownership does not establish actual course enrollment. Automatic approval is a prototype convenience and should be replaced by institutional enrollment verification for production. Guests can browse fictional profiles only, and can upgrade through their profile. Email upgrades send a confirmation link before asking for a password. Google upgrades require manual linking. An address already attached to another account must use the existing account instead.

## Local app

```sh
npm start
```

Open http://localhost:8000. Sign in with the demo email and DEMO_PASSWORD. Internet access is required for the Supabase, Tailwind and icon CDNs. Use separate browser profiles or a private window for B. A sends to B, B responds via the bell, and A opens Profile → Request history. Click a student's name to view permitted contact fields. Profile settings control sharing independently for phone and email.

For a fully local Supabase instance, install Docker and the Supabase CLI, then run `supabase start` and `supabase db reset` (this destroys the local database). Use the local URL and keys printed by `supabase status` in .env and config.js. Run the demo command and execute scripts/seed-demo.sql in the local Studio SQL Editor at the Studio URL printed by the CLI. Then start the app.

## Verification

```sh
npm test
npm run test:hosted
```

The first command runs offline JavaScript and schema structure checks. The second uses three independent authenticated API sessions and checks persistence, duplicate/self/cross-occurrence denial, receiver-only responses, notifications, decline, acceptance, direct table access, verification restrictions and contact consent. Run it against a freshly seeded demo project. It creates real request history. To repeat, an administrator can run scripts/reset-demo-requests.sql, which permanently removes requests between the three demo accounts and their dependent records. The test restores profile settings. Also verify the browser flow in two separate browser profiles.

## Cloudflare Pages

Connect the repository to Pages. Set build command to `node scripts/build.mjs` and output directory to `dist`. Set SUPABASE_URL and SUPABASE_ANON_KEY to the project URL and publishable/anon key in Pages build variables. Deploy. The build copies only index.html and generated config.js. Do not add service-role keys or database passwords to Pages. For a local build, set those same environment variables and run `npm run build`.

## Security and scope

All 12 tables have RLS enabled and browser roles have no direct table privileges. Authenticated RPCs expose explicit projections and controlled writes. Sending and responding run in database transactions. A unique partial index prevents concurrent duplicate live invitations. Contact fields live in the protected student table and shared_contact returns only opted-in fields to accepted participants. The application uses the signed-in user ID from the database session. Email/password demo accounts are fictional and do not establish UM or FCSIT membership. Production needs institutional identity and enrollment verification, operational monitoring and appropriate privacy review.
