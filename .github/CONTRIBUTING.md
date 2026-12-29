# Contributing to Database

Start with the [build guide](../docs/BUILD.md). Keep a pull request focused on one change. Explain the user-visible effect, identify the devices or emulators you tested and include a regression test for a bug fix where possible.

Use fictional data for documents, screenshots and test accounts. Keep signing keys, account configuration, backup files, personal data and release binaries out of the repository. Include origin and licence information when adding a dependency or asset.

Run `python3 scripts/check_source.py` after staging changes. Then run the relevant Flutter or native tests. If editing storage or sync code, test upgrade and restore using a disposable vault.

For confidential issues, follow the [security reporting guide](../SECURITY.md).
