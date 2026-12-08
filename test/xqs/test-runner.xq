xquery version "3.1";

(:~
 : XQSuite runner for one test module per request.
 :
 : The public watchdog (query-timeout 125s, just above nginx) applies to every
 : query that does not opt in. This file used to import every suite and run
 : them in one request, so CI died at that cap while still compiling the
 : graph. xqSuite.js calls this once per module. A single heavy module may
 : outlive 125s; 600000 ms is the opt-in. eXist treats exist:timeout "-1" as
 : 0 ms, so the value must stay a positive integer.
 :
 : test-runner.xq?module=ts-refs.xqm
 : test-runner.xq?module=xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm
 :
 : @see https://github.com/eXist-db/exist-markdown/blob/master/test/xqs/test-runner.xq
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/44
 : @see http://www.exist-db.org/exist/apps/doc/xqsuite
 :)
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";
declare namespace exist = "http://exist.sourceforge.net/NS/exist";

import module namespace test = "http://exist-db.org/xquery/xqsuite" at "resource:org/exist/xquery/lib/xqsuite/xqsuite.xql";
import module namespace inspect = "http://exist-db.org/xquery/inspection";
import module namespace request = "http://exist-db.org/xquery/request";

declare option output:method "json";
declare option output:media-type "application/json";
declare option exist:timeout "600000";

declare function local:allowed-uri($name as xs:string) as xs:anyURI? {
	if (matches($name, "^ts-[A-Za-z0-9-]+\.xqm$")) then
		xs:anyURI($name)
	else if (
		$name =
			("xmldb:exist:///db/apps/BetMasWeb/modules/titlesData.xqm", "xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm")
	) then
		xs:anyURI($name)
	else (
	)
};

let $name := try { request:get-parameter("module", ())[1] } catch * { () }
let $uri := if ($name) then
	local:allowed-uri($name)
else (
)
return if (exists($uri)) then
	test:suite(inspect:module-functions($uri))
else
	error(
		QName("https://www.betamasaheft.uni-hamburg.de/BetMasWeb/test-runner", "BAD_MODULE"),
		"XQSuite runner requires one module per request: module=ts-name.xqm, or the titlesData or locus module URI."
	)
