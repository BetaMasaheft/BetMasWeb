xquery version "3.1" encoding "UTF-8";

(:~
 : Shared offline place-label resolution: process cache, the maintained
 : placeNamesLabels list, the reference itself for wd:/gn:/pleiades: ids, then
 : the structural place name of the expanded TEI (selectors:place-name).
 : Stale-aware serving of the generated place-labels.xml artifact lives only in
 : catalog:resolve-label via catalog:artifact; this module never doc()s the
 : catalogs collection, so a STALE pin cannot leak here. Authority HTTP helpers
 : places:fetch and below are retained for other callers but not on this path.
 :)
module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places";

declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace http = "http://expath.org/ns/http-client";
declare namespace sparql = "http://www.w3.org/2005/sparql-results#";
declare namespace feed = "http://www.w3.org/2005/Atom";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace selectors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-selectors" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog-selectors.xqm";
import module namespace cache = "http://exist-db.org/xquery/cache";

declare variable $places:CACHE := "catalog-place-labels";

declare variable $places:list := doc("/db/apps/lists/placeNamesLabels.xml");

(:~
 : Expanded corpus, bound once per module instead of once per label call.
 :)
declare variable $places:expanded := collection($config:data-root);

declare %private function places:cache-name() as xs:string {
	let $ensure := cache:create($places:CACHE, map {"maximumSize": 10000, "expireAfterWrite": 86400})
	return $places:CACHE
};

(:~
 : True for the identifier shapes that have no BetMasaheft record and must be
 : resolved against an external authority.
 :)
declare function places:external($ref as xs:string) as xs:boolean {
	matches($ref, "wd:Q\d+") or starts-with($ref, "gn:") or starts-with($ref, "pleiades:")
};

declare function places:remember($ref as xs:string, $name as item()*) {
	cache:put(places:cache-name(), $ref, $name)
};

(:~
 : Bare record id from a ref: strips the canonical data prefix ($config:BMurl)
 : or this instance's own origin ($config:appUrl), and any fragment.
 :)
declare %private function places:bare-id($ref as xs:string) as xs:string {
	let $ref := replace($ref, "#.*$", "")
	let $server := $config:appUrl || "/"
	return if (starts-with($ref, $config:BMurl)) then
		substring-after($ref, $config:BMurl)
	else if ($config:appUrl ne "" and starts-with($ref, $server)) then
		substring-after($ref, $server)
	else
		$ref
};

(:~
 : TEI record for $id from the module-bound expanded collection. Falls back to a
 : live collection() only on a miss, so records stored after module load (test
 : fixtures) are still found; a record replaced or deleted after module load
 : may come back stale from the bound set.
 :)
declare %private function places:expanded-tei($id as xs:string) as element(t:TEI)? {
	let $bound := ($places:expanded/id($id))[self::t:TEI][1]
	return if (exists($bound)) then
		$bound
	else if ($id castable as xs:NCName) then
		(collection($config:data-root)/id($id))[self::t:TEI][1]
	else (
	)
};

(:~
 : Structural place label for a BetMas place record. Accepts a bare xml:id or a
 : record URL under $config:BMurl or $config:appUrl (an optional fragment is
 : ignored), looks the TEI up with id(), and returns the same name
 : catalog:record-label uses for place records. Never reads title type=full.
 :
 : @param $ref bare record id or record URL
 : @return normalized place name, or the empty sequence when there is no TEI or
 : the name is blank
 : @see selectors:place-name
 :)
declare function places:structural-label($ref as xs:string) as xs:string? {
	let $id := places:bare-id($ref)
	return if (normalize-space($id) = "") then (
	) else
		let $tei := places:expanded-tei($id)
		let $name := if (exists($tei)) then
			normalize-space(string(selectors:place-name($tei)))
		else
			""
		return if ($name = "") then (
		) else
			$name
};

declare function places:label($ref as xs:string) {
	let $cached := cache:get(places:cache-name(), $ref)
	return if (exists($cached)) then
		$cached
	else
		let $matches := $places:list//t:item[@corresp = $ref]
		let $listed := head($matches)/text()
		return if (exists($listed)) then
			$listed
		else if (places:external($ref)) then
			$ref
		else
			places:structural-label($ref)
};

declare function places:fetch($ref as xs:string) {
	if (starts-with($ref, "gn:")) then
		places:geonames($ref)
	else if (starts-with($ref, "pleiades:")) then
		places:pleiades($ref)
	else if (matches($ref, "wd:Q\d+")) then
		places:wikidata($ref)
	else (
	)
};

declare function places:geonames($string as xs:string) {
	let $gnid := substring-after($string, "gn:")
	let $xml-url := concat("http://api.geonames.org/get?geonameId=", $gnid, "&amp;username=betamasaheft")
	let $data := try {
		let $request := <http:request href="{ xs:anyURI($xml-url) }" method="GET" />
		return http:send-request($request)[2]
	} catch * { $err:description }
	return if ($data//toponymName) then
		$data//toponymName/text()
	else
		"no data from geonames"
};

declare function places:pleiades($string as xs:string) {
	let $plid := substring-after($string, "pleiades:")
	let $url := concat("https://pleiades.stoa.org/places/", $plid, "/atom")
	let $request := <http:request href="{ $url }" method="GET">
		<http:header name="Connection" value="close" />
	</http:request>
	let $title :=
		let $response := http:send-request($request)
		let $response-body := $response[2]
		return $response-body//feed:title
	return string($title[1])
};

declare function places:wikidata($ref as xs:string) {
	let $qid := substring-after($ref, "wd:")
	let $sparql := "SELECT * WHERE {
  wd:" || $qid || ' rdfs:label ?label .
  FILTER (langMatches( lang(?label), "EN" ) )
}'
	let $query := "https://query.wikidata.org/sparql?query=" || xmldb:encode-uri($sparql)
	let $req := try {
		let $request := <http:request href="{ xs:anyURI($query) }" method="GET" />
		return http:send-request($request)[2]
	} catch * { $err:description }
	return $req//sparql:result/sparql:binding[@name eq "label"]/sparql:literal[@xml:lang = "en"]/text()
};
