# agent-audit-trail -- shared Makefile
#
# The tests are offline contract tests: no ledger, no network, no
# third-party packages. Run: make test

PYTHON ?= python3
PYTEST ?= $(PYTHON) -m pytest

.PHONY: help test test-publication lint lint-shell clean deploy delete seed verify audit-claims

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  %-24s %s\n", $$1, $$2}'

test: ## Run the offline contract tests
	$(PYTHON) -m unittest discover -s tests -v

test-publication: ## Validate the README, tags and media assets (needs pytest)
	$(PYTEST) tests/publication/ -v --tb=short

lint: ## Lint Python (ruff) with the same selection CI enforces
	$(PYTHON) -m ruff check . --select F401,F841 --line-length 100

lint-shell: ## Lint shell scripts (not run by CI; needs shellcheck installed)
	shellcheck openshift/*.sh demo.sh

deploy: ## Deploy on OpenShift (see openshift/deploy.sh for options)
	./openshift/deploy.sh

delete: ## Delete the deployment (preserves the data volume)
	oc delete project agent-audit-trail

seed: ## Write sample agent decisions to the ledger
	$(PYTHON) seed_demo.py

verify: ## Verify the hash chain offline from an exported bundle
	$(PYTHON) ledger_verify.py --bundle fixtures/praxis-evidence.json

clean: ## Remove local virtualenv and caches
	rm -rf .venv __pycache__ .pytest_cache

audit-claims: ## List claims in the registry that are not verified
	@python3 -c "import yaml,sys; claims=yaml.safe_load(open('tests/claim_registry.yaml'))['claims']; unverified=[c for c in claims if not c.get('verified')]; [print(f'UNVERIFIED: {c[\"id\"]}: {c[\"value\"]}') for c in unverified]; print(f'{len(claims)} claims, {len(unverified)} unverified'); sys.exit(1 if unverified else 0)" 2>/dev/null || echo "Install pyyaml for claim auditing"
