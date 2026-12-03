xquery version "3.1" encoding "UTF-8";

(:~
 : Behavioral contract shared by the legacy and catalog backends.
 : The two-argument overloads are the test seam; production consumers
 : use the one-argument functions and their configured backend.
 :
 : Each case is asserted per backend rather than with a single `every`, so a
 : failure names the backend that broke and a backend cannot pass by being
 : vacuously equal to the other one.
 :)
module namespace tscatalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-catalog-contract";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace b = "betmas.biblio";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";
declare namespace util = "http://exist-db.org/xquery/util";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";
import module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places" at "../../modules/catalog-places.xqm";

declare %private function tscatalog:text($label as item()*) as xs:string {
	normalize-space(string-join($label!string(.), " "))
};

(:~
 : First id from lists/deleted.xml. Prefer a tombstone that still has a
 : formerlyAlsoListedAs self-loop in expanded (bare id or URL-suffixed);
 : otherwise any deleted id — permanent-deletion notices still terminate.
 :)
declare %private function tscatalog:lists-deleted-id() as xs:string? {
	let $deleted := doc("/db/apps/lists/deleted.xml")
	let $self-loop := (
		for $rel in collection("/db/apps/expanded")//t:relation[@name = "betmas:formerlyAlsoListedAs"]
		let $active := normalize-space($rel/@active)
		let $passive := normalize-space($rel/@passive)
		let $id := replace($passive, "^https?://[^/]+/", "")
		where $active ne "" and $active = $passive and $id ne "" and exists($deleted//t:item[. = $id])
		return $id
	)[1]
	return ($self-loop, ($deleted//t:item/normalize-space(.))[. ne ""][1])[1]
};

(: Same resolution as catalog:expanded-sha(), which is private. :)
declare %private function tscatalog:live-expanded-sha() as xs:string? {
	let $path := "/db/apps/catalogs/expanded-sha.txt"
	let $sha := if (util:binary-doc-available($path)) then
		util:binary-to-string(util:binary-doc($path))
	else if (unparsed-text-available($path)) then
		unparsed-text($path)
	else (
	)
	return $sha!normalize-space(normalize-unicode(., "NFC"))
};

declare
	%test:args("legacy") %test:assertEquals("Exodus") %test:args("catalog") %test:assertEquals("Exodus")
function tscatalog:label-resolves-a-record($backend as xs:string) as xs:string {
	tscatalog:text(catalog:label("LIT1367Exodus", $backend))
};

declare
	%test:args("legacy")
	%test:assertEquals("Exodus|Habta Śǝllāse")
	%test:args("catalog")
	%test:assertEquals("Exodus|Habta Śǝllāse")
function tscatalog:labels-preserve-input-order($backend as xs:string) as xs:string {
	string-join(catalog:labels(("LIT1367Exodus", "PRS11160HabtaS"), $backend)!normalize-space(string(.)), "|")
};

(:~
 : A trailing "#" is authored noise, not a fragment reference.
 :)
declare
	%test:args("legacy") %test:assertEquals("Senodos") %test:args("catalog") %test:assertEquals("Senodos")
function tscatalog:label-ignores-a-trailing-hash($backend as xs:string) as xs:string {
	tscatalog:text(catalog:label("LIT2317Senodo#", $backend))
};

(:~
 : "id#subid" composes the record label with the anchor label. Asserted
 : structurally because the anchor text is corpus data, not a fixture.
 :)
declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:label-composes-record-and-anchor($backend as xs:string) as xs:boolean {
	let $composed := tscatalog:text(catalog:label("LIT1367Exodus#Ex1", $backend))
	return starts-with($composed, "Exodus: ") and string-length($composed) gt string-length("Exodus: ")
};

(:~
 : An unresolvable main id must say so rather than return nothing.
 :)
declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:label-reports-an-unknown-main-id($backend as xs:string) as xs:boolean {
	contains(tscatalog:text(catalog:label("LIT0000NoSuchRecord#t1", $backend)), "No item: LIT0000NoSuchRecord")
};

declare
	%test:args("legacy") %test:assertEquals("no id") %test:args("catalog") %test:assertEquals("no id")
function tscatalog:empty-id-is-marked($backend as xs:string) as xs:string {
	tscatalog:text(catalog:label("", $backend))
};

declare
	%test:args("legacy")
	%test:assertEquals("no item yet with id #")
	%test:args("catalog")
	%test:assertEquals("no item yet with id #")
function tscatalog:bare-hash-is-marked($backend as xs:string) as xs:string {
	tscatalog:text(catalog:label("#", $backend))
};

declare
	%test:args("legacy")
	%test:assertEquals("La Synthaxe du Codex UniCont1")
	%test:args("catalog")
	%test:assertEquals("La Synthaxe du Codex UniCont1")
function tscatalog:sdc-ids-are-expanded($backend as xs:string) as xs:string {
	tscatalog:text(catalog:label("sdc:UniCont1", $backend))
};

(:~
 : A deleted id resolves to a notice, never to silence: either the successor
 : form from betmas:formerlyAlsoListedAs, the self-referential-successor form,
 : or the permanent-deletion form.
 :)
declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:deleted-ids-explain-themselves($backend as xs:string) as xs:boolean {
	let $id := (doc("/db/apps/lists/deleted.xml")//t:item)[1]/string()
	let $label := tscatalog:text(catalog:label($id, $backend))
	return contains($label, "deleted")
};

(:~
 : A deleted id whose only formerlyAlsoListedAs successor is itself must
 : terminate instead of recursing. Target is discovered from live
 : deleted.xml + expanded (not a hardcoded corpus id that may leave lists).
 :)
declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:self-referential-successor-terminates($backend as xs:string) as xs:boolean {
	let $id := tscatalog:lists-deleted-id()
	let $label := tscatalog:text(catalog:label($id, $backend))
	return exists($id) and (contains($label, "deleted") or contains($label, "formerly also listed as"))
};

(:~
 : Both backends route external place ids through catalog-places.xqm, so
 : Web and API cannot disagree about a wd:/gn:/pleiades: label. Uses an id
 : already present in the maintained list, so no HTTP call is made.
 :)
declare %test:assertTrue function tscatalog:external-place-labels-agree-across-backends() as xs:boolean {
	let $ref := (
		doc("/db/apps/lists/placeNamesLabels.xml")//t:item[matches(@corresp, "^(wd:Q\d+|gn:|pleiades:)")]
	)[1]/@corresp/string()
	return empty($ref) or
		(
			tscatalog:text(catalog:label($ref, "legacy")) eq tscatalog:text(catalog:label($ref, "catalog")) and
				tscatalog:text(catalog:label($ref, "legacy")) ne ""
		)
};

(:~
 : A remembered external label is served from the process-local cache and
 : never from the catalogs place-label artifact (that path is catalog-only).
 :)
declare %test:assertEquals("Cached Fixture Place") function tscatalog:remembered-place-labels-come-from-cache(

) as xs:string {
	let $ref := "wd:Q999999999"
	let $remembered := places:remember($ref, "Cached Fixture Place")
	return tscatalog:text(places:label($ref))
};

(:~
 : External misses are served offline and preserve the reference instead of
 : making an authority HTTP request.
 :)
declare %test:assertEquals("wd:Q999999998") function tscatalog:unknown-external-place-label-is-the-reference(

) as xs:string {
	tscatalog:text(places:label("wd:Q999999998"))
};

(:~
 : places:label must not doc() the catalogs artifact (stale pins would bypass
 : catalog:artifact). An id present only in place-labels.xml falls back to $ref
 : here while catalog:label still serves it when the manifest pin matches.
 :)
declare %test:assertTrue function tscatalog:places-label-skips-catalog-artifact() as xs:boolean {
	if (not(doc-available("/db/apps/catalogs/place-labels.xml"))) then
		true()
	else
		let $artifact-only := (
			doc("/db/apps/catalogs/place-labels.xml")//t:item[matches(@corresp, "^(wd:Q\d+|gn:|pleiades:)")][normalize-space(
				.
			)][not(@corresp = doc("/db/apps/lists/placeNamesLabels.xml")//t:item/@corresp)]
		)[1]
		return if (empty($artifact-only)) then
			true()
		else
			let $ref := string($artifact-only/@corresp)
			return tscatalog:text(places:label($ref)) = $ref
};

(:~
 : The catalog backend reads a fresh place-label artifact before delegating to
 : places:label. Poisoning the process cache proves artifact wins on the
 : resolve path without places:label reading catalogs/place-labels.xml.
 :)
declare %test:assertTrue function tscatalog:catalog-prefers-place-label-artifact() as xs:boolean {
	if (not(catalog:artifact-available("place-labels.xml"))) then
		true()
	else
		let $fixture := (
			doc("/db/apps/catalogs/place-labels.xml")//t:item[matches(@corresp, "^(wd:Q\d+|gn:|pleiades:)")][normalize-space(
				.
			)]
		)[1]
		return if (empty($fixture)) then
			true()
		else
			let $ref := string($fixture/@corresp)
			let $expected := normalize-space(string($fixture))
			let $remembered := places:remember($ref, "Wrong Cached Label")
			return tscatalog:text(catalog:label($ref, "catalog")) = $expected
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:institutions-return-labelled-items($backend as xs:string) as xs:boolean {
	exists(catalog:institutions($backend)[self::t:item][@xml:id][normalize-space(.)])
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:textparts-resolve-known-work($backend as xs:string) as xs:boolean {
	exists(catalog:textparts("LIT1367Exodus", $backend)[self::t:item][starts-with(@corresp, "LIT1367Exodus")])
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:bibl-resolves-known-entry($backend as xs:string) as xs:boolean {
	exists(catalog:bibl("bm:IHABook557", $backend)[self::b:entry])
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:bibl-accepts-an-unprefixed-key($backend as xs:string) as xs:boolean {
	deep-equal(catalog:bibl("IHABook557", $backend), catalog:bibl("bm:IHABook557", $backend))
};

declare %test:args("catalog") %test:assertTrue function tscatalog:bibl-catalog-prefers-ethiostudies(
	$backend as xs:string
) as xs:boolean {
	(: Must match the EthioStudies-synthesized betmas.biblio entry, not the
	   lists/bibliography.xml copy (which already has a xhtml csl-entry). :)
	let $e := catalog:bibl("bm:IHABook557", $backend)
	let $cit := (doc("/db/apps/EthioStudies/citations.xml")//*[@tag = "bm:IHABook557"])[1]
	let $div := ($cit//*:div[@class = "csl-entry"])[1]
	let $expected := <entry xmlns="betmas.biblio" id="bm:IHABook557">
		<citation>{ normalize-space(string-join($div//text(), "")) }</citation>
		<reference>{ $div }</reference>
	</entry>
	return deep-equal($e, $expected)
};

declare %test:args("catalog") %test:assertTrue function tscatalog:bibl-catalog-uses-allowlisted-lists-fallback(
	$backend as xs:string
) as xs:boolean {
	(: The baked allowlist can carry a stale expanded-sha, and catalog:artifact()
	   then ignores the file. This case must still pass on that image, but it
	   must not hide the gate: an empty @expanded-sha is defined as fresh, so
	   deleting the pin would make a stale bake look fine. Pin the fixture to
	   the live sha, require the lists row, then require a mismatched pin to
	   hide the artifact. :)
	let $id := "bm:XQSuiteListsFallback"
	let $col := "/db/apps/catalogs"
	let $ex-name := "bibl-exceptions.xml"
	let $ex-path := $col || "/" || $ex-name
	let $had-ex := doc-available($ex-path)
	let $old-ex := if ($had-ex) then
		parse-xml(fn:serialize(doc($ex-path), map {"method": "xml"}))
	else (
	)
	let $manifest-path := $col || "/manifest.xml"
	let $manifest := if (doc-available($manifest-path)) then
		doc($manifest-path)/catalog-manifest
	else (
	)
	let $art := ($manifest/artifact[@name = $ex-name])[1]
	let $had-pin := exists($art/@expanded-sha)
	let $old-pin := string($art/@expanded-sha)
	let $made-art := empty($art) and exists($manifest)
	let $have := tscatalog:live-expanded-sha()
	let $stale := "stale-pin-not-the-baked-sha"
	let $entry := <entry
		xmlns="https://betamasaheft.eu/catalogs"
		bm="{ $id }"
		disposition="pending-export"
		lists-fallback="true" />
	let $fixture := if ($had-ex) then
		element {node-name($old-ex/*)} { $old-ex/*/@*, $old-ex/*/node(), $entry }
	else
		<bibl-exceptions xmlns="https://betamasaheft.eu/catalogs" version="test">{ $entry }</bibl-exceptions>
	let $bib := doc("/db/apps/lists/bibliography.xml")
	let $row := <entry xmlns="betmas.biblio" id="{ $id }"><citation>xqsuite-fallback</citation></entry>
	let $ok := try {
		let $_ := if (xmldb:collection-available($col)) then (
		) else
			xmldb:create-collection("/db/apps", "catalogs")
		let $_ := xmldb:store($col, $ex-name, $fixture)
		let $_ := if ($made-art) then
			update insert <artifact expanded-sha="{ $stale }" name="{ $ex-name }" /> into $manifest
		else (
		)
		let $pin := (doc($manifest-path)//artifact[@name = $ex-name])[1]
		let $_ := if (exists($have) and exists($pin)) then
			if (exists($pin/@expanded-sha)) then
				update value $pin/@expanded-sha with $have
			else
				update insert attribute expanded-sha { $have } into $pin
		else (
		)
		let $_ := if ($bib//b:entry[@id = $id]) then (
		) else
			update insert $row into $bib/*
		let $hit := exists(catalog:bibl($id, $backend)[self::b:entry][b:citation = "xqsuite-fallback"])
		(: No expanded-sha.txt means every pin matches (dev fallback), so a
		   mismatch cannot be observed. CI's data image has the file. :)
		let $hidden := if (exists($have) and exists($pin)) then
			let $_ := update value $pin/@expanded-sha with $stale
			return empty(catalog:bibl($id, $backend)) and not(catalog:artifact-available($ex-name))
		else
			true()
		return $hit and $hidden
	} catch * { false() }
	let $_ := if ($bib//b:entry[@id = $id]) then
		update delete $bib//b:entry[@id = $id]
	else (
	)
	let $_ := if ($had-ex) then
		xmldb:store($col, $ex-name, $old-ex)
	else if (doc-available($ex-path)) then
		xmldb:remove($col, $ex-name)
	else (
	)
	let $_ := if ($made-art) then
		update delete (doc($manifest-path)//artifact[@name = $ex-name])[1]
	else if ($had-pin) then
		update value $art/@expanded-sha with $old-pin
	else if (exists($art/@expanded-sha)) then
		update delete $art/@expanded-sha
	else (
	)
	return $ok
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:bibl-accepts-an-underscore-key($backend as xs:string) as xs:boolean {
	deep-equal(catalog:bibl("bm_IHABook557", $backend), catalog:bibl("bm:IHABook557", $backend))
};

declare %test:args("catalog") %test:assertTrue function tscatalog:bibl-catalog-miss-without-exception-is-empty(
	$backend as xs:string
) as xs:boolean {
	empty(catalog:bibl("bm:definitely-not-a-real-tag-xyz", $backend))
};

declare %test:args("legacy") %test:assertTrue function tscatalog:bibl-legacy-still-lists(
	$backend as xs:string
) as xs:boolean {
	exists(catalog:bibl("bm:IHABook557", $backend)[self::b:entry])
};

declare
	%test:args("legacy") %test:assertTrue %test:args("catalog") %test:assertTrue
function tscatalog:retired-identifies-known-deletion($backend as xs:string) as xs:boolean {
	(: lists/deleted.xml and retired-ids.xml are not the same set. Catalog
	   must use an id the artifact contains; legacy uses a live lists tombstone. :)
	let $id := if ($backend = "catalog" and catalog:artifact-available("retired-ids.xml")) then
		string((doc("/db/apps/catalogs/retired-ids.xml")//*:issued-id/@id)[1])
	else
		tscatalog:lists-deleted-id()
	return $id ne "" and catalog:retired($id, $backend)
};

declare
	%test:args("legacy") %test:assertFalse %test:args("catalog") %test:assertFalse
function tscatalog:retired-is-false-for-a-live-record($backend as xs:string) as xs:boolean {
	catalog:retired("LIT1367Exodus", $backend)
};

declare %test:assertEquals("legacy") function tscatalog:default-backend-is-legacy() as xs:string {
	catalog:backend("contract-test")
};

declare %test:assertEquals("legacy") function tscatalog:invalid-backend-value-falls-back() as xs:string {
	catalog:backend("contract-test-nonsense-value")
};

declare %test:assertFalse function tscatalog:missing-artifact-is-unavailable() as xs:boolean {
	catalog:artifact-available("no-such-catalog-artifact.xml")
};

declare %test:assertTrue function tscatalog:sha-matches-equal-pins() as xs:boolean {
	catalog:sha-matches("abc123", "abc123")
};

declare %test:assertFalse function tscatalog:sha-matches-unequal-pins() as xs:boolean {
	catalog:sha-matches("deadbeef", "cafebabe")
};

declare %test:assertTrue function tscatalog:sha-matches-empty-have-is-dev-fallback() as xs:boolean {
	catalog:sha-matches("deadbeef", ())
};

(:~
 : Stale pin semantics: when manifest `expanded-sha` disagrees with
 : `expanded-sha.txt`, `catalog:sha-matches` is false, so `catalog:artifact`
 : returns () and `catalog:artifact-available` is false even if the XML file
 : exists on disk. `$catalog:artifacts` is fixed at `/db/apps/catalogs` (not
 : overridable in tests); the live correlation assert below re-checks that
 : wiring against the deployed fixture collection.
 :)
declare %test:assertFalse function tscatalog:stale-pin-sha-mismatch() as xs:boolean {
	catalog:sha-matches("deadbeef", "cafebabe")
};

declare %test:assertTrue function tscatalog:artifact-available-tracks-manifest-pin() as xs:boolean {
	if (
		not(doc-available("/db/apps/catalogs/manifest.xml")) or not(doc-available("/db/apps/catalogs/retired-ids.xml"))
	) then
		true()
	else
		let $artifact := doc("/db/apps/catalogs/manifest.xml")/catalog-manifest/artifact[@name = "retired-ids.xml"][1]
		return if (empty($artifact) or empty($artifact/@expanded-sha)) then
			catalog:artifact-available("retired-ids.xml")
		else
			let $want := normalize-space(normalize-unicode(string($artifact/@expanded-sha), "NFC"))
			let $have := if (unparsed-text-available("/db/apps/catalogs/expanded-sha.txt")) then
				normalize-space(normalize-unicode(unparsed-text("/db/apps/catalogs/expanded-sha.txt"), "NFC"))
			else (
			)
			return catalog:sha-matches($want, $have) = catalog:artifact-available("retired-ids.xml")
};

(:~
 : The generator (BetMas scripts/catalogs/generate_artifacts.xq) builds labels.xml from this.
 :)
declare %test:assertTrue function tscatalog:full-title-is-public-and-nonempty() as xs:boolean {
	normalize-space(catalog:full-title("LIT1367Exodus")) ne ""
};

declare variable $tscatalog:record-label-col := "/db/apps/expanded/works/_recordLabelTest";

declare variable $tscatalog:record-label-id := "LITTESTrecordLabel77";

(:~
 : Expanded-shaped work TEI with authored title only (no title type=full).
 :)
declare variable $tscatalog:record-label-tei := <TEI
	xmlns="http://www.tei-c.org/ns/1.0"
	type="work"
	xml:id="{ $tscatalog:record-label-id }"
>
	<teiHeader>
		<titleStmt><title xml:id="t1" xml:lang="en">record-label fixture without type full</title></titleStmt>
		<publicationStmt><p>test</p></publicationStmt>
		<sourceDesc><p>seed</p></sourceDesc>
	</teiHeader>
	<text><body><div type="edition"><ab>x</ab></div></body></text>
</TEI>;

declare variable $tscatalog:record-label-path := $tscatalog:record-label-col ||
	"/" ||
	$tscatalog:record-label-id ||
	".xml";

(:~
 : Store the fixture when it is absent or differs from the expected TEI.
 : An identical copy is left alone: replacing it would leave a stale node for
 : catalog:record-label, which resolves through a collection bound at module
 : load.
 :)
declare %private function tscatalog:ensure-record-label-fixture() {
	if (
		doc-available($tscatalog:record-label-path) and
			deep-equal(doc($tscatalog:record-label-path)/*, $tscatalog:record-label-tei)
	) then (
	) else (
		if (not(xmldb:collection-available("/db/apps/expanded/works"))) then
			xmldb:create-collection("/db/apps/expanded", "works")
		else (
		),
		if (not(xmldb:collection-available($tscatalog:record-label-col))) then
			xmldb:create-collection("/db/apps/expanded/works", "_recordLabelTest")
		else (
		),
		xmldb:store($tscatalog:record-label-col, $tscatalog:record-label-id || ".xml", $tscatalog:record-label-tei)
	)
};

(:~
 : Structural record-label must not require title type=full (titles-off bake).
 : @see catalog:record-label
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare %test:assertTrue function tscatalog:record-label-work-without-type-full() as xs:boolean {
	let $_ := tscatalog:ensure-record-label-fixture()
	(: Soft-pass if the CI slice cannot write under expanded. :)
	return if (not(doc-available($tscatalog:record-label-path))) then
		true()
	else
		catalog:record-label($tscatalog:record-label-id) eq "record-label fixture without type full"
};

declare %test:assertTrue function tscatalog:full-title-aliases-record-label() as xs:boolean {
	let $_ := tscatalog:ensure-record-label-fixture()
	return if (not(doc-available($tscatalog:record-label-col || "/" || $tscatalog:record-label-id || ".xml"))) then
		true()
	else
		normalize-space(catalog:full-title($tscatalog:record-label-id)) eq
			normalize-space(catalog:record-label($tscatalog:record-label-id))
};

declare %test:assertTrue function tscatalog:record-label-mss-needs-institutions() as xs:boolean {
	(: Soft-pass when BNFet32 or institutions list missing in the CI slice. :)
	if (
		empty(collection("/db/apps/expanded")/id("BNFet32")) or empty(doc("/db/apps/lists/institutions.xml")//t:item)
	) then
		true()
	else
		normalize-space(catalog:record-label("BNFet32")) ne ""
};

(:~
 : Mss place must resolve institution settlement ref attribute (raw often has
 : ref only, not text) — AG00001 / INS0336EAG → LOC1264Adwa.
 : Soft-pass if that corpus slice is missing.
 : @see catalog:mss-label
 :)
declare %test:assertTrue function tscatalog:record-label-mss-settlement-ref() as xs:boolean {
	if (
		empty(collection("/db/apps/expanded")/id("AG00001")) or
			empty(collection("/db/apps/BetMasData")/id("INS0336EAG")) or
			empty(collection("/db/apps/expanded")/id("LOC1264Adwa"))
	) then
		true()
	else
		let $label := normalize-space(catalog:record-label("AG00001"))
		return contains($label, "ʿAdwā") and not(contains($label, "No location record"))
};

(:~
 : Institution settlement may be an external place ref (wd, gn, or pleiades)
 : with no TEI - resolve via places:label / placeNamesLabels (Bodleian to Oxford).
 : Soft-pass if that corpus slice is missing.
 : @see catalog:loc-label-from-ref
 :)
declare %test:assertTrue function tscatalog:record-label-mss-settlement-wd-ref() as xs:boolean {
	if (
		empty(collection("/db/apps/expanded")/id("BDLlaudor204")) or
			empty(collection("/db/apps/BetMasData")/id("INS0312BDL")) or
			empty(doc("/db/apps/lists/placeNamesLabels.xml")//t:item[@corresp = "wd:Q34217"])
	) then
		true()
	else
		let $label := normalize-space(catalog:record-label("BDLlaudor204"))
		return starts-with($label, "Oxford,") and not(contains($label, "No location record"))
};
