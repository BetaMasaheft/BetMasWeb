xquery version "3.1";

module namespace expand = "https://www.betamasaheft.uni-hamburg.de/BetMas/expand";

declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xi = "http://www.w3.org/2001/XInclude";

import module namespace titles = "https://www.betamasaheft.uni-hamburg.de/BetMas/titles" at "xmldb:exist:///db/apps/BetMasWeb/modules/titlesData.xqm";
import module namespace switch2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/switch2" at "xmldb:exist:///db/apps/BetMasWeb/modules/switch2.xqm";
import module namespace expandnorm = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/expand-normalize-dimensions" at "xmldb:exist:///db/apps/BetMasWeb/modules/expand-normalize-dimensions.xqm";
import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";
import module namespace console = "http://exist-db.org/xquery/console";

declare variable $expand:zotero := collection("/db/apps/EthioStudies");

declare variable $expand:BMurl := "https://betamasaheft.eu/";

declare variable $expand:editorslist := doc("/db/apps/lists/editors.xml");

declare variable $expand:canontax := doc("/db/apps/lists/canonicaltaxonomy.xml");

declare variable $expand:fullTEIcol-path := "/db/apps/expanded";

(:~
 : Shared CURIE prefixDefs from the lists package (same source as
 : apprest / viewItem / exptit). Do not hardcode a twin here — it drifts
 : (pleiades matchPattern already had).
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/152
 :)
declare variable $expand:listPrefixDef := doc("/db/apps/lists/listPrefixDef.xml");

(:~
 : Calendars injected into the first profileDesc of expanded TEI.
 : Loaded from calendars/calendarDesc.xml — do not hardcode a twin here.
 :)
declare variable $expand:calendarDesc := doc($config:app-root || "/calendars/calendarDesc.xml")/t:calendarDesc;

(:~
 : When true, expand:file embeds EthioStudies/Zotero biblStruct for bm: ptrs.
 : Default false (Debake Task 2): keep source ptr/children; serve via catalog.
 : Override per call via expand:file options map or makeExpand ?enrich=bibl.
 : @see expand:file
 : @see catalog:bibl
 : @see batchExpand:enrich-opts
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/312
 :)
declare variable $expand:enrich-bibl as xs:boolean := false();

