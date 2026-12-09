-- Imports or updates taluks and places. Safe to re-run.
-- Run from database/import with taluks.csv and places.csv present:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v source='LGD YYYY-MM-DD' -f import_locations.sql
-- taluks.csv: district_name,taluk_code,taluk_name,taluk_name_ta
-- places.csv: district_name,taluk_code,type,code,name,name_ta   (type: village|town|city|locality)
begin;
create temp table s_taluks (district_name text, taluk_code int, taluk_name text, taluk_name_ta text) on commit drop;
create temp table s_places (district_name text, taluk_code int, type text, code int, name text, name_ta text) on commit drop;
\copy s_taluks from 'taluks.csv' with (format csv, header true)
\copy s_places from 'places.csv' with (format csv, header true)

create temp view district_lookup as
  select id, lower(n) as n from districts, unnest(aliases || name_en) n;

-- Stop, rather than silently dropping rows, if a district name is not recognised.
select set_config('import.bad', coalesce((select string_agg(distinct district_name, ', ')
  from (select district_name from s_taluks union all select district_name from s_places) s
  where lower(trim(district_name)) not in (select n from district_lookup)), ''), true);
do $$ begin
  if current_setting('import.bad') <> '' then
    raise exception 'Unknown district names (add to districts.aliases): %', current_setting('import.bad');
  end if;
end $$;

insert into taluks (district_id, lgd_code, name_en, name_ta, source)
select d.id, s.taluk_code, trim(s.taluk_name), nullif(trim(s.taluk_name_ta), ''), :'source'
from s_taluks s join district_lookup d on d.n = lower(trim(s.district_name))
on conflict (lgd_code) do update set district_id = excluded.district_id, name_en = excluded.name_en,
  name_ta = coalesce(excluded.name_ta, taluks.name_ta), is_active = true, source = excluded.source;

insert into localities (district_id, taluk_id, type, lgd_code, name_en, name_ta, source)
select d.id, t.id, s.type::place_type, s.code, trim(s.name), nullif(trim(s.name_ta), ''), :'source'
from s_places s
join district_lookup d on d.n = lower(trim(s.district_name))
left join taluks t on t.lgd_code = s.taluk_code
on conflict (type, lgd_code) do update set district_id = excluded.district_id, taluk_id = excluded.taluk_id,
  name_en = excluded.name_en, name_ta = coalesce(excluded.name_ta, localities.name_ta),
  is_active = true, source = excluded.source;
commit;
