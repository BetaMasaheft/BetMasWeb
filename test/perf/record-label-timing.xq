xquery version "3.1";

(:~
 : Bake-shape timing for catalog:record-label: one query, module bound once,
 : loop the sample ids per class (like generate_artifacts.xq) and time each
 : class with util:system-time(). Emits per-class totals and every label so
 : two module variants can be diffed byte-for-byte.
 :
 : The sample is read from /tmp/sample.xml inside the container
 : (test/perf/sample_ids.py output).
 :)

declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";

declare variable $local:sample := parse-xml(file:read("/tmp/sample.xml"))/sample;

declare function local:ms($start as xs:time, $end as xs:time) as xs:decimal {
	($end - $start) div xs:dayTimeDuration("PT0.001S")
};

<run>
	{
		for $class in distinct-values($local:sample/id/@class)
		let $ids := $local:sample/id[@class = $class]/string()
		let $start := util:system-time()
		let $labels :=
			for $id in $ids
			let $t0 := util:system-time()
			let $label := catalog:record-label($id)
			let $t1 := util:system-time()
			return <l id="{ $id }" ms="{ local:ms($t0, $t1) }">{ $label }</l>
		let $n := count($labels)
		let $end := util:system-time()
		return <class
			ms="{ local:ms($start, $end) }"
			ms-per-id="{ round-half-to-even(local:ms($start, $end) div $n, 2) }"
			n="{ $n }"
			name="{ $class }"
		>{ $labels }</class>
	}
</run>
