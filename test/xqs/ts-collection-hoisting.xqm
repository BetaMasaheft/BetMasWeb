xquery version "3.1" encoding "UTF-8";

(:~
 : Regression & parity suite for hoisting per-call collection() bindings to
 : module variables across BetMasWeb read-only serving/expand modules.
 :
 : Binding collection($path) inside a function re-evaluates on every call in
 : eXist (~47 ms/lookup vs ~0.23 ms through a module-bound variable).
 :)
module namespace tscolhoist = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/ts-collection-hoisting";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "../../modules/config.xqm";
import module namespace switch2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/switch2" at "../../modules/switch2.xqm";
import module namespace coord = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/coord" at "../../modules/coordinates.xqm";
import module namespace titles = "https://www.betamasaheft.uni-hamburg.de/BetMas/titles" at "../../modules/titlesData.xqm";

declare variable $tscolhoist:hoisted-modules := (
	"/db/apps/BetMasWeb/modules/switch2.xqm",
	"/db/apps/BetMasWeb/modules/item.xqm",
	"/db/apps/BetMasWeb/modules/dtslib.xqm",
	"/db/apps/BetMasWeb/modules/localdts.xqm",
	"/db/apps/BetMasWeb/modules/apprest.xqm",
	"/db/apps/BetMasWeb/modules/queries.xqm",
	"/db/apps/BetMasWeb/modules/titlesData.xqm",
	"/db/apps/BetMasWeb/modules/expand.xqm",
	"/db/apps/BetMasWeb/modules/coordinates.xqm",
	"/db/apps/BetMasWeb/modules/annotations.xqm",
	"/db/apps/BetMasWeb/modules/LitFlow.xqm",
	"/db/apps/BetMasWeb/modules/academics.xqm",
	"/db/apps/BetMasWeb/modules/error.xqm",
	"/db/apps/BetMasWeb/modules/resources.xqm",
	"/db/apps/BetMasWeb/restviews/collatex.xqm",
	"/db/apps/BetMasWeb/restviews/items.xqm",
	"/db/apps/BetMasWeb/restviews/compare.xqm",
	"/db/apps/BetMasWeb/restviews/viewer.xqm",
	"/db/apps/BetMasWeb/restviews/ids.xqm"
);

(:~
 : Return offending module:line entries where collection(...) is invoked
 : outside a module-level `declare variable` binding (ignoring comments,
 : string literals, and genuinely dynamic collection($c)/collection($col) args).
 :)
declare %private function tscolhoist:unhoisted-collection-calls($path as xs:string) as xs:string* {
	let $raw := util:binary-to-string(util:binary-doc($path))
	let $no-comments := replace($raw, "\(:[\s\S]*?:\)", "")
	for $raw-line at $n in tokenize($no-comments, "\r?\n")
	let $line := replace(replace($raw-line, '"[^"]*"', '""'), "'[^']*'", "''")
	where matches($line, "(^|[^:A-Za-z0-9_-])collection\s*\(") and
		not(matches($line, "^\s*declare\s+variable\s")) and
		not(matches($line, "(^|[^:A-Za-z0-9_-])collection\(\$(c|col)\)")) and
		not(matches($raw-line, "collection\(""'\s*\|\|"))
	return $path || ":" || $n || " " || normalize-space($line)
};

declare %test:assertEquals("") function tscolhoist:no-per-call-collection-in-hoisted-modules() {
	string-join(
		for $m in $tscolhoist:hoisted-modules
		return tscolhoist:unhoisted-collection-calls($m),
		" | "
	)
};

(:~
 : switch2:collectionVar returns the right bound collection for each corpus.
 :)
declare %test:assertTrue function tscolhoist:switch2-collectionvar-resolves-manuscript() {
	let $id := ($config:data-rootMS => collection() => head())/t:TEI/@xml:id/string()
	return exists($id) and exists(switch2:collectionVar("manuscripts")/id($id)[self::t:TEI])
};

declare %test:assertTrue function tscolhoist:switch2-collectionvar-resolves-work() {
	let $id := ($config:data-rootW => collection() => head())/t:TEI/@xml:id/string()
	return exists($id) and exists(switch2:collectionVar("works")/id($id)[self::t:TEI])
};

declare %test:assertTrue function tscolhoist:switch2-collectionvar-resolves-default-all() {
	let $id := ($config:data-rootIn => collection() => head())/t:TEI/@xml:id/string()
	return exists($id) and exists(switch2:collectionVar("unknown")/id($id)[self::t:TEI])
};

(:~
 : titles:manuscriptLabelFormatter still produces a non-empty label with
 : hoisted $titles:collection-rootIn.
 :)
declare %test:assertTrue function tscolhoist:titles-manuscript-label-formatter-works() {
	let $ms := (collection($config:bmdata-root || "/manuscripts")//t:TEI[.//t:repository/@ref])[1]
	return exists($ms) and string-length(normalize-space(titles:manuscriptLabelFormatter($ms))) gt 0
};

(:~
 : coord:getCoords resolves a local place with t:geo via hoisted PlIn binding.
 :)
declare %test:assertTrue function tscolhoist:coord-getcoords-resolves-local-place() {
	let $pl := (collection($config:data-rootPl)//t:TEI[.//t:geo[not(@rend = "polygon")][normalize-space(.) ne ""]])[1]
	let $id := string($pl/@xml:id)
	let $res := coord:getCoords($config:BMurl || $id)
	return exists($pl) and contains(string-join($res, ""), ",")
};
