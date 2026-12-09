# Tamil Nadu CivicConnect

Tamil Nadu CivicConnect is a civic problem reporting and community collaboration platform.

## Current implementation
- Phase 1: initial frontend/backend project structure.
- Phase 2: PostgreSQL schema, reference seed, RLS policies, Storage bucket and security test scripts.
- Phase 3: Supabase-backed authentication endpoints, JWT validation middleware, role checks, profile APIs, location/reference APIs, problem create/list/detail APIs and secure evidence image upload.

Phase 3 does not yet include the user-facing login/reporting pages, admin verification workflow UI, department dashboard, or statewide official locality import. Those remain future phases.

## Requirements
- Node.js 22 or later
- npm
- A Supabase project

## Database setup
In Supabase SQL Editor, run the existing files in this exact order:
1. `database/migrations/001_schema.sql`
2. `database/migrations/002_functions.sql`
3. `database/migrations/003_rls.sql`
4. `database/migrations/004_storage.sql`
5. `database/migrations/005_user_management.sql`
6. `database/seed/001_reference.sql`

Do not rerun migrations blindly against a database where they have already been applied. Use the existing `database/tests/run_tests.sh` in a disposable/test database to validate policies.

## Backend setup
```bash
cd backend
npm install
```
Copy `backend/.env.example` to `backend/.env` and fill in:
```env
PORT=4000
CORS_ORIGIN=http://localhost:5173
SUPABASE_URL=https://YOUR-PROJECT.supabase.co
SUPABASE_ANON_KEY=YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY
```

Start the API:
```bash
npm run dev
```

Check: `http://localhost:4000/api/health`

Type-check/build:
```bash
npm run typecheck
npm run build
```

## Frontend setup
```bash
cd frontend
npm install
```
Create `frontend/.env`:
```env
VITE_API_URL=http://localhost:4000/api
```
Start frontend:
```bash
npm run dev
```

## Security notes
- The backend uses the Supabase anon/publishable key and the caller's Bearer access token. This keeps RLS active for every user request.
- Do not place a Supabase service-role/secret key in frontend code or commit it to Git.
- Self-registration supports only citizen and volunteer, matching the existing `handle_new_user()` trigger. Admin and department roles must be assigned by an authorized administrator through the existing database workflow.
- The evidence bucket is private. Uploads are limited to JPEG, PNG and WEBP, verified by file signatures, up to 5 MB each.
- Problem status and severity are not accepted from citizens; existing SQL workflow functions control these transitions.

See `docs/API.md` for endpoints and request formats.

## One-time first-admin bootstrap

The existing SQL workflow intentionally prevents users from self-selecting the admin role. After creating the trusted administrator account through `/api/auth/register` and confirming the email if required, a project owner can promote that account once in the Supabase SQL Editor. Replace the placeholder with the exact email used for that account:

```sql
update public.profiles
set role_id = (select id from public.roles where name = 'admin'),
    department_id = null
where id = (
  select id from auth.users where email = 'ADMIN_EMAIL@example.com'
);
```

Verify that exactly one profile row was updated. After this bootstrap, use the protected `/api/admin/users/:id/role` endpoint and the existing `admin_set_role` function for role changes. Never expose database-owner credentials or the service-role key to the browser.
