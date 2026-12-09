-- The ledger service connects as this restricted role: INSERT and SELECT on
-- ledger_entries, and nothing else. It verifies that at startup and refuses to
-- serve if the grants are wider than this.
--
-- Unlike the upstream development bootstrap, no password is set here. The
-- deployment's init hook (openshift/init/apply.sh) sets one from the
-- `ledger-db` Secret, so no credential ever lives in this file.
CREATE ROLE ledger_app WITH LOGIN;

GRANT USAGE ON SCHEMA are_ledger TO ledger_app;
GRANT INSERT, SELECT ON are_ledger.ledger_entries TO ledger_app;
GRANT INSERT, SELECT, UPDATE ON are_ledger.ledger_write_outbox TO ledger_app;
GRANT INSERT, SELECT, UPDATE ON are_ledger.ledger_chain_tips TO ledger_app;

-- Explicitly do NOT grant UPDATE or DELETE on ledger_entries to ledger_app.
-- The ledger service verifies this at startup.
