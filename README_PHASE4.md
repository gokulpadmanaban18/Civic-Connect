# Tamil Nadu CivicConnect — Phase 4 frontend

This frontend builds on the existing Phase 3 Express API. It does not modify database migrations or backend routes.

## Frontend environment
Create `frontend/.env` from `frontend/.env.example` and set:

- `VITE_API_URL=http://localhost:4000/api`
- `VITE_SUPABASE_URL` — your Supabase project URL
- `VITE_SUPABASE_ANON_KEY` — publishable/anon key (never service-role/secret key)

The Supabase browser client is used only to persist/refresh the Auth session and sign out. All application data access goes through the existing backend API.

## Run
Terminal 1:

```powershell
cd civicconnect\backend
npm run dev
```

Terminal 2:

```powershell
cd civicconnect\frontend
npm install
npm run dev
```

Open `http://localhost:5173`.

## Implemented screens
- Public overview with live report counts from the public problem-list API
- Login and registration (citizen/volunteer only, matching backend schema)
- Public report listing, search and status/district filters
- Report details with signed evidence images and coordinates map
- Issue map using actual returned coordinates
- Authenticated problem report form with dynamic districts/taluks/localities/categories and optional evidence upload
- Profile update
- Admin role/activation actions using existing admin endpoints

## Known API limitations retained intentionally
- There is no endpoint to list all users; admin UI therefore performs actions only when an admin supplies a user UUID.
- No dedicated `my reports` filter exists in the API; that screen shows only records allowed by current RLS and clearly discloses this.
- No endpoint exists to change problem status, assign departments, or set severity; no fake controls were added.
- Volunteer/department workflow-specific actions are not exposed because corresponding backend endpoints are absent.
- Location reference tables may be empty until the official location import is completed.
- Evidence upload is limited to five files, 5 MB each, JPEG/PNG/WEBP per backend.

## Security
No service-role key is used in the frontend. Protected requests send the user's Supabase access token to the backend, preserving existing backend authorization and RLS.
