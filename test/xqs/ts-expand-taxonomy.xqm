xquery version "3.1" encoding "UTF-8";

(:~
 : XQSuite for expand taxonomy policy (BetMasWeb#89 option 3).
 : encodingDesc must not inject canonicaltaxonomy (inline or xi:include).
 : The lists Roaster route remains for direct consumers.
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
 : No classDecl injected into encodingDesc (#89 drop).
 :)
declare %test:assertTrue function tsexpandtax:no-classDecl-injected() {
	empty(expand:tei2fulltei($tsexpandtax:encodingDesc, ())//t:classDecl)
};

(:~
 : No taxonomy xi:include either.
 :)
declare %test:assertTrue function tsexpandtax:no-taxonomy-xi-include() {
	empty(expand:tei2fulltei($tsexpandtax:encodingDesc, ())//xi:include[contains(@href, "canonicaltaxonomy")])
};

(:~
 : Must not bake the unavailable sentinel.
 :)
declare %test:assertTrue function tsexpandtax:no-unavailable-sentinel() {
	empty(
		expand:tei2fulltei($tsexpandtax:encodingDesc, ())
		//t:p[normalize-space(.) = "Canonical taxonomy unavailable."]
	)
};

(:~
 : Roaster handler still serves the lists document for direct API use.
 :)
declare %test:assertEquals("classDecl") function tsexpandtax:route-body-is-classDecl() {
	local-name(rutil:body(listsTax:canonicaltaxonomy(map {})))
};

declare %test:assertEquals(200) function tsexpandtax:route-is-roaster-200() {
	listsTax:canonicaltaxonomy(map {})($router:RESPONSE_CODE)
};
