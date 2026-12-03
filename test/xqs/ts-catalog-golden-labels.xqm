xquery version "3.1" encoding "UTF-8";

(:~
 : Golden-set label gate: a small pinned set of expected labels, checked
 : against `catalog:record-label` (records) and `catalog:institutions("catalog")`
 : (institutions). Replaces the legacy-vs-catalog walk on routine CI; the
 : walk is manual dispatch only.
 :
 : Neither resolver reads `title[@type="full"]`, so the set stays valid when the
 : titles-off expanded corpus lands.
 :
 : Fixture: `catalog-golden-labels.xml` beside this module, TEI namespace
 : (`t:goldenLabels/t:item[@corresp][@kind]`). The TEI namespace matches the
 : lists the catalog reads (`t:item` in lists/institutions.xml and
 : lists/deleted.xml). Seed with `scripts/seed-catalog-golden-labels.xq`.
 :
 : A failing mismatch row means either the label rules changed (review the
 : diff, then re-seed) or the corpus changed (re-seed or swap the id).
 :)
module namespace tsgolden = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-catalog-golden-labels";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";
import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "../../modules/config.xqm";

declare variable $tsgolden:fixture-path as xs:string := $config:app-root || "/test/xqs/catalog-golden-labels.xml";

(:~
 : Fixture items, or empty when the fixture is not deployed.
 : Absence is reported by `tsgolden:fixture-has-rows`, not by an XQuery error,
 : so the failure names the cause.
 :)
declare %private function tsgolden:items() as element(t:item)* {
	if (doc-available($tsgolden:fixture-path)) then
		doc($tsgolden:fixture-path)/t:goldenLabels/t:item
	else (
	)
};

declare %private function tsgolden:row($id as xs:string, $expected as xs:string, $actual as xs:string) as xs:string {
	$id || " | " || $expected || " | " || $actual
};

(:~
 : Drifted rows as `id | expected | actual`, one string per row, so a CI
 : failure prints every row that moved. Empty when all rows match.
 :)
declare %test:assertEmpty function tsgolden:label-mismatches() as xs:string* {
	let $items := tsgolden:items()
	(: Bound once: without a baked artifact the institutions list is rebuilt from raw TEI on every call. :)
	let $institutions := catalog:institutions("catalog")
	for $item in $items
	let $id := string($item/@corresp)
	let $expected := normalize-space($item)
	let $actual := try {
		switch (string($item/@kind))
			case "record" return
				normalize-space(string(catalog:record-label($id)))
			case "institution" return
				normalize-space(string(($institutions[@xml:id = $id])[1]))
			default return
				"unknown kind " || string($item/@kind)
	} catch * { "ERROR: " || string($err:code) || " " || string($err:description) }
	where $actual ne $expected
	return tsgolden:row($id, $expected, $actual)
};

(:~
 : Guards a vacuous pass: a missing or truncated fixture makes the mismatch
 : test succeed with nothing to compare.
 :)
declare %test:assertTrue function tsgolden:fixture-has-rows() as xs:boolean {
	let $items := tsgolden:items()
	return count($items) ge 100 and exists($items[@kind = "record"]) and exists($items[@kind = "institution"])
};

(:~
 : Record ids that no longer resolve in expanded. This is corpus drift, not a
 : label-rule change: re-seed or swap the id.
 :)
declare %test:assertEmpty function tsgolden:record-ids-resolve-in-expanded() as xs:string* {
	for $item in tsgolden:items()[@kind = "record"]
	let $id := string($item/@corresp)
	where empty(($catalog:expanded/id($id))[self::t:TEI])
	return "corpus drift: golden record id not in expanded: " || $id
};
