#!/usr/bin/env bash
# Print oracle CI scope: "full" or "smoke".
# Usage: catalog-oracle-scope.sh <event_name> <changed_paths_newline_list>
# event_name: push | pull_request | …
set -euo pipefail

event="${1:-pull_request}"
paths="${2:-}"

if [[ "$event" != "pull_request" ]]; then
	printf 'full\n'
	exit 0
fi

# Paths that can change legacy↔catalog parity or the gate itself.
if printf '%s\n' "$paths" | grep -E -q \
	'^(modules/catalog|test/xqs/catalog|test/catalog-reviewed|scripts/run-catalog-oracle\.sh|scripts/catalog-oracle-scope\.sh|test/CATALOG_ORACLE|test/gate-catalog-oracle|test/catalog-oracle-scope\.bats|\.github/workflows/exist\.yml|\.github/actions/exist-ci-stack/)'; then
	printf 'full\n'
	exit 0
fi

printf 'smoke\n'
