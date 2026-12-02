xquery version "3.1" encoding "UTF-8";

(:~
 : Named-entity HTML resolves labels via catalog when expand leaves empty
 : ref-attribute text (assemble-only / enrich-titles off).
 : In-memory empties are not enough: eXist empty-*persistent* nodes NPE unless
 : call sites go through `entity-html` (empty → catalog; nonempty via lookup).
 : @see viewItem:entity-html
 : @see catalog:label
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/323
 :)
module namespace tsvine = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-viewitem-namedentity";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "../../modules/viewItem.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";

declare variable $tsvine:bm := "https://betamasaheft.eu/";

(: Persistent empty-ref fixtures — in-memory constructors do not hit the NPE. :)
declare variable $tsvine:empty-col := "/db/apps/BetMasWeb/test/_emptyNamedEntity";

declare %private function tsvine:html($items as item()*) as xs:string {
	string-join(
		for $x in $items
		return if ($x instance of node()) then
			serialize($x)
		else
			string($x)
	)
};

declare %test:setUp function tsvine:empty-persistent-setUp() {
	if (xmldb:collection-available($tsvine:empty-col)) then
		xmldb:remove($tsvine:empty-col)
	else (
	),
	xmldb:create-collection("/db/apps/BetMasWeb/test", "_emptyNamedEntity"),
	xmldb:store(
		$tsvine:empty-col,
		"place.xml",
		<placeName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }LOC3080Ferheb" />
	),
	xmldb:store(
		$tsvine:empty-col,
		"person.xml",
		<persName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }PRS1854Amdase" />
	),
	xmldb:store(
		$tsvine:empty-col,
		"title.xml",
		<title xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }LIT1960Mashaf" />
	)
};

declare %test:tearDown function tsvine:empty-persistent-tearDown() {
	if (xmldb:collection-available($tsvine:empty-col)) then
		xmldb:remove($tsvine:empty-col)
	else (
	)
};

(:~
 : Empty placeName with ref → catalog label inside the link (not a blank `a`).
 : @see viewItem:namedEntityPlace
 :)
declare %test:assertTrue function tsvine:place-empty-ref-uses-catalog-label() {
	let $expected := normalize-space(string(catalog:label("LOC3080Ferheb")))
	let $el := <placeName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }LOC3080Ferheb" />
	let $html := tsvine:html(viewItem:namedEntityPlace($el))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Empty persName with ref → catalog label (via TEI2HTML → namedEntity).
 : @see viewItem:TEI2HTML
 :)
declare %test:assertTrue function tsvine:person-empty-ref-uses-catalog-label() {
	let $expected := normalize-space(string(catalog:label("PRS1854Amdase")))
	let $el := <persName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }PRS1854Amdase" />
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Empty title with ref → catalog label (via TEI2HTML → namedEntity).
 : @see viewItem:TEI2HTML
 :)
declare %test:assertTrue function tsvine:title-empty-ref-uses-catalog-label() {
	let $expected := normalize-space(string(catalog:label("LIT1960Mashaf")))
	let $el := <title xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }LIT1960Mashaf" />
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Non-empty text still wins over catalog when present.
 : @see catalog:label
 : @see viewItem:entity-display
 :)
declare %test:assertTrue function tsvine:person-keeps-baked-text-when-present() {
	let $el := <persName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }PRS1854Amdase">BakedName</persName>
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	return contains($html, "BakedName")
};

(:~
 : Stored empty placeName (ref only): must not NPE in entity-html, and must
 : still resolve the catalog label. In-memory empties alone miss this hole.
 : @see viewItem:namedEntityPlace
 : @see viewItem:entity-html
 :)
declare %test:assertTrue function tsvine:persistent-empty-place-uses-catalog-label() {
	(: Render before catalog:label — a prior label call masks the empty-persistent NPE. :)
	let $pn := collection($tsvine:empty-col)//t:placeName[@ref][empty(node())]
	let $html := tsvine:html(viewItem:namedEntityPlace($pn))
	let $expected := normalize-space(string(catalog:label("LOC3080Ferheb")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Stored empty persName via TEI2HTML → namedEntityPerson → entity-html.
 : @see viewItem:TEI2HTML
 : @see viewItem:entity-html
 :)
declare %test:assertTrue function tsvine:persistent-empty-person-uses-catalog-label() {
	let $el := collection($tsvine:empty-col)//t:persName[@ref][empty(node())]
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	let $expected := normalize-space(string(catalog:label("PRS1854Amdase")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Stored empty title via TEI2HTML → namedEntityTitle → entity-html.
 : @see viewItem:TEI2HTML
 : @see viewItem:entity-html
 :)
declare %test:assertTrue function tsvine:persistent-empty-title-uses-catalog-label() {
	let $el := collection($tsvine:empty-col)//t:title[@ref][empty(node())]
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	let $expected := normalize-space(string(catalog:label("LIT1960Mashaf")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : Stored empty persName via namedEntityPersonNoLink (except note + entity-html).
 : Belt-and-suspenders for the NoLink span path (same gate as linked person).
 : @see viewItem:namedEntityPersonNoLink
 : @see viewItem:entity-html
 :)
declare %test:assertTrue function tsvine:persistent-empty-person-nolink-uses-catalog-label() {
	let $el := collection($tsvine:empty-col)//t:persName[@ref][empty(node())]
	let $html := tsvine:html(viewItem:namedEntityPersonNoLink($el))
	let $expected := normalize-space(string(catalog:label("PRS1854Amdase")))
	return contains($html, $expected) and string-length($expected) gt 0
};

(:~
 : msItem accordion button calls namedEntityTitleNoLink($msItem/t:title).
 : Records with no direct title (ESma008) must not XPTY0004 on entity-label-string.
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/332
 :)
declare %test:assertTrue function tsvine:msitem-without-title-does-not-xpty() {
	try {
		let $ms := <msItem xmlns="http://www.tei-c.org/ns/1.0" xml:id="ms_i1"><locus from="1" to="2" /></msItem>
		let $html := tsvine:html(viewItem:msItem($ms))
		return contains($html, "Item")
	} catch * { false() }
};
