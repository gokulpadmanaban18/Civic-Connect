# Architecture

    React (Vite) ──sign-in──────────────> Supabase Auth
         │  Authorization: Bearer <JWT>
         v
    Express REST API ──user's JWT───────> PostgreSQL (Row Level Security)
         └──────────────────────────────> Supabase Storage (private bucket)

## Three layers of permission checks
1. Express middleware: verifies the token and role, validates input.
2. Express queries the database **with the user's token**, so RLS still applies if a route has a bug.
3. The database allows status, severity, role and account changes only through checked functions.

Layer 3 matters because the anon key is public: anyone can call Supabase directly, skipping the API.
The service-role key stays on the server and is for narrow administrative tasks only.

## Folders
    backend/src/{routes,controllers,middleware,services,validators,config}
    frontend/src/{components,pages,layouts,hooks,services,contexts,types,utils}
    database/{migrations,seed,import,tests}
    docs/

## Status workflow
| From | To | Who |
|---|---|---|
| pending_verification | verified (needs photo + severity) | admin, not own report |
| pending_verification | rejected / more_evidence_required (remarks) | admin, not own report |
| more_evidence_required | pending_verification | reporter |
| verified | rejected (remarks) | admin |
| verified | in_progress | assigned department |
| in_progress | resolved (needs new evidence) | assigned department |
| resolved | closed, or in_progress (remarks) | admin |

"Resolved" means the department says it is fixed. "Closed" means an admin confirmed it.

## Design decisions to review
- One role per account. Sign-up can choose citizen or volunteer only.
- Pending and rejected reports are visible only to the reporter, admins and any assigned department.
- Towns and cities can exist without a taluk, because urban bodies do not always fit inside one.
- Signed-in users can see other users' display names (for comments), never phone numbers.
- Reports must fall inside a rectangle around Tamil Nadu. This is not the true state boundary,
  so some points in neighbouring states pass. A boundary polygon check can be added in Phase 6.