(:~
 : When true, inject title type=full, fill empty ref-attribute text, and fill
 : empty authFile / corresp t:ref text. URL rewrite of ref/corresp stays.
 : Default false (Debake Task 6): leave empty refs; HTML uses catalog labels.
 : When false, title type=full is omitted (not left empty). Override via
 : expand:file / tei2fulltei options map or makeExpand ?enrich=titles.
 : @see expand:file
 : @see expand:tei2fulltei
 : @see expand:ref-enrich-text
 : @see catalog:label
 : @see batchExpand:enrich-opts
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare variable $expand:enrich-titles as xs:boolean := false();

declare function expand:enrich-bibl() as xs:boolean {
	$expand:enrich-bibl
};

declare function expand:enrich-titles() as xs:boolean {
	$expand:enrich-titles
};

(:~
 : Option map override helper. Missing key → $default.
 :)
declare function expand:opt-boolean($opts as map(*), $key as xs:string, $default as xs:boolean) as xs:boolean {
	let $v := map:get($opts, $key)
	return if (exists($v)) then
		boolean($v)
	else
		$default
};

(:~
 : Resolve enrich-bibl / enrich-titles once so tei2fulltei does not re-default
 : per node. Other keys in $opts are preserved; enrich keys win as booleans.
 :)
declare function expand:with-enrich-defaults($opts as map(*)) as map(*) {
	map:merge(
		(
			$opts,
			map {
				"enrich-bibl": expand:opt-boolean($opts, "enrich-bibl", $expand:enrich-bibl),
				"enrich-titles": expand:opt-boolean($opts, "enrich-titles", $expand:enrich-titles)
			}
		),
		map {"duplicates": "use-last"}
	)
};

(:~
 : Indexed EthioStudies citation by bm: @tag (new-range Full). Catalog-aligned.
 :)
declare function expand:citation-by-tag($ptr as xs:string) as element()? {
	head(doc("/db/apps/EthioStudies/citations.xml")//*[@tag = $ptr])
};

(:~
 : TEI biblStruct for a bm: ptr — single head() lookup (no double if-scan).
 :)
declare function expand:biblStruct-by-bm($ptr as xs:string) as element(t:biblStruct)? {
	head($expand:zotero//t:biblStruct[t:note[@type = "tags"]/t:note[@type = "tag"] = $ptr])
};

(:~
 : Build expand bibl children from a Zotero/EthioStudies biblStruct.
 :)
declare %private function expand:bibl-element-from-struct(
	$ptr as xs:string,
	$z as element(t:biblStruct)
) as element(t:bibl) {
	<bibl xmlns="http://www.tei-c.org/ns/1.0">
		{
			if ($z/@corresp) then
				attribute corresp { $z/@corresp }
			else (
			)
		}
		{
			if ($z/@type) then
				attribute type { $z/@type }
			else (
			)
		}
		<ptr target="{ $ptr }" />
		{
			for $t in $z//t:title
			return <title>{ $t/@* }{ $t/node() }</title>
		}
		{
			for $a in $z//t:author
			return <author>{ $a/@* }{ $a/node() }</author>
		}
		{
			for $a in $z//t:editor
			return <editor>{ $a/@* }{ $a/node() }</editor>
		}
		{
			for $a in $z//t:pubPlace
			return <pubPlace>{ $a/@* }{ $a/node() }</pubPlace>
		}
		{
			for $a in $z//t:publisher
			return <publisher>{ $a/@* }{ $a/node() }</publisher>
		}
		{
			for $a in $z//t:date
			return <date>{ $a/@* }{ $a/node() }</date>
		}
		{
			for $a in $z//t:series
			return <series>{ $a/@* }{ $a/node() }</series>
		}
		{
			for $a in $z//t:biblScope
			return <biblScope>{ $a/@* }{ $a/node() }</biblScope>
		}
		{
			for $a in $z//t:note
			return <note>{ $a/@* }{ $a/node() }</note>
		}
	</bibl>
};

(:~
 : Citation-only fallback when biblStruct is missing but @tag hit (rare).
 :)
declare %private function expand:bibl-element-from-citation($ptr as xs:string, $cit as element()) as element(t:bibl) {
	<bibl xmlns="http://www.tei-c.org/ns/1.0">
		<ptr target="{ $ptr }" />
		<title>{ normalize-space(string-join($cit//text(), " ")) }</title>
	</bibl>
};

(:~
 : Resolve one bm: ptr to an enrich bibl element.
 : Prefer indexed citations.xml @tag (catalog-aligned); materialize TEI from
 : biblStruct when present (same shape as today's bake); citation title
 : fallback; else live Zotero TEI.
 :)
declare function expand:bibl-enrich-entry($ptr as xs:string) as element(t:bibl)? {
	let $cit := expand:citation-by-tag($ptr)
	let $z := expand:biblStruct-by-bm($ptr)
	return if (exists($z)) then
		expand:bibl-element-from-struct($ptr, $z)
	else if (exists($cit)) then
		expand:bibl-element-from-citation($ptr, $cit)
	else
		try {
			let $remote := head(
				doc(concat("https://api.zotero.org/groups/358366/items?tag=", $ptr, "&amp;format=tei"))//t:biblStruct
			)
			return if (exists($remote)) then
				expand:bibl-element-from-struct($ptr, $remote)
			else (
			)
		} catch * { console:log($err:description), () }
};

(:~
 : True when a bibl already carries expand-baked EthioStudies/Zotero children.
 :)
declare %private function expand:bibl-has-baked-kids($bibl as element(t:bibl)) as xs:boolean {
	exists(
		$bibl/(t:title | t:author | t:editor | t:pubPlace | t:publisher | t:date | t:series | t:biblScope | t:note | t:seg)
	)
};

(:~
 : One bibl: if bm: ptr-only, inject EthioStudies children (response copy).
 : Keeps authoring citedRange / ref. No-op when already baked or no cache hit.
 :)
declare %private function expand:enrich-bibl-one($bibl as element(t:bibl)) as element(t:bibl) {
	let $ptr := normalize-space($bibl/t:ptr/@target)
	return if (not(starts-with($ptr, "bm:")) or expand:bibl-has-baked-kids($bibl)) then
		element {fn:QName("http://www.tei-c.org/ns/1.0", "bibl")} { ($bibl/@*, expand:enrich-bibl-nodes($bibl/node())) }
	else
		let $entry := expand:bibl-enrich-entry($ptr)
		return if (empty($entry)) then
			element {fn:QName("http://www.tei-c.org/ns/1.0", "bibl")} { ($bibl/@*, expand:enrich-bibl-nodes($bibl/node())) }
		else
			element {fn:QName("http://www.tei-c.org/ns/1.0", "bibl")} {
				($bibl/@*[not(name() = "corresp")], $entry/@*, $entry/node(), $bibl/t:citedRange, $bibl/t:ref)
			}
};

(:~
 : Deep copy with bm: bibl enrich-on-read (does not write the DB).
 :)
declare function expand:enrich-bibl-nodes($nodes as node()*) as node()* {
	for $n in $nodes
	return typeswitch ($n)
		case element(t:bibl) return
			expand:enrich-bibl-one($n)
		case element() return
			element {node-name($n)} { ($n/@*, expand:enrich-bibl-nodes($n/node())) }
		case document-node() return
			document { expand:enrich-bibl-nodes($n/node()) }

		default return
			$n
};

(:~
 : Enrich-on-download: TEI copy with EthioStudies biblStruct children for bm:
 : ptrs that lack baked kids. Store stays ptr-only; do not xmldb:store result.
 : @param $tei expanded (or authoring) TEI root
 : @return new TEI element
 :)
declare function expand:enrich-bibl-tei($tei as element(t:TEI)) as element(t:TEI) {
	expand:enrich-bibl-nodes($tei)
};

(:~
 : Wall-clock CKPT line for expand:file (docker logs: grep 'expand:file CKPT').
 :)
declare %private function expand:ckpt($filepath as xs:string, $step as xs:string, $t0 as item()) {
	let $ms := ((util:system-time() - $t0) div xs:dayTimeDuration("PT1S")) * 1000
	return util:log("info", "expand:file CKPT " || $step || " " || $ms || "ms path=" || $filepath)
};

(:~
 : Recursively creates new collections if necessary.
 : improved from former gitsync:create-collections
 : to avoid issues with parts of a uri which are the same
 : and directly change ownership and access
 : @param $uri url to resource being added to db
 :)
declare function expand:create-collections($uri as xs:string) {
	let $collection-uri := substring($uri, 1)
	let $parts :=
		for $part at $p in tokenize($collection-uri, "/")
		return <part n="{ $p }">{ $part }</part>
	for $collection at $p in $parts
	let $index := $collection/@n
	let $parent-collection := concat("/", string-join($parts[@n lt $index]/text(), "/"), "/")
	let $current-path := concat($parent-collection, $collection)
	return if (xmldb:collection-available($current-path) or $current-path = "//") then (
	) else (
		xmldb:create-collection($parent-collection, $collection),
		let $createdcol := xs:anyURI($parent-collection || $collection)
		return (sm:chgrp($createdcol, "Cataloguers"), sm:chmod($createdcol, "rwxrwxr-x"))
	)
};

(:~
 : Safe placeholder for an unresolved expand:id CURIE. Callers write the
 : result straight into a @ref/@resp/@sameAs attribute rendered unescaped
 : as <a href>, so a prose diagnostic there breaks the link; this stays a
 : well-formed, traceable URI instead. Logs the diagnosis for debugging.
 : @param $prefix the CURIE prefix that failed to resolve
 : @param $id the original CURIE/id that could not be resolved
 : @param $reason short diagnosis, written to the log only
 : @return an https://betamasaheft.eu/unresolved-prefix/ URI, never $id
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/127
 :)
declare %private function expand:unresolved-id(
	$prefix as xs:string,
	$id as xs:string,
	$reason as xs:string
) as xs:string {
	util:log("warn", "expand:id: " || $reason || " - " || $id),
	$expand:BMurl || "unresolved-prefix/" || encode-for-uri($prefix) || "?id=" || encode-for-uri($id)
};

(:~
 : Resolve a CURIE / bare id to a URI via $expand:listPrefixDef.
 : Applies prefixDef matchPattern only as a whole-string match so
 : fn:replace cannot re-prefix underscore-separated runs (the ecrm
 : P129_is_about → …/P129_http://…/is_http://…/about failure mode).
 : @param $id CURIE, absolute http(s) URI, or bare BetMas id
 : @return resolved URI, or expand:unresolved-id's safe placeholder when the
 : prefix/pattern misses
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/127
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/152
 :)
declare function expand:id($id) {
	(: refactoring from post.xslt post:id :)
	if (starts-with($id, "http")) then
		$id
	else if (matches($id, "betmas:")) then
		$id
	else if (contains($id, ":") and not(contains($id, "."))) then
		let $prefix := substring-before($id, ":")
		let $local := substring-after($id, ":")
		let $pdef := $expand:listPrefixDef//t:prefixDef[@ident = $prefix]
		return if ($pdef) then
			let $pattern := "^" || string($pdef/@matchPattern) || "$"
			return if (matches($local, $pattern)) then
				replace($local, $pattern, string($pdef/@replacementPattern))
			else
				expand:unresolved-id($prefix, $id, "matchPattern does not match local part")
		else
			expand:unresolved-id($prefix, $id, "prefix not found in listPrefixDef")
	else
		"https://betamasaheft.eu/" || $id
};

declare function expand:should-mint-edition-id($node as node()) as xs:boolean {
	(: Only edition-structure divs — handNote/witness also use expand:attributes but must not share the div path. :)
	$node/self::t:div and
		$node/ancestor-or-self::t:div[@type = "edition"] and
		not($node/@xml:id) and
		($node/@type = "edition" or (not($node/@n) and not($node/@subtype)))
};

(:~
 : Mint a unique @xml:id for edition-structure divs that lack @n/@subtype.
 : Suffix encodes each ancestor-or-self div's local sibling index under the
 : edition subtree so nested divs (e.g. edition + section) cannot collide.
 : @param $node edition-structure t:div
 : @return minted id string
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/100
 :)
declare function expand:mint-edition-id($node as node()) as xs:string {
	let $tei-id := string(($node/ancestor::t:TEI/@xml:id)[1])
	let $path := string-join(
		for $d in $node/ancestor-or-self::t:div[ancestor-or-self::t:div[@type = "edition"]]
		return local-name($d) || string(count($d/preceding-sibling::*[local-name() = local-name($d)]) + 1),
		""
	)
	return if ($tei-id != "") then
		$path || $tei-id
	else
		$path || generate-id()
};

declare function expand:token($val) {
	(: refactoring from post.xslt post:token :)
	if (contains($val, " ")) then
		let $links :=
			for $l in tokenize($val, " ")
			return expand:id($l)
		return string-join($links, " ")
	else
		expand:id($val)
};

declare function expand:tei2fulltei($nodes as node()*, $bibliography) {
	expand:tei2fulltei($nodes, $bibliography, map {})
};

declare function expand:tei2fulltei($nodes as node()*, $bibliography, $opts as map(*)) {
	(: refactoring of post.xslt :)
	for $node in $nodes
	return typeswitch ($node)
		(: clears all comments :)
		case comment() return
			()
		case element(t:TEI) return
			<TEI xmlns="http://www.tei-c.org/ns/1.0">
				{
					$node/@type,
					$node/@xml:lang,
					$node/@xml:id,
					expand:tei2fulltei($node/t:teiHeader, $bibliography, $opts),
					if (count($node//t:listRelation) ge 1) then
						<standOff xmlns="http://www.tei-c.org/ns/1.0">
							<listRelation>
								{
									for $relations in $node//t:listRelation
									return expand:tei2fulltei($relations/node(), $bibliography, $opts)
								}
							</listRelation>
						</standOff>
					else (
					),
					expand:tei2fulltei($node/t:facsimile, $bibliography, $opts),
					expand:tei2fulltei($node/t:text, $bibliography, $opts)
				}
			</TEI>
		case element(t:listRelation) return
			()
		case element(t:listPrefixDef) return
			()
		case element(t:publicationStmt) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				($node/@*, expand:tei2fulltei($node/node(), $bibliography, $opts), expand:dateidno($node))
			}
		case element(t:encodingDesc) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					(: Drop stale expand artefacts (pre-#90 assertion wrapped as source-url);
					   log which file it was found in so a future legitimate source-url isn't
					   silently discarded unnoticed. :)
					let $stale := $node/node()[local-name() = "source-url"]
					let $_ := if (exists($stale)) then
						util:log(
							"warn",
							"expand:tei2fulltei: dropping " ||
								count($stale) ||
								" stale source-url element(s) in encodingDesc of " ||
								string($node/ancestor::t:TEI/@xml:id)
						)
					else (
					)
					return expand:tei2fulltei($node/node()[not(local-name() = "source-url")], $bibliography, $opts)
				),
				<p xmlns="http://www.tei-c.org/ns/1.0">Encoded according
                        to the <ref
						target="https://betamasaheft.eu/Guidelines/"
					>Beta maṣāḥǝft Guidelines</ref>.
                        These Guidelines detail the TEI format ruled by
                        the <ref
						target="https://betamasaheft.eu/Guidelines/?id=schemaView"
					>Beta maṣāḥǝft Schema</ref>.
                        The present TEI file is enriched with an
                        <ref
						target="https://github.com/BetaMasaheft/BetMas/blob/master/db/apps/BetMasWeb/modules/expand.xqm"
					>Xquery transformation</ref>
                        taking advantage of the <ref
						target="https://betamasaheft.eu"
					>exist-db database instance</ref> where
                        the data is stored and of the many external resources to which this data points to.</p>,
				$expand:listPrefixDef,
				let $mainid := $node/ancestor::t:TEI/@xml:id
				let $taxid := $expand:canontax//t:category[@xml:id]
				return if (not($mainid = $taxid/@xml:id)) then
					(: Public HTTPS URI so XInclude works outside eXist. Always
					   uses prod $expand:BMurl (not the local app host) so expanded
					   TEI artefacts stay portable; xi:fallback covers offline.
					   Served by GET /api/lists/canonicaltaxonomy.xml (BetMasWeb
					   Roaster for now — should move to BetMasApi one day). :)
					<xi:include
						xmlns:xi="http://www.w3.org/2001/XInclude"
						href="{ $expand:BMurl }api/lists/canonicaltaxonomy.xml"
						parse="xml"
					><xi:fallback><p>Canonical taxonomy unavailable.</p></xi:fallback></xi:include>
				else (
				),
				<refsDecl xmlns="http://www.tei-c.org/ns/1.0">
					{
						let $text := $node/ancestor::t:TEI//t:div[@type = "edition"]
						let $cS := expand:citeStructBypass($text/(t:div | t:lg | t:l))
						(: grouping + TEI NS citeStructure (no strip-ns); nested then desc per TEI :)
						return <citeStructure
							xmlns="http://www.tei-c.org/ns/1.0"
							delim="."
							match="//div[@type='edition']"
							unit="edition"
							use="@xml:id"
						>{ expand:groupCS($cS) }</citeStructure>
					}
				</refsDecl>
			}
		case element(t:relation) return
			<relation xmlns="http://www.tei-c.org/ns/1.0" name="{ $node/@name }" ref="{ expand:id($node/@name) }">
				{
					for $attribute in ($node/@active | $node/@passive | $node/@mutual)
					return attribute {$attribute/name()} { expand:token(normalize-space($attribute)) },
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				}
			</relation>
		case element(t:titleStmt) return
			<titleStmt xmlns="http://www.tei-c.org/ns/1.0">
				{
					(: enrich-titles false → omit title[@type=full] entirely (not an empty element). :)
					if (expand:opt-boolean($opts, "enrich-titles", $expand:enrich-titles)) then
						<title type="full">
							{
								try { expand:printTitleMainID(string($node/ancestor-or-self::t:TEI/@xml:id)) } catch * {
									util:log("INFO", concat("no full title added for ", string($node/ancestor-or-self::t:TEI/@xml:id)))
								}
							}
						</title>
					else (
					)
				}
				{ expand:tei2fulltei($node/node(), $bibliography, $opts) }
				{
					let $gened := $node//t:editor[@role = "generalEditor"]/@key
					for $resp in distinct-values($gened)
					return <respStmt corresp="https://betamasaheft.eu/team.html#{ $resp }" xml:id="ged-{ $resp }">
						<resp>general editor</resp>
						<name>{ $expand:editorslist//t:item[@xml:id = string($resp)]/text() }</name>
					</respStmt>
				}
				{
					let $ekeys := $node//t:editor[not(@role = "generalEditor")]/@key
					for $resp in distinct-values($ekeys)
					let $editor := $node//t:editor[@key = $resp][not(@role = "generalEditor")][1]
					let $role := $editor/@role
					return <respStmt
						corresp="https://betamasaheft.eu/team.html#{ $resp }"
						xml:id="{
							if ($role) then
								concat(substring($role, 1, 3), "-", $resp)
							else
								concat("ed-", $resp)
						}"
					>
						<resp>
							{
								if ($role) then
									string($role)
								else
									"editor"
							}
						</resp>
						<name>{ $expand:editorslist//t:item[@xml:id = string($resp)]/text() }</name>
					</respStmt>
				}
				{
					let $ekeys := $node//t:editor/@key
					let $cwhos := $node/ancestor-or-self::t:TEI//t:change/@who
					for $resp in distinct-values($cwhos[not(. = $ekeys)])
					return <respStmt corresp="https://betamasaheft.eu/team.html#{ $resp }" xml:id="{ $resp }">
						<resp>contributor</resp>
						<name>{ $expand:editorslist//t:item[@xml:id = string($resp)]/text() }</name>
					</respStmt>
				}
			</titleStmt>
		case element(t:revisionDesc) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				expand:tei2fulltei($node/node(), $bibliography, $opts)
			}
		case element(t:change) return
			<change xmlns="http://www.tei-c.org/ns/1.0" when="{ $node/@when }" who="#{ $node/@who }">
				<!--{let $resp := $node/@who return $expand:editorslist//t:item[@xml:id = string($resp)]/text()}: -->
				{ $node/text() }
			</change>
		case element(t:profileDesc) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					expand:tei2fulltei($node/node(), $bibliography, $opts),
					(: Inject calendarDesc once — multiple profileDesc siblings
					   would otherwise repeat the same xml:ids (world, …). :)
					if (empty($node/preceding-sibling::t:profileDesc)) then
						$expand:calendarDesc
					else (
					)
				)
			}
		case element(t:title) return
			expand:refel($node, $bibliography, $opts)
		case element(t:persName) return
			expand:refel($node, $bibliography, $opts)
		case element(t:placeName) return
			expand:refel($node, $bibliography, $opts)
		case element(t:origPlace) return
			expand:refel($node, $bibliography, $opts)
		case element(t:repository) return
			expand:refel($node, $bibliography, $opts)
		case element(t:msIdentifier) return
			expand:refel($node, $bibliography, $opts)
		case element(t:settlement) return
			expand:refel($node, $bibliography, $opts)
		case element(t:region) return
			expand:refel($node, $bibliography, $opts)
		case element(t:country) return
			expand:refel($node, $bibliography, $opts)
		case element(t:ref) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*[not(name() = "ref")][not(name() = "corresp")],
					expand:ref-link-attrs($node),
					expand:ref-enrich-text($node, $opts),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:editor) return
			let $k := $node/@key
			let $role := $node/@role
			return element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					attribute corresp { concat("https://betamasaheft.eu/team.html#", $k) },
					attribute {"xml:id"} {
						if ($role) then
							concat(substring($role, 1, 2), "-", $k)
						else
							$k
					},
					$expand:editorslist//t:item[@xml:id = string($k)]/text(),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:bibl) return
			(: enrich-bibl false: keep source ptr/children; do not swap in Zotero/EthioStudies. :)
			if (not(expand:opt-boolean($opts, "enrich-bibl", $expand:enrich-bibl))) then
				element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
					($node/@*, expand:tei2fulltei($node/node(), $bibliography, $opts))
				}
			else
				let $target := $node/t:ptr/@target
				let $matchingbibl := $bibliography[t:ptr/@target = $target]
				return element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
					(
						$node/@*[not(name() = "corresp")],
						$matchingbibl/@*[not(name() = "type")],
						if ($node/@corresp or $matchingbibl/@type) then
							<seg xmlns="http://www.tei-c.org/ns/1.0">
								{
									if ($node/@corresp) then
										attribute corresp { $node/@corresp }
									else (
									),
									if ($matchingbibl/@type) then
										attribute type { $matchingbibl/@type }
									else (
									)
								}
								<!-- attributes from original bibl-->
							</seg>
						else (
						),
						$matchingbibl/element(),
						expand:tei2fulltei($node/t:citedRange, $bibliography, $opts),
						if ($node/@corresp) then
							expand:biblCorresp($node/@corresp, $node)
						else (
						),
						expand:tei2fulltei($node/t:note, $bibliography, $opts),
						expand:tei2fulltei($node/t:ref, $bibliography, $opts)
					)
				}
		case element(t:handNote) return
			expand:attributes($node, $bibliography, $opts)
		case element(t:div) return
			expand:attributes($node, $bibliography, $opts)
		case element(t:witness) return
			expand:attributes($node, $bibliography, $opts)
		case element(t:term) return
			let $k := $node/@key
			return element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					attribute ana { concat("#", $k) },
					if (empty($node)) then
						$expand:canontax//t:category[@xml:id = $k]/t:catDesc/text()
					else (
					),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		(: case element(t:locus)
                return
                    element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
                        ($node/@*,
                        if ($node[not(text())]) then
                            (
                            let $valandcomma := (
                            let $fF := if ($node/preceding-sibling::text())
                            then
                                let $prevTextNode := $node/preceding-sibling::text()
                                let $clean := replace(string-join($prevTextNode), '\s', '')
                                return
                                    if (matches($clean, '[^\.]$'))
                                    then
                                        'f'
                                    else
                                        'F'
                            else
                                'F'
                            let $fFornot := if (($node/preceding-sibling::element())[1]/name() = 'locus') then
                                'x'
                                else if ($node/ancestor-or-self::t:TEI//t:extent/t:measure[@unit = 'page']) then 'pp'
                            else
                                if (($node/following-sibling::element())[1]/name() = 'locus') then
                                    ($fF || 'ols')
                                else
                                    ($fF || 'ol')

                            let $value :=
                            (if ($node/@from and $node/@to)
                            then

                                (
                                if ($fFornot = 'x') then
                                    ()
                                else
                                    ($fFornot ||
                                    (if (ends-with($fFornot, 's')) then
                                        ' '
                                    else
                                        's ')
                                    ))
                                || string($node/@from) || '–' || string($node/@to)
                            else
                                if ($node/@from) then
                                    ((if ($fFornot = 'x') then
                                        ()
                                    else
                                        ($fFornot || (if (ends-with($fFornot, 's')) then
                                            ' '
                                        else
                                            's ')))
                                    || string($node/@from || ' and following'))
                                else
                                    if ($node/@target)
                                    then
                                        let $targets :=
                                        if (contains($node/@target, ' '))
                                        then
                                            let $ts := for $t in tokenize($node/@target, ' ')
                                            return
                                                substring-after($t, '#')
                                            return
                                                (if ($fFornot = 'x') then
                                                    ()
                                                else
                                                    ($fFornot || 's. '))
                                                || string-join($ts, ', ')
                                        else
                                            ((if ($fFornot = 'x') then
                                                ()
                                            else
                                                ($fFornot || '. '))
                                            || substring-after(string($node/@target), '#'))
                                        let $cutlistoftargets := if (count($targets) ge 3) then
                                            (subsequence($targets, 1, 3), 'etc.')
                                        else
                                            $targets
                                        return
                                            string-join($cutlistoftargets, ', ')
                                    else
                                        $node/node()
                            )
                            return
                                $value
                            ,
                            if (($node/following-sibling::element())[1]/name() = 'locus') then
                                ', '
                            else
                                ()
                            )

                            return
                                replace(string-join($valandcomma), ' , ', ', ')
                            )
                        else
                            (),
                        expand:tei2fulltei($node/node(), $bibliography, $opts))
                    } :)
		case element(t:idno) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					if ($node/@facs) then
						let $mainFacs := $node/@facs
						return attribute corresp {
							if (
								starts-with($mainFacs, "http") or
									(starts-with($mainFacs, "#")) or
									contains($mainFacs, "vatlib") or
									contains($mainFacs, "gallica")
							) then
								$mainFacs
							else
								concat(
									$expand:BMurl,
									"api/iiif/",
									$node/ancestor-or-self::t:TEI/@xml:id,
									"/manifest",
									(
										if ($node/parent::t:altIdentifier/@xml:id) then
											"?alt=" || string($node/parent::t:altIdentifier/@xml:id)
										else if ($node/parent::t:altIdentifier) then
											"?alt=alt"
										else (
										)
									)
								)
						}
					else (
					),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:material) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					if (empty($node)) then
						string($node/@key)
					else (
					),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:condition) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					if (empty($node)) then
						string($node/@key)
					else (
					),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:custEvent) return
			element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
				(
					$node/@*,
					if (empty($node)) then
						string($node/@type)
					else (
					),
					expand:tei2fulltei($node/node(), $bibliography, $opts)
				)
			}
		case element(t:origDate) return
			expand:datelike($node, $bibliography, $opts)
		case element(t:date) return
			expand:datelike($node, $bibliography, $opts)
		case element(t:birth) return
			expand:datelike($node, $bibliography, $opts)
		case element(t:death) return
			expand:datelike($node, $bibliography, $opts)
		case element(t:floruit) return
			expand:datelike($node, $bibliography, $opts)
		(: any other not named element goes through :)
		case element() return
			try {
				element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
					(
						$node/@*,
						(: if($node[t:subst|t:choice]) then expand:optionsexpand($node, $bibliography)
                                 else :)
						expand:tei2fulltei($node/node(), $bibliography, $opts)
					)
				}
			} catch * { util:log("INFO", $err:description), util:log("INFO", (concat("error in the node ", name($node)))) }

		(: anything which is not a node of those named above, including text() and attributes :)
		default return
			$node
};

