xquery version "3.1";

(:~
 : Parity oracle. Compares resolved labels and bibliography entries for
 : backend-a and backend-b over expanded ids and bm: pointers.
 : A mismatch is unreviewed unless catalog-reviewed-mismatches.xml triages it
 : better, worse, or neutral (optional @backendA/@backendB pin live values).
 : Does not disable the optimizer.
 :)

declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace exist = "http://exist.sourceforge.net/NS/exist";
declare namespace request = "http://exist-db.org/xquery/request";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";
import module namespace oraclelib = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-oracle-lib" at "xmldb:exist:///db/apps/BetMasWeb/test/xqs/catalog-oracle-lib.xqm";

declare option output:method "json";
declare option output:media-type "application/json";

(:~
 : First backend. Request parameter "backend-a" overrides this.
 : Default artifact (Debake Arm A: labels.xml / institutions.xml maps).
 : "legacy" remains available for freeze-era compares.
 :)
declare variable $backend-a external := "artifact";

(:~
 : Second backend. Request parameter "backend-b" overrides this. Default catalog.
 :)
declare variable $backend-b external := "catalog";

declare variable $effective-backend-a := try { request:get-parameter("backend-a", $backend-a) } catch * { $backend-a };

declare variable $effective-backend-b := try { request:get-parameter("backend-b", $backend-b) } catch * { $backend-b };

(:~
 : Optional cap for a local or CI smoke run. Empty or non-positive means the
 : full id space. Request parameter "limit" overrides this external variable.
 :)
declare variable $limit external := ();

(:~
 : 1-based start into the institutions→titles→bibl case list. Used with limit
 : for chunked CI runs so each REST call can finish and log progress.
 : Request parameter "start" overrides this external variable.
 :)
declare variable $start external := 1;

declare variable $effective-limit := try {
	let $p := request:get-parameter("limit", ())
	return if (exists($p) and $p castable as xs:integer) then
		xs:integer($p)
	else if (exists($limit) and $limit castable as xs:integer) then
		xs:integer($limit)
	else (
	)
} catch * { () };

declare variable $effective-start := try {
	let $p := request:get-parameter("start", ())
	let $n := if (exists($p) and $p castable as xs:integer) then
		xs:integer($p)
	else if (exists($start) and $start castable as xs:integer) then
		xs:integer($start)
	else
		1
	return if ($n lt 1) then
		1
	else
		$n
} catch * { 1 };

declare variable $reviewed-path := "/db/apps/BetMasWeb/test/catalog-reviewed-mismatches.xml";

declare variable $reviewed := if (doc-available($reviewed-path)) then
	doc($reviewed-path)/reviewed-mismatches/mismatch
else (
);

(:~
 : Title labels from catalogs/labels.xml keyed by corresp (Arm A artifact map).
 :)
declare function local:labels-artifact-map() as map(*) {
	if (not(doc-available("/db/apps/catalogs/labels.xml"))) then
		map {}
	else
		map:merge(
			for $item in doc("/db/apps/catalogs/labels.xml")//*[@corresp]
			return map:entry(string($item/@corresp), normalize-space(string($item)))
		)
};

(:~
 : Normalized institution labels keyed by @xml:id, built once per backend.
 : artifact = institutions.xml only (no TEI re-derive).
 :)
declare function local:institution-map($backend as xs:string) as map(*) {
	if ($backend = "artifact") then
		if (not(doc-available("/db/apps/catalogs/institutions.xml"))) then
			map {}
		else
			map:merge(
				for $item in doc("/db/apps/catalogs/institutions.xml")//t:item[@xml:id]
				return map:entry(string($item/@xml:id), normalize-space(string($item)))
			)
	else
		map:merge(
			for $item in catalog:institutions($backend)
			return map:entry(string($item/@xml:id), normalize-space(string($item)))
		)
};

(:~
 : Resolves one case through one backend. legacy reaches the frozen
 : pre-Phase-2 chain in catalog-legacy.xqm. catalog uses this phase's own
 : resolution. artifact is bake maps only (titles: labels.xml; bibl falls
 : through to catalog presence — titles are the Arm A cost win).
 : A backend that raises is reported as an ERROR value so one bad identifier
 : cannot silence the whole run.
 :
 : @param $backend "legacy", "catalog", or "artifact"
 : @param $kind "title" or "bibliography" (institutions use local:institution-map, not this)
 : @param $key the id or bm: pointer
 : @param $title-artifact-map prebuilt labels map when backend is artifact; else unused
 : @return the normalized resolved value, or an ERROR string
 :)
declare function local:resolve(
	$backend as xs:string,
	$kind as xs:string,
	$key as xs:string,
	$title-artifact-map as map(*)
) as xs:string {
	if (not($backend = ("legacy", "catalog", "artifact"))) then
		error(xs:QName("oracle:UNKNOWN_BACKEND"), "Unknown oracle backend: " || $backend)
	else
		try {
			if ($kind = "title") then
				if ($backend = "artifact") then
					($title-artifact-map($key), "")[1]
				else
					normalize-space(
						string-join(
							for $item in catalog:label($key, $backend)
							return string($item),
							" "
						)
					)
			else
				(: Phase 4 D1: EthioStudies vs lists markup/citation text may differ;
				   gate presence via non-empty b:citation — see oraclelib:bibl-presence.
				   artifact has no bibl bake — same presence rule as catalog. :)
				let $bibl-backend := if ($backend = "artifact") then
					"catalog"
				else
					$backend
				return oraclelib:bibl-presence(catalog:bibl($key, $bibl-backend))
		} catch * { "ERROR " || $err:code || ": " || $err:description }
};

