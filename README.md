[![CI](https://github.com/rh-ai-quickstart/agent-audit-trail/actions/workflows/ci.yaml/badge.svg)](https://github.com/rh-ai-quickstart/agent-audit-trail/actions/workflows/ci.yaml)

# Deploy tamper-evident audit trails for AI agent decisions

Give auditors proof of what your AI agents did. Write decisions to a tamper-evident, append-only ledger, then verify the exported evidence offline.

## Watch the quickstart

[![Watch the agent audit trail walkthrough](docs/media/agent-audit-trail-poster.png)](docs/media/agent-audit-trail.mp4)

[Download the video (MP4)](docs/media/agent-audit-trail.mp4) · [English captions (WebVTT)](docs/media/agent-audit-trail.vtt)

## Table of Contents

- [Overview](#overview)
- [Detailed description](#detailed-description)
  - [See it in action](#see-it-in-action)
  - [Architecture diagrams](#architecture-diagrams)
- [Requirements](#requirements)
  - [Minimum hardware requirements](#minimum-hardware-requirements)
  - [Minimum software requirements](#minimum-software-requirements)
  - [Required user permissions](#required-user-permissions)
- [Deploy](#deploy)
  - [Prerequisites](#prerequisites)
  - [Installation](#installation)
  - [Validating the deployment](#validating-the-deployment)
- [Delete](#delete)
- [Security considerations](#security-considerations)
- [Repository structure](#repository-structure)
- [References](#references)
- [Technical details](#technical-details)
- [Tags](#tags)

## Overview

An AI agent approves a payment, reads a customer record, denies a request, or
ships a change. Later, an auditor, a regulator, a customer or your own incident
team asks what it did, in what order, and under which policy. The answer usually
comes from application logs: mutable, spread across vendors, and trusted only
because nobody has challenged them yet. This quickstart closes that gap with an
auditable record you can hand to someone outside your organization.

This quickstart deploys the evidence side of that problem on Red Hat OpenShift.
Every agent decision is written to an append-only, hash-chained ledger. At any
point you export a self-contained evidence bundle, hand it to someone else, and
that person re-computes every hash and chain link **on a machine that cannot
reach the ledger**. If a single byte changed, the bundle does not verify.

**This is tamper-evident, not tamper-proof.** The ledger does not stop an
attacker; it makes silent, after-the-fact modification detectable, including
deletion of the newest entries. That distinction decides what you can promise an
auditor, and it is spelled out in
[Security considerations](#security-considerations) — read that section before
calling the output "evidence".

What you get:

- A ledger that stores agent decisions without update or delete paths, and
  refuses to start if its application role is over-privileged.
- An authenticated REST gateway, so a public Route is not an open write endpoint.
- Four standard-library tools: export, offline verify, incident trace, SIEM tail.
- A sample of six synthetic decisions that exercise the interesting case — one
  incident id shared by two producers across four steps.

This is a quickstart: a worked example you can deploy, inspect and adapt. It is
not a Red Hat product and carries no Red Hat support commitment.

## Detailed description

Autonomous systems create a new class of audit problem. A traditional
application logs what a developer told it to log. An agent decides at runtime
which tool to call, with which arguments, under which policy, and then asks for
more autonomy. When a decision is disputed — a denied claim, an approved
payment, a redaction that did not happen — the log line is the only record, and
the party that produced it also controls it.

In financial services, the same gap shows up in three places: model and agent
governance reviews that ask for evidence a year after the fact, dispute handling
where the bank must show what was authorised and why, and incident response
where "the gateway blocked it" needs to survive contact with an adversary who
had write access. Insurance, healthcare and public sector teams describe the
same requirement with different vocabulary. In every case the deliverable is the
same: a portable bundle a third party can check without access to your systems.

This quickstart gives you that bundle. Producers write entries through a REST
gateway; entries are hash-chained per decision type and anchored with a recorded
chain tip; the consumer tools export a bundle and verify it offline. The sample
data is deliberately mundane — an HR copilot that reads compensation, is denied
an SSN read, is allowed a scoped read, and has its output modified by a
redaction step — because sensitive-data decisions are the easiest to reason
about. Swap the producer and the same pipeline carries payment authorisations,
claim adjudications or KYC checks; the tools do not know or care what the
decision means. The point of the exercise is the last step: you edit one byte of
the exported bundle, or delete its newest entry, and verification fails with a
specific reason. Try that with a text log.

### See it in action

The [quickstart video](#watch-the-quickstart) shows the offline verifier. To run
the full workflow locally, use the laptop companion repository, which
runs the same ledger and the same four tools against a local compose stack and
shows captured output for every step:

- [Prove what your agents did — five-minute laptop run](https://github.com/jkershawrh/are-ledger-quickstart)
- [The producer side: an upstream Praxis gateway demo that writes real agent decisions into the ledger](https://github.com/jkershawrh/are-immutable-ledger/tree/main/demo/praxis-audit)
  — Praxis is an upstream project here, not a Red Hat product; this quickstart
  consumes its evidence contract but does not ship it.

### Architecture diagrams

[![Architecture diagram: producers write through an authenticated REST gateway into a hash-chained ledger backed by PostgreSQL; consumer tools export an evidence bundle and a separate verifier recomputes hashes, links, sequence and the recorded chain tip offline](docs/images/architecture-overview.svg)](docs/images/architecture-overview.svg)

Two paths share one gateway. On the write path, producers (an agent, an API
gateway, CI/CD, a database audit feed) post a decision; the ledger appends it to
the chain for that `entry_type` and updates the chain tip in the same
transaction. On the read path, the consumer tools page through `/api/entries`,
write an evidence bundle, and hand it to a verifier that never calls the ledger.
The verifier only needs the bundle and a Python 3.9+ interpreter.

## Requirements

### Minimum hardware requirements

This quickstart deploys no model and needs no GPU. Three small pods, one
persistent volume:

| Component | CPU request / limit | Memory request / limit |
|---|---|---|
| PostgreSQL | 100m / 500m | 256Mi / 512Mi |
| Ledger service | 100m / 500m | 64Mi / 256Mi |
| REST gateway | 100m / 500m | 128Mi / 512Mi |
| **Total** | **300m / 1.5 vCPU** | **448Mi / 1.25Gi** |

- **Storage:** one `ReadWriteOnce` volume, 5 GiB requested
  (`postgres-data`). Any default StorageClass works; tested with
  `ocs-storagecluster-ceph-rbd`.
- **Cluster:** any OpenShift worker. No GPU nodes, no machine sets, no
  OpenShift AI installation required.

### Minimum software requirements

- **Red Hat OpenShift 4.14 or later.** Tested on OpenShift 4.18.16.
- **`oc` CLI 4.14 or later**, authenticated to the cluster. Tested with 4.21.12.

**Validated on Intel hardware (Dec 2026, Intel Folsom lab):** deployed and
verified on an Intel Xeon 6767P (Granite Rapids) single-node OpenShift 4.22
cluster with Intel AI Accelerators. Five tamper-evident entries written via
the gateway API at ~36ms average write latency (SHA-256 hash-chaining in
real time), hash chain cryptographically valid end-to-end on first
deployment from a fresh clone of this repo.
- **Python 3.9 or later** on the machine that runs the consumer tools. Standard
  library only — nothing to `pip install`, no SDK, no gRPC.
- **Network access** from that machine to the OpenShift Route, and from the
  cluster to `ghcr.io` and `quay.io` for the three images.

### Required user permissions

A regular user with standard permissions is enough. You need `edit` (or `admin`)
on a single project — that is the role that carries everything below:

- create and update Deployments, Services, Routes, ConfigMaps, Secrets and
  PersistentVolumeClaims in that project;
- read pod logs and deployment status while you validate;
- delete the same objects again when you clean up.

Self-provisioning is disabled on many managed and enterprise clusters, so
`oc new-project` fails there even though nothing else about your account is
limited. Ask an administrator for a project plus `edit` on it, then name it
explicitly — the script reuses an existing project instead of creating one:

```bash
PROJECT=my-audit ./openshift/deploy.sh
```

No cluster-admin, no SCC changes, no `anyuid`. All three pods run under the
default `restricted-v2` security context constraint with an arbitrary UID.

## Deploy

### Prerequisites

Before deploying, make sure you have:

- access to an OpenShift 4.14+ cluster, and `oc login` already done;
- `oc` and `python3` on your PATH;
- outbound access to `ghcr.io` (ledger and gateway images) and `quay.io`
  (PostgreSQL image) from the cluster.

### One command

With the prerequisites above met, the deploy is one command:

```bash
./demo.sh
```

It runs `openshift/deploy.sh` with the same project name and the same pinned
images, then prints the seed, export and verify steps. The sections below are
that same work written out step by step, for when you want to run each one
yourself.

`./demo.sh --local` does not deploy anything: the laptop path is the companion
repository, [are-ledger-quickstart](https://github.com/jkershawrh/are-ledger-quickstart),
and `--local` prints where to go rather than pretending to run it here.

### Installation

1. Clone the repository:

   ```bash
   git clone https://github.com/rh-ai-quickstart/agent-audit-trail.git
   cd agent-audit-trail
   ```

2. Deploy the stack:

   ```bash
   ./openshift/deploy.sh
   ```

   The script creates the project `agent-audit-trail`, or reuses it if it
   already exists (override the name with `PROJECT=my-audit`); it generates the
   database passwords and the gateway bearer token into Secrets, builds a
   ConfigMap from `schema/`, applies `openshift/`, and waits for the three
   Deployments. It prints three exports:

   ```text
     gateway ready at https://gateway-agent-audit-trail.apps.example.com

     export PROJECT=agent-audit-trail
     export LEDGER=https://gateway-agent-audit-trail.apps.example.com
     export LEDGER_TOKEN=...
   ```

   Copy those three lines into your shell. Everything below uses them — the
   validation steps in particular need `$PROJECT`.

   To use your own images instead of the published pins:

   ```bash
   LEDGER_IMAGE=quay.io/me/are-immutable-ledger:dev \
   GATEWAY_IMAGE=quay.io/me/are-ledger-gateway:dev \
   ./openshift/deploy.sh
   ```

3. Write the sample decisions:

   ```bash
   ./seed_demo.py
   ```

   ```text
     ok      agent.decision   praxis-gateway   position 1
     ok      agent.decision   praxis-gateway   position 2
     ok      db.access        postgres-audit   position 1
     ok      agent.decision   praxis-gateway   position 3
     ok      deploy.change    ci-pipeline      position 1
     ok      agent.decision   praxis-gateway   position 4

     ledger holds 6 entries (6 new in this run, 0 from earlier runs)
     one investigation: inc-2026-1209-7f3a (4 entries, 2 sources)
   ```

   Every entry carries an idempotency key, so running the seed again adds
   nothing. The content says it is synthetic, and it is.

4. Export the evidence:

   ```bash
   ./ledger_export.py --out evidence.json
   ```

   ```text
   wrote evidence.json
     entries          6 (server reported 6)
     complete         yes
     agent.decision                                  4 entries  positions 1..4
     db.access                                       1 entries  positions 1..1
     deploy.change                                   1 entries  positions 1..1
   ```

5. Verify it offline. The verifier does not need `LEDGER` or `LEDGER_TOKEN`, and
   works with the network unplugged:

   ```bash
   ./ledger_verify.py evidence.json
   ```

   ```text
   Bundle verification (offline)
     source endpoint  https://gateway-agent-audit-trail.apps.example.com
     filters          (none - full ledger)
     entries          6 (server reported 6)
     complete export  yes

     agent.decision                           VALID          4 entries  positions 1..4
     db.access                                VALID          1 entries  positions 1..1
     deploy.change                            VALID          1 entries  positions 1..1

     All chains verified: hashes and links recomputed locally, tail matches recorded tip.
     Note: writer signatures are covered by the hash but not cryptographically
     checked here (that needs the key named by signer_key_reference).
   ```

6. Prove that the check bites. Change one byte of content in the bundle and
   verify again:

   ```bash
   python3 - <<'PY'
   import json
   b = json.load(open("evidence.json"))
   for e in b["entries"]:
       if e["entry_type"] == "agent.decision" and e["chain_position"] == 2:
           e["content_raw"] = e["content_raw"].replace("Denied", "DENIED")
   json.dump(b, open("tampered.json", "w"))
   PY
   ./ledger_verify.py tampered.json; echo "exit=$?"
   ```

   ```text
   Bundle verification (offline)
     source endpoint  https://gateway-agent-audit-trail.apps.example.com
     filters          (none - full ledger)
     entries          6 (server reported 6)
     complete export  yes

     agent.decision                           INVALID        4 entries  positions 1..4
         - position 2 (c77a8148-5147-43f9-9048-e9176cdced7e): hash mismatch, stored a19b877809a00e22..., recomputed c6dd708fe07967f6...
     db.access                                VALID          1 entries  positions 1..1
     deploy.change                            VALID          1 entries  positions 1..1

     VERIFICATION FAILED - do not treat this bundle as evidence.
   exit=1
   ```

   Only the edited chain fails, and the message names the entry and both
   digests. Entry ids, hashes and timestamps differ on your run — they are
   generated per write — but the shape of the output does not.

   Deleting the newest entry is caught too, by the recorded tip, because there
   is no successor left to break a link. Restore `evidence.json` and trace the
   incident instead:

   ```bash
   ./ledger_trace.py
   ```

   ```text
   Correlation (multiple)
     6 entries, 3 source(s), 3 entry type(s)
     sources   ci-pipeline, postgres-audit, praxis-gateway
     window    2026-12-10 14:16:14.661 .. 2026-12-10 14:16:15.305

     2026-12-10 14:16:14.661  praxis-gateway           agent.decision               action=Allowed tool=hr.read_compensation
     2026-12-10 14:16:14.819  praxis-gateway           agent.decision               action=Denied tool=hr.read_ssn
     2026-12-10 14:16:14.926  postgres-audit           db.access                    action=Read
     2026-12-10 14:16:15.060  praxis-gateway           agent.decision               action=Modified tool=hr.read_ssn
     2026-12-10 14:16:15.162  ci-pipeline              deploy.change                status=succeeded
     2026-12-10 14:16:15.305  praxis-gateway           agent.decision               action=Allowed tool=hr.list_team

     Cross-system links (same correlation id, different source_id):
       inc-2026-1209-7f3a: 4 entries
   ```

   `ledger_trace.py` takes `--correlation-id` to narrow to one investigation
   (`./ledger_trace.py --correlation-id inc-2026-1209-7f3a`) and otherwise
   groups everything. To feed a SIEM instead of a bundle,
   `./ledger_siem_tail.py --follow` writes one JSON line per entry to stdout and
   keeps polling for new writes until you interrupt it; the banner line goes to
   stderr, so the stream stays pipeable.

### Validating the deployment

1. All three pods are running and ready:

   ```bash
   oc get pods -n $PROJECT
   ```

   ```text
   NAME                        READY   STATUS    RESTARTS      AGE
   gateway-66fd9db98f-44vm5    1/1     Running   0             50s
   ledger-844c55f4c6-bqhr2     1/1     Running   2 (45s ago)   50s
   postgres-7cc4fc56b6-2xcx7   1/1     Running   0             50s
   ```

   `RESTARTS` above zero on the ledger is expected on a first deploy: it exits
   until PostgreSQL accepts connections and the init hook has created the
   schema, then starts and stays up. A restart *after* the pod has been Ready
   for a while is a real failure — `oc logs deployment/ledger --previous` shows
   why it stopped.

2. The gateway answers through the Route, and refuses anonymous callers:

   ```bash
   curl -s "$LEDGER/healthz"; echo
   curl -s -o /dev/null -w '%{http_code}\n' "$LEDGER/api/entries"
   ```

   ```text
   {"status":"ok","service":"are-ledger-gateway"}
   401
   ```

3. The ledger reports its stored chains as valid, over the same authenticated
   API:

   ```bash
   curl -s -H "Authorization: Bearer $LEDGER_TOKEN" "$LEDGER/api/verify" \
     | python3 -c 'import json,sys; d=json.load(sys.stdin); print("all_valid:",
       d["all_valid"]); [print("  %s valid=%s entries=%d" % (c["entry_type"],
       c["chain_valid"], c["entries_checked"])) for c in d["chains"]]'
   ```

   ```text
   all_valid: True
     agent.decision valid=True entries=4
     db.access valid=True entries=1
     deploy.change valid=True entries=1
   ```

4. The application role cannot delete entries:

   ```bash
   oc exec -n $PROJECT deploy/postgres -- \
     psql -U ledger_app -d ledger -c "DELETE FROM are_ledger.ledger_entries"
   ```

   ```text
   ERROR:  permission denied for table ledger_entries
   ```

5. `./ledger_verify.py evidence.json` exits `0`. Exit codes are CI-friendly:
   `0` verified, `1` failed, `2` unusable bundle.

## Delete

Delete the project; that removes the Deployments, Services, Route, Secrets,
ConfigMap and the `postgres-data` PersistentVolumeClaim:

```bash
oc delete project $PROJECT
```

Deleting the claim discards the ledger — and with it any ability to answer a
question about the entries that were in it. Whether the bytes are actually gone
depends on your storage backend: a claim that was snapshotted, replicated or
backed up by a storage operator survives the delete. Treat this as "stop paying
for it", not as erasure, and check the reclaim policy of your StorageClass (and
your backup retention) if erasure is the goal.

The evidence bundles you exported are files outside the cluster and are
unaffected. That is deliberate: they are the part meant to outlive the ledger.

## Security considerations

Read this before describing the output as evidence. The design is honest about
what it can and cannot do, and so should you be.

### Tamper-evident, not tamper-proof

| Question | Answer |
|---|---|
| Can the application rewrite or delete entries? | No. `ledger_app` gets `INSERT` and `SELECT` on `ledger_entries` — no `UPDATE`, no `DELETE`. It holds `INSERT`/`SELECT`/`UPDATE` on the outbox and chain-tip tables, which carry no decision content; the service only ever advances a tip. The service checks the grants at startup and refuses to serve if they are wider. |
| Can someone with database or cluster access? | Yes. The superuser that created the tables, anyone who can read the `ledger-db` Secret, a cluster admin, or anyone with the volume or a backup can rewrite history directly. The hash chain makes that **detectable later**, not impossible. |
| Can someone who holds an exported bundle alter it? | No, without failing verification: every hashed field, link, sequence number and the recorded chain tip is re-derived locally. |
| Can someone delete entries **before** you export? | The bundle is then internally consistent and verifies `VALID`. This is the boundary of the guarantee, and it is why you anchor the tip outside the cluster. |
| Does the ledger prove the decision was correct? | No. It proves a writer asserted it and that the assertion was not changed afterwards. Integrity, not truth. |

The practical consequence: **an export is evidence only relative to a copy you
already hold elsewhere.** Keep the tip hash, or the bundle itself, in a system
the ledger's administrators do not control — a WORM bucket, a ticketing system,
a transparency log, an RFC 3161 timestamp, or a second organisation. On the next
audit, compare. Without that, a compromised ledger produces a perfect-looking
bundle.

### What to decide before production

- **Gateway token is a write credential.** Anyone with it can write entries.
  It is generated per deployment and stored in a Secret; rotate it, and put the
  Route behind an identity-aware proxy or mTLS. One token for all producers
  means no per-producer attribution — write that into your risk register or add
  per-producer credentials before relying on `source_id`.
- **The Route is public by design here.** Edge TLS terminates at the router, so
  the bearer token is encrypted in transit but the hostname is reachable from
  anywhere. Narrow it if consumers are internal: restrict source addresses with
  `oc annotate route gateway haproxy.router.openshift.io/ip_allowlist=10.0.0.0/8`
  (router-level filtering, not authentication), or drop the Route entirely and
  reach the `gateway` Service from inside the cluster — the four tools take
  `LEDGER` as a URL, so `oc port-forward svc/gateway 28099` plus
  `export LEDGER=http://localhost:28099` is enough. Publishing the router
  itself as internal-only is a cluster-admin `IngressController` setting
  (`endpointPublishingStrategy` with internal scope), not a Route annotation, so
  plan for it before you deploy if that is a requirement.
- **Database traffic is plaintext inside the cluster** (`sslmode=disable`).
  Acceptable on a single-tenant cluster; enable PostgreSQL TLS if the network is
  shared or the volume is remote.
- **Content is stored verbatim and forever.** Whatever you write into `content`
  is in the ledger and in every export. Personal data in an immutable store
  collides with erasure obligations (GDPR Art. 17, CCPA): redact **before**
  writing, or store a token and keep the mapping elsewhere. The sample models
  this with a `Modified` redaction step rather than writing the SSN.
- **Signatures are carried, not checked.** `writer_signature` and
  `attestation_report` bytes are covered by the entry hash, but the shipped
  verifier does not resolve `signer_key_reference` or validate a signature.
  Proving *who* wrote an entry needs key distribution, rotation and a verifier
  you write. Key custody is the hard part of going from "tamper-evident" to
  "attributable".
- **Timestamps are acceptance times.** `written_ts` is the ledger's clock when
  it accepted the write; producer clocks vary. Do not build a legal timeline on
  them without an external time source.
- **The tip table is writable by the app role, by design.** `ledger_app` needs
  `UPDATE` on `ledger_chain_tips` to advance a chain, so the "cannot delete"
  guarantee rests on the `ledger_entries` grants, not on the tip. Anyone who can
  connect as `ledger_app` can append entries and move a tip; anyone with the
  superuser password can do anything at all. The control that does not depend on
  database grants is the external record of the tip described above — that is
  where to spend your effort.
- **No rate limiting.** A valid token can write without bound. Set quotas and
  Route rate limits before exposing this to untrusted producers.
- **This is a single-replica reference deployment.** One ledger pod, one
  ReadWriteOnce volume: a node failure is downtime, not data loss. High
  availability, backup/restore drills and retention policy are production work,
  not quickstart work.
- **Verifier provenance matters.** `ledger_verify.py` is what turns bytes into a
  verdict. Ship it, pin it, and review changes to it as carefully as the ledger
  itself.

## Repository structure

```text
.
├── docs/images/
│   └── architecture-overview.svg   # diagram used above
├── openshift/
│   ├── deploy.sh                   # create project, secrets, ConfigMap, apply
│   ├── mirror-images.sh            # copy both images into your own registry
│   ├── kustomization.yaml
│   ├── postgres.yaml               # PVC, Deployment, Service
│   ├── ledger.yaml                 # ledger service
│   ├── gateway.yaml                # REST gateway, Service and Route
│   └── init/apply.sh               # schema hook run at database init
├── schema/                         # vendored ledger schema, applied at init
├── fixtures/praxis-evidence.json   # a real 27-record Praxis export, for offline tests
├── tests/test_offline_verify.py    # stdlib unittest suite, no cluster needed
├── _common.py                      # hashing and REST helpers
├── ledger_export.py                # write a portable evidence bundle
├── ledger_verify.py                # verify a bundle offline
├── ledger_trace.py                 # one incident, many systems
├── ledger_siem_tail.py             # JSON lines into a SIEM
└── seed_demo.py                    # six synthetic decisions
```

## References

- [Immutable Ledger for Agentic Systems](https://github.com/jkershawrh/are-immutable-ledger) — the ledger itself, Apache-2.0, including `deploy/harden-roles.sql` and the Praxis producer demo.
- [OpenShift security context constraints](https://docs.redhat.com/en/documentation/openshift_container_platform/4.18/html/authentication_and_authorization/managing-pod-security-policies) — why all three pods run as arbitrary UIDs.
- [OpenShift Routes and TLS termination](https://docs.redhat.com/en/documentation/openshift_container_platform/4.18/html/ingress_and_load_balancing/routes)
- [NIST SP 800-92, Guide to Computer Security Log Management](https://csrc.nist.gov/pubs/sp/800/92/final) — the log-integrity problem in regulator language.
- [RFC 3161 timestamping](https://www.rfc-editor.org/rfc/rfc3161) — one way to anchor a chain tip outside your own infrastructure.

## Technical details

The ledger is a Rust service with a PostgreSQL backend. Entries are grouped into
independent chains by `entry_type`; each entry's V3 hash commits to every field
that identifies it: `hash_version`, `entry_id`, `entry_type`, agent id, the raw
content bytes, `content_type`, `source_id`, `correlation_id`, `idempotency_key`,
`input_hash`, `writer_signature`, `signer_key_reference`, `attestation_report`,
`chain_position`, `written_ts`, and `previous_hash`. Each write also advances a
persisted tip anchor in the same transaction, which is what lets verification
detect a deleted chain tail.

The REST gateway is a small FastAPI service in front of the ledger's gRPC API.
It adds the bearer token, preserves the historical 400-on-bad-query contract,
and exposes `/healthz` unauthenticated so probes and load balancers work.

On OpenShift the database is `quay.io/sclorg/postgresql-16-c9s`, chosen because
it runs under `restricted-v2` with an arbitrary UID. The schema is applied once,
by a shell hook the image sources after `initdb`, from a ConfigMap built out of
`schema/`. The hook creates the `ledger` database, applies migrations 001–009,
and sets `ledger_app`'s password from the `ledger-db` Secret — so no credential
lives in a SQL file.

Schema files 001–008 and the four consumer tools are vendored from
`are-immutable-ledger` at tag `v0.3.1`; `009_permissions.sql` is the upstream
`demo/postgres-init/03-permissions.sql` with the development password removed.

`fixtures/praxis-evidence.json` is not synthetic. It is a 27-record export taken
from a ledger that had received the Praxis demo's own audit decisions:
`entry_type` `cpex.decision`, product `Praxis Policy Engine OCSF Audit`, the
`jwt-user` and `jwt-client` plugins in `aid.decision.steps`, and the
`aid.stream` epoch and sequence fields. Reproducing it means running
`demo/praxis-audit/` in `are-immutable-ledger` — Keycloak, the Praxis gateway,
the HR MCP server — against a ledger, then exporting again. Entry ids, hashes
and timestamps come from that run, so a future export verifies just as well but
will not match this bundle byte for byte.

That is what this quickstart consumes: the evidence contract, not the producer.
The pipeline that generated these records is documented in the ledger project;
you run it if you want to re-derive the fixture, not to use the bundle.

### Container images

Two images are pinned in the manifests, both built by the ledger project's own
release workflow from `are-immutable-ledger` tag `v0.3.1`, both multi-arch and
labelled with `org.opencontainers.image.{source,version,revision}`:

```text
ghcr.io/jkershawrh/are-immutable-ledger:0.3.1
  linux/amd64  sha256:e4ea0d92d49e6d5431004bac70adde029711ac8d1b391ae3ea540dbbac4ab209
  linux/arm64  sha256:38997f98c7fd82a5ede83ca5b07df7f212a54f88f2fe5f566f99248b55fa57b7

ghcr.io/jkershawrh/are-ledger-gateway:0.3.1
  linux/amd64  sha256:eff720a8a6edba2084163aed9018479872dbd581f559f406dbbaa4e3d3f14559
  linux/arm64  sha256:204d56ce4b49eb9dfb6a871568858598a8bd803e60b7bfb208d0e74100c5ee2f
```

Check that the tag still resolves to the digest for your architecture before
relying on it — a moved tag is what a supply-chain attack against this
quickstart looks like:

```bash
podman pull --platform linux/amd64 ghcr.io/jkershawrh/are-immutable-ledger:0.3.1
podman image inspect --format '{{.Digest}}' ghcr.io/jkershawrh/are-immutable-ledger:0.3.1
```

Build them yourself if your policy forbids third-party registries. Both
`Dockerfile`s live in `are-immutable-ledger` (the ledger at the repository root,
the gateway at `api/Dockerfile`), and `deploy.sh` accepts replacements:

```bash
LEDGER_IMAGE=quay.io/you/are-immutable-ledger:dev \
GATEWAY_IMAGE=quay.io/you/are-ledger-gateway:dev \
./openshift/deploy.sh
```

If the cluster cannot reach `ghcr.io`, or your policy says the images must live
in a registry you control, mirror them instead of rebuilding. The script copies
the manifest lists, so both architectures survive the move:

```bash
podman login quay.io          # or your registry
./openshift/mirror-images.sh quay.io/your-org
```

It prints the `LEDGER_IMAGE` and `GATEWAY_IMAGE` exports to use, and checks the
destination index afterwards so a single-architecture copy cannot pass silently.
Create the two destination repositories first — most registries refuse to create
them on push. Run it with `--dry-run` to see the destination references before
anything is uploaded.

Scan whatever you deploy. The ledger is built from a Cargo-locked dependency
set and the gateway from a pinned Python base image, and neither is scanned on
your behalf by this quickstart: run your own `trivy image`, `grype` or registry
scanner against them and against your own rebuilds, and treat a finding in the
ledger or gateway as a finding in the audit evidence you produce from it.

## Tags

- **Title:** Deploy tamper-evident audit trails for AI agent decisions
- **Description:** Give auditors proof of what your AI agents did. Write decisions to a tamper-evident, append-only ledger, then verify the exported evidence offline.
- **Industry:** Banking and securities
- **Product:** Red Hat OpenShift
- **Use case:** Security, compliance, audit
- **Partner:** Intel
- **Contributor org:** Red Hat
