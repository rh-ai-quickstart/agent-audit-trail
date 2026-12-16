# Contributing to agent-audit-trail

This quickstart gives auditors proof of what AI agents did. The core
value is the tamper-evident hash chain: every entry links to the
previous one, and the offline verifier recomputes the chain from the
exported JSON. Contributions that weaken the chain integrity or the
offline verification path will not be merged.

## Before you open a PR

Run the offline tests (no ledger, no network, no dependencies beyond
the Python standard library):

```bash
make test
```

If you change the hash algorithm, entry format, or schema:

```bash
make test VECTOR=proof-envelope-v4   # new hash version tests
make lint                              # ruff + schema lint
```

## Code style

- Python: `ruff check` must pass (line length 100, `F401`/`F841` strict).
- SQL: every schema change gets a new numbered migration (e.g.,
  `schema/010_your_change.sql`). Never edit an existing migration.
- Shell (`openshift/*.sh`): `shellcheck` must pass.

## What lives where

| Directory | What |
|---|---|
| `openshift/` | OpenShift deployment (kustomize, not Helm) |
| `schema/` | PostgreSQL migrations, numbered and append-only |
| `scripts/` | Consumer tools (export, verify, trace, SIEM tail) |
| `tests/` | Offline contract tests against a real fixture export |
| `fixtures/` | Pruned evidence exports for testing (no real data) |

## Adding a new consumer script

1. Inherit `default_endpoint()` / `default_token()` from `_common.py`.
2. Accept `--format json` and `--output FILE` so the script is pipeable.
3. Add an offline test in `tests/` that runs against `fixtures/praxis-evidence.json`.
4. Document the exit codes in the docstring and the README.

## Reporting issues

Include the OpenShift version, the gateway image tag, and the exact
command with its output. If the hash chain broke, include the entry
IDs on both sides of the break (not the full payloads).
