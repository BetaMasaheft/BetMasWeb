xquery version "3.1" encoding "UTF-8";

(:~
 : Authority place/person name lists and manuscript repository chip: empty
 : ref-attribute bodies use entity-html → catalog (titles-off leftovers).
 : Persistent empties — in-memory alone can miss the empty-sequence hole.
 : @see viewItem:placename
 : @see viewItem:persname
 : @see viewItem:repository
 : @see viewItem:entity-html
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
module namespace tsviauthnames = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-viewitem-authority-names";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "../../modules/viewItem.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";

declare variable $tsviauthnames:bm := "https://betamasaheft.eu/";

declare variable $tsviauthnames:col := "/db/apps/BetMasWeb/test/_emptyAuthorityNames";

declare %private function tsviauthnames:html($items as item()*) as xs:string {
	string-join(
		for $x in $items
		return if ($x instance of node()) then
			serialize($x)
		else
			string($x)
	)
};

declare %test:setUp function tsviauthnames:setUp() {
	if (xmldb:collection-available($tsviauthnames:col)) then
		xmldb:remove($tsviauthnames:col)
	else (
	),
	xmldb:create-collection("/db/apps/BetMasWeb/test", "_emptyAuthorityNames"),
	xmldb:store(
		$tsviauthnames:col,
		"place.xml",
		<place xmlns="http://www.tei-c.org/ns/1.0">
			<placeName ref="{ $tsviauthnames:bm }LOC3080Ferheb" xml:id="n1" />
		</place>
	),
	xmldb:store(
		$tsviauthnames:col,
		"person.xml",
		<person xmlns="http://www.tei-c.org/ns/1.0">
			<persName ref="{ $tsviauthnames:bm }PRS1854Amdase" xml:id="n1" />
		</person>
	),
	xmldb:store(
		$tsviauthnames:col,
		"repository.xml",
		<repository xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsviauthnames:bm }INS0880WHU" />
	)
};

declare %test:tearDown function tsviauthnames:tearDown() {
	if (xmldb:collection-available($tsviauthnames:col)) then
		xmldb:remove($tsviauthnames:col)
	else (
	)
};

(:~
 : Empty persistent placeName with xml:id + ref → catalog in the authority link.
 :)
declare %test:assertTrue function tsviauthnames:persistent-empty-placename-uses-catalog() {
	let $pn := collection($tsviauthnames:col)//t:placeName[@xml:id][@ref][empty(node())]
	let $html := tsviauthnames:html(viewItem:placename($pn))
	let $expected := normalize-space(string(catalog:label("LOC3080Ferheb")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Empty persistent persName with xml:id + ref → catalog in the authority link.
 :)
declare %test:assertTrue function tsviauthnames:persistent-empty-persname-uses-catalog() {
	let $pn := collection($tsviauthnames:col)//t:persName[@xml:id][@ref][empty(node())]
	let $html := tsviauthnames:html(viewItem:persname($pn))
	let $expected := normalize-space(string(catalog:label("PRS1854Amdase")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Empty persistent repository chip → catalog institution label.
 :)
declare %test:assertTrue function tsviauthnames:persistent-empty-repository-uses-catalog() {
	let $repo := collection($tsviauthnames:col)//t:repository[@ref][empty(node())]
	let $html := tsviauthnames:html(viewItem:repository($repo))
	let $expected := normalize-space(string(catalog:label("INS0880WHU")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Baked repository text still wins when present.
 :)
declare %test:assertTrue function tsviauthnames:repository-keeps-baked-text() {
	let $repo := <repository
		xmlns="http://www.tei-c.org/ns/1.0"
		ref="{ $tsviauthnames:bm }INS0880WHU"
	>BakedRepo</repository>
	let $html := tsviauthnames:html(viewItem:repository($repo))
	return contains($html, "BakedRepo")
};