declare function expand:rn($n) as xs:string {
	if ($n/name() = "cb") then (
		string($n/preceding::t:pb[@n][1]/@n) || string($n/@n)
	) else if ($n/name() = "pb" and $n/@corresp) then (
		string($n/@n) || "[" || substring-after($n/@corresp, "#") || "]"
	) else if ($n/@n) then
		string($n/@n)
	else if ($n/@xml:id) then
		string($n/@xml:id)
	else if ($n/@subtype) then
		string($n/@subtype)
	else
		"tei:" || $n/name() || "[" || $n/position() || "]"
};

(:~
 : Normalise a citeStructure/@unit value to a single RNG-safe token.
 : Collapses whitespace to hyphens; NFKD-folds and strips combining marks
 : (\p{M}) so the result matches expanded RNG (\p{L}|\p{N}|\p{P}|\p{S})+.
 : Empty input becomes "unit".
 :
 : @param $raw candidate unit string (subtype, label text, or element name)
 : @return token safe for expanded citeStructure/@unit
 :)
declare function expand:citeUnit($raw as xs:string?) as xs:string {
	let $n := normalize-space($raw)
	let $folded := if ($n) then
		replace(normalize-unicode($n, "NFKD"), "\p{M}+", "")
	else
		""
	let $token := replace($folded, "\s+", "-")
	return if ($token) then
		$token
	else
		"unit"
};

