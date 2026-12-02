#!/usr/bin/env bats

# Hermetic: oracle full vs smoke scope from a changed-path list (no git, no eXist).

SCOPE="$BATS_TEST_DIRNAME/../scripts/catalog-oracle-scope.sh"

@test "scope script exists and is executable" {
	[ -x "$SCOPE" ]
}

@test "push event is always full" {
	run "$SCOPE" push $'controller.xql\nabout.html'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}

@test "PR with only controller is smoke" {
	run "$SCOPE" pull_request $'controller.xql\nresources/css/style.css'
	[ "$status" -eq 0 ]
	[ "$output" = "smoke" ]
}

@test "PR touching catalog.xqm is full" {
	run "$SCOPE" pull_request $'modules/catalog.xqm\ncontroller.xql'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}

@test "PR touching catalog-legacy is full" {
	run "$SCOPE" pull_request $'modules/catalog-legacy.xqm'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}

@test "PR touching reviewed mismatches is full" {
	run "$SCOPE" pull_request $'test/catalog-reviewed-mismatches.xml'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}

@test "PR touching exist workflow is full" {
	run "$SCOPE" pull_request $'.github/workflows/exist.yml'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}

@test "PR touching run-catalog-oracle.sh is full" {
	run "$SCOPE" pull_request $'scripts/run-catalog-oracle.sh'
	[ "$status" -eq 0 ]
	[ "$output" = "full" ]
}
