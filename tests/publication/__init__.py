"""Publication gate: README shape, tags, links and the walkthrough media.

Run it with pytest:

    make test-publication

The suite is written against pytest, which `make test` deliberately does not
need. `load_tests` below is what keeps the two apart: unittest discovery walks
into this directory, finds an empty suite, and never imports the pytest module,
so the offline contract tests stay runnable with the standard library alone.
"""

import unittest


def load_tests(loader, tests, pattern):
    """Report no unittest tests here; pytest collects this directory instead."""
    return unittest.TestSuite()
