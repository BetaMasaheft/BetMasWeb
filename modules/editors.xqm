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
 : gets the name of the editor given the initials (leading # stripped).
 : Empty sequence when the key is unknown.
 :)
declare
	%test:arg("key", "PL")
	%test:assertEquals("Pietro Maria Liuzzo")
	%test:arg("key", "#PL")
	%test:assertEquals("Pietro Maria Liuzzo")
	%test:arg("key", "NOPE")
	%test:assertEmpty
function editors:editorKey($key as xs:string) {
	let $key := replace($key, "#", "")
	let $item := $editors:doc/id($key)
	return if (exists($item)) then
		normalize-space($item)
	else (
	)
};

(:~
 : given the short display name (@n), returns the initials.
 : Empty sequence when the name is unknown.
 :)
declare
	%test:arg("key", "Pietro") %test:assertEquals("PL") %test:arg("key", "NOPE") %test:assertEmpty
function editors:editorNames($key as xs:string) {
	let $item := ($editors:doc//t:item[@n eq $key])[1]
	return if (exists($item)) then
		string($item/@xml:id)
	else (
	)
};
