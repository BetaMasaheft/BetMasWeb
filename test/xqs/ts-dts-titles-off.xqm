xquery version "3.1" encoding "UTF-8";

(:~
 : DTS document TEI stays raw/linked when enrich-titles is off (Task 5 lock).
 : Empty named-entity refs and omitted title type=full are served as stored —
 : no resolve-on-serve. Parity with bibl raw passthrough.
 :
 : Asserts on stored expanded TEI (DTS document body is that passthrough).
 : @see $expand:enrich-titles
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 : @see https://exist-db.org/exist/apps/doc/xqsuite
 :)
module namespace tsdtsroff = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-dts-titles-off";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace batchExpand = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/batchExpand" at "../../modules/batchExpand.xqm";

declare variable $tsdtsroff:src-col := "/db/apps/BetMasData/works/_dtsTitlesOffTest";

declare variable $tsdtsroff:out-col := "/db/apps/expanded/works/_dtsTitlesOffTest";

declare variable $tsdtsroff:id := "LITTESTdtsTitlesOff77";

declare variable $tsdtsroff:tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" type="work" xml:id="{ $tsdtsroff:id }">
	<teiHeader>
		<titleStmt><title xml:lang="en">dts titles-off fixture</title></titleStmt>
		<publicationStmt><p>test</p></publicationStmt>
		<sourceDesc>
			<p><persName ref="PRS1111" /><placeName ref="LOC3080Ferheb" /><title ref="LIT1960Mashaf" /></p>
		</sourceDesc>
		<encodingDesc><p>seed</p></encodingDesc>
	</teiHeader>
	<text><body><div type="edition"><ab>x</ab></div></body></text>
</TEI>;

declare %private function tsdtsroff:ensure-expanded() {
	(: expand:file is in-memory only — store via batchExpand (enrich-flags shape). :)
	if (not(xmldb:collection-available("/db/apps/BetMasData/works"))) then
		xmldb:create-collection("/db/apps/BetMasData", "works")
	else (
	),
	if (xmldb:collection-available($tsdtsroff:src-col)) then (
	) else
		xmldb:create-collection("/db/apps/BetMasData/works", "_dtsTitlesOffTest"),
	if (xmldb:collection-available($tsdtsroff:out-col)) then
		xmldb:remove($tsdtsroff:out-col)
	else (
	),
	xmldb:store($tsdtsroff:src-col, $tsdtsroff:id || ".xml", $tsdtsroff:tei),
	batchExpand:expandCollection($tsdtsroff:src-col, map {"enrich-bibl": false(), "enrich-titles": false()})
};

declare %private function tsdtsroff:document() as element(t:TEI)? {
	(: Store first. Prefer live collection()/id() over dtslib module-bound
	   collection (can miss docs stored after module load in XQSuite). DTS
	   document body is the expanded TEI passthrough — same nodes. :)
	let $_ := tsdtsroff:ensure-expanded()
	return (collection("/db/apps/expanded")/id($tsdtsroff:id))[self::t:TEI][1]
};

(:~
 : Full-document DTS body (no passage) is the stored expanded TEI.
 :)
declare
	%test:name("DTS document titles-off omits title type=full") %test:assertEmpty
function tsdtsroff:omits-full-title() {
	tsdtsroff:document()//t:title[@type = "full"]
};

declare
	%test:name("DTS document titles-off leaves empty persName ref text")
	%test:assertXPath("exists($result[@ref]) and empty($result/node())")
function tsdtsroff:empty-persname-ref() {
	tsdtsroff:document()//t:persName[@ref][1]
};

declare
	%test:name("DTS document titles-off leaves empty placeName ref text")
	%test:assertXPath("exists($result[@ref]) and empty($result/node())")
function tsdtsroff:empty-placename-ref() {
	tsdtsroff:document()//t:placeName[@ref][1]
};

declare
	%test:name("DTS document titles-off leaves empty title ref text")
	%test:assertXPath("exists($result[@ref]) and empty($result/node())")
function tsdtsroff:empty-title-ref() {
	tsdtsroff:document()//t:title[@ref][1]
};

(:~
 : Explicitly not filled labels — string content stays blank (raw/linked).
 :)
declare
	%test:name("DTS document titles-off does not resolve-on-serve entity labels") %test:assertEquals("")
function tsdtsroff:no-resolve-on-serve() {
	let $doc := tsdtsroff:document()
	return normalize-space(
		string-join(($doc//t:persName[@ref][1]//text(), $doc//t:placeName[@ref][1]//text(), $doc//t:title[@ref][1]//text()))
	)
};
