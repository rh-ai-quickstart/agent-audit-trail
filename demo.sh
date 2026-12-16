#!/usr/bin/env bash
# One-command launcher for agent-audit-trail.
#
#   ./demo.sh           # deploy on OpenShift, then print the seed/export/verify steps
#   ./demo.sh --local   # print where the laptop path lives (does not deploy)
#
# Prerequisites: OpenShift CLI (oc) authenticated, or PostgreSQL
# for the local path. No model endpoint required.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MODE="${1:-}"

cleanup() { echo ""; echo "Done."; }
trap cleanup EXIT

if [ "$MODE" = "--local" ]; then
  echo "agent-audit-trail — laptop path"
  echo ""
  echo "  This repository is the OpenShift quickstart. The laptop run, with the"
  echo "  same ledger and the same four tools, is the companion repository:"
  echo ""
  echo "    https://github.com/jkershawrh/are-ledger-quickstart"
  echo ""
  echo "  Nothing has been deployed. Re-run without --local to deploy here."
else
  echo "agent-audit-trail — OpenShift deploy"
  echo ""
  if ! command -v oc &>/dev/null; then
    echo "  Error: oc CLI not found. Install from:"
    echo "  https://docs.openshift.com/container-platform/latest/cli_reference/oc/oc.html"
    exit 1
  fi

  if ! oc whoami &>/dev/null; then
    echo "  Error: not logged in. Run: oc login <cluster-url>"
    exit 1
  fi

  echo "  Deploying ledger stack (PostgreSQL + ledger + gateway)..."
  "$SCRIPT_DIR/openshift/deploy.sh"

  echo ""
  echo "  Stack deployed. Next:"
  echo "    python3 seed_demo.py           # write sample agent decisions"
  echo "    python3 ledger_export.py       # export evidence bundle"
  echo "    python3 ledger_verify.py       # verify hash chain offline"
  echo ""
  echo "  Validated on Intel Xeon 6767P (Granite Rapids) with"
  echo "  Intel AI Accelerators (Intel Folsom lab, Dec 2026)."
fi
