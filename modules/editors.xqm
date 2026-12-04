xquery version "3.1" encoding "UTF-8";

(:~
 : Resolve editor initials against the shared lists/editors.xml catalogue.
 :
 : @author Pietro Liuzzo
 :)
module namespace editors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/editors";

declare namespace test = "http://exist-db.org/xquery/xqsuite";
declare namespace t = "http://www.tei-c.org/ns/1.0";

declare variable $editors:doc := doc("/db/apps/lists/editors.xml");

(:~
 : Strip whitespace and a leading/embedded hash from an editor key / who value.
 :)
declare
	%test:arg("key", "PL")
	%test:assertEquals("PL")
	%test:arg("key", "#PL")
	%test:assertEquals("PL")
	%test:arg("key", "  #PL  ")
	%test:assertEquals("PL")
function editors:normalize-key($key as xs:string) as xs:string {
	replace(normalize-space($key), "#", "")
};

(:~
 : Full display name for initials. Empty sequence when unknown.
 :)
declare
	%test:arg("key", "PL")
	%test:assertEquals("Pietro Maria Liuzzo")
	%test:arg("key", "#PL")
	%test:assertEquals("Pietro Maria Liuzzo")
	%test:arg("key", "NOPE")
	%test:assertEmpty
function editors:editorKey($key as xs:string) as xs:string? {
	let $id := editors:normalize-key($key)
	let $item := if ($id) then
		$editors:doc/id($id)
	else (
	)
	return if (exists($item)) then
		normalize-space($item)
	else (
	)
};

(:~
 : Initials for the short display name (@n). Empty string when unknown
 : (keeps edit/user callers in xs:string territory).
 :)
declare
	%test:arg("key", "Pietro") %test:assertEquals("PL") %test:arg("key", "NOPE") %test:assertEquals("")
function editors:editorNames($key as xs:string) as xs:string {
	let $matches := $editors:doc//t:item[@n eq $key]
	let $item := head($matches)
	return if (exists($item)) then
		string($item/@xml:id)
	else
		""
};
