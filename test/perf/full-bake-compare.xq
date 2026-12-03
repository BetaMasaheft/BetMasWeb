xquery version "3.1";

(:~
 : Full bake-shape run: the generate_artifacts.xq labels loop (minus storing),
 : timed, and compared item by item with the labels.xml already in the image.
 : Emits counts, elapsed ms and every mismatching id.
 :)

declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";

let $start := util:system-time()
let $labels := <list xmlns="http://www.tei-c.org/ns/1.0">
	{
		for $id in collection("/db/apps/expanded")/t:TEI/@xml:id/string()
		let $title := catalog:full-title($id)
		where normalize-space($title) ne ""
		return <item corresp="{ $id }">{ $title }</item>
	}
</list>
let $n := count($labels/t:item)
let $end := util:system-time()
let $baked := map:merge(
	for $item in doc("/db/apps/catalogs/labels.xml")//t:item
	return map:entry(string($item/@corresp), string($item)),
	map {"duplicates": "use-last"}
)
let $mismatch :=
	for $item in $labels/t:item
	let $id := string($item/@corresp)
	where not(map:contains($baked, $id)) or $baked($id) ne string($item)
	return <diff baked="{ $baked($id) }" id="{ $id }" now="{ string($item) }" />
let $generated := map:merge(
	for $item in $labels/t:item
	return map:entry(string($item/@corresp), true()),
	map {"duplicates": "use-last"}
)
let $missing := map:keys($baked)[not(map:contains($generated, .))]
return <full
	baked="{ map:size($baked) }"
	items="{ $n }"
	mismatches="{ count($mismatch) }"
	missing-now="{ count($missing) }"
	ms="{ ($end - $start) div xs:dayTimeDuration("PT0.001S") }"
>
	{
		$mismatch[position() le 200],
		for $id in $missing[position() le 200]
		return <missing id="{ $id }" />
	}
</full>
