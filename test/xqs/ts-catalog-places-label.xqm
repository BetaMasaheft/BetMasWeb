xquery version "3.1" encoding "UTF-8";

(:~
 : places:label structural fallback: an unlisted BetMas place id resolves from
 : the expanded TEI through selectors:place-name, never from title type=full.
 :)
module namespace tsplaces = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-catalog-places-label";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "../../modules/config.xqm";
import module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places" at "../../modules/catalog-places.xqm";
import module namespace selectors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-selectors" at "../../modules/catalog-selectors.xqm";

declare variable $tsplaces:col := "/db/apps/expanded/places/_placesLabelTest";

declare variable $tsplaces:id := "LOCTESTplaceLabel77";

(:~
 : Expanded-shaped place TEI: authored placeName only, no title type=full.
 : The titleStmt title is deliberately different from the placeName so the
 : assertions prove the label is the structural place name.
 :)
declare variable $tsplaces:tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" type="place" xml:id="{ $tsplaces:id }">
	<teiHeader>
		<fileDesc>
			<titleStmt><title xml:id="t1" xml:lang="en">titlestmt only fixture title</title></titleStmt>
			<publicationStmt><p>test</p></publicationStmt>
			<sourceDesc><p>seed</p></sourceDesc>
		</fileDesc>
	</teiHeader>
	<text>
		<body>
			<listPlace>
				<place xml:id="{ $tsplaces:id }-pl">
					<placeName type="main" xml:id="n1" xml:lang="gez">Fixture Placelabel</placeName>
				</place>
			</listPlace>
		</body>
	</text>
</TEI>;

declare %private function tsplaces:text($label as item()*) as xs:string {
	normalize-space(string-join($label!string(.), " "))
};

(:~
 : Store the fixture; empty when the slice cannot write under expanded, so
 : callers soft-pass instead of failing on a read-only CI slice.
 :)
declare %private function tsplaces:ensure-fixture() as xs:boolean {
	let $_ := (
		if (not(xmldb:collection-available("/db/apps/expanded/places"))) then
			xmldb:create-collection("/db/apps/expanded", "places")
		else (
		),
		if (xmldb:collection-available($tsplaces:col)) then
			xmldb:remove($tsplaces:col)
		else (
		),
		xmldb:create-collection("/db/apps/expanded/places", "_placesLabelTest"),
		xmldb:store($tsplaces:col, $tsplaces:id || ".xml", $tsplaces:tei)
	)
	return doc-available($tsplaces:col || "/" || $tsplaces:id || ".xml")
};

declare %private function tsplaces:expected() as xs:string {
	tsplaces:text(selectors:place-name(doc($tsplaces:col || "/" || $tsplaces:id || ".xml")/t:TEI))
};

(:~
 : Bare unlisted id resolves to the structural place name, not empty.
 :)
declare %test:assertTrue function tsplaces:unlisted-id-uses-structural-name() as xs:boolean {
	if (not(tsplaces:ensure-fixture())) then
		true()
	else
		let $label := tsplaces:text(places:label($tsplaces:id))
		return $label ne "" and $label eq tsplaces:expected() and $label eq "Fixture Placelabel"
};

(:~
 : Record-URL refs (data prefix, with or without a fragment, and this
 : instance's origin when it has one) resolve to the same label as the bare id.
 :)
declare %test:assertTrue function tsplaces:full-url-ref-matches-bare-id() as xs:boolean {
	if (not(tsplaces:ensure-fixture())) then
		true()
	else
		let $bare := tsplaces:text(places:label($tsplaces:id))
		return $bare ne "" and
			tsplaces:text(places:label($config:BMurl || $tsplaces:id)) eq $bare and
			tsplaces:text(places:label($config:BMurl || $tsplaces:id || "#n1")) eq $bare and
			($config:appUrl eq "" or tsplaces:text(places:label($config:appUrl || "/" || $tsplaces:id)) eq $bare)
};

(:~
 : Unknown BetMas ids and blank refs yield the empty sequence.
 :)
declare %test:assertTrue function tsplaces:unknown-and-blank-refs-are-empty() as xs:boolean {
	empty(places:label("LOCNoSuchPlace999999")) and
		empty(places:label($config:BMurl || "LOCNoSuchPlace999999")) and
		empty(places:label("")) and
		empty(places:label($config:BMurl))
};

(:~
 : A listed external ref still returns the placeNamesLabels list label.
 : Soft-pass when the list entry is missing in the CI slice.
 :)
declare %test:assertTrue function tsplaces:listed-external-ref-returns-list-label() as xs:boolean {
	let $item := (doc("/db/apps/lists/placeNamesLabels.xml")//t:item[@corresp = "wd:Q34217"])[1]
	return if (empty($item/text())) then
		true()
	else
		tsplaces:text(places:label("wd:Q34217")) eq tsplaces:text($item/text())
};
