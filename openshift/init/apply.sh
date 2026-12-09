#!/bin/bash
# Sourced by the sclorg PostgreSQL entrypoint right after initdb, while the
# local server is running and before it accepts outside connections.
#
# The directory this script is mounted into also holds the schema as `*.sql`
# keys of the same ConfigMap, so there is one copy of the schema and no
# separate build step.
#
# This hook runs only when the data directory was just initialized. That is
# why the statements below do not need to be idempotent: on a re-deploy
# against an existing PVC the entrypoint skips this file, the database and
# schema are already there, and the role password is already set.
#
# The database and the roles are created here rather than by
# $POSTGRESQL_USER/$POSTGRESQL_DATABASE, because this hook runs *before* the
# image creates those, and the schema needs the `ledger` database to exist.
#
# Deliberately no `set -u` or `set -o pipefail`: this file is sourced into the
# entrypoint's own shell, and stricter flags would leak into the rest of the
# container startup.
set -e

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
db=${LEDGER_DATABASE:-ledger}

# Fail closed: 009_permissions.sql creates `ledger_app` with LOGIN but no
# password, so a deployment that loses this Secret cannot end up with a
# password-less application role.
: "${LEDGER_APP_PASSWORD:?LEDGER_APP_PASSWORD is required (ledger-db Secret)}"

echo "=> ledger schema: create database $db"
psql --set ON_ERROR_STOP=1 --quiet -d postgres \
    -c "CREATE DATABASE \"$db\""

for file in "$here"/*.sql; do
    echo "=> ledger schema: $(basename "$file")"
    psql --set ON_ERROR_STOP=1 --quiet -d "$db" -f "$file"
done

echo "=> ledger schema: set ledger_app password from Secret"
psql --set ON_ERROR_STOP=1 --quiet -d "$db" \
    --set=pw="${LEDGER_APP_PASSWORD}" <<'SQL'
ALTER ROLE ledger_app WITH PASSWORD :'pw';
SQL
