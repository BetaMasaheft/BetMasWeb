xquery version "3.1" encoding "UTF-8";

(:~
 : Named-entity HTML resolves labels via catalog when expand leaves empty
 : ref-attribute text (assemble-only / enrich-titles off).
 : @see viewItem:entity-display
 : @see catalog:label
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
module namespace tsvine = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-viewitem-namedentity";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "../../modules/viewItem.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";

declare variable $tsvine:bm := "https://betamasaheft.eu/";

declare %private function tsvine:html($items as item()*) as xs:string {
	string-join(
		for $x in $items
		return if ($x instance of node()) then
			serialize($x)
		else
			string($x)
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
 : Non-empty text still wins (enrich-titles still on during transition).
 :)
declare %test:assertTrue function tsvine:person-keeps-baked-text-when-present() {
	let $el := <persName xmlns="http://www.tei-c.org/ns/1.0" ref="{ $tsvine:bm }PRS1854Amdase">BakedName</persName>
	let $html := tsvine:html(viewItem:TEI2HTML($el))
	return contains($html, "BakedName")
};
