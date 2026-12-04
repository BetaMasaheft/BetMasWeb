xquery version "3.1" encoding "UTF-8";

(:~
 : Catalog facade. Production arities choose a per-consumer backend from
 : services.xml (CATALOG_BACKEND_<CONSUMER>); test arities select one
 : explicitly. Unknown or missing values fail safe to "legacy".
 :
 : `legacy` is the frozen pre-Phase-2 implementation in catalog-legacy.xqm.
 : `catalog` is this module's own resolution: a Phase 3 artifact when one is
 : present, otherwise a query over expanded TEI through the shared selectors.
 : Bibliography is the exception: EthioStudies first, then an allowlisted
 : lists fallback, else empty.
 : The two are separate code paths on purpose — the parity oracle compares
 : them, which only means anything if they can disagree.
 :)
module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog";

declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace b = "betmas.biblio";
declare namespace util = "http://exist-db.org/xquery/util";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace selectors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-selectors" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog-selectors.xqm";
import module namespace legacy = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-legacy" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog-legacy.xqm";
import module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog-places.xqm";

declare variable $catalog:expanded := collection($config:data-root);

declare variable $catalog:raw := collection($config:bmdata-root);

(:
 : titleCache.xml is not consulted on the catalog backend — labels.xml /
 : structural catalog:record-label are the fact path (Phase 5). Legacy still
 : reads titleCache via catalog-legacy.xqm.
 :)

declare variable $catalog:textparts := doc("/db/apps/lists/textpartstitles.xml");

declare variable $catalog:persons := doc("/db/apps/lists/persNamesLabels.xml");

declare variable $catalog:institutions := doc("/db/apps/lists/institutions.xml");

declare variable $catalog:deleted := doc("/db/apps/lists/deleted.xml");

declare variable $catalog:bibliography := doc("/db/apps/lists/bibliography.xml");

declare variable $catalog:artifacts := "/db/apps/catalogs";

(:~
 : Text of the item whose @corresp is $id, or empty; the last match wins (a few
 : ids are listed twice). The lists and catalogs collections have range indexes
 : on @corresp (see their collection.xconf), so this is an index lookup, not a scan.
 :
 : Keep the predicate as the whole path and apply the position to the bound
 : result. Writing `($list//t:item[@corresp = $id])[last()]` defeats the index
 : and makes every lookup a full scan: about 220 ms each instead of about 1.5 ms.
 :
 : Do not replace this with a map or cache: a module-level map was rebuilt for
 : every query, and a cached map shared between requests returned other ids'
 : labels under concurrency.
 :)
declare %private function catalog:corresp-label($list as document-node()?, $id as xs:string) as xs:string? {
	let $matches := $list//t:item[@corresp = $id]
	return if (exists($matches)) then
		string($matches[last()])
	else (
	)
};

(:~
 : Labels / place-labels artifacts: doc() only, do not call catalog:artifact (private + freshness).
 :)
declare %private function catalog:artifact-doc($file as xs:string) as document-node()? {
	let $path := $catalog:artifacts || "/" || $file
	return if (doc-available($path)) then
		doc($path)
	else (
	)
};

declare function catalog:backend($consumer as xs:string) as xs:string {
	let $name := "CATALOG_BACKEND_" || upper-case(replace($consumer, "[^A-Za-z0-9]", "_"))
	let $configured := lower-case(config:service-url($name, "legacy"))
	return if ($configured = ("legacy", "catalog")) then
		$configured
	else
		"legacy"
};

declare %private function catalog:manifest() as element(catalog-manifest)? {
	if (doc-available($catalog:artifacts || "/manifest.xml")) then
		doc($catalog:artifacts || "/manifest.xml")/catalog-manifest
	else (
	)
};

declare %private function catalog:expanded-sha() as xs:string? {
	let $path := $catalog:artifacts || "/expanded-sha.txt"
	let $sha := if (util:binary-doc-available($path)) then
		util:binary-to-string(util:binary-doc($path))
	else if (unparsed-text-available($path)) then
		unparsed-text($path)
	else (
	)
	return $sha!normalize-space(normalize-unicode(., "NFC"))
};

declare function catalog:sha-matches($want as xs:string, $have as xs:string?) as xs:boolean {
	empty($have) or $want = $have
};