declare function local:mismatch-entry(
	$kind as xs:string,
	$key as xs:string,
	$a as xs:string,
	$b as xs:string
) as map(*) {
	let $review := $reviewed[@kind = $kind][@key = $key][1]
	return map {
		"kind": $kind,
		"key": $key,
		"backendA": $a,
		"backendB": $b,
		"triage": string($review/@triage),
		"reviewed": oraclelib:review-covers($review, $a, $b),
		"note": string($review/@note)
	}
};

let $institutions-a := local:institution-map($effective-backend-a)
let $institutions-b := local:institution-map($effective-backend-b)
let $titles-artifact-a := if ($effective-backend-a = "artifact") then
	local:labels-artifact-map()
else
	map {}
let $titles-artifact-b := if ($effective-backend-b = "artifact") then
	local:labels-artifact-map()
else
	map {}
let $artifact-ready := not($effective-backend-a = "artifact" or $effective-backend-b = "artifact") or
	(doc-available("/db/apps/catalogs/labels.xml") and count(doc("/db/apps/catalogs/labels.xml")//*[@corresp]) gt 0)
let $title-ids := distinct-values(
	(
		collection("/db/apps/expanded")/t:TEI/@xml:id/string()!normalize-space(.),
		collection("/db/apps/expanded")//t:title[contains(@corresp, "#")]/@corresp/string()!normalize-space(.),
		doc("/db/apps/lists/deleted.xml")//t:item/string()!normalize-space(.)
	)[. ne ""]
)
let $bibliography-ids := distinct-values(
	collection("/db/apps/expanded")//t:ptr[starts-with(@target, "bm:")]/@target/string()
)
let $institution-ids := distinct-values((map:keys($institutions-a), map:keys($institutions-b)))
(: Institutions first so CATALOG_ORACLE_LIMIT smokes still cover HP2. :)
let $all-cases := (
	for $key in $institution-ids
	return map {"kind": "institutions", "key": $key},
	for $key in $title-ids
	return map {"kind": "title", "key": $key},
	for $key in $bibliography-ids
	return map {"kind": "bibliography", "key": $key}
)
let $total-cases := count($all-cases)
let $cases := if (exists($effective-limit) and $effective-limit gt 0) then
	subsequence($all-cases, $effective-start, $effective-limit)
else if ($effective-start gt 1) then
	subsequence($all-cases, $effective-start)
else
	$all-cases
let $mismatches-resolved :=
	for $case in $cases[.?kind = ("title", "bibliography")]
	let $kind := $case?kind
	let $key := $case?key
	let $a := local:resolve($effective-backend-a, $kind, $key, $titles-artifact-a)
	let $b := local:resolve($effective-backend-b, $kind, $key, $titles-artifact-b)
	where $a ne $b
	return local:mismatch-entry($kind, $key, $a, $b)
let $mismatches-institutions :=
	for $case in $cases[.?kind = "institutions"]
	let $key := $case?key
	let $a := ($institutions-a($key), "")[1]
	let $b := ($institutions-b($key), "")[1]
	where $a ne $b
	return local:mismatch-entry("institutions", $key, $a, $b)
let $mismatches := ($mismatches-resolved, $mismatches-institutions)
(: Filter with where — $mismatches[not(.?reviewed)] FORG0006s on boolean sequences in eXist 6. :)
let $unreviewed :=
	for $m in $mismatches
	where $m?reviewed eq false()
	return $m
let $invalid-reviewed-entries :=
	for $r in $reviewed
	where not(oraclelib:valid-review($r))
	return $r
(: Self-check valid-review helpers + fail closed on bad rows in the XML. :)
let $triage-validation-passed := count($invalid-reviewed-entries) eq 0 and
	(
		every
			$review in
			(<mismatch triage="better" />, <mismatch triage="worse" />, <mismatch triage="neutral" />) satisfies
			oraclelib:valid-review($review)
	) and
	not(oraclelib:valid-review(<mismatch />)) and
	not(oraclelib:valid-review(<mismatch triage="invalid" />))
return serialize(
	map {
		"backendA": $effective-backend-a,
		"backendB": $effective-backend-b,
		"comparisonMode": "resolved-values+bibl-presence",
		"artifactReady": $artifact-ready,
		"limit":
			if (exists($effective-limit)) then
				$effective-limit
			else (
			),
		"start": $effective-start,
		"totalCases": $total-cases,
		"titleCases": count($title-ids),
		"institutionCases": count($institution-ids),
		"bibliographyCases": count($bibliography-ids),
		"comparedCases": count($cases),
		"resolutionCallsA": count($cases),
		"resolutionCallsB": count($cases),
		"mismatchCount": count($mismatches),
		"unreviewedCount": count($unreviewed),
		"invalidReviewedEntries": count($invalid-reviewed-entries),
		"triageValidationPassed": $triage-validation-passed,
		"mismatches": array { $mismatches }
	},
	map {"method": "json"}
)
