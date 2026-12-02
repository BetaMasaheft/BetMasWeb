xquery version "3.1" encoding "UTF-8";

(:~
 : Summary locus parens, taxonomy sentinel hide, empty incipit/explicit lang.
 :)
module namespace tsvisum = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-viewitem-summary-incipit";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "../../modules/viewItem.xqm";

declare %private function tsvisum:html($items as item()*) as xs:string {
	string-join(
		for $x in $items
		return if ($x instance of node()) then
			serialize($x)
		else
			string($x)
	)
};

(:~
 : Extracted summary must not emit empty "()" when msItem has no locus.
 :)
declare %test:assertTrue function tsvisum:summary-omits-empty-locus-parens() {
	let $tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" xml:id="TESTsumLocus">
		<teiHeader>
			<sourceDesc>
				<msDesc xml:id="ms">
					<msContents><summary>seed</summary><msItem xml:id="ms_i1"><title>Four Gospels</title></msItem></msContents>
				</msDesc>
			</sourceDesc>
		</teiHeader>
	</TEI>
	let $html := tsvisum:html(viewItem:TEI2HTML($tei//t:summary))
	return contains($html, "ms_i1") and contains($html, "Four Gospels") and not(contains($html, "()"))
};

(:~
 : Locus still wrapped in parens when present.
 :)
declare %test:assertTrue function tsvisum:summary-keeps-locus-parens() {
	let $tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" xml:id="TESTsumLocus2">
		<teiHeader>
			<sourceDesc>
				<msDesc xml:id="ms">
					<msContents>
						<summary>seed</summary>
						<msItem xml:id="ms_i1"><locus from="1r" to="2v" /><title>Four Gospels</title></msItem>
					</msContents>
				</msDesc>
			</sourceDesc>
		</teiHeader>
	</TEI>
	let $html := tsvisum:html(viewItem:TEI2HTML($tei//t:summary))
	return contains($html, "ms_i1") and contains($html, "(") and contains($html, "Four Gospels")
};

(:~
 : Baked expand fallback must not surface in encodingDesc HTML.
 :)
declare %test:assertTrue function tsvisum:hides-taxonomy-unavailable-sentinel() {
	let $p := <p xmlns="http://www.tei-c.org/ns/1.0">Canonical taxonomy unavailable.</p>
	let $html := tsvisum:html(viewItem:TEI2HTML($p))
	return not(contains($html, "Canonical taxonomy unavailable"))
};

(:~
 : Incipit without xml:lang must not render empty "()".
 :)
declare %test:assertTrue function tsvisum:incipit-omits-empty-lang-parens() {
	let $n := <incipit xmlns="http://www.tei-c.org/ns/1.0"><foreign xml:lang="en" /></incipit>
	let $html := tsvisum:html(viewItem:TEI2HTML($n))
	return contains($html, "Incipit") and not(contains($html, "Incipit ("))
};
