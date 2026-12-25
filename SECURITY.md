# Security policy

Agent Inventory reads configuration files that can hold secrets, so these reports have priority.

## Reporting a problem

Please do not open a public issue. Use
[private vulnerability reporting](https://github.com/BorjaDelgadoDev/agent-inventory/security/advisories/new) and
include the steps to reproduce it. Use invented values, never real secrets.

## What counts

- A secret (token, password, command argument or value of a variable) that ends up in the generated files.
- A file in a cloned project that makes the scanner run something or write outside its output folder.
- The app or the scanner changing your configuration or making network requests.

## Supported versions

Only the latest release gets fixes. To update, download it from Releases, run `brew upgrade --cask agent-inventory`, or run `git pull` and `./scripts/install.sh`.
