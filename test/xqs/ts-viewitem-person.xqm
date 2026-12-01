xquery version "3.1" encoding "UTF-8";

(:~
 : XQSuite tests for modules/viewItem.xqm's html-templating conversion of
 : the "pers" body render - viewItem:person($item) calls
 : templates:apply(templates/itemPerson.html, ...) instead of building the
 : element tree inline.
 : Naming follows tei-publisher-lib: test/ts-<component>.xqm
 : @see https://github.com/eeditiones/tei-publisher-lib
 :
 : Written and confirmed passing against the pre-conversion viewItem:person
 : first (same TDD-for-a-refactor discipline as the other ts-viewitem-*
 : test modules), then re-confirmed after the conversion.
 :)
module namespace tsviperson = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-viewitem-person";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xmldb = "http://exist-db.org/xquery/xmldb";

import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "../../modules/viewItem.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";

(: Persistent empty persName — in-memory constructors do not reproduce #323. :)
declare variable $tsviperson:empty-pn-col := "/db/apps/BetMasWeb/test/_emptyPersName";

declare %private function tsviperson:doc($id as xs:string) as element()? {
	collection("/db/apps/expanded/persons")//t:TEI[@xml:id = $id]
};

(:
 : Following ts-viewitem-place.xqm's documented finding: live XPath on
 : templates:apply's returned node sequence is unreliable in this eXist
 : version, so assertions go through serialize()-then-contains() rather
 : than querying the live result.
 :
 : Following ts-viewitem-work.xqm's documented finding: bare <h2>/<h3>/<h4>
 : elements returned by non-wrap section functions pick up a stray
 : xmlns="" attribute when serialized standalone like this (invisible in
 : the real page, where they're part of the whole xhtml-namespaced
 : document instead), so heading assertions use `>Text<` rather than
 : `<h3>Text</h3>`.
 :)
declare %private function tsviperson:render($item as element()) as xs:string {
	string-join(
		for $x in viewItem:person($item)
		return serialize($x)
	)
};

declare %test:assertXPath("contains($result, 'id=&quot;MainData&quot;')") function tsviperson:renders-maindata-wrapper(

) {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare %test:assertTrue function tsviperson:names-heading-fixture-has-persname() {
	exists(tsviperson:doc("PRS8278SablaWa")//(t:personGrp | t:person)/t:persName)
};

declare %test:assertXPath("contains($result, '>Names<')") function tsviperson:renders-names-heading() {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare %test:assertXPath("contains($result, 'id=&quot;history&quot;')") function tsviperson:renders-history-section() {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare %test:assertTrue function tsviperson:notes-section-fixture-has-note() {
	exists(tsviperson:doc("PRS8663Sebastia")//t:person/t:note)
};

declare %test:assertXPath("contains($result, 'w3-container')") function tsviperson:renders-notes-section() {
	tsviperson:render(tsviperson:doc("PRS8663Sebastia"))
};

declare %test:assertTrue function tsviperson:sameas-fixture-has-sameas-attribute() {
	exists(tsviperson:doc("PRS8083Raphael")//t:person/@sameAs)
};

declare %test:assertXPath("contains($result, 'icon-vcard')") function tsviperson:renders-sameas-link-in-sidebar-heading(

) {
	tsviperson:render(tsviperson:doc("PRS8083Raphael"))
};

declare %test:assertTrue function tsviperson:dates-fixture-has-dated-birth-or-death() {
	exists(tsviperson:doc("PRS8787Severian")//(t:birth | t:death)[@when or @notBefore or @notAfter])
};

declare %test:assertXPath("contains($result, '>Dates')") function tsviperson:renders-dates-section() {
	tsviperson:render(tsviperson:doc("PRS8787Severian"))
};

declare %test:assertTrue function tsviperson:residence-fixture-has-residence() {
	exists(tsviperson:doc("PRS8692segeDen")//t:residence)
};

declare
	%test:assertXPath("contains($result, 'id=&quot;residence&quot;')")
function tsviperson:renders-residence-section() {
	tsviperson:render(tsviperson:doc("PRS8692segeDen"))
};

declare %test:assertXPath("contains($result, '>Author of<')") function tsviperson:renders-authorship-relation-section(

) {
	tsviperson:render(tsviperson:doc("PRS6378Ludolf"))
};

declare
	%test:assertXPath("contains($result, 'id=&quot;bibliography&quot;')")
function tsviperson:renders-bibliography-section() {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare %test:assertXPath("contains($result, 'Publication Statement')") function tsviperson:renders-standards-section(

) {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare
	%test:assertXPath("contains($result, 'data-value=&quot;person&quot;')")
function tsviperson:renders-attestations-button() {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

declare %test:assertXPath("contains($result, 'class=&quot;w3-hide&quot;')") function tsviperson:renders-resp-section() {
	tsviperson:render(tsviperson:doc("PRS8278SablaWa"))
};

(:~
 : Empty persistent persName in the person sidebar: `except` avoids
 : boolean-to-node-set (#323); sidebar must use entity-display so catalog
 : fills ref-only names (same hole as namedEntityPlace).
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/323
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare %test:setUp function tsviperson:empty-pn-setUp() {
	if (xmldb:collection-available($tsviperson:empty-pn-col)) then
		xmldb:remove($tsviperson:empty-pn-col)
	else (
	),
	xmldb:create-collection("/db/apps/BetMasWeb/test", "_emptyPersName"),
	xmldb:store(
		$tsviperson:empty-pn-col,
		"empty-pers.xml",
		<TEI xmlns="http://www.tei-c.org/ns/1.0" xml:id="PRSTESTempty">
			<teiHeader>
				<fileDesc>
					<titleStmt><title>empty persName fixture</title></titleStmt>
					<publicationStmt><p>test</p></publicationStmt>
					<sourceDesc>
						<listPerson><person><persName ref="https://betamasaheft.eu/PRS1854Amdase" /></person></listPerson>
					</sourceDesc>
				</fileDesc>
			</teiHeader>
			<text><body><div><p /></div></body></text>
		</TEI>
	)
};

declare %test:tearDown function tsviperson:empty-pn-tearDown() {
	if (xmldb:collection-available($tsviperson:empty-pn-col)) then
		xmldb:remove($tsviperson:empty-pn-col)
	else (
	)
};

declare %test:assertTrue function tsviperson:empty-persistent-persname-sidebar-without-boolean-error() {
	(: Render before catalog:label — prior label calls mask empty-persistent holes. :)
	let $item := collection($tsviperson:empty-pn-col)//t:TEI[@xml:id = "PRSTESTempty"]
	let $html := <wrap>{ viewItem:personSidebarNamesList(<ul />, map {"item": $item}) }</wrap>
	let $serialized := serialize($html)
	let $expected := normalize-space(string(catalog:label("PRS1854Amdase")))
	return exists($html//*:a) and string-length($expected) gt 0 and contains($serialized, $expected)
};
