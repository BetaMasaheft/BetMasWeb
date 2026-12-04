xquery version "3.1" encoding "UTF-8";

(:~
 : Regression & parity suite for range-indexed lookup shapes across
 : catalog / lists / EthioStudies modules.
 :
 : Parenthesizing a range-indexed path before a positional predicate —
 : e.g. `($list//t:item[@corresp = $ref])[1]` — defeats eXist's range-index
 : optimizer (~3.5–7 ms/call full scan instead of ~0.02 ms/call indexed).
 : Bind the lookup path first and apply `head(...)` / `[last()]` to the bound
 : sequence.
 :)
module namespace tsrange = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-range-index-lookups";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace b = "betmas.biblio";

import module namespace places = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog-places" at "../../modules/catalog-places.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "../../modules/catalog.xqm";
import module namespace editors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/editors" at "../../modules/editors.xqm";
import module namespace zc = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/zc" at "../../modules/zoteroCache.xqm";

declare variable $tsrange:guarded-modules := (
	"/db/apps/BetMasWeb/modules/catalog-places.xqm",
	"/db/apps/BetMasWeb/modules/catalog.xqm",
	"/db/apps/BetMasWeb/modules/editors.xqm",
	"/db/apps/BetMasWeb/modules/zoteroCache.xqm"
);

(:~
 : Return offending module:line entries where a `//` equality-predicate lookup
 : is parenthesized and immediately sliced with `[1]` or `[last()]`.
 :)
declare %private function tsrange:parenthesized-positional-lookups($path as xs:string) as xs:string* {
	let $raw := util:binary-to-string(util:binary-doc($path))
	let $no-comments := replace($raw, "\(:[\s\S]*?:\)", "")
	for $line at $n in tokenize($no-comments, "\r?\n")
	where matches($line, "\([^\n]*//[^()\n]*\[[^\]]*(=|\seq\s)[^\]]*\]\)\[(1|last\(\))\]")
	return $path || ":" || $n || " " || normalize-space($line)
};

declare %test:assertEquals("") function tsrange:no-parenthesized-positional-range-lookups() {
	string-join(
		for $m in $tsrange:guarded-modules
		return tsrange:parenthesized-positional-lookups($m),
		" | "
	)
};

declare %test:assertEquals("London") function tsrange:places-label-listed-external() {
	normalize-space(string(places:label("wd:Q84")))
};

declare %test:assertTrue function tsrange:catalog-deleted-lookup() {
	contains(string(catalog:label("LIT0000test", "catalog")), "deleted")
};

declare %test:assertTrue function tsrange:catalog-bibl-from-lists() {
	let $doc := doc("/db/apps/lists/bibliography.xml")
	let $first-id := string(head($doc//b:entry/@id))
	let $entry := catalog:bibl($first-id, "legacy")
	return exists($entry) and string($entry/@id) = $first-id
};

declare %test:assertEquals("PL") function tsrange:editors-editornames-lookup() {
	editors:editorNames("Pietro")
};

declare %test:assertTrue function tsrange:zotero-cache-cit-lookup() {
	let $cit-doc := doc("/db/apps/EthioStudies/citations.xml")
	let $tag := string(head($cit-doc//*[@tag]/@tag))
	return if ($tag = "") then
		true()
	else
		exists(zc:cit("citations.xml", $tag))
};
