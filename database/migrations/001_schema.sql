-- Core tables. Run migrations in filename order.
create extension if not exists pg_trgm;

create type problem_status as enum
  ('pending_verification','verified','rejected','more_evidence_required','in_progress','resolved','closed');
create type severity_level as enum ('low','medium','high');
create type place_type as enum ('village','town','city','locality');

create or replace function set_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

create table roles (
  id smallint primary key,
  name text not null unique check (name in ('citizen','admin','department','volunteer'))
);

create table districts (
  id serial primary key,
  lgd_code integer unique,
  name_en text not null unique,
  name_ta text not null,
  aliases text[] not null default '{}'
);

create table taluks (
  id serial primary key,
  district_id integer not null references districts,
  lgd_code integer unique,
  name_en text not null,
  name_ta text,
  is_active boolean not null default true,
  source text not null,
  unique (district_id, name_en)
);

-- Urban bodies may not belong to a single taluk, so taluk_id is optional.
create table localities (
  id serial primary key,
  district_id integer not null references districts,
  taluk_id integer references taluks,
  parent_id integer references localities,
  type place_type not null,
  lgd_code integer,
  name_en text not null,
  name_ta text,
  is_active boolean not null default true,
  source text not null,
  unique (type, lgd_code)
);

create table departments (
  id serial primary key,
  name_en text not null unique,
  name_ta text,
  is_active boolean not null default true
);

create table profiles (
  id uuid primary key references auth.users on delete cascade,
  role_id smallint not null default 1 references roles,
  department_id integer references departments,
  full_name text not null check (char_length(full_name) between 1 and 100),
  phone text check (phone ~ '^\+?[0-9]{10,15}$'),
  district_id integer references districts,
  preferred_language text not null default 'en' check (preferred_language in ('en','ta')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((role_id = 3) = (department_id is not null))
);

create table problem_categories (
  id serial primary key,
  slug text not null unique,
  name_en text not null,
  name_ta text not null,
  is_active boolean not null default true
);

create table problems (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references profiles,
  category_id integer not null references problem_categories,
  district_id integer not null references districts,
  taluk_id integer references taluks,
  locality_id integer references localities,
  locality_text text not null check (char_length(trim(locality_text)) between 2 and 200),
  title text not null check (char_length(trim(title)) between 5 and 150),
  description text not null check (char_length(trim(description)) between 20 and 5000),
  notes text check (char_length(notes) <= 2000),
  latitude double precision not null check (latitude between 8.0 and 13.7),
  longitude double precision not null check (longitude between 76.1 and 80.5),
  observed_at timestamptz not null,
  status problem_status not null default 'pending_verification',
  severity severity_level,           -- set only by an admin
  support_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table problem_images (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references problems on delete cascade,
  uploaded_by uuid not null references profiles,
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  size_bytes integer not null check (size_bytes between 1 and 5242880),
  created_at timestamptz not null default now()
);

create table problem_verifications (
  id bigserial primary key,
  problem_id uuid not null references problems on delete cascade,
  verifier_id uuid not null references profiles,
  decision problem_status not null,
  severity severity_level,
  remarks text,
  created_at timestamptz not null default now()
);

create table problem_status_history (
  id bigserial primary key,
  problem_id uuid not null references problems on delete cascade,
  old_status problem_status,
  new_status problem_status not null,
  changed_by uuid references profiles,
  remarks text,
  created_at timestamptz not null default now()
);

create table department_assignments (
  id bigserial primary key,
  problem_id uuid not null references problems on delete cascade,
  department_id integer not null references departments,
  assigned_by uuid not null references profiles,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index one_active_assignment on department_assignments (problem_id) where is_active;

create table progress_updates (
  id bigserial primary key,
  problem_id uuid not null references problems on delete cascade,
  author_id uuid not null default auth.uid() references profiles,
  body text not null check (char_length(trim(body)) between 5 and 2000),
  created_at timestamptz not null default now()
);

create table resolution_evidence (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references problems on delete cascade,
  uploaded_by uuid not null default auth.uid() references profiles,
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  size_bytes integer not null check (size_bytes between 1 and 5242880),
  caption text check (char_length(caption) <= 500),
  created_at timestamptz not null default now()
);

create table comments (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references problems on delete cascade,
  author_id uuid not null default auth.uid() references profiles,
  parent_id uuid references comments on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 2000),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table comment_reports (
  comment_id uuid not null references comments on delete cascade,
  reporter_id uuid not null default auth.uid() references profiles,
  reason text not null check (char_length(trim(reason)) between 3 and 500),
  created_at timestamptz not null default now(),
  primary key (comment_id, reporter_id)
);

create table supports (
  problem_id uuid not null references problems on delete cascade,
  user_id uuid not null default auth.uid() references profiles,
  created_at timestamptz not null default now(),
  primary key (problem_id, user_id)        -- one vote per user
);

create table solution_suggestions (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references problems on delete cascade,
  author_id uuid not null default auth.uid() references profiles,
  body text not null check (char_length(trim(body)) between 10 and 3000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table community_initiatives (
  id uuid primary key default gen_random_uuid(),
  problem_id uuid not null references problems on delete cascade,
  created_by uuid not null default auth.uid() references profiles,
  title text not null check (char_length(trim(title)) between 5 and 150),
  description text not null check (char_length(description) <= 3000),
  scheduled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table volunteer_participation (
  initiative_id uuid not null references community_initiatives on delete cascade,
  volunteer_id uuid not null default auth.uid() references profiles,
  created_at timestamptz not null default now(),
  primary key (initiative_id, volunteer_id)
);

create table duplicate_report_links (
  id bigserial primary key,
  problem_id uuid not null references problems on delete cascade,
  other_problem_id uuid not null references problems on delete cascade,
  link_type text not null check (link_type in ('duplicate','related')),
  state text not null default 'suggested' check (state in ('suggested','confirmed','dismissed')),
  created_by uuid not null default auth.uid() references profiles,
  reviewed_by uuid references profiles,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (problem_id <> other_problem_id)
);
create unique index one_link_per_pair on duplicate_report_links
  (least(problem_id, other_problem_id), greatest(problem_id, other_problem_id), link_type);

-- Stores a translation key, not a sentence, so the UI can show English or Tamil.
create table notifications (
  id bigserial primary key,
  user_id uuid not null references profiles on delete cascade,
  problem_id uuid references problems on delete cascade,
  message_key text not null,
  params jsonb not null default '{}',
  read_at timestamptz,
  created_at timestamptz not null default now()
);

-- Indexes
create index on taluks (district_id);
create index on localities (district_id, taluk_id);
create index on localities using gin (name_en gin_trgm_ops);
create index on localities using gin (name_ta gin_trgm_ops);
create index on problems (reporter_id);
create index on problems (status, created_at desc);
create index on problems (district_id, status);
create index on problems (category_id, latitude, longitude);
create index on problem_images (problem_id);
create index on problem_verifications (problem_id);
create index on problem_status_history (problem_id, created_at);
create index on department_assignments (department_id) where is_active;
create index on progress_updates (problem_id);
create index on resolution_evidence (problem_id);
create index on comments (problem_id, created_at);
create index on solution_suggestions (problem_id);
create index on community_initiatives (problem_id);
create index on notifications (user_id, created_at desc);

do $$
declare t text;
begin
  foreach t in array array['profiles','problems','department_assignments','comments',
    'solution_suggestions','community_initiatives','duplicate_report_links'] loop
    execute format('create trigger touch_%I before update on %I for each row execute function set_updated_at()', t, t);
  end loop;
end $$;