declare function expand:citeStructure($level) {
	<citeStructure xmlns="http://www.tei-c.org/ns/1.0">
		{
			attribute unit {
				expand:citeUnit(
					if ($level/@subtype) then
						string($level/@subtype)
					else if ($level/t:label) then
						string-join($level/t:label//text())
					else if (local-name($level) = ("lb", "cb", "pb")) then
						local-name($level)
					else
						string($level/name())
				)
			}
		}
		{ attribute match { $level/name() } }
		{
			attribute use {
				if ($level/@n) then
					"@n"
				else if ($level/@subtype) then
					"@subtype"
				else
					"@xml:id"
			}
		}
		{ expand:citeStructBypass($level/(t:div | t:lg | t:l | t:cb | t:pb | t:lb)) }
		{ expand:citeStructBypass($level/t:ab/(t:div | t:lg | t:l | t:cb | t:pb | t:lb)) }
		<desc>{ expand:rn($level) }</desc>
	</citeStructure>
};

declare function expand:citeStructBypass($nodes) {
	for $sublevel in $nodes
	return expand:citeStructure($sublevel)
};

declare function expand:groupCS($cS) {
	for $c in $cS
	group by $Unit := $c/@unit
	return <citeStructure
		xmlns="http://www.tei-c.org/ns/1.0"
		match="{ string((distinct-values($c/@match))[1]) }"
		unit="{ expand:citeUnit($Unit) }"
		use="{ string((distinct-values($c/@use))[1]) }"
	>
		{ expand:groupCS($c/t:citeStructure) }
		<desc>
			<list>
				{
					for $desc in distinct-values($c/t:desc)
					return <item>{ $desc }</item>
				}
			</list>
		</desc>
	</citeStructure>
};

declare function expand:dateidno($node) {
	let $id := string($node/ancestor-or-self::t:TEI/@xml:id)
	(: let $log := util:log('INFO', $id) :)
	return (
		<date xmlns="http://www.tei-c.org/ns/1.0" type="expanded">
			{ format-dateTime(current-dateTime(), "[D1].[M1].[Y1] at [H01]:[m01]:[s01]") }
		</date>,
		let $time := max($node/ancestor-or-self::t:TEI//t:revisionDesc/t:change/xs:date(@when))
		return (
			<date xmlns="http://www.tei-c.org/ns/1.0" type="lastModified">{ format-date($time, "[D].[M].[Y]") }</date>,
			let $col := switch2:col($node/ancestor-or-self::t:TEI/@type)
			return (
				<idno xmlns="http://www.tei-c.org/ns/1.0" type="collection">{ $col }</idno>,
				<idno xmlns="http://www.tei-c.org/ns/1.0" type="url">https://betamasaheft.eu/{ $col }/{ $id }/main</idno>
			),
			<idno xmlns="http://www.tei-c.org/ns/1.0" type="URI">https://betamasaheft.eu/{ $id }</idno>,
			<idno xmlns="http://www.tei-c.org/ns/1.0" type="filename">{ $id }.xml</idno>,
			<idno xmlns="http://www.tei-c.org/ns/1.0" type="ID">{ $id }</idno>
		)
	)
};

declare function expand:datelike($node, $bibliography) {
	expand:datelike($node, $bibliography, map {})
};

declare function expand:datelike($node, $bibliography, $opts as map(*)) {
	element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
		(
			$node/@*,
			if (empty($node)) then
				let $atts :=
					for $att in $node/@*
					return (
						(
							switch ($att/name())
								case "notBefore" return
									"not before"
								case "notAfter" return
									"not after"
								case "cert" return
									"certainty:"
								case "resp" return
									string(expand:printTitleMainID(string($att)))
								default return
									$att/name()
						) ||
							" " ||
							$att/data()
					)
				return string-join($atts, " ")
			else (
			),
			(: if($node[t:subst|t:choice]) then expand:optionsexpand($node, $bibliography)
                                 else :)
			expand:tei2fulltei($node/node(), $bibliography, $opts)
		)
	}
};

declare function expand:refel($node, $bibliography) {
	expand:refel($node, $bibliography, map {})
};

declare function expand:refel($node, $bibliography, $opts as map(*)) {
	element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
		(
			$node/@*[not(name() = "ref")],
			if ($node/@ref) then
				expand:reflike($node/@ref)
			else (
			),
			if (expand:opt-boolean($opts, "enrich-titles", $expand:enrich-titles) and $node/@ref and not($node/text())) then
				(: repository/settlement/region/country content is macro.xtext
				   (text|g only) — unwrap expand:asTeiTitle's <seg> fallback to
				   plain text for these elements. :)
				let $title := expand:teiTitle(string($node/@ref))
				return if (
					local-name($node) = ("repository", "settlement", "region", "country") and $title instance of element()
				) then
					string($title)
				else
					$title
			else (
			),
			(: if($node[t:subst|t:choice]) then expand:optionsexpand($node, $bibliography)
                                 else :) expand:tei2fulltei($node/node(), $bibliography, $opts)
		)
	}
};

