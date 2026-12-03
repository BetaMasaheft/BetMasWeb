xquery version "3.1";

(:~
 : Function-level trace of catalog:record-label over the mss sample classes
 : (system:trace call counts and elapsed time per function).
 :
 : Reads /tmp/sample.xml inside the container: docker cp test/perf/sample.xml
 : into it first (run-variant.sh does this for the timing harness).
 :)

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";

declare variable $local:ids := parse-xml(file:read("/tmp/sample.xml"))/sample/id[@class =
	("mss_loc", "mss_wd", "pers")]/string();

let $_ := system:clear-trace()
let $_ := system:enable-tracing(true(), false())
let $n := count(
	for $id in $local:ids
	return catalog:record-label($id)
)
let $trace := system:trace()
let $_ := system:enable-tracing(false())
return <trace ids="{ $n }">{ $trace }</trace>
