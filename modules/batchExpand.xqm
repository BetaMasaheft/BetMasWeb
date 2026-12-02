xquery version "3.1" encoding "UTF-8";

(:~
 : Parametrized batch expand driver for CI / makeExpand.
 : Imports canonical BetMasWeb expand.xqm (not frozen BetMas / Service copies).
 :
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 :)
module namespace batchExpand = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/batchExpand";

declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace expand = "https://www.betamasaheft.uni-hamburg.de/BetMas/expand" at "xmldb:exist:///db/apps/BetMasWeb/modules/expand.xqm";

declare variable $batchExpand:data-root := "/db/apps/BetMasData";

(:~
 : Parse makeExpand ?enrich= allowlist into an expand:file options map.
 : Absent / empty sequence → map {} (module defaults: bibl off, titles off).
 : Present (including empty string) → only listed enrichments are true;
 : unknown tokens ignored. Tokens: bibl, titles (aliases enrich-bibl /
 : enrich-titles accepted).
 : @param $enrich request:get-parameter("enrich", ()) value(s), or ()
 : @return options map for expand:file / expandCollection
 : @see expand:file
 : @see $expand:enrich-bibl
 : @see $expand:enrich-titles
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/312
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function batchExpand:enrich-opts($enrich as item()*) as map(*) {
	if (empty($enrich)) then
		map {}
	else
		let $tokens :=
			for $raw in $enrich
			for $t in tokenize(string($raw), ",")
			let $tok := lower-case(normalize-space($t))
			where $tok ne ""
			return $tok
		return map {
			"enrich-bibl": ($tokens = "bibl" or $tokens = "enrich-bibl"),
			"enrich-titles": ($tokens = "titles" or $tokens = "enrich-titles")
		}
};

(:~
 : Trims $collectionUri and refuses empty, out-of-tree, or missing input
 : (no silent full-corpus run). Shared preamble for expandCollection and
 : expandUnmirrored.
 : @param $collectionUri e.g. /db/apps/BetMasData/works/1-1000
 : @return $collectionUri, trimmed of a trailing slash
 :)
declare %private function batchExpand:validated-collection($collectionUri as xs:string?) as xs:string {
	(: Trailing slash(es) stripped: left in, they shift tokenize's last
	   segment to "" and corrupt every downstream relative-path comparison
	   in prune-mirror (a double slash matches no real resource path). :)
	let $col := replace(normalize-space($collectionUri), "/+$", "")
	return if ($col = "" or empty($collectionUri)) then
		error(xs:QName("batchExpand:EMPTY"), "collection parameter is required")
	else if (not(expand:is-allowed-collection($col, $batchExpand:data-root))) then
		error(
			xs:QName("batchExpand:BAD_ROOT"),
			"collection must be under " || $batchExpand:data-root || " without .. segments, got: " || $col
		)
	else if (not(xmldb:collection-available($col))) then
		error(xs:QName("batchExpand:MISSING"), "collection not found: " || $col)
	else
		$col
};

(:~
 : Expand every TEI under $collectionUri into /db/apps/expanded/... and prune
 : the mirrored subtree so it contains no resources absent from BetMasData
 : (mirror sync). Refuses empty / missing / out-of-tree collection (no silent
 : full-corpus run). Prune runs only after a successful expand pass.
 :
 : @param $collectionUri e.g. /db/apps/BetMasData/works/1-1000
 : @return summary "expanded N file(s) in T seconds"
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 :)
declare function batchExpand:expandCollection($collectionUri as xs:string?) as xs:string {
	batchExpand:expandCollection($collectionUri, map {})
};

(:~
 : Same as expandCollection#1 with an expand:file options map
 : (enrich-bibl / enrich-titles overrides).
 :)
declare function batchExpand:expandCollection($collectionUri as xs:string?, $opts as map(*)) as xs:string {
	let $col := batchExpand:validated-collection($collectionUri)
	return let $context := collection($col)//t:TEI
		let $expanded-col := batchExpand:expanded-mirror($col)
		let $t0 := util:system-time()
		let $_ :=
			for $file in $context
			return batchExpand:expandOne($file, $opts)
		(: Fresh, not a pre-loop snapshot - avoids pruning a file a
		   concurrent writer stored here while this batch was expanding. :)
		let $pruned := batchExpand:prune-mirror($expanded-col, batchExpand:expected-relative-paths($col))
		let $_log := if ($pruned gt 0) then
			util:log("INFO", "pruned " || $pruned || " stale resource(s) from " || $expanded-col)
		else (
		)
		let $secs := (util:system-time() - $t0) div xs:dayTimeDuration("PT1S")
		return "expanded " || count($context) || " file(s) in " || $secs || " seconds"
};

(:~
 : Expand TEI under $collectionUri that have no resource at the mirrored
 : expanded URI. Creates new subcollections as needed (expanded#40). Does
 : not re-expand existing twins and does not prune the mirror.
 :
 : @param $collectionUri e.g. /db/apps/BetMasData/manuscripts
 : @return summary "expanded N file(s) in T seconds" (N may be 0)
 : @see https://github.com/BetaMasaheft/expanded/issues/40
 :)
declare function batchExpand:expandUnmirrored($collectionUri as xs:string?) as xs:string {
	batchExpand:expandUnmirrored($collectionUri, map {})
};

(:~
 : Same as expandUnmirrored#1 with an expand:file options map.
 :)
declare function batchExpand:expandUnmirrored($collectionUri as xs:string?, $opts as map(*)) as xs:string {
	let $col := batchExpand:validated-collection($collectionUri)
	return let $missing :=
			for $file in collection($col)//t:TEI
			return if (doc-available(replace(base-uri($file), "/BetMasData/", "/expanded/"))) then (
			) else
				$file
		let $t0 := util:system-time()
		let $_ :=
			for $file in $missing
			return batchExpand:expandOne($file, $opts)
		let $secs := (util:system-time() - $t0) div xs:dayTimeDuration("PT1S")
		return "expanded " || count($missing) || " file(s) in " || $secs || " seconds"
};

(:~
 : Mirrored expanded collection URI for a BetMasData collection. Prefix
 : substitution, not a delimiter-anchored replace: the bare root has no
 : trailing slash for "/BetMasData/" to match, which used to alias back
 : onto the live source. Reuses $expand:fullTEIcol-path so the two roots
 : can't drift apart.
 : @param $data-col $batchExpand:data-root or a collection under it
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 :)
declare function batchExpand:expanded-mirror($data-col as xs:string) as xs:string {
	$expand:fullTEIcol-path || substring-after($data-col, $batchExpand:data-root)
};

(:~
 : TEI paths (relative to $col) currently present in $col. Not memoized -
 : callers should call this right before using the result.
 : @param $col a BetMasData collection
 : @return distinct paths, relative to $col, of every t:TEI currently in it
 :)
declare function batchExpand:expected-relative-paths($col as xs:string) as xs:string* {
	distinct-values(
		for $file in collection($col)//t:TEI
		return substring-after(base-uri($file), $col || "/")
	)
};

(:~
 : True when $rel (path relative to a mirrored expanded collection) has a
 : path segment exactly `new`, at any depth - ID-reservation stubs written
 : straight into the mirror (no BetMasData source yet) live under a `new/`
 : subcollection and must survive prune until promoted to a permanent path.
 : @param $rel path relative to an expanded mirror collection
 : @return true if any path segment is the literal string "new"
 : @see https://github.com/BetaMasaheft/expanded/issues/31
 :)
declare %private function batchExpand:is-new-reservation-path($rel as xs:string) as xs:boolean {
	some $seg in tokenize($rel, "/") satisfies $seg = "new"
};

(:~
 : True when $col itself is an ID-reservation collection (last path segment
 : is exactly `new`). Expanding such a collection mirrors to
 : `/db/apps/expanded/.../new`; relative resource paths then have no `new`
 : segment, so is-new-reservation-path cannot protect app-only WIP.
 : @param $col absolute collection URI (BetMasData or expanded mirror)
 : @return true if the collection is a reservation staging area
 :)
declare %private function batchExpand:is-new-reservation-collection($col as xs:string) as xs:boolean {
	tokenize($col, "/")[last()] = "new"
};

(:~
 : Remove resources under $expanded-col whose path (relative to
 : $expanded-col) is not in $expected. Ignores eXist collection metadata.
 : Refuses to prune when $expected is empty: a source collection that
 : exists but currently has zero TEI files is indistinguishable from a
 : sync race, and pruning would otherwise wipe the entire mirrored
 : subtree - the same "no silent full-corpus" guarantee expandCollection
 : already gives the top-level empty/missing checks.
 : A descendant whose relative path has a `new` segment is a WIP
 : ID-reservation stub, not an orphan expand leftover - unless its
 : basename also appears elsewhere in $expected outside `new/`, which
 : means the id was promoted to a permanent path and the stale copy under
 : `new/` is a resolved leftover, safe to remove.
 : When $expanded-col itself is a reservation collection (`…/new`), skip
 : prune entirely: relative paths lack a `new` segment, and app-only WIP
 : (create-new → expanded, not yet in BetMasData) must survive a dedicated
 : `{corpus}/new` expand job. Overdue cleanup stays with assemble (git) and
 : parent-expand promotion (live).
 :
 : @param $expanded-col e.g. /db/apps/expanded/works/1-1000
 : @param $expected source paths (relative to the BetMasData collection
 : that mirrors to $expanded-col) that must remain
 : @return number of resources removed
 : @see https://github.com/BetaMasaheft/expanded/issues/11
 : @see https://github.com/BetaMasaheft/expanded/issues/31
 :)
declare %private function batchExpand:prune-mirror($expanded-col as xs:string, $expected as xs:string*) as xs:integer {
	if (empty($expected)) then (
		util:log(
			"warn",
			"batchExpand:prune-mirror: skipping " || $expanded-col || " - source collection currently has 0 TEI file(s)"
		),
		0
	) else if (not(xmldb:collection-available($expanded-col))) then
		0
	else if (batchExpand:is-new-reservation-collection($expanded-col)) then (
		util:log(
			"info",
			"batchExpand:prune-mirror: skipping reservation collection " || $expanded-col || " - keep app-only WIP"
		),
		0
	) else
		let $expected-map := map:merge(
			for $e in $expected
			return map:entry($e, true())
		)
		let $promoted-basenames := map:merge(
			for $e in $expected
			where not(batchExpand:is-new-reservation-path($e))
			return map:entry(tokenize($e, "/")[last()], true())
		)
		let $removed :=
			for $path in batchExpand:descendant-resources($expanded-col)
			let $name := tokenize($path, "/")[last()]
			let $rel := substring-after($path, $expanded-col || "/")
			where not($name = "__contents__.xml") and
				not(map:contains($expected-map, $rel)) and
				(not(batchExpand:is-new-reservation-path($rel)) or map:contains($promoted-basenames, $name))
			return try {
				let $parent := replace(substring($path, 1, string-length($path) - string-length($name)), "/$", "")
				let $_ := xmldb:remove($parent, $name)
				return 1
			} catch * { util:log("warn", "prune failed for " || $path || ": " || $err:description), () }
		return count($removed)
};

(:~
 : Absolute URIs of all resources under $col (recursive).
 :)
declare %private function batchExpand:descendant-resources($col as xs:string) as xs:string* {
	(
		for $r in xmldb:get-child-resources($col)
		return $col || "/" || $r,
		for $c in xmldb:get-child-collections($col)
		return batchExpand:descendant-resources($col || "/" || $c)
	)
};

declare %private function batchExpand:expandOne($file as element(t:TEI), $opts as map(*)) {
	let $xmlid := $file/@xml:id
	let $start-time := util:system-time()
	let $filepath := base-uri($file)
	let $expanded := expand:file($filepath, $opts)
	let $file-name := tokenize($filepath, "/")[last()]
	let $collection := replace(
		replace(
			substring($filepath, 1, string-length($filepath) - string-length($file-name)),
			"/BetMasData/",
			"/expanded/"
		),
		"/+$",
		""
	)
	let $_mk := if (xmldb:collection-available($collection)) then (
	) else
		expand:create-collections($collection || "/")
	let $_remove := batchExpand:removeDuplicates($collection, $xmlid)
	let $_store := batchExpand:storeDoc($collection, $file-name, $expanded)
	let $_perm := batchExpand:setPermissions($collection || "/" || $file-name)
	let $runtime-ms := ((util:system-time() - $start-time) div xs:dayTimeDuration("PT1S")) * 1000
	return util:log(
		"INFO",
		"stored " || $file-name || " into " || $collection || " in " || $runtime-ms || " milliseconds"
	)
};

declare %private function batchExpand:removeDuplicates($collection-uri as xs:string, $xmlid) {
	let $existings := collection($collection-uri)/id($xmlid)[self::t:TEI or ancestor-or-self::t:TEI]
	let $teis := $existings/ancestor-or-self::t:TEI
	return if (empty($teis)) then
		util:log("info", " no other file with id " || $xmlid)
	else
		for $existing in $teis
		let $filebase := base-uri($existing)
		let $filename := tokenize($filebase, "/")[last()]
		let $filecoll := replace(substring($filebase, 1, string-length($filebase) - string-length($filename)), "/$", "")
		let $_ := try { xmldb:remove($filecoll, $filename) } catch * { util:log("info", $err:description) }
		return util:log("info", "removed " || $filebase)
};

declare %private function batchExpand:storeDoc(
	$collection-uri as xs:string,
	$file-name as xs:string,
	$file as item()
) as xs:string {
	try {
		let $stored := xmldb:store($collection-uri, $file-name, $file)
		return if (empty($stored) or string($stored) = "") then
			error(xs:QName("batchExpand:STORE"), "xmldb:store returned empty for " || $collection-uri || "/" || $file-name)
		else
			string($stored)
	} catch batchExpand:STORE { error($err:code, $err:description) }catch * {
		error(
			xs:QName("batchExpand:STORE"),
			"xmldb:store failed for " || $collection-uri || "/" || $file-name || ": " || $err:description
		)
	}
};

declare %private function batchExpand:setPermissions($stored as xs:string) {
	let $uri := xs:anyURI($stored)
	(: Cataloguers may be absent in bare CI images; chmod must still apply when possible. :)
	let $_grp := try { sm:chgrp($uri, "Cataloguers") } catch * { util:log("info", $err:description) }
	return try { sm:chmod($uri, "rwxrwxr-x") } catch * { util:log("info", $err:description) }
};
