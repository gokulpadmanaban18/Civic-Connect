# CivicConnect API (Phase 3)

Base URL: `http://localhost:4000/api`

Protected endpoints require `Authorization: Bearer <Supabase access_token>`. The API validates the token with Supabase Auth and creates a user-scoped Supabase client so database and Storage Row Level Security policies remain active.

## Health
- `GET /health`

## Authentication
- `POST /auth/register` — JSON `{ "email", "password", "fullName", "role": "citizen" | "volunteer" }`. The existing database trigger creates the profile. Admin and department roles cannot be self-selected.
- `POST /auth/login` — JSON `{ "email", "password" }`; returns the Supabase session.
- `GET /auth/me` — protected; returns the authenticated user's profile and role.

The frontend should sign out using its Supabase client (`supabase.auth.signOut()`) so it can clear its stored refresh token.

## Profiles
- `GET /profiles/me` — protected.
- `PATCH /profiles/me` — protected; allowed fields: `full_name`, `phone`, `district_id`, `preferred_language`.

## Reference data
- `GET /locations/districts`
- `GET /locations/taluks?district_id=1`
- `GET /locations/localities?district_id=1&taluk_id=1&search=...
- `GET /locations/categories`

## Problems
- `GET /problems?page=1&limit=20&district_id=1&category_id=1&status=verified&severity=high` — public records are filtered by RLS; an optional Bearer token allows the caller to see records permitted by their role.
- `GET /problems/:id` — RLS-controlled visibility.
- `POST /problems` — protected; citizen/volunteer only. Requires `category_id`, `district_id`, `locality_text`, `title`, `description`, `latitude`, `longitude`, `observed_at`; `taluk_id`, `locality_id`, `notes` are optional.
- `POST /problems/:id/images` — protected multipart form, field name `images`, up to five JPEG/PNG/WEBP images, 5 MB each. Only the report owner can upload while the report is pending verification or needs more evidence.

Problem status, severity, verification, and department assignment are deliberately not writable through generic CRUD endpoints. Use the database's existing workflow RPCs and role policies when those Phase 4+ workflows are implemented.

## Example: create a problem
```http
POST /api/problems
Authorization: Bearer <access_token>
Content-Type: application/json

{
  "category_id": 1,
  "district_id": 3,
  "locality_text": "Teynampet, Chennai",
  "title": "Large pothole near bus stop",
  "description": "A large pothole is present near the bus stop and vehicles are swerving around it.",
  "latitude": 13.0418,
  "longitude": 80.2341,
  "observed_at": "2026-12-08T10:00:00.000Z"
}
```

The API does not use a service-role key. Configure only the Supabase project URL and anon/publishable key on the backend. Keep credentials out of source control.

## Admin account management
- `PATCH /admin/users/:id/role` — admin only; JSON `{ "role": "citizen" | "admin" | "department" | "volunteer", "department_id": 12 }`. `department_id` is required for department users. Calls the existing `admin_set_role` SQL function.
- `PATCH /admin/users/:id/active` — admin only; JSON `{ "is_active": true | false }`. Calls the existing `admin_set_active` SQL function from migration `005_user_management.sql`.

Both operations are checked by backend role middleware and again by the database security-definer functions. An admin cannot change their own role or account state under the existing SQL rules.
