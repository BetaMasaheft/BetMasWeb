xquery version "3.1";

(:~
 : Focused XQSuite runner: catalog contract, selectors, oracle helpers, and golden labels.
 :)
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace exist = "http://exist.sourceforge.net/NS/exist";

import module namespace test = "http://exist-db.org/xquery/xqsuite" at "resource:org/exist/xquery/lib/xqsuite/xqsuite.xql";
import module namespace inspect = "http://exist-db.org/xquery/inspection";

declare option output:method "json";
declare option output:media-type "application/json";
(: Five catalog modules in one request. Same positive opt-in as test-runner.xq
   so the 125s public watchdog does not kill a local catalog run. :)
declare option exist:timeout "600000";

test:suite(
	(
		inspect:module-functions(xs:anyURI("ts-catalog-contract.xqm")),
		inspect:module-functions(xs:anyURI("ts-catalog-selectors.xqm")),
		inspect:module-functions(xs:anyURI("ts-catalog-places-label.xqm")),
		inspect:module-functions(xs:anyURI("ts-catalog-oracle.xqm")),
		inspect:module-functions(xs:anyURI("ts-catalog-golden-labels.xqm"))
	)
)
