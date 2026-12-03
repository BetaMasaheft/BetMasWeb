xquery version "3.1";

(:~
 : Micro-timings for the lookup shapes on the record-label hot path, same ids
 : for each shape. Each shape runs over all sample ids; ms are per lookup.
 :
 : Reads /tmp/sample.xml inside the container: docker cp test/perf/sample.xml
 : into it first (run-variant.sh does this for the timing harness).
 :)

declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog-places.xqm";

declare variable $local:sample := parse-xml(file:read("/tmp/sample.xml"))/sample;

declare variable $local:ids := $local:sample/id/string();

declare variable $local:expanded := collection($config:data-root);

declare variable $local:raw := collection($config:bmdata-root);

declare variable $local:institutions := doc("/db/apps/lists/institutions.xml");

declare variable $local:placelist := doc("/db/apps/lists/placeNamesLabels.xml");

declare function local:time($name as xs:string, $keys as xs:string*, $f as function (xs:string) as item()*) {
	let $start := util:system-time()
	let $n := sum(
		for $k in $keys
		return count($f($k))
	)
	let $end := util:system-time()
	let $ms := ($end - $start) div xs:dayTimeDuration("PT0.001S")
	return <shape
		calls="{ count($keys) }"
		hits="{ $n }"
		ms="{ $ms }"
		ms-per-call="{ round-half-to-even($ms div count($keys), 3) }"
		name="{ $name }" />
};

let $ins-ids := distinct-values(
	for $id in $local:sample/id[starts-with(@class, "mss_")]
	let $ref := string((($local:expanded/id(string($id)))[1]//t:repository/@ref)[1])
	return if (starts-with($ref, $config:BMurl)) then
		substring-after($ref, $config:BMurl)
	else
		$ref
)[. ne ""]
let $wd := distinct-values($local:placelist//t:item/@corresp[starts-with(., "wd:")])[position() le 100]
return <micro>
	{
		local:time(
			"collection(data-root)/id per call",
			$local:ids,
			function ($id) { (collection($config:data-root)/id($id))[self::t:TEI][1] }
		),
		local:time(
			"collection(data-root)/id per call, again",
			$local:ids,
			function ($id) { (collection($config:data-root)/id($id))[self::t:TEI][1] }
		),
		local:time("module-bound expanded/id", $local:ids, function ($id) { ($local:expanded/id($id))[self::t:TEI][1] }),
		local:time("collection(data-root) bind only", $local:ids, function ($id) { count(collection($config:data-root)) }),
		local:time(
			"collection(persons subcoll)/id per call",
			$local:ids,
			function ($id) { (collection($config:data-rootPr)/id($id))[self::t:TEI][1] }
		),
		local:time(
			"expanded TEI xml:id range predicate",
			$local:ids,
			function ($id) { $local:expanded/t:TEI[@xml:id = $id] }
		),
		local:time("module-bound raw/id (ins ids)", $ins-ids, function ($id) { ($local:raw/id($id))[self::t:TEI][1] }),
		local:time(
			"collection(bmdata)/id per call (ins ids)",
			$ins-ids,
			function ($id) { (collection($config:bmdata-root)/id($id))[self::t:TEI][1] }
		),
		local:time(
			"institutions list item xml:id predicate",
			$ins-ids,
			function ($id) { $local:institutions//t:item[@xml:id = $id][1] }
		),
		local:time("institutions list id()", $ins-ids, function ($id) { $local:institutions/id($id) }),
		local:time(
			"placeNamesLabels corresp predicate (wd)",
			$wd,
			function ($id) { ($local:placelist//t:item[@corresp = $id])[1]/text() }
		),
		local:time("places:label (wd)", $wd, function ($id) { places:label($id) })
	}
</micro>
