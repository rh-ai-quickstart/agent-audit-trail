#!/usr/bin/env bash
# Deploy the ledger stack on OpenShift and print the three variables the
# consumer scripts and the validation steps need.
#
#   ./openshift/deploy.sh                       # project "agent-audit-trail"
#   PROJECT=my-audit ./openshift/deploy.sh      # your own project name
#   LEDGER_IMAGE=... GATEWAY_IMAGE=... ./openshift/deploy.sh   # your build
#
# Uses a normal user account: no cluster-admin, no SCC changes. Everything
# runs under the default restricted-v2 policy.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROJECT=${PROJECT:-agent-audit-trail}
LEDGER_IMAGE=${LEDGER_IMAGE:-}
GATEWAY_IMAGE=${GATEWAY_IMAGE:-}

info() { printf '  %s\n' "$*"; }
die() { printf '  error: %s\n' "$*" >&2; exit 1; }

command -v oc >/dev/null 2>&1 || die "oc CLI not found"
oc whoami >/dev/null 2>&1 || die "not logged in — run: oc login <cluster>"

# ── project ─────────────────────────────────────────────────────────
if oc get project "$PROJECT" >/dev/null 2>&1; then
    info "project $PROJECT exists"
else
    info "creating project $PROJECT"
    oc new-project "$PROJECT" >/dev/null
fi

# ── secrets (generated once, kept across re-deploys) ────────────────
gen() { openssl rand -hex 24 2>/dev/null || od -An -tx1 -N24 /dev/urandom | tr -d ' \n'; }

if oc get secret ledger-db -n "$PROJECT" >/dev/null 2>&1; then
    info "secret ledger-db exists"
else
    info "generating database passwords"
    oc create secret generic ledger-db -n "$PROJECT" \
        --from-literal=postgres-admin-password="$(gen)" \
        --from-literal=ledger-app-password="$(gen)" >/dev/null
fi

if oc get secret ledger-gateway -n "$PROJECT" >/dev/null 2>&1; then
    info "secret ledger-gateway exists"
else
    info "generating gateway bearer token"
    oc create secret generic ledger-gateway -n "$PROJECT" \
        --from-literal=api-token="$(gen)" >/dev/null
fi

# ── schema (one ConfigMap: the vendored SQL plus the init hook) ─────
info "applying ledger schema ConfigMap from schema/"
oc create configmap ledger-schema -n "$PROJECT" \
    --from-file="$ROOT/schema" \
    --from-file=apply.sh="$ROOT/openshift/init/apply.sh" \
    --dry-run=client -o yaml | oc apply -f - >/dev/null

# ── workloads ───────────────────────────────────────────────────────
info "applying postgres, ledger, gateway, route"
oc apply -k "$ROOT/openshift" >/dev/null

if [ -n "$LEDGER_IMAGE" ]; then
    info "ledger image: $LEDGER_IMAGE"
    oc set image deployment/ledger ledger="$LEDGER_IMAGE" -n "$PROJECT" >/dev/null
fi
if [ -n "$GATEWAY_IMAGE" ]; then
    info "gateway image: $GATEWAY_IMAGE"
    oc set image deployment/gateway gateway="$GATEWAY_IMAGE" -n "$PROJECT" >/dev/null
fi

for d in postgres ledger gateway; do
    info "waiting for deployment/$d"
    oc rollout status "deployment/$d" -n "$PROJECT" --timeout=300s >/dev/null \
        || die "deployment/$d did not become ready — check: oc logs deployment/$d -n $PROJECT"
done

host=$(oc get route gateway -n "$PROJECT" -o jsonpath='{.spec.host}')
token=$(oc get secret ledger-gateway -n "$PROJECT" -o jsonpath='{.data.api-token}' | base64 -d)

[ -n "$host" ] || die "route/gateway has no host"

info "gateway ready at https://$host"
printf '\n  export PROJECT=%s\n  export LEDGER=https://%s\n  export LEDGER_TOKEN=%s\n\n  next: ./seed_demo.py\n\n' \
    "$PROJECT" "$host" "$token"
