xquery version "3.1" encoding "UTF-8";

(:~
 : XQSuite for parametrized batch expand (expanded#11 / makeExpand plan Task 1).
 :)
module namespace tsbatchexp = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-batch-expand";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace batchExpand = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/batchExpand" at "../../modules/batchExpand.xqm";

declare variable $tsbatchexp:src-col := "/db/apps/BetMasData/works/_batchExpandTest";

declare variable $tsbatchexp:out-col := "/db/apps/expanded/works/_batchExpandTest";

declare variable $tsbatchexp:file := "LITTESTbatchExpand.xml";

declare variable $tsbatchexp:tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="LITTESTbatchExpand">
	<teiHeader>
		<titleStmt><title xml:lang="en">batch expand fixture</title></titleStmt>
		<publicationStmt><p>test</p></publicationStmt>
		<sourceDesc><p>test</p></sourceDesc>
		<encodingDesc><p>seed</p></encodingDesc>
	</teiHeader>
	<text><body><div type="edition"><ab>x</ab></div></body></text>
</TEI>;

declare %private function tsbatchexp:ensure-src() {
	if (not(xmldb:collection-available("/db/apps/BetMasData"))) then
		error(xs:QName("tsbatchexp:NODATA"), "/db/apps/BetMasData is not available")
	else if (not(xmldb:collection-available("/db/apps/BetMasData/works"))) then
		xmldb:create-collection("/db/apps/BetMasData", "works")
	else (
	),
	if (xmldb:collection-available($tsbatchexp:src-col)) then (
	) else
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandTest"),
	xmldb:store($tsbatchexp:src-col, $tsbatchexp:file, $tsbatchexp:tei)
};

declare variable $tsbatchexp:empty-src-col := "/db/apps/BetMasData/works/_batchExpandEmptyTest";

declare variable $tsbatchexp:empty-out-col := "/db/apps/expanded/works/_batchExpandEmptyTest";

(: Own collection pair (not the shared src/out-col above) so this test's
   nested subcollections churn independently of the other fixtures sharing
   one xqsuite request/transaction. :)
declare variable $tsbatchexp:path-src-col := "/db/apps/BetMasData/works/_batchExpandPathTest";

declare variable $tsbatchexp:path-out-col := "/db/apps/expanded/works/_batchExpandPathTest";

(: Own collection (not the shared src-col above) so storing a second file
   here can't affect tests asserting a one-file count on src-col. :)
declare variable $tsbatchexp:freshness-src-col := "/db/apps/BetMasData/works/_batchExpandFreshnessTest";

(: Parent + nested new/ for ID-reservation stub prune guards. :)
declare variable $tsbatchexp:new-parent-src := "/db/apps/BetMasData/works/_batchExpandNewParentTest";

declare variable $tsbatchexp:new-parent-out := "/db/apps/expanded/works/_batchExpandNewParentTest";

declare variable $tsbatchexp:new-col-parent-src := "/db/apps/BetMasData/works/_batchExpandNewColTest";

declare variable $tsbatchexp:new-col-parent-out := "/db/apps/expanded/works/_batchExpandNewColTest";

declare variable $tsbatchexp:new-col-src := $tsbatchexp:new-col-parent-src || "/new";

declare variable $tsbatchexp:new-col-out := $tsbatchexp:new-col-parent-out || "/new";

(: New BetMasData dirs with no expanded twin (expanded#40). :)
declare variable $tsbatchexp:gap-src-col := "/db/apps/BetMasData/works/_batchExpandGapTest";

declare variable $tsbatchexp:gap-out-col := "/db/apps/expanded/works/_batchExpandGapTest";

declare %private function tsbatchexp:remove-if-exists($col as xs:string) {
	if (xmldb:collection-available($col)) then
		try { xmldb:remove($col) } catch * { () }
	else (
	)
};

declare %private function tsbatchexp:cleanup() {
	tsbatchexp:remove-if-exists($tsbatchexp:out-col),
	tsbatchexp:remove-if-exists($tsbatchexp:src-col),
	tsbatchexp:remove-if-exists($tsbatchexp:empty-out-col),
	tsbatchexp:remove-if-exists($tsbatchexp:empty-src-col),
	tsbatchexp:remove-if-exists($tsbatchexp:path-out-col),
	tsbatchexp:remove-if-exists($tsbatchexp:path-src-col),
	tsbatchexp:remove-if-exists($tsbatchexp:freshness-src-col),
	tsbatchexp:remove-if-exists($tsbatchexp:new-parent-out),
	tsbatchexp:remove-if-exists($tsbatchexp:new-parent-src),
	tsbatchexp:remove-if-exists($tsbatchexp:new-col-parent-out),
	tsbatchexp:remove-if-exists($tsbatchexp:new-col-parent-src),
	tsbatchexp:remove-if-exists($tsbatchexp:gap-out-col),
	tsbatchexp:remove-if-exists($tsbatchexp:gap-src-col)
};

declare %test:setUp function tsbatchexp:setUp() {
	tsbatchexp:cleanup(), tsbatchexp:ensure-src()
};

declare %test:tearDown function tsbatchexp:tearDown() {
	tsbatchexp:cleanup()
};

(:~
 : Bare root (no trailing slash) and a nested subpath must both map.
 :)
declare %test:assertEquals("/db/apps/expanded") function tsbatchexp:expanded-mirror-maps-bare-root() {
	batchExpand:expanded-mirror($batchExpand:data-root)
};

declare %test:assertEquals("/db/apps/expanded/works/1-1000") function tsbatchexp:expanded-mirror-maps-subpath() {
	batchExpand:expanded-mirror($batchExpand:data-root || "/works/1-1000")
};

(:~
 : expected-relative-paths must re-read $col on every call, not memoize -
 : otherwise a file stored mid-batch would look stale and get pruned.
 :)
declare %test:assertEquals(2) function tsbatchexp:expected-relative-paths-sees-file-added-after-earlier-call() {
	let $_mk := xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandFreshnessTest")
	let $_seed := xmldb:store(
		$tsbatchexp:freshness-src-col,
		"FIRSTbatchExpand.xml",
		<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="FIRSTbatchExpand">
			<teiHeader><titleStmt><title>first</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
			<text><body><div type="edition"><ab>x</ab></div></body></text>
		</TEI>
	)
	let $_first-call := batchExpand:expected-relative-paths($tsbatchexp:freshness-src-col)
	let $_add := xmldb:store(
		$tsbatchexp:freshness-src-col,
		"SECONDbatchExpand.xml",
		<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="SECONDbatchExpand">
			<teiHeader><titleStmt><title>second</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
			<text><body><div type="edition"><ab>x</ab></div></body></text>
		</TEI>
	)
	return count(batchExpand:expected-relative-paths($tsbatchexp:freshness-src-col))
};

(:~
 : Empty / missing collection must refuse (no silent full-corpus).
 :)
declare %test:assertError("batchExpand:EMPTY") function tsbatchexp:refuse-empty-collection() {
	batchExpand:expandCollection("")
};

declare %test:assertError("batchExpand:EMPTY") function tsbatchexp:refuse-missing-param() {
	batchExpand:expandCollection(())
};

declare %test:assertError("batchExpand:BAD_ROOT") function tsbatchexp:refuse-outside-betmasdata() {
	batchExpand:expandCollection("/db/apps/lists")
};

declare %test:assertError("batchExpand:BAD_ROOT") function tsbatchexp:refuse-prefix-sibling() {
	batchExpand:expandCollection("/db/apps/BetMasDataEvil")
};

declare %test:assertError("batchExpand:BAD_ROOT") function tsbatchexp:refuse-dotdot-traversal() {
	batchExpand:expandCollection("/db/apps/BetMasData/../lists")
};

declare %test:assertError("batchExpand:MISSING") function tsbatchexp:refuse-missing-collection() {
	batchExpand:expandCollection("/db/apps/BetMasData/works/_batchExpandMissingCol")
};

(:~
 : Expanding a one-file fixture under BetMasData stores a TEI doc under
 : /db/apps/expanded/... at the expected path.
 :)
declare %test:assertTrue function tsbatchexp:stores-tei-document-at-expected-path() {
	let $_ := batchExpand:expandCollection($tsbatchexp:src-col)
	return doc-available($tsbatchexp:out-col || "/" || $tsbatchexp:file)
};

(:~
 : After a successful collection expand, resources under the expanded mirror
 : that are not in the BetMasData source set are removed (mirror sync).
 :)
declare %test:assertFalse function tsbatchexp:prunes-stale-mirror-resources() {
	let $_seed := (
		if (xmldb:collection-available($tsbatchexp:out-col)) then (
		) else
			xmldb:create-collection("/db/apps/expanded/works", "_batchExpandTest"),
		xmldb:store(
			$tsbatchexp:out-col,
			"ORPHANbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ORPHANbatchExpand">
				<teiHeader><titleStmt><title>orphan</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:src-col)
	return doc-available($tsbatchexp:out-col || "/ORPHANbatchExpand.xml")
};

(:~
 : A trailing slash on $collectionUri must not defeat prune-mirror's
 : relative-path comparisons - normalize-space alone doesn't strip it, and
 : the resulting double slash matches no real resource path.
 :)
declare %test:assertFalse function tsbatchexp:trailing-slash-does-not-defeat-prune() {
	let $_seed := (
		if (xmldb:collection-available($tsbatchexp:out-col)) then (
		) else
			xmldb:create-collection("/db/apps/expanded/works", "_batchExpandTest"),
		xmldb:store(
			$tsbatchexp:out-col,
			"ORPHANtrailingSlash.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ORPHANtrailingSlash">
				<teiHeader><titleStmt><title>orphan</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:src-col || "/")
	return doc-available($tsbatchexp:out-col || "/ORPHANtrailingSlash.xml")
};

(:~
 : An existing collection with zero TEI files right now must not be treated
 : as "nothing is expected" and wipe its whole expanded mirror - that's
 : indistinguishable from a full accidental wipe.
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 :)
declare %test:assertTrue function tsbatchexp:does-not-wipe-mirror-when-source-has-no-tei-yet() {
	let $_seed := (
		if (xmldb:collection-available($tsbatchexp:empty-src-col)) then (
		) else
			xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandEmptyTest"),
		if (xmldb:collection-available($tsbatchexp:empty-out-col)) then (
		) else
			xmldb:create-collection("/db/apps/expanded/works", "_batchExpandEmptyTest"),
		xmldb:store(
			$tsbatchexp:empty-out-col,
			"SURVIVORbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="SURVIVORbatchExpand">
				<teiHeader><titleStmt><title>survivor</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:empty-src-col)
	return doc-available($tsbatchexp:empty-out-col || "/SURVIVORbatchExpand.xml")
};

(:~
 : prune-mirror must key staleness off the path relative to the mirrored
 : collection, not the bare filename - two same-named files in different
 : subcollections must not shadow each other.
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 :)
declare %test:assertEquals(2) function tsbatchexp:prunes-by-relative-path-not-basename() {
	let $subB := $tsbatchexp:path-src-col || "/subB"
	let $orphanCol := $tsbatchexp:path-out-col || "/subA"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandPathTest"),
		xmldb:create-collection($tsbatchexp:path-src-col, "subB"),
		xmldb:store(
			$subB,
			"SAMESHAPE.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="LITsubBsameshape">
				<teiHeader><titleStmt><title>subB</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandPathTest"),
		xmldb:create-collection($tsbatchexp:path-out-col, "subA"),
		xmldb:store(
			$orphanCol,
			"SAMESHAPE.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ORPHANsubAsameshape">
				<teiHeader><titleStmt><title>subA orphan</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:path-src-col)
	return (
		if (doc-available($tsbatchexp:path-out-col || "/subA/SAMESHAPE.xml")) then
			0
		else
			1,
		if (doc-available($tsbatchexp:path-out-col || "/subB/SAMESHAPE.xml")) then
			1
		else
			0
	)
		=> sum()
};

(:~
 : ID-reservation stubs live under a path segment `new/` (mirroring
 : BetMasData/{corpus}/new). Expanding a parent collection must not prune
 : those stubs just because they are absent from that batch's expected set.
 : @see https://github.com/BetaMasaheft/expanded/issues/31
 :)
declare %test:assertTrue function tsbatchexp:keeps-stubs-under-new-when-pruning-parent() {
	let $newOut := $tsbatchexp:new-parent-out || "/new"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandNewParentTest"),
		xmldb:store(
			$tsbatchexp:new-parent-src,
			"PARENTbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="PARENTbatchExpand">
				<teiHeader><titleStmt><title>parent</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandNewParentTest"),
		xmldb:create-collection($tsbatchexp:new-parent-out, "new"),
		xmldb:store(
			$newOut,
			"STUBbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="STUBbatchExpand">
				<teiHeader><titleStmt><title>stub</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		(: Still prune true orphans outside new/ :)
		xmldb:store(
			$tsbatchexp:new-parent-out,
			"ORPHANbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ORPHANbatchExpandNewParent">
				<teiHeader><titleStmt><title>orphan</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:new-parent-src)
	return doc-available($newOut || "/STUBbatchExpand.xml") and
		not(doc-available($tsbatchexp:new-parent-out || "/ORPHANbatchExpand.xml"))
};

(:~
 : When CI expands a corpus `new/` collection directly, relative paths under
 : the mirror have no `new` segment - so the parent-expand stub guard does
 : not apply. App-only WIP (no BetMasData source yet) must still survive:
 : skip prune entirely for reservation collections. Overdue cleanup is
 : assemble's job (git) / parent-expand promotion (live).
 : @see https://github.com/BetaMasaheft/expanded/issues/31
 :)
declare %test:assertTrue function tsbatchexp:keeps-app-only-wip-when-expanding-new-collection() {
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandNewColTest"),
		xmldb:create-collection($tsbatchexp:new-col-parent-src, "new"),
		xmldb:store(
			$tsbatchexp:new-col-src,
			"RESERVEDbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="RESERVEDbatchExpand">
				<teiHeader><titleStmt><title>reserved</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandNewColTest"),
		xmldb:create-collection($tsbatchexp:new-col-parent-out, "new"),
		xmldb:store(
			$tsbatchexp:new-col-out,
			"WIPinNewbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="WIPinNewbatchExpand">
				<teiHeader><titleStmt><title>app-only wip</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:new-col-src)
	return doc-available($tsbatchexp:new-col-out || "/WIPinNewbatchExpand.xml") and
		doc-available($tsbatchexp:new-col-out || "/RESERVEDbatchExpand.xml")
};

(:~
 : Once a reservation stub's basename also appears elsewhere in $expected,
 : outside `new/`, the id was promoted to a permanent path within the same
 : batch - the stale copy left under `new/` is a resolved leftover, not a
 : WIP stub, and must be pruned.
 : @see https://github.com/BetaMasaheft/expanded/issues/31
 :)
declare %test:assertFalse function tsbatchexp:prunes-promoted-stub-once-real-file-exists-elsewhere() {
	let $newOut := $tsbatchexp:new-parent-out || "/new"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandNewParentTest"),
		xmldb:store(
			$tsbatchexp:new-parent-src,
			"PARENTbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="PARENTbatchExpand">
				<teiHeader><titleStmt><title>parent</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		(: same basename now exists at a permanent (non-new) path: promoted :)
		xmldb:store(
			$tsbatchexp:new-parent-src,
			"STUBbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="STUBbatchExpandPromoted">
				<teiHeader><titleStmt><title>promoted</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandNewParentTest"),
		xmldb:create-collection($tsbatchexp:new-parent-out, "new"),
		xmldb:store(
			$newOut,
			"STUBbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="STUBbatchExpand">
				<teiHeader><titleStmt><title>stub</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandCollection($tsbatchexp:new-parent-src)
	return doc-available($newOut || "/STUBbatchExpand.xml")
};

(:~
 : The stored document keeps the source TEI's xml:id.
 :)
declare %test:assertEquals("LITTESTbatchExpand") function tsbatchexp:stored-document-has-correct-tei-id() {
	let $_ := batchExpand:expandCollection($tsbatchexp:src-col)
	return string(doc($tsbatchexp:out-col || "/" || $tsbatchexp:file)/t:TEI/@xml:id)
};

(:~
 : The summary reports exactly one file expanded.
 :)
declare %test:assertTrue function tsbatchexp:summary-reports-one-file-expanded() {
	matches(batchExpand:expandCollection($tsbatchexp:src-col), "^expanded 1 file\(s\) in ")
};

(:~
 : batchExpand:setPermissions chmods the stored file to rwxrwxr-x (not
 : world-writable). sm:get-permissions returns a document-node wrapping
 : sm:permission, so @mode must be read off the child element.
 :)
declare %test:assertEquals("rwxrwxr-x") function tsbatchexp:stored-file-has-expected-permissions() {
	let $_ := batchExpand:expandCollection($tsbatchexp:src-col)
	return string(sm:get-permissions(xs:anyURI($tsbatchexp:out-col || "/" || $tsbatchexp:file))/sm:permission/@mode)
};

(:~
 : expanded#40: a source TEI in a subcollection that has no expanded twin
 : must be stored there. Does not re-expand the whole parent mirror.
 :)
declare %test:assertTrue function tsbatchexp:unmirrored-stores-tei-in-new-subcollection() {
	let $_wipe := (
		tsbatchexp:remove-if-exists($tsbatchexp:gap-out-col), tsbatchexp:remove-if-exists($tsbatchexp:gap-src-col)
	)
	let $lib := $tsbatchexp:gap-src-col || "/newLib"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandGapTest"),
		xmldb:create-collection($tsbatchexp:gap-src-col, "newLib"),
		xmldb:store(
			$lib,
			"GAPbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="GAPbatchExpand">
				<teiHeader><titleStmt><title>gap</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandUnmirrored($tsbatchexp:gap-src-col)
	return doc-available($tsbatchexp:gap-out-col || "/newLib/GAPbatchExpand.xml")
};

(:~
 : Already-mirrored files are left alone (no rewrite of existing expanded TEI).
 :)
declare %test:assertEquals("kept") function tsbatchexp:unmirrored-skips-already-mirrored-file() {
	let $_expand := batchExpand:expandCollection($tsbatchexp:src-col)
	let $_mark := (
		let $doc := doc($tsbatchexp:out-col || "/" || $tsbatchexp:file)
		return xmldb:store(
			$tsbatchexp:out-col,
			$tsbatchexp:file,
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="LITTESTbatchExpand">
				<teiHeader><titleStmt><title>kept</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandUnmirrored($tsbatchexp:src-col)
	return string(doc($tsbatchexp:out-col || "/" || $tsbatchexp:file)/t:TEI/t:teiHeader/t:titleStmt/t:title)
};

(:~
 : Summary counts only files that were missing from the mirror, not the
 : already-expanded siblings in the same collection.
 :)
declare %test:assertTrue function tsbatchexp:unmirrored-summary-counts-only-missing() {
	let $_wipe := (
		tsbatchexp:remove-if-exists($tsbatchexp:gap-out-col), tsbatchexp:remove-if-exists($tsbatchexp:gap-src-col)
	)
	let $lib := $tsbatchexp:gap-src-col || "/newLib"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandGapTest"),
		xmldb:store(
			$tsbatchexp:gap-src-col,
			"ALREADYbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ALREADYbatchExpand">
				<teiHeader><titleStmt><title>already</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandGapTest"),
		xmldb:create-collection($tsbatchexp:gap-src-col, "newLib"),
		xmldb:store(
			$lib,
			"GAPbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="GAPbatchExpand">
				<teiHeader><titleStmt><title>gap</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandGapTest"),
		xmldb:store(
			$tsbatchexp:gap-out-col,
			"ALREADYbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ALREADYbatchExpand">
				<teiHeader><titleStmt><title>already</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	return matches(batchExpand:expandUnmirrored($tsbatchexp:gap-src-col), "^expanded 1 file\(s\) in ")
};

(:~
 : Gap-fill must not prune expanded resources absent from this batch
 : (unlike expandCollection). An unrelated mirror file survives.
 :)
declare %test:assertTrue function tsbatchexp:unmirrored-does-not-prune-unrelated-mirror() {
	let $_wipe := (
		tsbatchexp:remove-if-exists($tsbatchexp:gap-out-col), tsbatchexp:remove-if-exists($tsbatchexp:gap-src-col)
	)
	let $lib := $tsbatchexp:gap-src-col || "/newLib"
	let $_seed := (
		xmldb:create-collection("/db/apps/BetMasData/works", "_batchExpandGapTest"),
		xmldb:create-collection($tsbatchexp:gap-src-col, "newLib"),
		xmldb:store(
			$lib,
			"GAPbatchExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="GAPbatchExpand">
				<teiHeader><titleStmt><title>gap</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		),
		xmldb:create-collection("/db/apps/expanded/works", "_batchExpandGapTest"),
		xmldb:store(
			$tsbatchexp:gap-out-col,
			"ORPHANgapExpand.xml",
			<TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="ORPHANgapExpand">
				<teiHeader><titleStmt><title>orphan</title></titleStmt><encodingDesc><p>x</p></encodingDesc></teiHeader>
				<text><body><div type="edition"><ab>x</ab></div></body></text>
			</TEI>
		)
	)
	let $_ := batchExpand:expandUnmirrored($tsbatchexp:gap-src-col)
	return doc-available($tsbatchexp:gap-out-col || "/ORPHANgapExpand.xml")
};

declare %test:assertError("batchExpand:EMPTY") function tsbatchexp:unmirrored-refuse-empty-collection() {
	batchExpand:expandUnmirrored("")
};

declare %test:assertError("batchExpand:BAD_ROOT") function tsbatchexp:unmirrored-refuse-outside-betmasdata() {
	batchExpand:expandUnmirrored("/db/apps/lists")
};

(:~
 : BetMas#271: makeExpand.xql must opt into a long positive exist:timeout so a
 : finite global watchdog query-timeout in conf.xml never kills large expand
 : shards. Must be positive ms (eXist treats "-1" in exist:timeout as 0 ms).
 :)
declare %test:assertTrue function tsbatchexp:makeexpand-declares-positive-watchdog-timeout() {
	let $src := util:binary-to-string(util:binary-doc("/db/apps/BetMasWeb/modules/makeExpand.xql"))
	let $m := analyze-string($src, 'declare\s+option\s+exist:timeout\s+"([0-9]+)"\s*;')//fn:match/fn:group[@nr = "1"]
	return exists($m) and xs:integer($m[1]) ge 3600000
};
