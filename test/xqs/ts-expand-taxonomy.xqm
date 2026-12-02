xquery version "3.1" encoding "UTF-8";

(:~
 : XQSuite for expand taxonomy in encodingDesc (BetMasWeb#89).
 : When lists/canonicaltaxonomy.xml is present, expand inlines classDecl
 : (prod XInclude GET is broken). xi:include remains only as a no-local fallback.
 :)
module namespace tsexpandtax = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-expand-taxonomy";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xi = "http://www.w3.org/2001/XInclude";

import module namespace expand = "https://www.betamasaheft.uni-hamburg.de/BetMas/expand" at "../../modules/expand.xqm";
import module namespace router = "http://e-editiones.org/roaster/router";
import module namespace rutil = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/rutil" at "../../modules/roaster-util.xqm";
import module namespace listsTax = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/listsTax" at "../../restviews/listsTaxonomy.xqm";

(:~
 : Minimal TEI whose xml:id is not a taxonomy category id.
 :)
declare variable $tsexpandtax:tei := <TEI xmlns="http://www.tei-c.org/ns/1.0" xml:id="LITTESTtaxXi">
	<teiHeader><encodingDesc><p>seed</p></encodingDesc></teiHeader>
	<text><body><div type="edition"><ab>x</ab></div></body></text>
</TEI>;

declare variable $tsexpandtax:encodingDesc := $tsexpandtax:tei//t:encodingDesc;

(:~
 : With local lists taxonomy present, expand inlines classDecl (no xi:include).
 :)
declare %test:assertEquals("classDecl") function tsexpandtax:inlines-local-classDecl() {
	let $out := expand:tei2fulltei($tsexpandtax:encodingDesc, ())
	return local-name(($out//t:classDecl)[1])
};

(:~
 : No xi:include when the lists copy is available (avoid prod 400 fallback bake).
 :)
declare %test:assertTrue function tsexpandtax:no-xi-include-when-local-tax-present() {
	let $out := expand:tei2fulltei($tsexpandtax:encodingDesc, ())
	return empty($out//xi:include)
};

(:~
 : Must not bake the unavailable sentinel when local tax exists.
 :)
declare %test:assertTrue function tsexpandtax:no-unavailable-sentinel-when-local() {
	let $out := expand:tei2fulltei($tsexpandtax:encodingDesc, ())
	return empty($out//t:p[normalize-space(.) = "Canonical taxonomy unavailable."])
};

(:~
 : Roaster handler returns the stored classDecl document.
 :)
declare %test:assertEquals("classDecl") function tsexpandtax:route-body-is-classDecl() {
	local-name(rutil:body(listsTax:canonicaltaxonomy(map {})))
};

declare %test:assertEquals(200) function tsexpandtax:route-is-roaster-200() {
	listsTax:canonicaltaxonomy(map {})($router:RESPONSE_CODE)
};