declare %private function catalog:artifact-fresh($name as xs:string) as xs:boolean {
	let $manifest := catalog:manifest()
	let $artifact := $manifest/artifact[@name = $name]
	return if (empty($manifest) or empty($artifact) or empty($artifact/@expanded-sha)) then
		true()
	else
		let $expected := normalize-space(normalize-unicode(string($artifact/@expanded-sha), "NFC"))
		let $actual := catalog:expanded-sha()
		return catalog:sha-matches($expected, $actual)
};

declare %private function catalog:artifact($name as xs:string) as document-node()? {
	let $path := $catalog:artifacts || "/" || $name
	return if (doc-available($path) and catalog:artifact-fresh($name)) then
		doc($path)
	else (
	)
};

declare function catalog:artifact-available($name as xs:string) as xs:boolean {
	exists(catalog:artifact($name))
};

(:~
 : Structural label for one expanded record id (no title type=full).
 : Used by labels.xml bake and catalog:raw-label fallback.
 : @param $id bare betmas xml:id
 : @return normalized label string, or empty
 : @see catalog:full-title
 : @see selectors:work-title
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function catalog:record-label($id as xs:string) as xs:string? {
	let $resource := catalog:expanded-tei($id)
	return if (empty($resource)) then (
	) else
		let $raw := switch (string($resource/@type))
			case "mss" return
				catalog:mss-label($resource)
			case "place"
			case "ins" return
				selectors:place-name($resource)
			case "pers" return
				normalize-space(string((selectors:person-name($resource))[1]))
			case "work"
			case "nar"
			case "studies" return
				normalize-space(string((selectors:work-title($resource))[1]))
			default return
				normalize-space(string(($resource//t:titleStmt/t:title[normalize-space(.) ne ""])[1]))
		let $label := normalize-space($raw)
		return if ($label = "" or starts-with($label, "No item:") or starts-with($label, "More than 1 ")) then (
		) else
			$label
};

(:~
 : Expanded TEI record by xml:id. Look up through the module-bound
 : $catalog:expanded: re-binding collection() over the whole expanded
 : collection on every call is far more expensive than the id() itself and
 : runs once per id in the labels bake. Only a miss falls back to a live
 : collection(): documents stored after this module was loaded (XQSuite
 : fixtures) are not in the bound set. The bound set is not refreshed either,
 : so a document replaced or deleted after module load may come back stale.
 : Callers that must see documents written earlier in the same query cannot
 : rely on this function. Values that are not NCNames (wd:Q…, gn:…) can never
 : match id(), so they skip the fallback.
 :)
declare %private function catalog:expanded-tei($id as xs:string) as element(t:TEI)? {
	let $bound := ($catalog:expanded/id($id))[self::t:TEI][1]
	return if (exists($bound)) then
		$bound
	else if ($id castable as xs:NCName) then
		(collection($config:data-root)/id($id))[self::t:TEI][1]
	else (
	)
};

(:~
 : Bare betmas id from a ref attribute (URL or already bare).
 :)
declare %private function catalog:bare-id($ref as xs:string?) as xs:string? {
	let $id := replace(normalize-space($ref), "^https?://betamasaheft\.eu/", "")
	return if ($id = "") then (
	) else
		$id
};

(:~
 : Place/country label for a location ref attribute. Prefer expanded then raw
 : TEI via selectors:place-name; else places:label (placeNamesLabels / external
 : wd / gn / pleiades - process cache only, no list mutation).
 : Do not re-enter catalog:record-label (eXist NPE on nested public call from
 : mss-label). Not titles:decidePlaceNameSource.
 :)
declare %private function catalog:loc-label-from-ref($ref as xs:string?) as xs:string? {
	let $id := catalog:bare-id($ref)
	return if (empty($id)) then (
	) else
		let $expanded := catalog:expanded-tei($id)
		let $tei := if (exists($expanded)) then
			$expanded
		else
			($catalog:raw/id($id))[self::t:TEI][1]
		let $from-tei := if (empty($tei)) then (
		) else
			normalize-space(string(selectors:place-name($tei)))
		let $label := if ($from-tei) then
			$from-tei
		else
			normalize-space(string(places:label($id)))
		return if ($label = "") then (
		) else
			$label
};

(:~
 : Manuscript shelfmark-style label. Needs institutions list and/or BetMasData
 : institution TEI for repository name/place (app-image bake must have them).
 : Settlement/country often carry only a ref attribute in raw institutions —
 : resolve that ref (same shape as titles:manuscriptLabelFormatter).
 :)
declare %private function catalog:mss-label($resource as element(t:TEI)) as xs:string? {
	let $repository-id := catalog:bare-id(string(($resource//t:repository/@ref)[1]))
	(: Empty id() keys throw on range index — skip lookups when no repository ref. :)
	let $from-list := if (empty($repository-id)) then (
	) else
		$catalog:institutions//t:item[@xml:id = $repository-id][1]
	let $ins-tei := if (empty($repository-id)) then (
	) else
		($catalog:raw/id($repository-id))[self::t:TEI][1]
	let $repository-name := if ($from-list) then
		normalize-space(string($from-list))
	else if ($ins-tei) then
		normalize-space(string(selectors:place-name($ins-tei)))
	else (
	)
	let $settlement := ($ins-tei//t:settlement)[1]
	let $country := ($ins-tei//t:country)[1]
	let $repository-place := if (empty($ins-tei)) then (
	) else if ($settlement/@ref) then
		catalog:loc-label-from-ref(string($settlement/@ref))
	else if ($settlement[normalize-space(.) ne ""]) then
		normalize-space(string($settlement))
	else if ($country/@ref) then
		catalog:loc-label-from-ref(string($country/@ref))
	else if ($country[normalize-space(.) ne ""]) then
		normalize-space(string($country))
	else (
	)
	return selectors:manuscript-label($resource, $repository-name, $repository-place)
};

(:~
 : Alias of catalog:record-label (historical name used by generate_artifacts.xq).
 : @see catalog:record-label
 :)
declare function catalog:full-title($id as xs:string) as xs:string? {
	catalog:record-label($id)
};

(:~
 : Serve-path label for batch / printTitle / query sort. Prefer a baked
 : title type=full when present (titles-on), else catalog:record-label
 : (titles-off / structural). Bind the type=full sequence before taking
 : the first item — parenthesized `($node//…[@x=…])[1]` defeats range
 : indexes (see ts-range-index-lookups).
 :)
declare function catalog:baked-or-record-label($id as xs:string) as xs:string? {
	if ($id = "") then (
	) else
		let $resource := catalog:expanded-tei($id)
		let $full-titles := if (empty($resource)) then (
		) else
			$resource//t:title[@type = "full"]
		let $full := normalize-space(string(head($full-titles)))
		return if ($full) then
			$full
		else
			catalog:record-label($id)
};

declare %private function catalog:raw-label($id as xs:string) {
	let $label := catalog:corresp-label(catalog:artifact-doc("labels.xml"), $id)
	return if (exists($label)) then
		text { $label }
	else
		catalog:record-label($id)
};

declare %private function catalog:subtitle($node as node(), $sub-id as xs:string) as xs:string {
	selectors:subtitle(
		$node,
		$sub-id,
		map {"label": catalog:resolve-label#1, "text": function ($nodes as node()*) { $nodes/text() }, "additio": false()}
	)
};

(:~
 : Formerly-also-listed-as relations whose @passive is $id.
 :
 : @param $id deleted id
 : @return the relation elements, or empty
 :)
declare %private function catalog:formerly($id as xs:string) as element(t:relation)* {
	$catalog:expanded//t:relation[@name = "betmas:formerlyAlsoListedAs"][@passive = $id]
};

(:~
 : Label for a deleted id: the successor's label when one exists, otherwise
 : a deletion notice. Relations come from catalog:formerly.
 :
 : @param $id deleted id
 : @param $deleted the deleted.xml item for $id
 : @return the label text
 :)
declare %private function catalog:deleted-label($id as xs:string, $deleted as element(t:item)) {
	let $formerly := catalog:formerly($id)
	let $active := ($formerly[normalize-space(@active) ne normalize-space($id)]/normalize-space(@active))[1]
	return if ($active) then
		catalog:resolve-label($active) ||
			" [now " ||
			$active ||
			", formerly also listed as " ||
			$id ||
			", which was requested here but has been deleted on " ||
			string($deleted/@change) ||
			"]"
	else if ($formerly) then
		string(catalog:record-label($id)) ||
			" [deleted on " ||
			string($deleted/@change) ||
			"; formerlyAlsoListedAs is self-referential or empty]"
	else
		$id || " was permanently deleted"
};

declare %private function catalog:resolve-label($id as xs:string) {
	(: Live predicate — deleted.xml is small (~1k) and must match `. = $id`
	   atomization; a load-time map diverged from test/list fixtures.
	   Bind before head() so eXist uses the itemtext range index. :)
	let $deleted-matches := $catalog:deleted//t:item[. = $id]
	let $deleted := head($deleted-matches)
	return if ($deleted) then
		catalog:deleted-label($id, $deleted)
	else if (starts-with($id, "sdc:")) then
		"La Synthaxe du Codex " || substring-after($id, "sdc:")
	else if ($id = "#") then
		<span class="w3-tag w3-red">{ "no item yet with id " || $id }</span>
	else if (exists(catalog:corresp-label($catalog:textparts, $id))) then
		text { catalog:corresp-label($catalog:textparts, $id) }
	else if (exists(catalog:corresp-label($catalog:persons, $id))) then
		text { catalog:corresp-label($catalog:persons, $id) }
	else if (ends-with($id, "#")) then
		catalog:resolve-label(substring($id, 1, string-length($id) - 1))
	else if (places:external($id)) then
		let $place-label := catalog:corresp-label(catalog:artifact-doc("place-labels.xml"), $id)
		return if (exists($place-label)) then
			text { $place-label }
		else
			places:label($id)
	else if ($id = "") then
		<span class="w3-tag w3-red">{ "no id" }</span>
	else if (contains($id, "#")) then
		let $main-id := replace(substring-before($id, "#"), "^" || $config:BMurl, "")
		let $sub-id := substring-after($id, "#")
		let $node := ($catalog:expanded/id($main-id))[1]
		return if (not($node)) then
			<span class="w3-tag w3-red">{ "No item: " || $main-id || ", could not check for " || $sub-id }</span>
		else if (starts-with($sub-id, "t")) then
			let $subtitles := $node//t:title[contains(@corresp, $sub-id)]
			return (
				$subtitles[@type = "main"]/text(),
				$subtitles[@type = "normalized"]/text(),
				$node//t:title[@xml:id = $sub-id]/text()
			)[1]
		else
			normalize-space(catalog:resolve-label($main-id) || ": " || catalog:subtitle($node, $sub-id))
	else
		(: Unlike the legacy chain, dotted citation suffixes such as
		   LIT1340EnochE.1.6-9 are stripped before the record lookup.
		   Prefer labels.xml artifact, then structural record-label — never
		   mutable lists/titleCache.xml (Phase 5). :)
		catalog:raw-label(replace($id, "(\.[A-Za-z0-9\-]+)", ""))
};

declare function catalog:label($id as xs:string) {
	catalog:label($id, catalog:backend("label"))
};

declare function catalog:label($id as xs:string, $backend as xs:string) {
	if ($backend = "catalog") then
		catalog:resolve-label($id)
	else
		legacy:label($id)
};

declare function catalog:labels($ids as xs:string*) {
	catalog:labels($ids, catalog:backend("labels"))
};

declare function catalog:labels($ids as xs:string*, $backend as xs:string) {
	$ids!catalog:label(., $backend)
};

declare function catalog:institutions() as element(t:item)* {
	catalog:institutions(catalog:backend("institutions"))
};

declare function catalog:institutions($backend as xs:string) as element(t:item)* {
	if ($backend != "catalog") then
		$catalog:institutions//t:item
	else if (catalog:artifact("institutions.xml")) then
		catalog:artifact("institutions.xml")//t:item
	else
		for $institution in $catalog:raw/t:TEI[@type = "ins"]
		let $id := string($institution/@xml:id)
		let $label := normalize-space(string(selectors:place-name($institution)))
		order by $label
		return <item xmlns="http://www.tei-c.org/ns/1.0" xml:id="{ $id }">{ $label }</item>
};

declare function catalog:textparts($id as xs:string) as element(t:item)* {
	catalog:textparts($id, catalog:backend("textparts"))
};

declare function catalog:textparts($id as xs:string, $backend as xs:string) as element(t:item)* {
	let $source := if ($backend = "catalog") then
		(catalog:artifact("textparts.xml"), $catalog:textparts)[1]
	else
		$catalog:textparts
	return $source//t:item[starts-with(@corresp, $id)]
};

(:~
 : Bibliography entry for the configured CATALOG_BACKEND_BIBL.
 :
 : @param $bm key with or without a bm: or bm_ prefix
 : @return the entry for that backend, or empty
 :)
declare function catalog:bibl($bm as xs:string) as element(b:entry)? {
	catalog:bibl($bm, catalog:backend("bibl"))
};

(:~
 : Normalize a bibliography key to the bm: form.
 :
 : @param $bm key with a bm: prefix, a bm_ prefix, or neither
 : @return the key starting with bm:
 :)
declare %private function catalog:bibl-normalize($bm as xs:string) as xs:string {
	if (starts-with($bm, "bm_")) then
		"bm:" || substring-after($bm, "bm_")
	else if (starts-with($bm, "bm:")) then
		$bm
	else
		"bm:" || $bm
};

(:~
 : Lists copy of a bibliography entry.
 :
 : Two single-value @id lookups, not @id = ($id, $alt). A general comparison
 : against a sequence full-scans bibliography.xml (~14s); one value uses the
 : range index (~10ms).
 :
 : @param $id key already in bm: form
 : @return the lists entry, or empty
 :)
declare %private function catalog:bibl-from-lists($id as xs:string) as element(b:entry)? {
	let $exact-matches := $catalog:bibliography//b:entry[@id = $id]
	let $exact := head($exact-matches)
	return if ($exact) then
		$exact
	else
		let $alt := replace($id, ":", "_")
		let $alt-matches := $catalog:bibliography//b:entry[@id = $alt]
		return head($alt-matches)
};

(:~
 : EthioStudies citation synthesized as a betmas.biblio entry.
 : b:citation is the full csl-entry text.
 :
 : @param $id key already in bm: form
 : @return the synthesized entry, or empty when citations.xml has no csl-entry
 :)
declare %private function catalog:bibl-from-ethio($id as xs:string) as element(b:entry)? {
	try {
		let $cit-matches := doc("/db/apps/EthioStudies/citations.xml")//*[@tag = $id]
		let $cit := head($cit-matches)
		let $divs := $cit//*:div[@class = "csl-entry"]
		let $div := head($divs)
		return if (empty($div)) then (
		) else
			<entry xmlns="betmas.biblio" id="{ $id }">
				<citation>{ normalize-space(string-join($div//text(), "")) }</citation>
				<reference>{ $div }</reference>
			</entry>
	} catch * { () }
};

(:~
 : Allowlist row for a bibliography key. Ignored when the bibl-exceptions
 : artifact pin does not match expanded-sha.txt.
 :
 : @param $id key already in bm: form
 : @return the exception entry, or empty
 :)
declare %private function catalog:bibl-exception($id as xs:string) as element()? {
	let $doc := catalog:artifact("bibl-exceptions.xml")
	return if (empty($doc)) then (
	) else
		let $matches := $doc//*:entry[@bm = $id]
		return head($matches)
};

(:~
 : Bibliography entry for an explicit backend.
 : catalog: EthioStudies, then a lists fallback only when the allowlist says
 : lists-fallback="true", otherwise empty.
 : any other value: lists only.
 :
 : @param $bm key with or without a bm: or bm_ prefix
 : @param $backend "catalog" or "legacy"
 : @return the entry, or empty
 :)
declare function catalog:bibl($bm as xs:string, $backend as xs:string) as element(b:entry)? {
	let $id := catalog:bibl-normalize($bm)
	return if ($backend != "catalog") then
		catalog:bibl-from-lists($id)
	else
		let $ethio := catalog:bibl-from-ethio($id)
		return if (exists($ethio)) then
			$ethio
		else
			let $ex := catalog:bibl-exception($id)
			return if (exists($ex) and $ex/@lists-fallback = "true") then
				catalog:bibl-from-lists($id)
			else (
			)
};

declare function catalog:retired($id as xs:string) as xs:boolean {
	catalog:retired($id, catalog:backend("retired"))
};

declare function catalog:retired($id as xs:string, $backend as xs:string) as xs:boolean {
	let $artifact := if ($backend = "catalog") then
		catalog:artifact("retired-ids.xml")
	else (
	)
	return if ($artifact) then
		exists($artifact//*[@xml:id = $id or @id = $id])
	else
		exists($catalog:deleted//t:item[. = $id])
};
