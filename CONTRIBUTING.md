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

Run the publication gate (needs `pytest`; the suite is what CI's
`publication` job runs):

```bash
make test-publication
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
- Shell (`openshift/*.sh`, `demo.sh`): `make lint-shell` runs `shellcheck`. CI
  does not run it, because the runner does not install `shellcheck` -- treat
  that as a check you run before you merge.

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

## Deliberate deviations from the factory quickstart shape

This repository does not carry the full factory layout. Each deviation is
listed with its reason and whether it is a decision or outstanding work, so a
reader can tell the difference. A deviation nobody wrote down is a bug.

| Deviation | Reason | Status |
|---|---|---|
| `openshift/` uses kustomize, not a Helm chart | The stack is three Deployments, two Secrets and a ConfigMap generated from `schema/`. There is nothing to template per-install except the project name, which `deploy.sh` takes as `PROJECT`. | Decided |
| No `quay.io` chart artifact and no `make chart-check` | Follows from the line above. | Decided |
| One offline test suite, not `tests/unit` / `tests/integration` / `tests/contracts` | Every tool here is a standard-library client. The unit under test is the hash port and the chain walk, and the honest fixture for both is a real exported bundle (`fixtures/praxis-evidence.json`), not a mock. Splitting the suite would add directories without adding assertions. | Decided |
| No `validation_matrix.yaml` or `benchmark_rubric.yaml` | There is no model to benchmark and no performance claim to defend. Speed and latency claims live in `tests/claim_registry.yaml` with the measurement that produced them, and `make audit-claims` fails on any unverified entry. | Decided |
| Integration against a live cluster is not a CI job | CI has no cluster. The `openshift-manifests` job runs `kustomize build` on the manifests so a broken manifest fails the build; the end-to-end path is the [Validating the deployment](README.md#validating-the-deployment) section, run by a person. | Decided |
| `tests/publication/` needs `pytest`, the offline suite does not | The publication gate is a README-and-media check, not a contract test, so it uses the same `pytest` suite as the other quickstarts instead of being rewritten as `unittest`. `make test` still runs without third-party packages; `make test-publication` is the target that needs `pytest`. | Decided |
| `docs/images/` has a diagram and no UI screenshot | The UI in this quickstart is the command line plus the verifier output. | **Outstanding** |