declare function expand:attributes($node, $bibliography) {
	expand:attributes($node, $bibliography, map {})
};

declare function expand:attributes($node, $bibliography, $opts as map(*)) {
	element {fn:QName("http://www.tei-c.org/ns/1.0", name($node))} {
		(
			$node/@*[not(name() = "corresp")][not(name() = "resp")][not(name() = "who")][not(name() = "ref")][not(
				name() = "sameAs"
			)][not(name() = "calendar")],
			(
				if (expand:should-mint-edition-id($node)) then
					attribute xml:id { expand:mint-edition-id($node) }
				else (
				)
			),
			if ($node/@corresp and $node[not(@type = "external")]) then
				attribute corresp {
					$expand:BMurl ||
						(
							if (starts-with($node/@corresp, "#")) then
								string($node/ancestor-or-self::t:TEI/@xml:id) || string($node/@corresp)
							else
								string($node/@corresp)
						)
				}
			else if ($node/@corresp and $node[@type = "external"]) then
				attribute corresp {
					(
						if (starts-with($node/@corresp, "#")) then
							string($node/ancestor-or-self::t:TEI/@xml:id) || string($node/@corresp)
						else
							string($node/@corresp)
					)
				}
			else (
			),
			if ($node/@calendar) then
				attribute calendar { "#" || $node/@calendar/data() }
			else (
			),
			if ($node/@who) then
				expand:wholike($node/@who)
			else (
			),
			if ($node/@resp) then
				expand:wholike($node/@resp)
			else (
			),
			if ($node/@ref) then
				expand:reflike($node/@ref)
			else (
			),
			if ($node/@sameAs) then
				expand:reflike($node/@sameAs)
			else (
			),
			expand:tei2fulltei($node/node(), $bibliography, $opts)
		),
		if ($node/name() = "witness" and $node[not(@type = "external")] and not($node/text())) then (
			let $filename := if (contains($node/@corresp, "#")) then
				substring-before($node/@corresp, "#")
			else
				$node/@corresp
			let $file := collection("/db/apps/BetMasData/")/id($filename)
			return ($file//t:msIdentifier/t:idno)
		) else (
		)
	}
};

(:~
 : Rewrite t:ref ref / corresp attributes to URL form (always; not gated by
 : enrich-titles).
 : @see expand:reflike
 : @see expand:ref-enrich-text
 :)
declare %private function expand:ref-link-attrs($node as element(t:ref)) {
	switch (true())
		case exists($node/@ref) return
			expand:reflike($node/@ref)
		case exists($node/@corresp) return
			expand:reflike($node/@corresp)
		default return
			()
};

(:~
 : Label/text bake for empty t:ref. Gated by enrich-titles. URL rewrite stays
 : in expand:ref-link-attrs. authFile and typed corresp fills share this flag.
 : @see $expand:enrich-titles
 : @see expand:ref-link-attrs
 : @see expand:printTitleMainID
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare %private function expand:ref-enrich-text($node as element(t:ref), $opts as map(*)) {
	if (not(expand:opt-boolean($opts, "enrich-titles", $expand:enrich-titles))) then (
	) else
		switch (true())
			case ($node/@ref and not($node/text())) return
				expand:printTitleMainID(string($node/@ref))
			case ($node/@type = "authFile" and string-length($node/text()) = 0) return
				expand:printTitleMainID(string($node/@corresp))
			case ($node[not(text())] and $node/@corresp and exists($node/@type[not(. = "authFile")])) return
				let $corrnode := $node/ancestor-or-self::t:TEI/id($node/@corresp)
				return switch (true())
					case exists($corrnode) return
						string(expand:printTitleMainID(string($node/ancestor-or-self::t:TEI/@xml:id))) ||
							" element " ||
							$corrnode/name() ||
							" with id " ||
							string($node/@corresp)
					case starts-with($node/@corresp, "#") return
						string(expand:printTitleMainID(string($node/ancestor-or-self::t:TEI/@xml:id))) ||
							" id " ||
							string($node/@corresp)
					default return
						expand:teiTitle(string($node/@corresp))
			default return
				()
};

declare function expand:reflike($attribute) {
	attribute {name($attribute)} {
		let $v := string($attribute)
		return if (starts-with($v, "http")) then
			$v
		else if (string-length($v) le 3) then
			(: Short values used to get a leading "#" — but fragments that
			   already start with "#" (e.g. "#p2", length 3) became "##p2".
			   Only short values are passed through unchanged; longer
			   "#"-prefixed refs still resolve via expand:id() below, same
			   as before this guard existed. :)
			if (starts-with($v, "#")) then
				$v
			else
				concat("#", $v)
		else
			expand:id($attribute)
	}
};

declare function expand:wholike($attribute) {
	attribute {name($attribute)} {
		let $v := string($attribute)
		return if (starts-with($v, "#") or starts-with($v, "http")) then
			$v
		else
			expand:id($attribute)
	}
};

(:~
 : Whether expand should still mutate lists/titleCache.xml for a given
 : exptit backend name. False for "catalog" (Phase 5); true for "legacy".
 : Test arity — production uses expand:writes-title-cache#0.
 :)
declare function expand:writes-title-cache($backend as xs:string) as xs:boolean {
	$backend ne "catalog"
};

(:~
 : Whether expand should still mutate lists/titleCache.xml.
 : False when CATALOG_BACKEND_EXPTIT=catalog (Phase 5 flip): serving
 : resolves titles via catalog artifacts, so the mutable cache write is
 : retired. Legacy backend keeps the write for oracle Arm A / older stacks.
 :)
declare function expand:writes-title-cache() as xs:boolean {
	expand:writes-title-cache(catalog:backend("exptit"))
};

(:~
 : Expands one raw TEI source file into its full expanded form and, when
 : expand:writes-title-cache() is true, syncs this document's own entry in
 : the shared title cache (titles:updateTitleCache). Does not mutate
 : bibliography.xml. Does not persist the expanded document itself - that's
 : the caller's responsibility (see batchExpand:expandOne).
 :
 : @param $filepath db path to the raw source TEI file
 : @return the expanded document
 :)
declare function expand:file($filepath) {
	expand:file($filepath, map {})
};

declare function expand:file($filepath as xs:string, $opts as map(*)) {
	let $opts := expand:with-enrich-defaults($opts)
	let $t0 := util:system-time()
	let $doc := doc($filepath)
	(: util:expand needs to go to a node, therefore the processing instructions need to be added back :)
	let $expanded := util:expand($doc/t:TEI)
	let $_ckpt1 := expand:ckpt($filepath, "after-util-expand", $t0)
	let $zotero := if (not(map:get($opts, "enrich-bibl"))) then (
	) else
		for $ptr in distinct-values($expanded//t:ptr/@target[starts-with(., "bm:")])
		return expand:bibl-enrich-entry($ptr)
	let $_ckpt2 := expand:ckpt($filepath, "after-bibl-enrich", $t0)
	(: Computed dimensions/layout: only this entry point — tei2fulltei alone does not normalize. :)
	let $full := expand:tei2fulltei($expanded, $zotero, $opts)[self::t:TEI]
	let $_ckpt3 := expand:ckpt($filepath, "after-tei2fulltei", $t0)
	let $result := document { expandnorm:normalize-tei($full) }
	let $_ckpt4 := expand:ckpt($filepath, "after-normalize", $t0)
	let $ownId := string($result/t:TEI/@xml:id)
	let $ownTitle := string(head($result/t:TEI//t:title[@type = "full"]))
	let $_cache := if (expand:writes-title-cache()) then
		titles:updateTitleCache($ownId, $ownTitle)
	else (
	)
	let $_ckpt5 := expand:ckpt($filepath, "done", $t0)
	return $result
};

(:~
 : True if $col is $root or a path strictly under it, with no ".."/"."
 : segments (rejects prefix tricks and traversal). Shared guard for any
 : module that restricts a collection-URI parameter to one root tree.
 : @param $col candidate collection URI
 : @param $root the root collection $col must be under
 : @return true if $col is safely within $root
 :)
declare function expand:is-allowed-collection($col as xs:string, $root as xs:string) as xs:boolean {
	let $under := $col = $root or starts-with($col, $root || "/")
	let $segments := tokenize($col, "/")
	return $under and empty($segments[. = ("..", ".")])
};

(:~
 : True for an authenticated, non-guest principal who is a DBA or a member
 : of the Editors group. Shared authorization check for the write-side
 : expand endpoints (expandShards:list, expandShards:deletions,
 : makeExpand.xql).
 : @return true if the current eXist principal may run a write-side expand op
 :)
declare function expand:caller-is-dba-or-editor() as xs:boolean {
	let $user := sm:id()//sm:real/sm:username/string()
	let $groups := sm:get-user-groups($user)
	return sm:is-authenticated() and $user ne "guest" and (sm:is-dba($user) or $groups = "Editors")
};

(:~
 : One-time (or re-run as needed) migration: harvests the title
 : already present in each already-expanded document under
 : $collectionUri into the shared title cache, keyed by each
 : document's own xml:id. No-op when expand:writes-title-cache() is
 : false (Phase 5 catalog exptit). Otherwise does not re-expand —
 : expand:file keeps the cache in sync under legacy; this catches up
 : documents expanded before the cache existed.
 :
 : @param $collectionUri a collection under /db/apps/expanded
 : @return a one-line summary, e.g. "backfilled 42 title(s)" or "skipped …"
 :)
declare function expand:backfillTitleCache($collectionUri as xs:string?) as xs:string {
	let $col := normalize-space($collectionUri)
	return if ($col = "" or empty($collectionUri)) then
		error(xs:QName("expand:EMPTY"), "collection parameter is required")
	else if (not(expand:is-allowed-collection($col, $expand:fullTEIcol-path))) then
		error(
			xs:QName("expand:BAD_ROOT"),
			"collection must be under " || $expand:fullTEIcol-path || " without .. segments, got: " || $col
		)
	else if (not(xmldb:collection-available($col))) then
		error(xs:QName("expand:MISSING"), "collection not found: " || $col)
	else if (not(expand:writes-title-cache())) then
		"skipped title-cache backfill (CATALOG_BACKEND_EXPTIT=catalog)"
	else
		let $docs := collection($col)//t:TEI[@xml:id]
		let $resolved :=
			for $doc in $docs
			let $title := string(head($doc//t:title[@type = "full"]))
			where normalize-space($title) != ""
			return map {"id": string($doc/@xml:id), "title": $title}
		let $_ :=
			for $entry in $resolved
			return titles:updateTitleCache($entry?id, $entry?title)
		return "backfilled " || count($resolved) || " title(s)"
};

(:
declare function expand:optionsexpand($model, $bibliography){
if($model/t:choice[t:corr][t:sic]) then
<choice xmlns="http://www.tei-c.org/ns/1.0"><corr>{$model//t:corr/@resp}{
for $n in $model/node() return if ($n/self::t:choice) then expand:tei2fulltei($n/t:corr/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</corr>
<sic>{$model//t:sic/@resp}{for $n in $model/node() return if ($n/self::t:choice) then expand:tei2fulltei($n/t:sic/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</sic></choice>
else if ($model/t:choice[t:reg][t:orig]) then
<choice xmlns="http://www.tei-c.org/ns/1.0"><reg>{$model//t:reg/@resp}{for $n in $model/node() return if ($n/self::t:choice) then expand:tei2fulltei($n/t:reg/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</reg>
<orig>{$model//t:orig/@resp}{for $n in $model/node() return if ($n/self::t:choice) then expand:tei2fulltei($n/t:orig/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</orig></choice>
else
<subst xmlns="http://www.tei-c.org/ns/1.0"><del>{$model//t:del/@*}{for $n in $model/node() return if ($n/self::t:subst) then expand:tei2fulltei($n/t:del/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</del>
<add>{$model//t:add/@*}{for $n in $model/node() return if ($n/self::t:subst) then expand:tei2fulltei($n/t:add/node(), $bibliography, $opts) else expand:tei2fulltei($n, $bibliography, $opts)}</add></subst>
};
 :)

declare function expand:biblCorrTok($corresp, $node) {
	let $c := if (starts-with($corresp, "#")) then
		concat($node/ancestor-or-self::t:TEI/@xml:id, $corresp)
	else
		string($corresp)
	let $anchor := if (contains($corresp, "#")) then
		substring-after($corresp, "#")
	else
		string($corresp)
	let $anchornode := $node/id($anchor)
	let $listWit := if ($anchornode/name() = "listWit") then
		for $witness in $anchornode
		return expand:teiTitle(string($witness/@corresp))
	else (
	)
	let $prefix := if ($listWit ge 1) then
		$listWit
	else if (string-length($anchornode/name()) ge 1) then (
		" ", $anchornode/name(), " "
	) else (
	)
	let $lang := if (string-length($anchornode/@xml:lang) ge 1) then
		concat(" [", $node//t:language[@ident = $anchornode/@xml:lang], "]")
	else (
	)
	let $wit := if (
		$anchornode/name() = "witness" and $anchornode[not(@type = "external")] and not($anchornode/text())
	) then (
		let $filename := if (contains($anchornode/@corresp, "#")) then
			substring-before($anchornode/@corresp, "#")
		else
			$anchornode/@corresp
		let $file := collection("/db/apps/BetMasData/")/id($filename)
		return ($file//t:msIdentifier/t:idno)
	) else (
	)
	let $text := if ($anchornode//text()) then
		$anchornode//text()
	else if ($wit) then
		string($wit)
	else
		substring-after($corresp, "#")
	return (
		$prefix,
		<ref
			xmlns="http://www.tei-c.org/ns/1.0"
			target="https://betamasaheft.eu/{ $node/ancestor-or-self::t:TEI/@xml:id }#{ $anchor }"
		>{ $text }</ref>
	)
};

declare function expand:biblCorresp($corresp, $node) {
	let $string := normalize-space($corresp)
	return <note xmlns="http://www.tei-c.org/ns/1.0" type='about'>about {
			if (contains($string, " ")) then
				for $corr at $p in tokenize($string, " ")
				return (
					expand:biblCorrTok($corr, $node),
					if ($p = count(tokenize($string, " "))) then (
					) else
						", "
				)
			else
				expand:biblCorrTok($corresp, $node)
		}
	</note>
};

(:~
 : Convert HTML title fallbacks (or plain unresolved markers) into TEI seg
 : with @corresp for expanded TEI. Website titles:printTitleID stays HTML.
 : Non-TEI elements (empty-NS span / w3-tag) always convert; atomic strings
 : convert when they match titlesData / titles unresolved markers (not TEI
 : element titles that merely contain those words).
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/88
 :)
declare function expand:asTeiTitle($value, $corresp as xs:string) {
	let $text := normalize-space(string-join($value!string(.), ""))
	let $isHtmlFallback := $value instance of element() and
		namespace-uri($value) ne "http://www.tei-c.org/ns/1.0" and
		(local-name($value) = "span" or contains(string(($value/@class)[1]), "w3-tag"))
	let $isPlainFallback := not($value instance of element()) and
		(
			starts-with($text, "No item:") or
				starts-with($text, "no item yet") or
				$text = "no id" or
				$text = "?" or
				starts-with($text, "More than 1 ") or
				(: titles:printTitleID's self-loop deletion notice is the
				   resolved title with an internal-jargon diagnostic suffix
				   appended, not a pure placeholder — matched by suffix,
				   unlike the prefix-only markers above. :)
				contains($text, "; formerlyAlsoListedAs is self-referential or empty]") or
				(: Permanent tombstone when formerlyAlsoListedAs is absent. :)
				contains($text, " was permanently deleted") or
				contains($text, " which was requested here but has been deleted on ")
		)
	return if ($isHtmlFallback or $isPlainFallback) then
		<seg xmlns="http://www.tei-c.org/ns/1.0" corresp="{ $corresp }">{ $text }</seg>
	else
		$value
};

declare function expand:teiTitle($id as xs:string) {
	expand:asTeiTitle(titles:printTitleID($id), $id)
};

declare function expand:printTitleMainID($id) {
	expand:asTeiTitle(titles:printTitleMainID(string($id)), string($id))
};
