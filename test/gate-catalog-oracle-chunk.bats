#!/usr/bin/env bats

# Hermetic checks for chunk merge + REST chunk planning (no eXist).

setup() {
	load_chunk_helpers
}

load_chunk_helpers() {
	# shellcheck disable=SC1091
	eval "$(
		sed -n \
			-e '/^catalog_oracle_merge_chunks()/,/^}/p' \
			-e '/^catalog_oracle_chunk_plan()/,/^}/p' \
			"$BATS_TEST_DIRNAME/../scripts/run-catalog-oracle.sh"
	)"
}

@test "merge sums comparedCases and concatenates mismatches" {
	printf '%s\n' '{
		"backendA": "legacy",
		"backendB": "catalog",
		"comparisonMode": "resolved-values+bibl-presence",
		"artifactReady": true,
		"limit": 2,
		"start": 1,
		"totalCases": 10,
		"titleCases": 8,
		"institutionCases": 1,
		"bibliographyCases": 1,
		"comparedCases": 2,
		"resolutionCallsA": 2,
		"resolutionCallsB": 2,
		"mismatchCount": 1,
		"unreviewedCount": 1,
		"invalidReviewedEntries": 0,
		"triageValidationPassed": true,
		"mismatches": [
			{"kind": "title", "key": "A", "reviewed": false, "backendA": "x", "backendB": "y"}
		]
	}' >"$BATS_TEST_TMPDIR/c1.json"
	printf '%s\n' '{
		"backendA": "legacy",
		"backendB": "catalog",
		"comparisonMode": "resolved-values+bibl-presence",
		"artifactReady": true,
		"limit": 2,
		"start": 3,
		"totalCases": 10,
		"titleCases": 8,
		"institutionCases": 1,
		"bibliographyCases": 1,
		"comparedCases": 2,
		"resolutionCallsA": 2,
		"resolutionCallsB": 2,
		"mismatchCount": 1,
		"unreviewedCount": 0,
		"invalidReviewedEntries": 0,
		"triageValidationPassed": true,
		"mismatches": [
			{"kind": "title", "key": "B", "reviewed": true, "backendA": "p", "backendB": "q"}
		]
	}' >"$BATS_TEST_TMPDIR/c2.json"

	catalog_oracle_merge_chunks "$BATS_TEST_TMPDIR/out.json" \
		"$BATS_TEST_TMPDIR/c1.json" "$BATS_TEST_TMPDIR/c2.json"

	[ "$(jq -r .comparedCases "$BATS_TEST_TMPDIR/out.json")" -eq 4 ]
	[ "$(jq -r .mismatchCount "$BATS_TEST_TMPDIR/out.json")" -eq 2 ]
	[ "$(jq -r .unreviewedCount "$BATS_TEST_TMPDIR/out.json")" -eq 1 ]
	[ "$(jq -r .totalCases "$BATS_TEST_TMPDIR/out.json")" -eq 10 ]
	[ "$(jq -r .start "$BATS_TEST_TMPDIR/out.json")" -eq 1 ]
	[ "$(jq -r .artifactReady "$BATS_TEST_TMPDIR/out.json")" = "true" ]
	[ "$(jq -r '.mismatches | length' "$BATS_TEST_TMPDIR/out.json")" -eq 2 ]
}

@test "merge artifactReady is false if any chunk lacks it" {
	printf '%s\n' '{
		"backendA": "artifact",
		"backendB": "catalog",
		"comparisonMode": "resolved-values+bibl-presence",
		"artifactReady": true,
		"comparedCases": 1,
		"resolutionCallsA": 1,
		"resolutionCallsB": 1,
		"titleCases": 1,
		"institutionCases": 0,
		"bibliographyCases": 0,
		"totalCases": 2,
		"invalidReviewedEntries": 0,
		"triageValidationPassed": true,
		"mismatches": []
	}' >"$BATS_TEST_TMPDIR/c1.json"
	printf '%s\n' '{
		"backendA": "artifact",
		"backendB": "catalog",
		"comparisonMode": "resolved-values+bibl-presence",
		"artifactReady": false,
		"comparedCases": 1,
		"resolutionCallsA": 1,
		"resolutionCallsB": 1,
		"titleCases": 1,
		"institutionCases": 0,
		"bibliographyCases": 0,
		"totalCases": 2,
		"invalidReviewedEntries": 0,
		"triageValidationPassed": true,
		"mismatches": []
	}' >"$BATS_TEST_TMPDIR/c2.json"

	catalog_oracle_merge_chunks "$BATS_TEST_TMPDIR/out.json" \
		"$BATS_TEST_TMPDIR/c1.json" "$BATS_TEST_TMPDIR/c2.json"

	[ "$(jq -r .artifactReady "$BATS_TEST_TMPDIR/out.json")" = "false" ]
}

@test "merge fails on empty file list" {
	run catalog_oracle_merge_chunks "$BATS_TEST_TMPDIR/out.json"
	[ "$status" -ne 0 ]
}

@test "chunk plan covers total with last short window" {
	# chunk_size=3 total=7 → starts 1,4,7 with limits 3,3,1
	run catalog_oracle_chunk_plan 3 7 ""
	[ "$status" -eq 0 ]
	[ "$output" = $'1 3\n4 3\n7 1' ]
}

@test "chunk plan respects overall LIMIT" {
	run catalog_oracle_chunk_plan 5 100 8
	[ "$status" -eq 0 ]
	[ "$output" = $'1 5\n6 3' ]
}
