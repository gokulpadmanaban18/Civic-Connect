#!/usr/bin/env bash
# Runs migrations + security tests on a throwaway local PostgreSQL cluster.
# Needs PostgreSQL 15+. Run as a non-root user.
set -euo pipefail
DB="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${PG_BIN:-$(pg_config --bindir)}"
TMP="$(mktemp -d)"
trap '"$BIN/pg_ctl" -D "$TMP/data" stop -m immediate >/dev/null 2>&1 || true; rm -rf "$TMP"' EXIT
"$BIN/initdb" -D "$TMP/data" -U postgres -A trust -E UTF8 >/dev/null
"$BIN/pg_ctl" -D "$TMP/data" -o "-k $TMP -c listen_addresses=''" -l "$TMP/log" -w start >/dev/null
run() { PGOPTIONS='--client-min-messages=notice' psql -X -q -v ON_ERROR_STOP=1 -h "$TMP" -U postgres -d postgres "$@"; }
for f in "$DB"/tests/00_supabase_stub.sql "$DB"/migrations/*.sql "$DB"/seed/*.sql; do run -f "$f" >/dev/null; done
run -f "$DB/tests/10_security_test.sql"

# Importer: run twice with clearly fake rows to prove it is repeatable.
printf 'district_name,taluk_code,taluk_name,taluk_name_ta\nTrichy,999001,TEST Taluk,\n' > "$TMP/taluks.csv"
printf 'district_name,taluk_code,type,code,name,name_ta\nTrichy,999001,village,999002,TEST Village,\n' > "$TMP/places.csv"
for i in 1 2; do (cd "$TMP" && run -v source=TEST -f "$DB/import/import_locations.sql" >/dev/null); done
echo "Import rows after two runs (expect 1|1):"
run -At -c "select (select count(*) from taluks), (select count(*) from localities)"
