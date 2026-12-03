#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
QUERY="$ROOT/test/xqs/catalog-parity-oracle.xq"
OUT="${CATALOG_ORACLE_OUT:-$ROOT/test/catalog-oracle-result.json}"

# Defaults: artifact vs catalog (Debake Arm A). Override A=legacy for freeze-era.
# Local runs keep xst transport.
: "${EXISTDB_SERVER:=http://127.0.0.1:8082/exist}"
: "${EXISTDB_USER:=admin}"
: "${EXISTDB_PASS:=}"
: "${CATALOG_BACKEND_A:=artifact}"
: "${CATALOG_BACKEND_B:=catalog}"
: "${CATALOG_ORACLE_TRANSPORT:=xst}"
: "${CATALOG_ORACLE_LIMIT:=}"
: "${CATALOG_ORACLE_TIMEOUT:=3600}"
# When set (positive int), REST runs in chunks of this size with progress lines.
# Empty = single request (xst always single; pass limit/start via bind if needed).
: "${CATALOG_ORACLE_CHUNK:=}"
# Fail on unreviewed when set to 1 (default: warn only).
: "${CATALOG_ORACLE_STRICT:=0}"
export EXISTDB_SERVER EXISTDB_USER EXISTDB_PASS

# Hard fail: invalid Accepts, broken triage helper, or vacuous run.
# Soft (warn): unreviewedCount > 0 unless CATALOG_ORACLE_STRICT=1.
catalog_oracle_gate_ok() {
	jq -e '
		.invalidReviewedEntries == 0
		and .triageValidationPassed == true
		and .resolutionCallsA > 0
		and .resolutionCallsB > 0
		and (
			((.backendA // "") != "artifact" and (.backendB // "") != "artifact")
			or (.artifactReady == true)
		)
	' "$1" >/dev/null
}

catalog_oracle_print_report() {
	local out="$1"
	local unreviewed
	unreviewed="$(jq -r '.unreviewedCount // 0' "$out")"

	printf 'catalog oracle: compared=%s (titles=%s institutions=%s bibl=%s) mismatches=%s unreviewed=%s invalidReviewed=%s mode=%s\n' \
		"$(jq -r '.comparedCases // .resolutionCallsA' "$out")" \
		"$(jq -r '.titleCases' "$out")" \
		"$(jq -r '.institutionCases // 0' "$out")" \
		"$(jq -r '.bibliographyCases' "$out")" \
		"$(jq -r '.mismatchCount' "$out")" \
		"$unreviewed" \
		"$(jq -r '.invalidReviewedEntries // 0' "$out")" \
		"$(jq -r '.comparisonMode' "$out")"

	if [[ "$unreviewed" -eq 0 ]]; then
		return 0
	fi

	printf '\n'
	printf 'UNREVIEWED mismatches (%s) — actionable:\n' "$unreviewed"
	printf '  1. Triage each row (Accept / fix selectors / fix data).\n'
	printf '  2. For Accept: add a pinned row to test/catalog-reviewed-mismatches.xml\n'
	printf '     (see suggested XML below). Re-run the gate after merge.\n'
	printf '\n'
	printf 'KIND\tKEY\tA\tB\n'
	# Use a rare separator so empty A/B cells survive (tsv + read collapses them).
	jq -r '
		.mismatches[]
		| select(.reviewed == false)
		| [
				.kind,
				.key,
				(.backendA // ""),
				(.backendB // "")
			]
		| join("\u001f")
	' "$out" | while IFS=$'\x1f' read -r kind key a b; do
		printf '%s\t%s\t%s\t%s\n' "$kind" "$key" "$a" "$b"
	done

	printf '\nSuggested Accept rows (edit triage/note before committing):\n'
	local today
	today="$(date -u +%Y-%m-%d)"
	jq -r --arg today "$today" '
		.mismatches[]
		| select(.reviewed == false)
		| "<mismatch kind=\"\(.kind)\" key=\"\(.key)\" triage=\"neutral\" backendA=\"\(.backendA // "" | gsub("&"; "&amp;") | gsub("\""; "&quot;"))\" backendB=\"\(.backendB // "" | gsub("&"; "&amp;") | gsub("\""; "&quot;"))\" note=\"TODO triage \($today)\" />"
	' "$out"

	# GitHub Actions annotations (no-op locally).
	if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
		local line
		while IFS= read -r line; do
			# Escape % and newlines for workflow commands.
			line="${line//'%'/'%25'}"
			line="${line//$'\r'/'%0D'}"
			line="${line//$'\n'/'%0A'}"
			printf '::warning title=Catalog oracle unreviewed::%s\n' "$line"
		done < <(jq -r '
			.mismatches[]
			| select(.reviewed == false)
			| "\(.kind) \(.key): A=\(.backendA // "") B=\(.backendB // "") — add Accept or fix"
		' "$out")
		printf '::warning title=Catalog oracle::%s unreviewed mismatch(es); build continues (set CATALOG_ORACLE_STRICT=1 to fail). Artifact: catalog-oracle-result\n' "$unreviewed"
	fi
}

catalog_oracle_rest_once() {
	local start="$1"
	local limit="${2:-}"
	local dest="$3"
	local args=(
		--fail --silent --show-error
		--user "$EXISTDB_USER:$EXISTDB_PASS"
		--get
		--max-time "$CATALOG_ORACLE_TIMEOUT"
		--data-urlencode "backend-a=$CATALOG_BACKEND_A"
		--data-urlencode "backend-b=$CATALOG_BACKEND_B"
		--data-urlencode "start=$start"
	)
	if [[ -n "$limit" ]]; then
		args+=(--data-urlencode "limit=$limit")
	fi
	# Progress to stderr so piping stdout stays JSON-clean when needed.
	printf 'catalog oracle: REST start=%s limit=%s timeout=%ss\n' \
		"$start" "${limit:-none}" "$CATALOG_ORACLE_TIMEOUT" >&2
	curl "${args[@]}" \
		"$EXISTDB_SERVER/rest/db/apps/BetMasWeb/test/xqs/catalog-parity-oracle.xq" |
		jq -r 'if type == "string" then fromjson else . end' >"$dest"
	printf 'catalog oracle: chunk done start=%s compared=%s totalCases=%s mismatches=%s\n' \
		"$(jq -r '.start // empty' "$dest")" \
		"$(jq -r '.comparedCases // 0' "$dest")" \
		"$(jq -r '.totalCases // 0' "$dest")" \
		"$(jq -r '.mismatchCount // 0' "$dest")" >&2
}

catalog_oracle_merge_chunks() {
	local dest="$1"
	shift
	jq -s '
		if length == 0 then
			error("catalog oracle: no chunk results to merge")
		else
			.[0] as $first
			| {
					backendA: $first.backendA,
					backendB: $first.backendB,
					comparisonMode: $first.comparisonMode,
					artifactReady: (all(.[]; (.artifactReady // false) == true)),
					limit: $first.limit,
					start: 1,
					totalCases: $first.totalCases,
					titleCases: $first.titleCases,
					institutionCases: $first.institutionCases,
					bibliographyCases: $first.bibliographyCases,
					comparedCases: (map(.comparedCases // 0) | add),
					resolutionCallsA: (map(.resolutionCallsA // 0) | add),
					resolutionCallsB: (map(.resolutionCallsB // 0) | add),
					mismatches: [.[].mismatches[]?],
					invalidReviewedEntries: ([.[].invalidReviewedEntries] | max),
					triageValidationPassed: (all(.[]; .triageValidationPassed == true))
				}
			| .mismatchCount = (.mismatches | length)
			| .unreviewedCount = ([.mismatches[] | select(.reviewed == false)] | length)
		end
	' "$@" >"$dest"
}

# Emit "start limit" lines (1-based) covering 1..cap where
# cap = min(total, overall_limit) when overall_limit is set, else total.
catalog_oracle_chunk_plan() {
	local chunk_size="$1"
	local total="$2"
	local overall_limit="${3:-}"
	local cap="$total"
	local start=1
	local this remaining

	if [[ ! "$chunk_size" =~ ^[1-9][0-9]*$ ]]; then
		printf 'catalog oracle: invalid chunk size\n' >&2
		return 1
	fi
	if [[ ! "$total" =~ ^[1-9][0-9]*$ ]]; then
		printf 'catalog oracle: invalid total for chunk plan\n' >&2
		return 1
	fi
	if [[ -n "$overall_limit" ]]; then
		if [[ ! "$overall_limit" =~ ^[1-9][0-9]*$ ]]; then
			printf 'catalog oracle: invalid overall limit\n' >&2
			return 1
		fi
		if ((overall_limit < cap)); then
			cap=$overall_limit
		fi
	fi

	while ((start <= cap)); do
		this=$chunk_size
		remaining=$((cap - start + 1))
		if ((remaining < this)); then
			this=$remaining
		fi
		printf '%s %s\n' "$start" "$this"
		start=$((start + this))
	done
}

if [[ "$CATALOG_ORACLE_TRANSPORT" == "rest" ]]; then
	if [[ -n "${CATALOG_ORACLE_CHUNK:-}" && "$CATALOG_ORACLE_CHUNK" =~ ^[1-9][0-9]*$ ]]; then
		chunk_size="$CATALOG_ORACLE_CHUNK"
		tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/catalog-oracle.XXXXXX")"
		trap 'rm -rf "$tmpdir"' EXIT
		files=()
		n=0
		# First chunk discovers totalCases; remaining windows come from the plan.
		first_limit=$chunk_size
		if [[ -n "$CATALOG_ORACLE_LIMIT" ]]; then
			if ((CATALOG_ORACLE_LIMIT < first_limit)); then
				first_limit=$CATALOG_ORACLE_LIMIT
			fi
		fi
		n=1
		chunk_out="$tmpdir/chunk-$(printf '%04d' "$n").json"
		catalog_oracle_rest_once 1 "$first_limit" "$chunk_out"
		files+=("$chunk_out")
		compared="$(jq -r '.comparedCases // 0' "$chunk_out")"
		total="$(jq -r '.totalCases // 0' "$chunk_out")"
		if [[ "$compared" -eq 0 || "$total" -eq 0 ]]; then
			printf 'catalog oracle: empty first chunk — stopping\n' >&2
			catalog_oracle_merge_chunks "$OUT" "${files[@]}"
		else
			while read -r start this_limit; do
				if [[ "$start" -eq 1 ]]; then
					continue
				fi
				n=$((n + 1))
				chunk_out="$tmpdir/chunk-$(printf '%04d' "$n").json"
				catalog_oracle_rest_once "$start" "$this_limit" "$chunk_out"
				files+=("$chunk_out")
			done < <(catalog_oracle_chunk_plan "$chunk_size" "$total" "${CATALOG_ORACLE_LIMIT:-}")
			catalog_oracle_merge_chunks "$OUT" "${files[@]}"
			printf 'catalog oracle: merged %s chunk(s)\n' "$n" >&2
		fi
	else
		catalog_oracle_rest_once 1 "${CATALOG_ORACLE_LIMIT:-}" "$OUT"
	fi
else
	bind=$(jq -nc \
		--arg a "$CATALOG_BACKEND_A" \
		--arg b "$CATALOG_BACKEND_B" \
		--argjson lim "${CATALOG_ORACLE_LIMIT:-null}" \
		--argjson st "${CATALOG_ORACLE_START:-1}" \
		'{ "backend-a": $a, "backend-b": $b, start: $st } + (if $lim == null then {} else { limit: $lim } end)')
	xst run --file "$QUERY" --bind "$bind" >"$OUT"
fi

catalog_oracle_print_report "$OUT"

if ! catalog_oracle_gate_ok "$OUT"; then
	printf '\ncatalog oracle: HARD FAIL (invalid Accepts, triage helper, or vacuous run)\n' >&2
	exit 1
fi

if [[ "$(jq -r '.unreviewedCount // 0' "$OUT")" -gt 0 ]]; then
	if [[ "$CATALOG_ORACLE_STRICT" == "1" ]]; then
		printf '\ncatalog oracle: STRICT fail on unreviewedCount (CATALOG_ORACLE_STRICT=1)\n' >&2
		exit 1
	fi
	printf '\ncatalog oracle: WARN — unreviewed mismatches (not failing the job)\n'
fi
