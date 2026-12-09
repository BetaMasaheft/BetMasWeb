xquery version "3.1";

module namespace q = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/queries";

declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace xconf = "http://exist-db.org/collection-config/1.0";
declare namespace sr = "http://www.w3.org/2005/sparql-results#";
declare namespace range = "http://exist-db.org/xquery/range";

import module namespace all = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/all" at "xmldb:exist:///db/apps/BetMasWeb/modules/all.xqm";
import module namespace cache = "http://exist-db.org/xquery/cache";
import module namespace lib = "http://exist-db.org/xquery/html-templating/lib";
import module namespace templates = "http://exist-db.org/xquery/html-templating";
import module namespace editors = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/editors" at "xmldb:exist:///db/apps/BetMasWeb/modules/editors.xqm";
import module namespace lists = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/lists" at "xmldb:exist:///db/apps/BetMasWeb/modules/resources.xqm";
import module namespace exptit = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/exptit" at "xmldb:exist:///db/apps/BetMasWeb/modules/exptit.xqm";
import module namespace item2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/item2" at "xmldb:exist:///db/apps/BetMasWeb/modules/item.xqm";
import module namespace console = "http://exist-db.org/xquery/console";
import module namespace functx = "http://www.functx.com";
import module namespace kwic = "http://exist-db.org/xquery/kwic" at "resource:org/exist/xquery/lib/kwic.xql";
import module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem" at "xmldb:exist:///db/apps/BetMasWeb/modules/viewItem.xqm";
import module namespace fusekisparql = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/sparqlfuseki" at "xmldb:exist:///db/apps/BetMasWeb/fuseki/fuseki.xqm";
import module namespace switch2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/switch2" at "xmldb:exist:///db/apps/BetMasWeb/modules/switch2.xqm";
import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace apptable = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/apptable" at "xmldb:exist:///db/apps/BetMasWeb/modules/apptable.xqm";
import module namespace string = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/string" at "xmldb:exist:///db/apps/BetMasWeb/modules/tei2string.xqm";
import module namespace charts = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/charts" at "xmldb:exist:///db/apps/BetMasWeb/modules/charts.xqm";
import module namespace locus = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/locus" at "xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm";
import module namespace morpho = "http://betamasaheft.eu/parser/morpho" at "xmldb:exist:///db/apps/parser/modules/morphoparser.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";

declare variable $q:col := collection($config:data-root);

declare variable $q:col-ms := collection($config:data-rootMS);

declare variable $q:col-in := collection($config:data-rootIn);

declare variable $q:computed-subtype := "computed";

declare variable $q:deleted := doc("/db/apps/lists/deleted.xml");

declare variable $q:collection := request:get-parameter("collection", ());

declare variable $q:name := request:get-parameter("name", ());

declare variable $q:searchType := request:get-parameter("searchType", "text");

declare variable $q:mode := request:get-parameter("mode", "none");

declare variable $q:defop := request:get-parameter("defaultoperator", ());

declare variable $q:sort := if (request:get-parameter("sort", ())) then
	request:get-parameter("sort", ())
else
	"";

declare variable $q:params := request:get-parameter-names();

declare variable $q:facets := doc("/db/system/config/db/apps/expanded/collection.xconf")//xconf:facet/@dimension;

declare variable $q:TEIrangeFields := doc(
	"/db/system/config/db/apps/expanded/collection.xconf"
)//xconf:range/xconf:create/xconf:field/@name;

declare variable $q:populatefacets := for $parm in $q:params[ends-with(., "-facet")]
let $key := substring-before($parm, "-facet")
let $values := request:get-parameter($parm, ())
return map {$key: ($values)};

declare variable $q:populatefields := for $parm in $q:params[ends-with(., "-field")][not(contains(., "-operator-"))]
let $key := substring-before($parm, "-field")
let $values := request:get-parameter($parm, ())
return map {$key: ($values)};

declare variable $q:optionsFacet := map:merge($q:populatefacets);

declare variable $q:optionsFields := map:merge($q:populatefields);

declare variable $q:allopts := map {
	"default-operator": $q:defop,
	"phrase-slop": "0",
	"leading-wildcard": "no",
	"filter-rewrite": "yes",
	"facets": $q:optionsFacet,
	"fields": $q:optionsFields
};

declare variable $q:lists := collection("/db/apps/lists/");

declare variable $q:languages := doc("/db/apps/lists/languages.xml");

declare variable $q:tax := doc("/db/apps/lists/canonicaltaxonomy.xml");

(:~
 : Raw (key, frequency, distinct-doc-count, position) tuples for a range
 : field. Goes through util:eval-with-context rather than calling
 : range:index-keys-for-field directly against $q:col: that builtin
 : scopes its lookup to the *evaluating* query's own default collection,
 : not the collection actually bound via `$q:col/...`, so a direct call
 : from any module under /db/apps/BetMasWeb (a sibling of
 : /db/apps/expanded, not an ancestor) silently returns nothing on a
 : real deployed request even though the identical call works as an
 : ad-hoc REST eval. The ad-hoc query below opens its own collection and
 : applies the lookup to it directly, so it works regardless of where
 : the string itself is compiled; the <static-context> only needs to
 : carry the two external variables, not a default context.
 : The cache-flag argument to util:eval-with-context must stay false():
 : with true(), external variable bindings from an earlier call leak
 : into later ones (a subsequent call fails with "$field is not set"),
 : confirmed by running this function repeatedly against a live
 : instance - a real correctness bug in the cached path, not just a
 : missed performance win.
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/124
 : @param $rangeindexname the range index field name
 : @param $max maximum number of keys to retrieve
 : @return one map per key, with "key"/"freq"/"docs"/"pos" entries
 :)
declare %private function q:rangeindexRawKeys($rangeindexname as xs:string, $max as xs:integer) as map(*)* {
	let $query :=
	'
		declare namespace range = "http://exist-db.org/xquery/range";
		declare variable $field as xs:string external;
		declare variable $max as xs:integer external;
		let $col := collection("' ||
		$config:data-root ||
		'")
		let $lookup := function-lookup(xs:QName("range:index-keys-for-field"), 3)
		return $col/$lookup(
			$field,
			function ($key, $count) { map { "key": $key, "freq": $count[1], "docs": $count[2], "pos": $count[3] } },
			$max
		)
	'
	let $ctx := <static-context>
		<variable name="field">{ $rangeindexname }</variable>
		<variable name="max">{ $max }</variable>
	</static-context>
	return util:eval-with-context($query, $ctx, false())
};

declare variable $q:util-index-lookup := (
	function-lookup(xs:QName("util:index-keys"), 5), function-lookup(xs:QName("util:index-keys"), 4)
)[1];

declare variable $q:paramargs := doc($config:app-root || "/paramargs.xml")/indexes;

(:~
 : Functions with values which depend on the request parameters (to keep values as selected when the user runs a query.
 : called by newSearch.html
 :)

declare function q:querytype($node as node(), $model as map(*)) {
	let $querytypeparam := request:get-parameter("searchType", ())
	return <select class="w3-select" id="SType" name="searchType">
		<option value="text">
			{
				if ($querytypeparam = "" or $querytypeparam = "text") then
					attribute selected { "selected" }
				else (
				)
			}Simple Text search (or click here for other search types)</option>
		<option value="bmid">
			{
				if ($querytypeparam = "bmid") then
					attribute selected { "selected" }
				else (
				)
			}Lookup Beta maṣāḥǝft ID</option>
		<option value="linkeddata">
			{
				if ($querytypeparam = "linkeddata") then
					attribute selected { "selected" }
				else (
				)
			}Lookup Wikidata, Geonames, Pleiades (with prefix)</option>
		<option value="clavis">
			{
				if ($querytypeparam = "clavis") then
					attribute selected { "selected" }
				else (
				)
			}Lookup Clavis Aethiopica Number</option>
		<option value="otherclavis">
			{
				if ($querytypeparam = "otherclavis") then
					attribute selected { "selected" }
				else (
				)
			}Lookup other Clavis ID</option>
		<option value="placeSearch">
			{
				if ($querytypeparam = "placeSearch") then
					attribute selected { "selected" }
				else (
				)
			}Manuscript Place Search</option>
		<option value="xpath">
			{
				if ($querytypeparam = "xpath") then
					attribute selected { "selected" }
				else (
				)
			}Xpath</option>
		<option value="sparql">
			{
				if ($querytypeparam = "sparql") then
					attribute selected { "selected" }
				else (
				)
			}SPARQL</option>
	</select>
};

(:~
 : Reveals a searchType-conditional fieldset ("w3-hide" by default) whose
 : content selectForm.js otherwise only shows via `#SType`'s `change`
 : handler - which never fires on a plain page load from a pre-selected
 : `option`, so a reload of e.g. `?searchType=xpath` left `#xpath` hidden
 : even though the dropdown itself already showed "Xpath" selected.
 :
 : @param $expected-type the searchType value this fieldset belongs to (data-template-expected-type)
 : @return $node with "w3-hide" stripped from its class when searchType matches
 :)
declare function q:searchTypeFieldset($node as node(), $model as map(*), $expected-type as xs:string) as element() {
	element {node-name($node)} {
		templates:filter-attributes($node, $model) except $node/@class,
		let $class := string($node/@class)
		return if (request:get-parameter("searchType", ()) = $expected-type) then
			attribute class { normalize-space(replace($class, "w3-hide", "")) }
		else
			$node/@class,
		$node/node()!templates:process(., $model)
	}
};

(:~
 : Request parameter names the ten "#fields" field-scoped search rows
 : (q:fieldInputXXX) can submit.
 :)
declare %private variable $q:field-search-params := (
	"signature-field",
	"decoDesc-field",
	"handDesc-field",
	"binding-field",
	"supportDesc-field",
	"msContent-field",
	"text-field",
	"colophon-field",
	"incipit-field",
	"explicit-field",
	"additions-field",
	"title-field",
	"place-field",
	"person-field"
);

(:~
 : Reveals "#fields" when any field-scoped search row is submitted.
 : Previously guarded by q:searchTypeFieldset checking searchType =
 : "fields", a value #SType's real options never include - that guard
 : could never open on any real request.
 :)
declare function q:fieldsSection($node as node(), $model as map(*)) as element() {
	element {node-name($node)} {
		templates:filter-attributes($node, $model) except $node/@class,
		let $class := string($node/@class)
		return if (q:any-active($q:field-search-params!request:get-parameter(., ()))) then
			attribute class { normalize-space(replace($class, "w3-hide", "")) }
		else
			$node/@class,
		$node/node()!templates:process(., $model)
	}
};

(:~
 : Request parameter names the "General filters" block itself (ident/
 : termkey/changewho/dateRange) can submit - deliberately excludes
 : "work-types", which lives in its own separate visual block above
 : "General filters" and is a checkbox (never has a non-blank markup
 : default, so it doesn't need this section's own disabled-fieldset
 : treatment - see q:generalFiltersSection below).
 :)

(:~
 : Plain numeric/checkbox fields in "#manuscriptsFilters" that are not
 : paramargs.xml range-index lookups.
 :)
declare %private variable $q:manuscripts-dimension-params := (
	"images",
	"height",
	"width",
	"depth",
	"columnsNum",
	"tmargin",
	"bmargin",
	"rmargin",
	"lmargin",
	"intercolumn",
	"qn",
	"qcn",
	"folia",
	"wL",
	"numberOfParts"
);

(:~
 : q:MssPersRoles production-role request parameter names. "author" is
 : shared with q:WorkAuthors' own "author" param - see
 : q:mss-author-role-active below.
 :)
declare %private variable $q:mss-pers-role-param-names := (
	"translator",
	"sponsor",
	"scribe",
	"presentCustodian",
	"patron",
	"owner",
	"other",
	"mainCollector",
	"illustrator",
	"bequeather",
	"author",
	"donor"
);

(:~
 : Production-role names unambiguous on a manuscripts search - every
 : name except the shared "author" param.
 :)
declare %private variable $q:mss-pers-unambiguous-role-param-names := (
	"translator",
	"sponsor",
	"scribe",
	"presentCustodian",
	"patron",
	"owner",
	"other",
	"mainCollector",
	"illustrator",
	"bequeather",
	"donor"
);

declare %private variable $q:persons-plain-params := ("gender", "birthRange", "deathRange", "floruitRange");

declare %private variable $q:places-plain-params := ("tabot", "anyDateRange");

(:~
 : "General filters" param names: paramargs form="g" plus dateRange.
 :)
declare %private function q:general-fields-only-param-names() as xs:string* {
	distinct-values(("dateRange", $q:paramargs/rangeindex[@form = "g"]/@name/string()))
};

(:~
 : Top-level "#filters" panel fields outside the four collection sections.
 :)
declare %private function q:general-filter-param-names() as xs:string* {
	distinct-values(("work-types", q:general-fields-only-param-names()))
};

(:~
 : Every request parameter "#manuscriptsFilters" can submit: plain
 : dimension/role fields plus all paramargs form="m" range-index names.
 :)
declare function q:manuscripts-filter-param-names() as xs:string* {
	distinct-values(
		($q:manuscripts-dimension-params, $q:mss-pers-role-param-names, $q:paramargs/rangeindex[@form = "m"]/@name/string())
	)
};

(:~
 : Request parameter names "#worksFilters" can submit.
 :)
declare %private function q:works-filter-param-names() as xs:string* {
	distinct-values(("author", $q:paramargs/rangeindex[@form = "w"]/@name/string()))
};

(:~
 : Request parameter names "#persFilters" can submit.
 :)
declare %private function q:persons-filter-param-names() as xs:string* {
	distinct-values(($q:persons-plain-params, $q:paramargs/rangeindex[@form = "pr"]/@name/string()))
};

(:~
 : Request parameter names "#placesFilters" can submit.
 :)
declare %private function q:places-filter-param-names() as xs:string* {
	distinct-values(($q:places-plain-params, $q:paramargs/rangeindex[@form = "pl"]/@name/string()))
};

(:~
 : Every request parameter the "#filters" panel can submit.
 :)
declare %private function q:filters-panel-param-names() as xs:string* {
	distinct-values(
		(
			q:general-filter-param-names(),
			q:manuscripts-filter-param-names(),
			q:works-filter-param-names(),
			q:persons-filter-param-names(),
			q:places-filter-param-names()
		)
	)
};

(:~
 : Whether a submitted "author" value counts as a manuscripts production-
 : role search (shared with q:WorkAuthors' unrelated "author" param).
 :)
declare function q:mss-author-role-active-impl($author as xs:string*, $work-types as xs:string*) as xs:boolean {
	q:any-active($author) and "mss" = $work-types
};

declare %private function q:mss-author-role-active($values as map(*)) as xs:boolean {
	if (q:any-active($values("author"))) then
		q:mss-author-role-active-impl($values("author"), request:get-parameter("work-types", ()))
	else
		false()
};

(:~
 : Whether "#manuscriptsFilters" should reveal on reload. Bare "author"
 : alone is not enough - it also opens q:WorkAuthors' works section.
 :)
declare function q:manuscripts-section-active-impl($values as map(*), $work-types as xs:string*) as xs:boolean {
	let $non-author-mss-params := distinct-values(
		(
			$q:manuscripts-dimension-params,
			$q:mss-pers-unambiguous-role-param-names,
			$q:paramargs/rangeindex[@form = "m"]/@name/string()
		)
	)
	return q:any-active($non-author-mss-params!$values(.)) or
		q:mss-author-role-active-impl($values("author"), $work-types)
};

declare %private function q:manuscripts-section-active($values as map(*)) as xs:boolean {
	let $work-types := if (q:any-active($values("author"))) then
		request:get-parameter("work-types", ())
	else (
	)
	return q:manuscripts-section-active-impl($values, $work-types)
};

declare %private function q:mss-pers-roles-active($values as map(*)) as xs:boolean {
	q:any-active($q:mss-pers-unambiguous-role-param-names!$values(.)) or q:mss-author-role-active($values)
};

(:~
 : Shared reveal shape for the panel and its section-reveal functions.
 : $node must be a <fieldset>: disabling it excludes every descendant
 : control from submission, unlike @style alone - #gsf is one form
 : wrapping every field, and CSS display:none doesn't stop a hidden
 : field's markup default from being resubmitted. @style/@disabled
 : (not a class) since selectForm.js/filters.js toggle these elements
 : via jQuery, which only writes inline attributes - it can't override
 : w3.css's `!important` `.w3-hide` class.
 :
 : @param $active whether this section/panel has a submitted value to restore
 : @return $node with @style/@disabled stripped when active, kept when not
 :)
declare function q:sectionReveal($node as node(), $model as map(*), $active as xs:boolean) as element() {
	element {node-name($node)} {
		templates:filter-attributes($node, $model) except ($node/@style, $node/@disabled),
		if ($active) then (
		) else (
			$node/@style, $node/@disabled
		),
		$node/node()!templates:process(., $model)
	}
};

(:~
 : Reveals the "#advanced" advanced-search panel server-side when any of
 : its own fields (across all five sections) has a submitted value.
 :)
declare function q:filtersPanelFieldset($node as node(), $model as map(*)) as element() {
	q:sectionReveal($node, $model, q:any-active(q:filters-panel-param-names()!request:get-parameter(., ())))
};

(:~
 : Reveals "#manuscriptsFilters" when any of its own fields is submitted.
 : Ignores "#collectionfilter"'s dropdown value - unpersisted, purely
 : client-side.
 :)
(:~
 : Every q:manuscripts-filter-param-names() entry resolved from the request,
 : computed once and threaded to this section's children via $model
 : (key "mssFieldValues") - q:includeMssRangeIndexesFilters/
 : q:includeMssPersRoles/q:includeRoles read it instead of each taking
 : their own positional param per field name, which both avoids
 : templates:call's 20-parameter arity cap (as.html's
 : app:manuscriptsFiltersSection hit exactly this in production once
 : this list grew past it) and keeps the field-name list itself in one
 : place.
 :)
declare %private function q:manuscripts-field-values() as map(*) {
	map:merge(q:manuscripts-filter-param-names()!map:entry(., request:get-parameter(., ())))
};

declare function q:manuscriptsFiltersSection($node as node(), $model as map(*)) as element() {
	let $values := q:manuscripts-field-values()
	let $model2 := map:merge(($model, map {"mssFieldValues": $values}))
	return q:sectionReveal($node, $model2, q:manuscripts-section-active($values))
};

(:~
 : Reveals "General filters" (ident/termkey/changewho/dateRange) when any
 : is submitted - see q:manuscriptsFiltersSection.
 :)
declare function q:generalFiltersSection($node as node(), $model as map(*)) as element() {
	q:sectionReveal($node, $model, q:any-active(q:general-fields-only-param-names()!request:get-parameter(., ())))
};

(:~
 : Reveals "#worksFilters" server-side - see q:manuscriptsFiltersSection's doc comment.
 :)
declare function q:worksFiltersSection($node as node(), $model as map(*)) as element() {
	q:sectionReveal($node, $model, q:any-active(q:works-filter-param-names()!request:get-parameter(., ())))
};

(:~
 : Reveals "#persFilters" server-side - see q:manuscriptsFiltersSection's doc comment.
 :)
declare function q:persFiltersSection($node as node(), $model as map(*)) as element() {
	q:sectionReveal($node, $model, q:any-active(q:persons-filter-param-names()!request:get-parameter(., ())))
};

(:~
 : Reveals "#placesFilters" server-side - see q:manuscriptsFiltersSection's doc comment.
 :)
declare function q:placesFiltersSection($node as node(), $model as map(*)) as element() {
	q:sectionReveal($node, $model, q:any-active(q:places-filter-param-names()!request:get-parameter(., ())))
};

(:~
 : Echoes one end of a min/max input pair sharing the same submitted
 : parameter name (e.g. dateFrom/dateTo both name="dateRange") - or a
 : plain single-value input, when $position is 1 and there's only ever
 : one submitted value. The "#filters" panel's own plain number inputs
 : (dateRange/height/width/depth/margins/qn/birthRange/deathRange/
 : floruitRange/anyDateRange/columnsNum/qcn/folia/wL/numberOfParts) all
 : previously carried a hardcoded default and never echoed what was
 : actually submitted on reload. Falls back to $node's own existing
 : @value (the markup's original hardcoded default) rather than a
 : separate data-template attribute, so the default only has to be
 : written once, in the markup itself.
 :
 : @param $name the shared request parameter name (data-template-name)
 : @param $position which submitted value to use, 1-based (data-template-position)
 : @return $node with @value set to the submitted value, or unchanged when nothing was submitted at that position
 :)
(:~
 : Rebuilds $node with data-template/data-template-* markers stripped, matching templates:filter-attributes.
 :)
declare %private function q:strip-markers($node as element(), $model as map(*)) as element() {
	element {node-name($node)} { templates:filter-attributes($node, $model), $node/node() }
};

declare function q:rangeInput(
	$node as node(),
	$model as map(*),
	$name as xs:string,
	$position as xs:integer
) as element() {
	q:strip-markers(q:rangeInput-impl($node, request:get-parameter($name, ()), $position), $model)
};

(:~
 : Pure rendering logic behind q:rangeInput, split out so it's directly
 : unit-testable without a live request (request:get-parameter isn't
 : bound outside a real dispatched HTTP request, so the entry point
 : above can't itself be called from an XQSuite test).
 :)
declare function q:rangeInput-impl($node as node(), $submitted as xs:string*, $position as xs:integer) as element() {
	if (count($submitted) >= $position) then
		element {node-name($node)} { $node/@* except $node/@value, attribute value { $submitted[$position] } }
	else
		$node
};

(:~
 : Echoes a checkbox's own @checked state from the request - the
 : checkbox's existing @value attribute IS the submitted value to look
 : for (e.g. work-types' "mss" checkbox has value="mss"), so no separate
 : expected-value param is needed, only the shared field name.
 :
 : @param $name the request parameter name (data-template-name)
 : @return $node with @checked set when its own @value was submitted
 :)
declare function q:checkboxEcho($node as node(), $model as map(*), $name as xs:string) as element() {
	q:strip-markers(q:checkboxEcho-impl($node, request:get-parameter($name, ())), $model)
};

(:~
 : Pure rendering logic behind q:checkboxEcho - see q:rangeInput-impl's
 : doc comment for why this split exists.
 :)
declare function q:checkboxEcho-impl($node as node(), $submitted as xs:string*) as element() {
	let $own-value := string($node/@value)
	return element {node-name($node)} {
		$node/@* except $node/@checked,
		if ($own-value = $submitted) then
			attribute checked { "checked" }
		else (
		)
	}
};

declare function q:textquerymode($node as node(), $model as map(*)) {
	let $textquerymodeparam := request:get-parameter("mode", ())
	return <select class="w3-select" name="mode" style="padding:0px 0px;">
		<option value="none">
			{
				if ($textquerymodeparam = "" or $textquerymodeparam = "none") then
					attribute selected { "selected" }
				else (
				)
			}default (no mode)</option>
		<option value="any">
			{
				if ($textquerymodeparam = "any") then
					attribute selected { "selected" }
				else (
				)
			}any</option>
		<option value="all">
			{
				if ($textquerymodeparam = "all") then
					attribute selected { "selected" }
				else (
				)
			}all</option>
		<option value="phrase">
			{
				if ($textquerymodeparam = "phrase") then
					attribute selected { "selected" }
				else (
				)
			}phrase</option>
		<option value="regex">
			{
				if ($textquerymodeparam = "regex") then
					attribute selected { "selected" }
				else (
				)
			}regex</option>
		<option
			title="Needs ≥3 letters for names (Yoh*); BM id prefixes must stay under the Lucene clause limit (PRS18* ok, PRS*/PRS1* rejected). No leading * or ?."
			value="wildcard"
		>
			{
				if ($textquerymodeparam = "wildcard") then
					attribute selected { "selected" }
				else (
				)
			}wildcard</option>
		<option value="fuzzy">
			{
				if ($textquerymodeparam = "fuzzy") then
					attribute selected { "selected" }
				else (
				)
			}fuzzy</option>
		<option value="near-ordered">
			{
				if ($textquerymodeparam = "near-ordered") then
					attribute selected { "selected" }
				else (
				)
			}near-ordered</option>
		<option value="near-unordered">
			{
				if ($textquerymodeparam = "near-unordered") then
					attribute selected { "selected" }
				else (
				)
			}near-unordered</option>
	</select>
};

declare function q:textquerydefaultoperator($node as node(), $model as map(*)) {
	let $defopparam := $q:defop
	return <select class="w3-select" name="defaultoperator" style="padding:0px 0px;">
		<option value="OR">
			{
				if ($defopparam = "" or $defopparam = "OR") then
					attribute selected { "selected" }
				else (
				)
			}default (OR)</option>
		<option value="AND">
			{
				if ($defopparam = "AND") then
					attribute selected { "selected" }
				else (
				)
			}AND</option>
	</select>
};

declare function q:homophonecheckbox($node as node()*, $model as map(*)) {
	let $h := request:get-parameter("homophones", ())
	return <input name="homophones" type="checkbox">
		{
			if (not($q:params = $h) or $h = "on") then
				attribute checked { "checked" }
			else (
			)
		}
	</input>
};

declare function q:ranking($node as node()*, $model as map(*)) {
	let $h := request:get-parameter("sort", ())
	return <input name="sort" type="checkbox">
		{
			if ($h = "on") then
				attribute checked { "checked" }
			else (
			)
		}
	</input>
};

declare function q:translitcheckbox($node as node()*, $model as map(*)) {
	let $h := request:get-parameter("translit", ())
	return <input name="translit" type="checkbox">
		{
			if ($h = "on") then
				attribute checked { "checked" }
			else (
			)
		}
	</input>
};

(:~
 : the most generic ft:query call returning a map with the  query, the results, the timing and the type of query
 :)
declare function q:query($node as node()*, $model as map(*), $query as xs:string*) {
	let $start-time := util:system-time()
	let $t := if (request:get-parameter("searchType", ())) then
		$q:searchType
	else
		"undefined"
	return if ((string-length($query) lt 1) and ($t != "fields") and (count($q:params) = 0)) then (
		util:log("info", ("doing nothing there is no query and no fields, stated parameters names: ", count($q:params)))
	) else if (
		count($q:params) = 3 and
			$q:params = "searchType" and
			$q:params = "mode" and
			$q:params = "query" and
			(string-length($query) lt 1)
	) then (
		util:log(
			"info",
			(
				"doing nothing there is no query and no fields, stated parameters names are only the necessary ones: ",
				count($q:params),
				": ",
				string-join($q:params, ","),
				" should simply return the empty form."
			)
		)
	) else
		let $hits := q:switchSearchType($t, $query, $q:params)

		let $runtime-ms := ((util:system-time() - $start-time) div xs:dayTimeDuration("PT1S")) * 1000
		return map:merge(
			(
				map {"runtime": $runtime-ms, "type": $t, "query": $query, "hits": $hits("tei"), "qs": $hits("qs")},
				if (map:contains($hits, "error")) then
					map {"error": $hits("error")}
				else
					map {}
			)
		)
};

(:~
 : This function takes the query string and the parameters and redirects to the correct query type and result format passing on filtering parameters
 :)
declare function q:switchSearchType($t, $q, $params) {
	switch ($t)
		(: a query based on ft:query() and lucene indexes will always have facets and fields activated and search the two parallel indexes on the full TEI
like the facet, simple and advanced searches :)
		case "text" return
			q:text($q, $params)
		(: a generic xpath returning elements of any kind according to the specified path :)
		case "fields" return
			q:text($q, $params)
		(: a generic xpath returning elements of any kind according to the specified path :)
		case "xpath" return
			q:xpath($q, $params)
		(: a query to the sparql endpoint to the RDF, returning a sparql response :)
		case "sparql" return
			q:sparql($q)
		(: a query to a specific element returning options to filter it in more detail e.g. decorations, bibliography, additions :)
		case "clavis" return
			q:clavis($q)
		case "otherclavis" return
			q:otherclavis($q)
		case "placeSearch" return
			q:placeSearch($q)
		case "bmid" return
			q:bmid($q)
		case "linkeddata" return
			q:linkeddata($q)
		(: default is a search for the empty string, returning all data... :)
		default return
			q:text($q, $params)
};

(:~
 : from the results of a q:query displays in the header of the search result the time of the query (not of loading the HTML... or response from the server...)
 :)
declare function q:displayQtime($node as node()*, $model as map(*)) {
	<div>
		{
			if (map:contains($model, "error") and string($model("error")) != "") then
				<p class="w3-panel w3-red" id="query-error">{ string($model("error")) }</p>
			else (
			)
		}
		{
			if ($model("type") = "bibliography") then
				<p>There are <span xmlns="http://www.w3.org/1999/xhtml" class="w3-tag w3-gray" id="hit-count">
						{ count($model("hits")) }
					</span>
                    distinct bibliographical references</p>
			else if ($model("type") = "matches") then
				<p>You found <span class="w3-tag w3-gray">
						{ q:create-field-query($model("query"), $q:mode) }
					</span> in
                        <span
						xmlns="http://www.w3.org/1999/xhtml"
						class="w3-tag w3-gray"
						id="hit-count"
					>{ count($model("hits")) }</span> results</p>
			else (
				<p> There are <span xmlns="http://www.w3.org/1999/xhtml" class="w3-tag w3-gray" id="hit-count">
						{
							if ($q:searchType = "sparql") then (
								" the following "
							) else
								count($model("hits"))
						}
					</span>
                        entities matching your
                        <span class="w3-label w3-gray">
						{ $q:searchType }
					</span>
					<span class="w3-tooltip" style="word-break:break-all"> query for "{
							$model("query")
						}" with the parameters shown on the right.
                            <span class="w3-text"> (searched: <em>
								{
									if ($q:searchType != "sparql") then
										string-join($model("qs"), ", ")
									else (
									)
								}
							</em>)</span>
					</span>
				</p>
			),
			<span>{ "Search time: " }<span class="w3-badge">{ $model("runtime") div 1000 }</span>{ " seconds." }</span>
		}
	</div>
};

declare function q:placeSearch($place) {
	if (not(starts-with($place, "LOC"))) then (
		util:log("info", "sorry, this is not a valid place identifier, it should start with LOC"),
		map {"qs": "sorry, this is not a valid place identifier, it should start with LOC"}
	) else
		let $placeuri := ($config:appUrl || "/" || $place)
		let $file := $q:col/id($place)[self::t:TEI]
		let $sameAs := string($file//t:place/@sameAs)
		let $allrepositories :=
			for $repo in
				(
					$q:col//t:settlement[@ref eq $placeuri],
					$q:col//t:region[@ref eq $placeuri],
					$q:col//t:country[@ref eq $placeuri],
					$q:col//t:settlement[@ref eq $sameAs],
					$q:col//t:region[@ref eq $sameAs],
					$q:col//t:country[@ref eq $sameAs]
				)
			return string($repo/ancestor::t:TEI/@xml:id)
		let $t := util:log("info", count($allrepositories))
		let $repositoriesIDS := config:distinct-values($allrepositories)
		let $t2 := util:log("info", string-join($repositoriesIDS, " - "))
		let $selected := if (count($repositoriesIDS) ge 1) then
			let $fullrepoids :=
				for $r in $repositoriesIDS
				return ($config:appUrl || "/" || $r)

			let $t3 := util:log("info", string-join($fullrepoids, " - "))
			return $q:col//t:repository[@ref eq $fullrepoids]
		else (
		)
		let $t4 := util:log("info", count($selected))
		let $TEI := if (count($selected) ge 1) then (
			for $s in $selected
			return $s/ancestor::t:TEI
		) else (
		)
		return map {"tei": $TEI, "qs": $place}
};

(:~
 : The id fragment a search was asked for, as a string, with an absent,
 : empty or whitespace-only fragment collapsed to the empty string.
 :
 : contains() is not a filter until the string it tests against discriminates,
 : and the empty string does not: contains($x, "") is true for every value and
 : contains($x, ()) is true for every value too. Both shapes reach this
 : function - an absent request parameter arrives as an empty sequence via the
 : dispatcher's xs:string*, a submitted-but-blank field as "". Normalising
 : them to one comparable value here is what lets callers test for "no
 : fragment" without repeating the empty-sequence case.
 :
 : @param $q the fragment as the caller holds it: a string, or () for absent
 : @return the trimmed fragment, or "" when there is nothing to search for
 :)
declare function q:id-fragment($q) as xs:string {
	normalize-space(string-join($q, ""))
};

(:~
 : Whether an id fragment is specific enough to search with, i.e. whether
 : contains(@xml:id, $fragment) can be expected to exclude something.
 :
 : @param $fragment the fragment, as returned by q:id-fragment
 : @return true() when the fragment can discriminate between records
 :)
declare function q:usable-id-fragment($fragment as xs:string) as xs:boolean {
	string-length($fragment) gt 0
};

(:~
 : Records whose xml:id contains the given fragment.
 :
 : The fragment may be any part of an id, not only a whole one, so this stays
 : a substring match over the expanded collection rather than an index
 : lookup. It is a paginated search-result source (q:results, 40 rows a page),
 : not a typeahead, so the result set is deliberately not capped: a cap here
 : would hide records the caller can page to. What bounds the work is refusing
 : a fragment that selects nothing out, which for an empty fragment would mean
 : every record in the collection.
 :
 : @param $q the fragment as the caller holds it: a string, or () for absent
 : @return the matching t:TEI, empty when the fragment is absent or blank
 : @see q:id-fragment
 :)
declare function q:bmid($q) {
	let $fragment := q:id-fragment($q)
	let $TEI := if (q:usable-id-fragment($fragment)) then
		$q:col//t:TEI[contains(@xml:id, $fragment)]
	else (
	)

	return map {"tei": $TEI, "qs": $fragment}
};

declare function q:linkeddata($q) {
	let $TEI := ($q:col//t:place[contains(@sameAs, $q)] | $q:col//t:person[contains(@sameAs, $q)])
	return map {"tei": $TEI, "qs": $q}
};

declare function q:otherclavis($q) {
	let $clavisType := request:get-parameter("clavistype", ())
	(: BetMasWeb#3: was util:eval on unvalidated $clavisType/$q, injectable via ?clavistype=/?query= :)
	let $allTEI := if (($q = "") and (matches($clavisType, "\w+"))) then
		$q:col//t:TEI[@type = "work"][descendant::t:bibl[@type eq $clavisType]]
	else
		$q:col//t:TEI[@type = "work"][descendant::t:bibl[@type eq $clavisType][t:citedRange eq $q]]
	let $selector := if (($q = "") and (matches($clavisType, "\w+"))) then
		"[descendant::t:bibl[@type eq '" || $clavisType || "']]"
	else
		"[descendant::t:bibl[@type eq '" || $clavisType || "'][t:citedRange eq '" || $q || "']]"
	return map {"tei": $allTEI, "qs": $selector}
};

(:~
 : A clavis number as the four-digit string it is matched against, or () when
 : the fragment cannot be one.
 :
 : Clavis ids are numeric and zero-padded, so "50" and "0050" must find the
 : same records. format-number($q, "0000") produced that normalisation and
 : incidentally blocked non-numeric input, since it raised XPTY0004 rather
 : than returning anything - but a raised type error is not a guard, it is a
 : 400, and it also made the caller's own empty check unreachable. Deciding
 : the shape here keeps both the normalisation and the rejection total.
 :
 : @param $q the fragment as the caller holds it: a string, or () for absent
 : @return the zero-padded clavis number, or () when the fragment is absent,
 : blank, or not numeric
 :)
declare function q:clavis-fragment($q) as xs:string? {
	let $fragment := q:id-fragment($q)
	return if ($fragment castable as xs:decimal) then
		format-number(xs:decimal($fragment), "0000")
	else (
	)
};

(:~
 : Works and withdrawn records carrying the given clavis number.
 :
 : Two indexes have to be combined here: the live works are found by a
 : substring match on @xml:id in the expanded collection, and the withdrawn
 : ones by a substring match on the id text in /db/apps/lists/deleted.xml.
 : That list exists so a clavis number whose record was pulled still answers,
 : so both kinds of hit are returned, labelled by their "type" key for the
 : search page to render.
 :
 : A fragment that is not a clavis number matches nothing. Returning an empty
 : result set rather than the unfiltered work list is deliberate: this is an
 : id search, and answering "every work" to an empty query box is a different
 : thing, one that should be asked for explicitly. See q:otherclavis, which
 : takes a clavistype parameter and does implement an explicit browse.
 :
 : @param $q the fragment as the caller holds it: a string, or () for absent
 : @return the hits, each map{"hit": node, "type": "match" | "deleted"},
 : empty when the fragment is not a clavis number
 : @see q:clavis-fragment
 :)
declare function q:clavis($q) {
	let $fragment := q:clavis-fragment($q)
	(:
	 : both lookups are skipped together: contains() against an empty sequence
	 : is true for every value, and eXist's index rewrite raises on the empty
	 : key rather than matching, so an absent fragment must not reach either
	 :)
	let $candidates := if (exists($fragment)) then (
		$q:col//t:TEI[@type = "work"][contains(@xml:id, $fragment)][not(ends-with(@xml:id, "IHA"))],
		doc("/db/apps/lists/deleted.xml")//t:item[contains(., $fragment)]
	) else (
	)
	let $withdrawn :=
		for $d in $candidates[self::t:item]
		return map {"hit": $d, "type": "deleted"}
	(: the following needs to group due to the two indexes :)
	let $live :=
		for $m in $candidates[self::t:TEI]
		group by $TEI := $m
		return map {"hit": $TEI, "type": "match"}
	return map {"tei": ($withdrawn, $live), "qs": $fragment}
};

declare function q:xpath($q, $params) {
	let $q :=
		for $query in normalize-space($q)
		return if ($q = "") then (
		) else
			$q
	let $xpath := replace($q, "\$config:collection-(\w+)(//.+)", "collection(\$config:data-$1)$2")
	let $TEI := util:eval($xpath)
	return map {"tei": $TEI, "qs": $q}
};

declare function q:sparql($q) {
	let $prefixes :=
	"PREFIX rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#>
         PREFIX rdfs: <http://www.w3.org/2000/01/rdf-schema#>
         PREFIX lawd: <http://lawd.info/ontology/>
         PREFIX oa: <http://www.w3.org/ns/oa#>
         PREFIX ecrm: <http://erlangen-crm.org/current/>
         PREFIX crm: <http://www.cidoc-crm.org/cidoc-crm/>
         PREFIX gn: <http://www.geonames.org/ontology#>
         PREFIX agrelon: <http://d-nb.info/standards/elementset/agrelon.owl#>
         PREFIX rel: <http://purl.org/vocab/relationship/>
         PREFIX dcterms: <http://purl.org/dc/terms/>
         PREFIX bm: <https://betamasaheft.eu/>
         PREFIX bmont: <https://betamasaheft.eu/ontology/>
         PREFIX pelagios: <http://pelagios.github.io/vocab/terms#>
         PREFIX syriaca: <http://syriaca.org/documentation/relations.html#>
         PREFIX saws: <http://purl.org/saws/ontology#>
         PREFIX snap: <http://data.snapdrgn.net/ontology/snap#>
         PREFIX pleiades: <https://pleiades.stoa.org/>
         PREFIX wd: <https://www.wikidata.org/>
         PREFIX dc: <http://purl.org/dc/elements/1.1/>
         PREFIX skos: <http://www.w3.org/2004/02/skos/core#>
         PREFIX xsd: <http://www.w3.org/2001/XMLSchema#>
         PREFIX t: <http://www.tei-c.org/ns/1.0>
         PREFIX geo: <http://www.w3.org/2003/01/geo/wgs84_pos#>
         PREFIX foaf: <http://xmlns.com/foaf/0.1/>
         PREFIX sdc: <https://w3id.org/sdc/ontology#>"
	let $allquery := ($prefixes || normalize-space($q))
	let $results := fusekisparql:query("betamasaheft", $allquery)
	return map {"tei": $results, "qs": $allquery}
};

(:~
 : Doubles single quotes so $value can sit inside a single-quoted string literal.
 :
 : @param $value text placed between single quotes
 : @return $value with each apostrophe doubled, or the empty sequence when $value is empty
 :)
declare function q:escape-single-quoted($value as xs:string?) as xs:string? {
	if (empty($value)) then (
	) else
		replace($value, "'", "''")
};

(:~
 : Predicate fragment for one list or search value.
 :
 : @param $parameter values to match
 : @param $context path step placed in the predicate
 : @param $mode unused
 : @param $function list, id, range, or search
 : @return a bracketed predicate
 :)
declare function q:ListQueryParam-rest($parameter, $context, $mode, $function) {
	let $keys := if ($parameter = "keyword") then (
		for $k in $parameter
		let $kk := $q:tax//t:category[t:catDesc eq $k]
		let $ks := $kk/t:catDesc/following-sibling::t:*/t:catDesc/text()
		let $nestedCats :=
			for $n in $ks
			return $n
		return if ($nestedCats >= 2) then (
			replace($k, "#", " ") || " OR " || string-join($nestedCats, " OR ")
		) else (
			replace($k, "#", " ")
		)
	) else (
		for $k in $parameter
		return replace($k, "#", " ")
	)

	return if ($function = "list") then
		let $all :=
			for $k in $keys
			return "descendant::" || $context || " eq '" || q:escape-single-quoted($k) || "'"
		return "[" || string-join($all, " and ") || "]"

	else if ($function = "id") then
		let $all :=
			for $k in $keys
			return "contains(descendant::" || $context || " , '" || q:escape-single-quoted($k) || "')"
		return "[" || string-join($all, " or ") || "]"

	else if ($function = "range") then
		let $all :=
			for $k in $keys
			return "descendant::" || $context || "[. = '" || q:escape-single-quoted($k) || "']"
		return "[" || string-join($all, " or ") || "]"
	else
		(: search :)
		let $limit :=
			for $k in $parameter
			return "descendant::" || $context || "[ft:query(.,'" || q:escape-single-quoted($k) || "')] "
		return "[" || string-join($limit, " or ") || "]"
};

declare %private function q:parrequest($par) {
	request:get-parameter($par, ())
};

(:~
 : Build the work-types XPath predicate fragment (no request).
 : Extracted for XQSuite; q:par-works-type is the request-facing wrapper.
 :
 : @param $work-type values of the work-types request parameter
 : @return a predicate string such as [@type="work"][…]
 :)
declare function q:par-works-type-impl($work-type as xs:string*) as xs:string {
	let $types :=
		for $w in $work-type
		return if ($w = "eth") then
			'@type="pers"][starts-with(@xml:id, "' || upper-case($w) || '")'
		(: IGNORES IHA and documentary corpora (BetMasWeb#193) in works search :)
		else if ($w = "work") then
			'@type="work"][not(ends-with(@xml:id, "IHA"))][not(starts-with(@xml:id, "corpus"))'
		else
			'@type="' || $w || '"'
	return "[" || string-join($types, " or ") || "]"
};

declare %private function q:par-works-type($work-type) {
	q:par-works-type-impl($work-type)
};

declare %private function q:par-allnames($names, $collection) {
	switch ($collection)
		case "manuscripts" return
			q:ListQueryParam-rest($names, "t:msIdentifier//t:idno", "any", "search")
		case "institutions" return
			q:ListQueryParam-rest($names, "t:place/t:placeName", "any", "search")
		case "places" return
			q:ListQueryParam-rest($names, "t:place/t:placeName", "any", "search")
		case "persons" return
			q:ListQueryParam-rest($names, "t:person/t:persName", "any", "search")
		case "ethnics" return
			q:ListQueryParam-rest($names, "t:personGrp/t:persName", "any", "search")
		case "works" return
			q:ListQueryParam-rest($names, "t:title", "any", "search")
		case "studies" return
			q:ListQueryParam-rest($names, "t:title", "any", "search")
		case "narratives" return
			q:ListQueryParam-rest($names, "t:title", "any", "search")
		default return
			()
};

declare function q:par-keywords($keywords) {
	(: keywords are used in a number of locations, so alternatives need to be built :)
	let $fields := (
		"descendant::t:ab/t:persName/@type",
		"descendant::t:place/@type",
		"descendant::t:occupation/@type",
		"descendant::t:desc/@type",
		"descendant::t:term/@key"
	)
	let $clauses :=
		for $kw in $keywords
		return "(" ||
			string-join(
				for $f in $fields
				return $f || " eq '" || $kw || "'",
				" or "
			) ||
			")"
	return "[" || string-join($clauses, " and ") || "]"
};

declare %private function q:par-contentPr($contentProvider) {
	switch ($contentProvider)
		case "BM" return
			"[not(starts-with(@xml:id, 'EMIP'))][not(starts-with(@xml:id, 'EMML'))][not(starts-with(@xml:id, 'ES'))][not(contains(@xml:id, 'IHA'))][not(starts-with(@xml:id, 'GG'))]"
		case "EMML" return
			"[starts-with(@xml:id, 'EMML')]"
		case "EMIP" return
			"[starts-with(@xml:id, 'EMIP')]"
		case "ES" return
			"[starts-with(@xml:id, 'ES')]"
		case "IHA" return
			"[contains(@xml:id, 'IHA')]"
		case "GG" return
			"[starts-with(@xml:id, 'GG')]"
		default return
			""
};

declare %private function q:par-CAeID($CAeID) {
	"[contains(@xml:id, '" || string(format-number($CAeID, "0000")) || "') and not(ends-with(@xml:id, 'IHA'))]"
};

declare %private function q:par-clavis($clavisID, $clavisType) {
	if (
		(empty($clavisID) or $clavisID = "" or not(matches($clavisID, "\d+"))) and
			(empty($clavisType) or $clavisType = "" or not(matches($clavisType, "\w+")))
	) then (
	) else if (
		(empty($clavisID) or $clavisID = "" or not(matches($clavisID, "\d+"))) and (matches($clavisType, "\w+"))
	) then
		"[descendant::t:bibl[@type eq '" || $clavisType || "']]"
	else
		"[descendant::t:bibl[@type eq '" || $clavisType || "'][t:citedRange eq '" || $clavisID || "']]"
};

(: two functions pass alternatively the parameters, because it is in this case legitimate that one may be empty for the query to run,
although it does need to know both :)
declare %private function q:par-ClavisIDs($clavisID, $clavisType) {
	let $clavisType := q:parrequest($clavisType)
	return q:par-clavis($clavisID, $clavisType)
};

declare %private function q:par-clavisType($clavisID, $clavisType) {
	let $clavisID := q:parrequest($clavisID)
	return q:par-clavis($clavisID, $clavisType)
};

(:~
 : Builds an XPath predicate filtering `descendant::t:origDate` by a
 : "min,max" year range - shared by queries.xqm's own case "dateRange"
 : dispatch (birth/death/floruit-style REST callers) and, since
 : 2026-08-27, app:query's as.html "date" facet, which used to
 : duplicate this logic with its own unquoted, unscoped predicate: that
 : version applied to `descendant::t:*` (any element at all, not just
 : `t:origDate`) and interpolated the raw year bounds as unquoted
 : integer literals, so a real search crashed with `XPTY0004` ("can
 : not compare xs:string('1400') with xs:integer('1700')") the moment
 : any element in the corpus had a non-numeric `@notBefore`/`@notAfter`
 : value - not a hypothetical, reproduced live with `dateRange=1700,
 : 1800`. This function's own comparisons are quoted strings against a
 : zero-padded 4-digit year, so they can't hit that failure mode.
 :
 : @param $element unused - always "origDate" in practice; kept for
 : the two existing call sites' signatures rather than widening scope
 : here
 : @param $dateRange the raw "min,max" (or comma-joined multi-value)
 : request parameter
 : @return an XPath predicate string, or the empty sequence when
 : $dateRange is absent, blank, or the full default range ("1,2000")
 :)
declare function q:par-date-range($element, $dateRange) {
	let $combinedString := string-join($dateRange, ",")
	let $parts := tokenize($combinedString, ",")

	let $cleanFrom := substring(string(head($parts)), 1, 4)
	let $cleanTo := substring(
		string(
			if (count($parts) gt 1) then
				$parts[2]
			else
				$parts[1]
		),
		1,
		4
	)

	let $fromYear := substring(concat("0000", $cleanFrom), string-length($cleanFrom) + 1)
	let $toYear := substring(concat("0000", $cleanTo), string-length($cleanTo) + 1)

	return if (($fromYear = "0001" and $toYear = "2000") or empty($dateRange) or $dateRange = "") then (
	) else
		"[
                descendant::t:origDate[
                    (@notBefore >= '" ||
			$fromYear ||
			"' and @notBefore <= '" ||
			$toYear ||
			"-12-31')
                    or
                    (@notAfter >= '" ||
			$fromYear ||
			"' and @notAfter <= '" ||
			$toYear ||
			"-12-31')
                ]
            ]"
};

(:~
 : Cache for q:max-folia/q:max-written-lines - both rescan the corpus
 : (see their own docs for why that's still worth ~200ms/~50ms rather
 : than ~40s/~1.8s), and are each called several times per page (once
 : for a slider's bounds, again for a filter's default-value check),
 : so memoizing avoids paying that scan repeatedly within, and across,
 : requests. TTL-bound rather than permanent since the corpus does
 : change between deployments. Same idiom as iiifut:CANVAS-CACHE
 : (modules/iiif-util.xqm) - html-templating itself has no caching
 : primitive of its own (checked directly: none of its functions -
 : apply/process/surround/each/if-model-key-equals/etc - memoize
 : anything), so eXist's own cache: module is the right tool here, not
 : something html-templating-native.
 :)
declare variable $q:CORPUS-STATS-CACHE := "corpus-stats";

declare variable $q:CORPUS-STATS-CACHE-TTL := 3600;

(:~
 : Highest real t:extent/t:measure[@unit='leaf'] value in the corpus,
 : excluding a recurring data-entry error: for at least 3 EMML
 : manuscripts (EMML1483, EMML2927, EMML5533, found 2026-08-26), the
 : leaf count is identical to the manuscript's own EMML catalog number,
 : off by an order of magnitude from genuine values - a systematic
 : conversion bug, not one typo. Confirmed each of these 3 values is
 : otherwise unique corpus-wide (occurs exactly once), so excluding the
 : literal values here excludes exactly those 3 records, without needing
 : to re-derive "is this an EMML self-reference" per candidate.
 :
 : Casts against distinct-values() rather than every matching element:
 : casting each of the ~14,000 raw elements (most of them repeat values)
 : forces an unindexed per-node scan (measured ~40s); collapsing to the
 : ~3,500 distinct values first, then casting only those, measured
 : ~200ms for an identical result - the index handles distinctness
 : efficiently, the cast doesn't need to run once per document.
 :
 : @return the corpus's real leaf-count candidates, empty if none are castable
 : @see https://github.com/BetaMasaheft/Manuscripts/issues/3505 tracks fixing the source data; this exclusion can be dropped once resolved
 :)
declare %private function q:max-folia-candidates() as xs:integer* {
	for $v in distinct-values($q:col-ms//t:extent/t:measure[@unit = "leaf"][not(@type)])
	where $v castable as xs:integer
	let $n := xs:integer($v)
	where not($n = (1483, 2927, 5533))
	return $n
};

(:~
 : Backs both forms/formfolia.html's slider bounds and q:par-folia's
 : default-value check below, so they can never drift apart from each
 : other the way the old hardcoded "1,1000" did from the slider's own
 : hardcoded max. Falls back to that same old literal if the corpus
 : ever yields zero candidates (e.g. a sparse test fixture) - a
 : dynamic cardinality error out of a slider-bounds function would
 : break every page that renders it, which is worse than a stale-but-
 : safe default.
 : @return the real max leaf count, as an integer
 :)
declare function q:max-folia() as xs:integer {
	let $ensureCache := cache:create(
		$q:CORPUS-STATS-CACHE,
		map {"maximumSize": 10, "expireAfterWrite": $q:CORPUS-STATS-CACHE-TTL}
	)
	let $cached := cache:get($q:CORPUS-STATS-CACHE, "max-folia")
	return if (exists($cached)) then
		$cached
	else
		let $candidates := q:max-folia-candidates()
		let $result := if (exists($candidates)) then
			max($candidates)
		else
			1000
		let $store := cache:put($q:CORPUS-STATS-CACHE, "max-folia", $result)
		return $result
};

(:~
 : @return the corpus's real written-lines candidates, empty if none are castable
 :)
declare %private function q:max-written-lines-candidates() as xs:integer* {
	for $v in distinct-values($q:col-ms//t:layout[@subtype = $q:computed-subtype]/t:writtenLines/@quantity)
	where $v castable as xs:integer
	return xs:integer($v)
};

(:~
 : Backs both forms/formWL.html's slider bounds and q:par-wL's
 : default-value check below, so they can never drift apart from each
 : other the way the old hardcoded "1,100" did from the slider's own
 : hardcoded max. Falls back to that same old literal if the corpus
 : ever yields zero candidates - see q:max-folia's own doc for why.
 :
 : Casts against distinct-values() rather than every matching attribute
 : - see q:max-folia's own doc for why that's meaningfully faster, same
 : reasoning applies here even though the un-optimized version of this
 : one measured only ~1.8s (fewer candidates than q:max-folia's), not
 : catastrophic, but there's no reason to leave it slower than it needs
 : to be.
 :
 : @return the real max written-lines count, as an integer
 :)
declare function q:max-written-lines() as xs:integer {
	let $ensureCache := cache:create(
		$q:CORPUS-STATS-CACHE,
		map {"maximumSize": 10, "expireAfterWrite": $q:CORPUS-STATS-CACHE-TTL}
	)
	let $cached := cache:get($q:CORPUS-STATS-CACHE, "max-written-lines")
	return if (exists($cached)) then
		$cached
	else
		let $candidates := q:max-written-lines-candidates()
		let $result := if (exists($candidates)) then
			max($candidates)
		else
			100
		let $store := cache:put($q:CORPUS-STATS-CACHE, "max-written-lines", $result)
		return $result
};

(:~
 : Shared range-predicate builder for the folia/wL/qn filters below and
 : their app:query/apprest:searchFilter-rest equivalents - was
 : triplicated by hand, which is exactly how the wL/folia sentinel
 : drift bug happened. No cast on $target: wrapping it defeats eXist's
 : range-index optimizer (~200x slower). Correct within one digit
 : width, silently wrong across a digit-length boundary (e.g. "9" vs
 : "1024") - a known, tracked tradeoff, not something to fix here.
 : @param $pathPrefix the path up to the range predicates, e.g. "descendant::t:extent/t:measure[@unit='leaf'][not(@type)]"
 : @param $target the step being range-filtered, e.g. "." or "@writtenLines"
 : @param $guards extra bracketed predicates to apply before the range check, e.g. ("[matches(.,'^\d+$')]")
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/95 tracks the lexicographic-comparison tradeoff
 :)
(:~
 : Canonical spelling of a decimal bound.
 :
 : @param $bound one end of a numeric range
 : @return the canonical xs:decimal form, or the empty sequence when $bound is not a decimal
 :)
declare function q:canonical-decimal($bound as xs:string?) as xs:string? {
	if ($bound castable as xs:decimal) then
		string(xs:decimal($bound))
	else (
	)
};

declare function q:range-predicate(
	$pathPrefix as xs:string,
	$target as xs:string,
	$guards as xs:string*,
	$min as xs:string,
	$max as xs:string
) as xs:string {
	let $minNum := q:canonical-decimal($min)
	let $maxNum := q:canonical-decimal($max)
	return if (empty($minNum) or empty($maxNum)) then
		""
	else
		"[" ||
			$pathPrefix ||
			string-join($guards, "") ||
			"[" ||
			$target ||
			" ge " ||
			$minNum ||
			"][" ||
			$target ||
			" le " ||
			$maxNum ||
			"]]"
};

(:~
 : True when $value is two unsigned integers separated by one comma.
 :
 : @param $value the candidate range
 : @return true for the form digits, comma, digits
 :)
declare function q:is-valid-range($value as xs:string?) as xs:boolean {
	exists($value) and matches($value, "^\d+,\d+$")
};

(:~
 : Expand-emitted outer axis path for range filters (BetMasWeb#113).
 : @param $axis height | width | depth
 :)
declare function q:computed-outer-axis-path($axis as xs:string) as xs:string {
	"descendant::t:dimensions[@subtype eq '" || $q:computed-subtype || "'][@type eq 'outer']/t:" || $axis
};

(:~
 : XPath prefix for expand-emitted computed layout rows.
 :)
declare function q:computed-layout-path() as xs:string {
	"descendant::t:layout[@subtype eq '" || $q:computed-subtype || "']"
};

(:~
 : XPath prefix for expand-emitted margin dims (@quantity in mm).
 : @param $dimType top | bottom | right | left | intercolumn
 :)
declare function q:computed-margin-dim-path($dimType as xs:string) as xs:string {
	"descendant::t:dimensions[@subtype eq '" ||
		$q:computed-subtype ||
		"'][@type eq 'margin']/t:dim[@type eq '" ||
		$dimType ||
		"']"
};

(:~
 : Reject empty or non-numeric range bounds before predicate concatenation.
 :)
declare %private function q:range-bounds-valid($min as xs:string, $max as xs:string) as xs:boolean {
	$min != "" and $max != "" and $min castable as xs:double and $max castable as xs:double
};

declare %private function q:min-bound-valid($min as xs:string) as xs:boolean {
	$min != "" and $min castable as xs:integer
};

declare %private function q:computed-range-filter(
	$range as xs:string?,
	$pathPrefix as xs:string,
	$target as xs:string,
	$default as xs:string
) as xs:string? {
	if (empty($range) or $range = "" or $range = $default) then (
	) else
		let $min := substring-before($range, ",")
		let $max := substring-after($range, ",")
		return if (q:range-bounds-valid($min, $max)) then
			q:range-predicate($pathPrefix, $target, (), $min, $max)
		else (
		)
};

(:~
 : Range filter on computed outer height (@quantity, mm). Empty when $range is absent or at default.
 :)
declare function q:computed-height-filter($range as xs:string?) as xs:string? {
	q:computed-range-filter($range, q:computed-outer-axis-path("height"), "@quantity", "1,1000")
};

declare function q:computed-width-filter($range as xs:string?) as xs:string? {
	q:computed-range-filter($range, q:computed-outer-axis-path("width"), "@quantity", "1,1000")
};

declare function q:computed-depth-filter($range as xs:string?) as xs:string? {
	q:computed-range-filter($range, q:computed-outer-axis-path("depth"), "@quantity", "1,1000")
};

declare function q:computed-written-lines-filter($range as xs:string?) as xs:string? {
	q:computed-range-filter(
		$range,
		"descendant::t:layout[@subtype eq '" || $q:computed-subtype || "']/t:writtenLines",
		"@quantity",
		"1," || string(q:max-written-lines())
	)
};

declare function q:computed-margin-filter($range as xs:string?, $dimType as xs:string) as xs:string? {
	q:computed-range-filter($range, q:computed-margin-dim-path($dimType), "@quantity", "1,100")
};

(:~
 : Range filter on computed layout @columns (cataloguer @columns copied to computed sibling).
 :)
declare function q:computed-columns-filter($range as xs:string?) as xs:string? {
	if (empty($range) or $range = "" or $range = "1,20") then (
	) else
		let $min := substring-before($range, ",")
		let $max := substring-after($range, ",")
		return if (q:range-bounds-valid($min, $max)) then
			q:range-predicate(q:computed-layout-path(), "@columns", ("[matches(@columns,'^\d+$')]"), $min, $max)
		else (
		)
};

(:~
 : Discrete column counts from facet/list REST params (not slider ranges).
 :)
declare function q:computed-columns-list-filter($values as xs:string*) as xs:string? {
	q:ListQueryParam-rest($values, "t:layout[@subtype eq '" || $q:computed-subtype || "']/@columns", "any", "list")
};

(:~
 : Expand-materialized msPartsCount element filter (replaces live msPart count).
 :)
declare function q:ms-parts-count-filter($min as xs:string?) as xs:string? {
	if (empty($min) or $min = "" or not(q:min-bound-valid(string($min)))) then (
	) else
		"[descendant::t:msPartsCount[@quantity ge " || $min || "]]"
};

declare %private function q:par-folia($Pfolia) {
	let $min := substring-before($Pfolia, ",")
	let $max := substring-after($Pfolia, ",")
	return if ($Pfolia = "1," || q:max-folia()) then (
	) else if (empty($Pfolia) or not(q:is-valid-range($Pfolia))) then (
	) else
		q:range-predicate("descendant::t:extent/t:measure[@unit='leaf'][not(@type)]", ".", (), $min, $max)
};

declare %private function q:par-wL($PwL) {
	q:computed-written-lines-filter($PwL)
};

declare %private function q:par-qn($Pqn) {
	if ($Pqn = "1,100" or not(q:is-valid-range($Pqn))) then (
	) else
		let $min := substring-before($Pqn, ",")
		let $max := substring-after($Pqn, ",")
		return q:range-predicate(
			"descendant::t:extent/t:measure[@unit eq 'quire'][not(@type)][not(.='')]",
			".",
			(),
			$min,
			$max
		)
};

declare %private function q:par-qcn($Pqcn) {
	if ($Pqcn = "1,40" or not(q:is-valid-range($Pqcn))) then (
	) else
		q:range-predicate(
			"descendant::t:dim[ancestor::t:collation][@unit eq 'leaf'][not(.='')]",
			".",
			(),
			substring-before($Pqcn, ","),
			substring-after($Pqcn, ",")
		)
};

declare %private function q:images($r) {
	if ($r = "all") then
		'[descendant::t:idno[@facs][@n] or descendant::t:idno[starts-with(@facs, "https")] or descendant::t:facsimile/t:graphic[@url]]'
	else if ($r = "ext") then
		"[descendant::t:facsimile/t:graphic[@url]]"
	else if ($r = "iiif") then
		'[descendant::t:idno[starts-with(@facs, "https")]]'
	else if ($r = "bm") then
		'[descendant::t:idno[@facs][@n] or descendant::t:idno[starts-with(@facs, "https")]]'
	else if ($r = "bmonly") then
		"[descendant::t:idno[@facs][@n]"
	else (
	)
};

(: returns a string of arguments to be appended to the main query context :)
declare function q:parameters2arguments($params) {
	(: let $test := util:log('info', string-join($params, '
    ')) :)
	(:
	 : "work-types" must be processed (and therefore emitted into the
	 : concatenated predicate string) before any other parameter -
	 : whatever order request:get-parameter-names() happens to return
	 : $params in otherwise ("author" sorts ahead of "work-types",
	 : reliably reproducing #120). Root-caused outside the app: eXist's
	 : optimizer throws "cannot convert xs:boolean('true') to a node
	 : set" whenever a descendant::...eq... content-matching predicate
	 : (e.g. author's) is the *first* predicate in the chain, regardless
	 : of what follows it - reordering the exact same predicates with
	 : work-types' own [@type=...][not(ends-with(...))] pair first
	 : always avoided the crash in testing.
	 :)
	let $ordered-params := ($params[. = "work-types"], $params[not(. = "work-types")])
	let $args :=
		for $p in $ordered-params
		(: let $t := util:log('info', $p) :)
		let $r := q:parrequest($p)
		(: let $t2 := util:log('info', $r) :)
		return if (ends-with($p, "-field")) then (
		) else if (ends-with($p, "-facet")) then
			let $facetkey := substring-before($p, "-facet")
			return if ($facetkey = "keywords") then
				q:par-keywords($r)
			else (
			)
		else if ((count($r) = 0) or ($r = "") or (empty($r)) or (string-length(string-join($r)) = 0)) then (
			(: util:log('info', concat(' not passing ', string-join($r))) :) ) else
			(: this switch maps each parameter which has a value to a function building a string with the argument for an Xpath :)
			switch ($p)
				case "images" return
					q:images($r)
				(: type of item :)
				case "work-types" return
					q:par-works-type($r)
				(: this should select a precise element to run a ft:query onto, it requires a collection,
while refactoring this has been left empty, the search here is always on all the TEI element and field are available for this
names are those of the indexes where the filter is built directly from there, otherwise assigned in the form constructors.
 :)
				case "mainname" return
					q:par-allnames($r, "")
				case "termkey" return
					q:par-keywords($r)
				case "cp" return
					q:par-contentPr($r)
				case "CAeID" return
					q:par-CAeID($r)
				case "ClavisIDs" return
					q:par-ClavisIDs($r, "clavistype")
				case "clavistype" return
					q:par-clavisType("ClavisIDs", $r)
				case "ident" return
					q:ListQueryParam-rest($r, "t:language/@ident", "any", "list")
				case "dateRange" return
					q:par-date-range("origDate", string-join($r, ","))
				case "birthRange" return
					q:par-date-range("birth", string-join($r, ","))
				case "deathRange" return
					q:par-date-range("death", string-join($r, ","))
				case "floruitRange" return
					q:par-date-range("floruit", string-join($r, ","))
				case "anyDateRange" return
					q:par-date-range("date", string-join($r, ","))
				case "numberOfParts" return
					q:ms-parts-count-filter(string($r))
				case "origPlace" return
					q:ListQueryParam-rest($r, "t:origPlace/t:placeName/@ref", "any", "search")
				case "height" return
					q:computed-height-filter(string-join($r, ","))
				case "width" return
					q:computed-width-filter(string-join($r, ","))
				case "depth" return
					q:computed-depth-filter(string-join($r, ","))
				case "tmargin" return
					q:computed-margin-filter(string-join($r, ","), "top")
				case "bmargin" return
					q:computed-margin-filter(string-join($r, ","), "bottom")
				case "rmargin" return
					q:computed-margin-filter(string-join($r, ","), "right")
				case "lmargin" return
					q:computed-margin-filter(string-join($r, ","), "left")
				case "intercolumn" return
					q:computed-margin-filter(string-join($r, ","), "intercolumn")
				case "form" return
					q:ListQueryParam-rest($r, "t:objectDesc/@form", "any", "list")
				case "materialkey" return
					q:ListQueryParam-rest($r, "t:support/t:material/@key", "any", "list")
				case "bmaterial" return
					q:ListQueryParam-rest($r, "t:decoNote[@type eq 'bindingMaterial']/t:material/@key", "any", "search")
				case "script" return
					q:ListQueryParam-rest($r, "t:handNote/@script", "any", "list")
				case "scribe" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'scribe']/@ref", "any", "list")
				case "donor" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'donor']/@ref", "any", "list")
				case "patron" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'patron']/@ref", "any", "list")
				case "owner" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'owner']/@ref", "any", "list")
				case "parchmentMaker" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'parchmentMaker']/@ref", "any", "list")
				case "binder" return
					q:ListQueryParam-rest($r, "t:persName[@role eq 'binder']/@ref", "any", "list")
				case "titletext" return
					q:ListQueryParam-rest($r, "t:title/@ref", "any", "list")
				case "tabot" return
					q:ListQueryParam-rest($r, "t:ab[@type eq 'tabot']//t:*/@*", "any", "id")
				case "placetype" return
					q:ListQueryParam-rest($r, "t:place/@type", "any", "search")
				case "authors" return
					q:ListQueryParam-rest(
						$r,
						"t:relation[(@name eq 'saws:isAttributedToAuthor') or (@name eq 'dcterms:creator')]/@passive",
						"any",
						"search"
					)
				case "occtype" return
					q:ListQueryParam-rest($r, "t:occupation/@type", "any", "search")
				case "faithtype" return
					q:ListQueryParam-rest($r, "t:faith/@type", "any", "search")
				case "gender" return
					q:ListQueryParam-rest($r, "t:person/@sex", "any", "list")
				case "period" return
					q:ListQueryParam-rest($r, "t:term/@key", "any", "search")
				case "custEventsubtype" return
					q:ListQueryParam-rest($r, "t:custEvent/@subtype", "any", "list")
				case "bindingtype" return
					q:ListQueryParam-rest($r, "t:binding/@contemporary", "any", "list")
				case "countrytext" return
					q:ListQueryParam-rest($r, "t:country/@ref", "any", "range")
				case "regiontext" return
					q:ListQueryParam-rest($r, "t:region/@ref", "any", "range")
				case "settlementtext" return
					q:ListQueryParam-rest($r, "t:settlement/@ref", "any", "range")
				case "folia" return
					q:par-folia($r)
				case "wL" return
					q:par-wL($r)
				case "qn" return
					q:par-qn(string-join($r, ","))
				case "qcn" return
					q:par-qcn($r)
				case "collectiontext" return
					q:ListQueryParam-rest($r, "t:collection", "any", "list")
				case "decoNtype" return
					q:ListQueryParam-rest($r, "t:decoDesc/@type", "any", "list")
				case "desctype" return
					q:ListQueryParam-rest($r, "t:desc/@type", "any", "list")
				case "itemtype" return
					q:ListQueryParam-rest($r, "t:item/t:desc/@type", "any", "list")
				case "explicit-type" return
					q:ListQueryParam-rest($r, "t:explicit/@type", "any", "list")
				case "incipit-type" return
					q:ListQueryParam-rest($r, "t:incipit/@type", "any", "list")
				case "colophon-type" return
					q:ListQueryParam-rest($r, "t:colophon/@type", "any", "list")
				case "translator" return
					q:ListQueryParam-rest($r, "t:persName[@role='translator']/@ref", "any", "list")
				case "sponsor" return
					q:ListQueryParam-rest($r, "t:persName[@role='sponsor']/@ref", "any", "list")
				case "scribe" return
					q:ListQueryParam-rest($r, "t:persName[@role='scribe']/@ref", "any", "list")
				case "presentCustodian" return
					q:ListQueryParam-rest($r, "t:persName[@role='presentCustodian']/@ref", "any", "list")
				case "patron" return
					q:ListQueryParam-rest($r, "t:persName[@role='patron']/@ref", "any", "list")
				case "owner" return
					q:ListQueryParam-rest($r, "t:persName[@role='owner']/@ref", "any", "list")
				case "other" return
					q:ListQueryParam-rest($r, "t:persName[@role='other']/@ref", "any", "list")
				case "mainCollector" return
					q:ListQueryParam-rest($r, "t:persName[@role='mainCollector']/@ref", "any", "list")
				case "illustrator" return
					q:ListQueryParam-rest($r, "t:persName[@role='illustrator']/@ref", "any", "list")
				case "bequeather" return
					q:ListQueryParam-rest($r, "t:persName[@role='bequeather']/@ref", "any", "list")
				case "author" return
					q:ListQueryParam-rest($r, "t:persName[@role='author']/@ref", "any", "list")
				case "donor" return
					q:ListQueryParam-rest($r, "t:persName[@role='donor']/@ref", "any", "list")
				case "columnsNum" return
					if (contains(string-join($r, ","), ",")) then
						q:computed-columns-filter(string-join($r, ","))
					else
						q:computed-columns-list-filter($r)
				case "repositorytext" return
					q:ListQueryParam-rest($r, "t:repository", "any", "list")
				(: parameters not provided in filter search :)
				case "reporef" return
					q:ListQueryParam-rest($r, "t:repository/@ref", "any", "id")
				case "biblref" return
					q:ListQueryParam-rest($r, "t:listBibl[@type='catalogue']/t:bibl/t:ptr/@target", "any", "id")
				case "persrole" return
					'[descendant::t:persName[@role="' || $r || '"]]'
				default return
					()

	return string-join($args)
};

(: dedupe by node identity, preserving order of first occurrence :)
declare %private function q:dedupPreserveOrder($seq as node()*) as node()* {
	for $r in $seq
	group by $TEI := $r
	return $TEI
};

(:~
 : Lucene predicate q:text appends to its query. A filter-only search still
 : gets a match-all ft:query, otherwise ft:facets has no hits to count and
 : the facet column stays empty (BetMasWeb#172).
 :
 : @param $q the raw query string, used verbatim (minus quotes) for phrases
 : @param $qs the parsed query string, empty for filter-only searches
 : @param $mode "phrase" or the search mode q:querystring was called with
 : @return an XPath predicate string, evaluated with $qs in scope
 :)
declare function q:ftPredicate($q as xs:string?, $qs as xs:string?, $mode as xs:string) as xs:string {
	if (empty($qs)) then
		"[ft:query(., (), $q:allopts)]"
	else if ($mode eq "phrase") then
		"[ft:query(., '""" || translate($q, '"', "") || """', <options><default-operator>and</default-operator></options>)]"
	else
		"[ft:query(., $qs, $q:allopts)]"
};

(:~
 : Whether q:text has to dedupe its hits. Only a free-text query, or a filter
 : adding its own ft:query (q:parameters2arguments' "search" mode for
 : origPlace, bmaterial, placetype, authors, ...), can land on the same TEI
 : twice. The match-all predicate of a filter-only search cannot, and the
 : group-by costs ~900ms on 20k results (BetMasWeb#3).
 :
 : @param $qs the parsed free-text query, empty for filter-only searches
 : @param $filters the predicates built by q:parameters2arguments
 : @return true if the results need q:dedupPreserveOrder
 :)
declare function q:needsDedup($qs as xs:string?, $filters as xs:string) as xs:boolean {
	exists($qs) or contains($filters, "ft:query(")
};

declare function q:text($q, $params) {
	(: let $test := util:log('info', $q:allopts) :)
	let $field-parts :=
		for $parm in $q:params[ends-with(., "-field")][not(contains(., "-operator-"))]
		return request:get-parameter($parm, ())
	let $unsafe := all:lucene-wildcard-too-broad($q) or
		(some $fp in $field-parts satisfies all:lucene-wildcard-too-broad($fp))
	return if ($unsafe) then
		map {"tei": (), "qs": (), "error": $all:LUCENE-WILDCARD-TOO-BROAD-MSG}
	else
		let $phrase := (starts-with($q, '"') and ends-with($q, '"')) or contains($q, "-")
		let $mode := if (matches($q, "([A-Z]{1,3}-\d{3})") or $phrase) then
			"phrase"
		else
			$q:mode
		let $qscheck := q:querystring($q, $mode)
		let $qs := if (normalize-space($qscheck) = "") then (
		) else
			$qscheck
		let $querycontext := "$q:col//t:TEI"
		let $ftquery := q:ftPredicate($q, $qs, $mode)
		let $parmstoquery := q:parameters2arguments($params)
		let $querytext := concat($querycontext, $parmstoquery, $ftquery)
		let $test2 := util:log("info", ("query:", $q || " mode:", $mode))
		(: not rewritten to native predicates - measured eval cost here is ~50-150ms regardless of
		result size, not the BetMasWeb#3 bottleneck; q:parameters2arguments is 200+ lines, too risky
		to touch for no measured gain :)(: TooManyClauses safety net if a broad wildcard slips past the prefix check :)
		let $queryOrError := try { util:eval($querytext) } catch * {
			if (contains($err:description, "TooManyClauses") or contains($err:description, "maxClauseCount")) then (
				util:log("warn", ("lucene TooManyClauses for query:", $q)), map {"error": $all:LUCENE-WILDCARD-TOO-BROAD-MSG}
			) else
				error($err:code, $err:description, $err:value)
		}
		return if ($queryOrError instance of map(*)) then
			map {"tei": (), "qs": $qs, "error": $queryOrError("error")}
		else
			let $query := $queryOrError
			(: let $query :=
          for $r in util:eval($querytext)
          let $expanded := kwic:expand($r) where exists($expanded//exist:match[not(ancestor::t:bibl)])
          return $r ~~ excluding bibl suppressed not to slow down :)
			let $needsDedup := q:needsDedup($qs, $parmstoquery)
			let $sizeClass := if (count($query) gt 300) then
				"large"
			else if ($q:sort = "") then
				"unsorted"
			else
				"sorted"
			let $allTEI := switch ($sizeClass)
				case "large" return
					let $ordered :=
						for $r in $query
						let $matchcount := ft:score($r)
						order by $matchcount descending
						return $r
					return if ($needsDedup) then
						q:dedupPreserveOrder($ordered)
					else
						$ordered
				case "unsorted" return
					let $ordered :=
						for $r in $query
						let $matchcount := ft:score($r)
						order by $matchcount descending
						return $r
					let $deduped := if ($needsDedup) then
						q:dedupPreserveOrder($ordered)
					else
						$ordered
					for $TEI in $deduped
					let $title := q:sortingkey(catalog:baked-or-record-label(string($TEI/@xml:id)))
					order by $title[1]
					return $TEI
				default return
					let $deduped := if ($needsDedup) then
						q:dedupPreserveOrder($query)
					else
						$query
					for $TEI in $deduped
					let $sort := q:enrichScore($TEI)
					order by $sort descending
					return $TEI
			return map {"tei": $allTEI, "qs": $qs}
};

declare function q:tracesquery($q) {
	let $sparql :=
	"PREFIX rdfs: <http://www.w3.org/2000/01/rdf-schema#>
SELECT DISTINCT ?translit
WHERE {
{  ?subject rdfs:label '" ||
		$q ||
		"'@gez ;
                 rdfs:label ?translit .
  FILTER (lang(?translit) = 'gez-trsl') }
  UNION
  {  ?subject rdfs:label '" ||
		$q ||
		"'@gez-trsl ;
                 rdfs:label ?translit .
  FILTER (lang(?translit) = 'gez') }
}"
	let $query := try { fusekisparql:query("traces", $sparql) } catch * { console:log($err:description) }
	return try { $query//sr:binding/sr:literal/text() } catch * { util:log("info", $err:description) }
};

declare function q:gettranslit($sequenceoftokens) {
	for $q in $sequenceoftokens
	let $traces := q:tracesquery($q)

	(: if nothing has been found in traces then the morphoparser can provide a tempative transliteration,
   which will be in none of the official formats, because this is made meaningless by the homophons substitutions :)
	return if (count($traces) ge 1) then
		$traces
	else
		q:prepareformorphoparser($q)
};

declare function q:translitquery($query-string) {
	let $tokenizedquery := if (contains($query-string, " ")) then
		tokenize($query-string, " ")
	else
		$query-string

	(: this variable will return at least one transliteration option for each token :)
	let $trytraces := q:gettranslit($tokenizedquery)
	(: traces contains only singe token annotations so the query must be repeated for each word. It may return for one part only of the query :)(: how to join this, which will then be passed to the substitutions and then to the query builder, depends on the mode and the operator
each transliteration is alternative to the term, so it should be (source OR translit) if the query is for any term
 :)(: but if this is a phrase search,
<query><phrase>(wä-kāʿǝbä OR ወካዕበ፡) (äʿräfä OR አዕረፈ፡)</phrase></query>
will not work
we need alternate phrases, so the results of the query for each term need to be joined among them before being grouped
 :)
	let $modejoin := if (request:get-parameter("mode", ()) = "phrase") then
		(: 'source1 source2' OR 'translit1 translit2' :)
		<query>
			<phrase>{ string-join($trytraces, " ") }</phrase>
			<phrase>{ string-join($tokenizedquery, " ") }</phrase>
		</query>

	else if ($q:defop = "AND") then
		(: (source1 AND source2) OR (translit1 AND translit2) :)
		<query>
			<bool>
				<bool occur="should">
					{
						for $t in $trytraces
						return <term occur="must">{ $t }</term>
					}
				</bool>
				<bool occur="should">
					{
						for $t in $tokenizedquery
						return <term occur="must">{ $t }</term>
					}
				</bool>
			</bool>
		</query>
	else
		(: (source1 OR translit1) AND/OR (source2 OR translit2)
here AND / OR should be the default operator chosen, so leaving it blank actually defaults to the configuration
(source1 OR translit1) (source2 OR translit2)    :)
		let $toks :=
			for $tok at $p in $tokenizedquery
			return <bool>
				{
					attribute occur {
						if ($q:defop = "AND") then
							"must"
						else
							"should"
					}
				}
				<term occur="should">{ $trytraces[$p] }</term>
				<term occur="should">{ $tok }</term>
			</bool>

		return <query><bool>{ $toks }</bool></query>

	return $modejoin
};

declare function q:prepareformorphoparser($q) {
	let $cleanup := morpho:cleanQ($q, "true", "BM")
	return (: if the string was in transliteration, I already have what I want :) if (
		not(matches($q, "\p{IsEthiopic}"))
	) then
		$cleanup
	else
		let $chars := functx:chars($q)
		let $parsed := morpho:formulas($chars, $q, "BM", "fuzzy")
		return morpho:genericTranscription($parsed)
};

(: before anything is done, get rid of punctuation... :)
declare function q:cleanquery($query-string) {
	replace($query-string, "፡", "")
};

declare function q:querystring($query-string, $mode as xs:string*) {
	let $query-string := q:cleanquery($query-string)
	let $fields :=
		for $parm in $q:params[ends-with(., "-field")][not(contains(., "-operator-"))]
		return request:get-parameter($parm, ())
	(: let $t := util:log('info', count($fields[.!=''])) :)
	return if (count($fields[. != ""]) != 0) then
		q:create-field-query($query-string, $mode)
	else
		let $homophonesparam := request:get-parameter("homophones", ())
		(: let $test := console:log($homophonesparam) :)
		let $translitparam := request:get-parameter("translit", ())
		let $homophones := if ($homophonesparam = "on" and (string-length($query-string) le 10)) then
			"true"
		else
			"false"
		let $translit-query-string := if ($translitparam = "on") then
			q:translitquery($query-string)
		else
			$query-string
		(: translit will return a query already. but if that did not go through the input may be a string :)(: here a temporary query is stored, which is either a parsing of a string or an improvement of the existing one it calls the creat-query function :)
		let $modequery := <querytemp>
			{
				if ($mode = "none") then (
					if (
						functx:contains-any-of(
							$translit-query-string,
							("AND", "OR", "NOT", "+", "-", "!", "~", "^", ".", "?", "*", "|", "{", "[", "(", "<", "@", "#", "&amp;")
						)
					) then
						q:create-query($translit-query-string, $mode)
					else
						$translit-query-string
				) else if ($mode = "regex" or $mode = "wildcard" or $mode = "fuzzy") then
					q:create-query($query-string, $mode)
				(: for these three modes ignore any homophones or transliteration :)
				else if ($mode = "phrase" or starts-with($mode, "near")) then
					typeswitch ($translit-query-string)
						case element(query) return
							$translit-query-string

						default return
							let $createq := q:create-query($translit-query-string, $mode)
							return $createq
				else
					q:create-query($translit-query-string, $mode)
			}
		</querytemp>

		let $subs-query-string := if ($mode = "regex" or $mode = "wildcard" or $mode = "fuzzy") then
			$modequery
		else
			<querytemp>{ q:loopqueryxml($modequery, $homophones) }</querytemp>

		let $query-clean-up := if ($mode = "regex" or $mode = "wildcard" or $mode = "fuzzy") then
			$modequery/querytemp
		else
			q:querycleanup($subs-query-string)

		return $query-clean-up
};

(: the query coming out of the substitutions pass contains extra terms and query elements
a descandant query element should be removed, only one is allowed at the top.
a term with children bool shuold also be removed
consecutive bool[@occur] with only one child element term[@occur] can be removed :)
declare function q:querycleanup($xmlquery) {
	for $node in $xmlquery/node()
	return typeswitch ($node)
		case element(query) return
			if ($node/ancestor::query) then
				q:querycleanup($node)
			else
				<query>{ q:querycleanup($node) }</query>
		case element(term) return
			if (
				(count($node/descendant::bool) ge 1) or
					($node/ancestor::fuzzy) or
					($node/ancestor::wildcard) or
					($node/ancestor::regex)
			) then
				q:querycleanup($node)
			else
				element {$node/name()} { ($node/@*, q:querycleanup($node)) }
		case element(bool) return
			if ($node/@occur = "must") then
				element {$node/name()} { ($node/@*, q:querycleanup($node)) }
			else if ($node/bool[@occur][count(term[@occur]) eq 1]) then
				for $term in $node/bool[@occur][count(term[@occur]) eq 1]
				group by $occur := $term/@occur
				return <bool>{ $occur }{ q:querycleanup($term) }</bool>
			else if ($node/ancestor::near or $node/ancestor::fuzzy) then
				q:querycleanup($node)
			else
				element {$node/name()} { ($node/@*, q:querycleanup($node)) }
		case element() return
			element {$node/name()} { ($node/@*, q:querycleanup($node)) }

		default return
			$node
};

(: the query may be text or already a moded xml query. This loops through whatever comes in and adds options from the substitutions
it should always get an xml node which should contain a query element and children

text children are those which should be passed to substitute and add options from homophones.
it goes in anyway, and the q:subst checks for the homophones parameter
if the query is a phrase query, nothing should be done. otherways options should be added within the query structure
 :)
declare function q:loopqueryxml($xmlquery, $homophones) {
	for $node in $xmlquery/node()
	return typeswitch ($node)
		case text() return
			(: this should return a list of options for a term. these need to be formatted into a part of query :)
			let $andchecksubs := if (
				not(
					functx:contains-any-of(
						$node,
						("AND", "OR", "NOT", "+", "-", "!", "~", "^", ".", "?", "*", "|", "{", "[", "(", "<", "@", "#", "&amp;")
					)
				) and
					contains($node, " ") and
					$q:defop = "AND"
			) then
				replace($node, " ", " AND ")
			else
				$node
			let $subs := q:subst($andchecksubs, $homophones)
			return typeswitch ($subs)
				(: if the result of substitutions is a query, go with that :)
				case element() return
					$subs/query
					(: if the result is a string, then pass it on to the query parser to make it into a series of element, but do not take the query element, which should already be there :)

				default return
					let $andchecksubs := if (
						not(
							functx:contains-any-of(
								$subs,
								("AND", "OR", "NOT", "+", "-", "!", "~", "^", ".", "?", "*", "|", "{", "[", "(", "<", "@", "#", "&amp;")
							)
						) and
							contains($subs, " ") and
							$q:defop = "AND"
					) then
						replace($subs, " ", " AND ")
					else
						$subs
					let $luceneParse := q:parse-lucene($andchecksubs)
					let $luceneXML := parse-xml($luceneParse)
					let $mode := if ($q:defop = "AND") then
						"all"
					else
						"any"
					let $lucene2xml := q:lucene2xml($luceneXML/node(), $mode)
					return $lucene2xml
		case element(phrase) return
			element {$node/name()} { $node/text() }

		default return
			element {$node/name()} { ($node/@*, q:loopqueryxml($node, $homophones)) }
};

(: all:substinsInQuery will return (term OR term1) strings. This reasons in terms of receiving a string.
The string can actually be also an already composed thing.
If that is the case, then the query will be built and the q:loopqueryxml called within, so xml will be returned.
in most cases a string query will be returned :)
declare function q:groupsubst($query, $homophones) {
	(: let $test := console:log($homophones) return :)
	(: query with AND :)
	if (contains($query, "AND")) then
		(
			let $parts :=
				for $qpart in tokenize($query, "AND")
				return all:substitutionsInQuery($qpart)
			return "(" || string-join($parts, ") AND (")
		) ||
			")"
	(: query with OR :)
	else if (contains($query, "OR") and (not(matches($query, "[\(\)]")))) then
		(
			let $parts :=
				for $qpart in tokenize($query, "OR")
				return all:substitutionsInQuery($qpart)
			return "(" || string-join($parts, ") OR (")
		) ||
			")"
	(: complex query :)
	else if (contains($query, "OR") and (matches($query, "[\(\)]"))) then
		let $luceneParse := q:parse-lucene($query)
		let $luceneXML := parse-xml($luceneParse)
		let $lucene2xml := <querytemp>{ q:lucene2xml($luceneXML/node(), "any") }</querytemp>

		return q:loopqueryxml($lucene2xml/query, $homophones)
	else
		(: only text :)
		all:substitutionsInQuery($query)
};

declare function q:subst($query, $homophones) {
	if ($query != "") then (
		if ($homophones = "true") then
			q:groupsubst($query, $homophones)
		else
			$query
	) else (
	)
};

declare function q:create-field-query($query-string, $mode) {
	let $fields :=
		for $field in $q:params[ends-with(., "-field")][not(contains(., "-operator"))]
		let $fieldpar := request:get-parameter($field, ())
		return if ($fieldpar = "") then (
		) else
			let $operator := replace($field, "-field", "-operator-field")
			return request:get-parameter($operator, ()) ||
				" " ||
				substring-before($field, "-field") ||
				":(" ||
				$fieldpar ||
				")"
	let $joinfields := string-join($fields, " ")
	let $query := $query-string ||
		" " ||
		(
			if ($query-string = "") then (
				if (starts-with($joinfields, "AND")) then
					substring-after($joinfields, "AND ")
				else
					substring-after($joinfields, "OR ")
			) else
				$joinfields
		)
	return $query
};

declare function q:showFacets($node as node()*, $model as map(*)) {
	if (
		$q:searchType = "clavis" or
			$q:searchType = "otherclavis" or
			$q:searchType = "xpath" or
			$q:searchType = "sparql" or
			$q:searchType = "linkeddata"
	) then
		<div><p>No facets available for this type of search.</p></div>
	else
		let $subsequence := $model("hits")
		let $itemtype := $q:facets[. eq "type"]
		let $general := $q:facets[parent::xconf:facet[not(@if)][not(@dimension eq "type")]]
		let $mss := $q:facets[parent::xconf:facet[contains(@if, "mss")]]
		let $works := $q:facets[parent::xconf:facet[contains(@if, "work")]]
		let $places := $q:facets[parent::xconf:facet[contains(@if, "place")]]
		let $persons := $q:facets[parent::xconf:facet[contains(@if, "pers")]]
		let $titleMap := lists:title-lookup-map()
		return <form action="" class="w3-container w3-center" id="facetsSearch">
			<div class="w3-row w3-left-align">
				<button
					class="w3-button w3-block w3-left-align w3-red w3-tooltip"
					title="first select then press"
					type="submit"
				>
					<i class="fas fa-search" />  refine search results  <span
						class="w3-text w3-tag w3-tiny"
					>first select then press</span>
				</button>
				{
					for $param in request:get-parameter-names()
					for $notfacet in $param[not(ends-with(., "-facet"))]
					let $p := request:get-parameter($notfacet, ())
					return if ((count($p) ge 1) and ($p != "") and (string-join($p, ",") != "0,2000")) then
						for $par in $p
						return <input hidden="hidden" name="{ $notfacet }" value="{ $par }" />
					else (
					)
				}
			</div>
			{ q:facetGroup($itemtype, "Resource type", $subsequence, $titleMap) }
			{ q:facetGroup($general, "General", $subsequence, $titleMap) }
			{ q:facetGroup($mss, "Manuscripts", $subsequence, $titleMap) }
			{ q:facetGroup($works, "Textual and Narrative Units", $subsequence, $titleMap) }
			{ q:facetGroup($places, "Places and Repositories", $subsequence, $titleMap) }
			{ q:facetGroup($persons, "Persons and Groups", $subsequence, $titleMap) }
			<div class="w3-row w3-left-align">
				<button
					class="w3-button w3-block w3-left-align w3-red w3-tooltip"
					title="first select then press"
					type="submit"
				>
					<i class="fas fa-search" />  refine search results  <span
						class="w3-text w3-tag w3-round-xlarge w3-dark-grey w3-small"
					>first select then press</span>
				</button>
			</div>
		</form>
};

(:~
 : Renders one facet-category section (e.g. "Manuscripts",
 : "Persons and Groups"), one q:facetDiv per facet dimension in
 : $group.
 :
 : @param $group the facet dimension names in this category
 : @param $groupname the category heading
 : @param $subsequence the current search's hit sequence
 : @param $titleMap a per-request lookup map from lists:title-lookup-map(),
 : built once by the caller and threaded through to every q:facetDiv -
 : see q:facetDiv for why
 : @return the category's <div>
 :)
declare function q:facetGroup($group, $groupname, $subsequence, $titleMap as map(*)) {
	<div>
		<div class="w3-row w3-left-align w3-margin-top"><b>{ $groupname }</b></div>
		{
			for $f in $group
			let $facetTitle := q:facetName($f)
			let $facets := if ($f = "authors") then
				let $values := $subsequence//t:relation[@name = ("dcterms:creator", "saws:isAttributedToAuthor")]/@passive
				for $v in distinct-values($values)
				return map {$v: count($subsequence//t:relation[@passive = $v])}
			else if ($f = "witness") then
				let $values := $subsequence//t:witness/@corresp
				for $v in distinct-values($values)
				return map {$v: count($subsequence//t:witness[@corresp = $v])}
			else if ($f = "sawsVersionOf") then
				let $values := $subsequence//t:relation[@name = "saws:isVersionOf"]/@passive
				for $v in distinct-values($values)
				return map {$v: count($subsequence//t:relation[@passive = $v])}
			else
				ft:facets($subsequence, string($f), ())
			order by $facetTitle
			return q:facetDiv($f, $facets, $facetTitle, $titleMap)
		}
	</div>
};

(:~
 : Builds a one-shot lookup map over every $q:tax category, keyed by
 : both @xml:id and catDesc text (whichever it has) - the two shapes a
 : keyword facet value can arrive in (a bare t:term/@key id, or a
 : BMurl-prefixed t:ref/@corresp value stripped to its bare id).
 :
 : Replaces q:facetDiv's keywords branch running its own
 : id($x, $q:tax)/self::t:category | $q:tax//t:category[t:catDesc eq $x]
 : scan over the whole taxonomy tree once per distinct facet value (twice,
 : once for the label and once for the section grouping) - a real N+1 on
 : broad result pages with many distinct keywords.
 :
 : Indexes by whichever of @xml:id/catDesc a category actually has,
 : not just catDesc-bearing ones - id($x, $q:tax) on the old code path
 : matched any category with a matching @xml:id regardless of catDesc,
 : and grouping only ever needed the category's own *parent* to carry
 : t:desc, so a catDesc-less category with an id must still resolve
 : here or its keyword silently loses its section grouping.
 :
 : @param $taxonomy the taxonomy document to index
 : @return a map from category @xml:id/catDesc text to its t:category node
 :)
declare %private function q:tax-lookup-map($taxonomy as node()) as map(*) {
	map:merge(
		for $category in $taxonomy//t:category
		return (
			if ($category/t:catDesc) then
				map:entry(string($category/t:catDesc[1]), $category)
			else (
			),
			if ($category/@xml:id) then
				map:entry(string($category/@xml:id), $category)
			else (
			)
		)
	)
};

(:~
 : Renders one facet dimension's value list (e.g. every distinct
 : "witness" or "repository" the current hits reference), one checkbox
 : + resolved label + count per distinct value.
 :
 : Label resolution for id-like values (BMurl-prefixed) used to call
 : exptit:printTitle() once per distinct value from inside a
 : map:for-each closure - an N+1 that dominates broad newSearch.html
 : result pages (witness alone can be 400+ distinct values). A first
 : attempt at fixing this batched the id() lookup but kept consuming it
 : from inside a map:for-each closure and measured ~20x slower: eXist
 : appears to re-evaluate a closure's captured let-binding from scratch
 : on every invocation, turning an intended O(n) batch fetch into
 : O(n²). Fixed via lists:batch-resolve-titles()/lists:resolve-batched-title()
 : (shared with lists:decoRes's own N+1, same shape) - one batch computed
 : up front, joined per label in the same flat FLWOR that builds
 : $inputs, no function value invoked per item.
 :
 : The "keywords" dimension has its own, separate taxonomy lookup
 : (q:tax-lookup-map()) instead of the title batch above - same shape of
 : fix, different backing data. Fixes a real, pre-existing grouping bug
 : along the way: the section-grouping step used to look up the *raw*
 : (possibly BMurl-prefixed) facet value instead of its already-stripped
 : $cleanval, so every BMurl-prefixed keyword silently grouped under an
 : empty "" section heading.
 :
 : @param $f the facet dimension name
 : @param $facets a map of distinct value -> hit count for this dimension
 : @param $facetTitle the dimension's display heading
 : @param $titleMap a per-request lookup map from lists:title-lookup-map()
 : @return the facet's <div>, or a log line instead of markup past 1000
 : distinct values (unchanged pre-existing guard)
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/3
 :)
declare function q:facetDiv($f, $facets, $facetTitle, $titleMap as map(*)) {
	q:facetDiv($f, $facets, $facetTitle, $titleMap, $q:tax)
};

(:~
 : Renders a facet using a caller-supplied taxonomy. Production callers
 : use q:facetDiv#4; this overload lets XQSuite exercise the complete
 : rendered keywords path against an isolated taxonomy fixture.
 :
 : @param $taxonomy the taxonomy document used by the keywords branch
 : @return the same facet markup as q:facetDiv#4
 :)
declare function q:facetDiv($f, $facets, $facetTitle, $titleMap as map(*), $taxonomy as node()) {
	let $facets := map:merge($facets)
	return if (map:size($facets) gt 1000) then (
		util:log("info", concat($facetTitle, " has ", map:size($facets), " facets"))
	) else
		<div class="w3-row w3-left-align">
			<button
				class="w3-button w3-block w3-left-align w3-gray"
				onclick="openAccordion('{ string($f) }-facet-list')"
				type="button"
			>{ $facetTitle }</button>
			<div class="w3-padding w3-hide" id="{ string($f) }-facet-list">
				{
					let $needsBatch := not($f = ("changeWho", "languages", "keywords"))
					let $bareIds := if ($needsBatch) then
						for $label in map:keys($facets)[starts-with(., $config:BMurl)]
						return substring-after($label, $config:BMurl)
					else (
					)
					let $batchTitles := lists:batch-resolve-titles($bareIds, $titleMap)
					let $taxByKey := if ($f = "keywords") then
						q:tax-lookup-map($taxonomy)
					else
						map {}
					let $inputs :=
						for $label in map:keys($facets)
						let $count := $facets($label)
						return <span>
							<input class="w3-check w3-margin-right" name="{ string($f) }-facet" type="checkbox" value="{ $label }" />
							{
								if ($f = "changeWho") then
									editors:editorKey(replace($label, "#", ""))
								else if ($f = "languages") then
									$q:languages//t:item[@xml:id eq $label]/text()
								else if ($f = "keywords") then
									let $cleanlabel := if (starts-with($label, $config:BMurl)) then
										substring-after($label, $config:BMurl)
									else
										$label
									return $taxByKey($cleanlabel)/t:catDesc[1]/text()
								else if (starts-with($label, $config:BMurl)) then
									lists:resolve-batched-title(substring-after($label, $config:BMurl), $titleMap, $batchTitles)
								else
									$label
							}
							<span class="w3-badge w3-margin-left">{ $count }</span>
							<br />
						</span>
					return if ($f = "keywords") then (
						for $input in $inputs
						let $val := $input/*:input/@value
						let $cleanval := if (starts-with($val, $config:BMurl)) then
							substring-after($val, $config:BMurl)
						else
							$val
						let $kk := $taxByKey($cleanval)
						let $taxonomy := string-join($kk/parent::t:category[t:desc][1]/t:desc[1]/text())
						group by $taxonomy
						order by $taxonomy
						return <div class="w3-row w3-left-align">
							<button
								class="w3-button w3-block w3-left-align w3-gray"
								onclick="openAccordion('{ string($f) }-{ replace($taxonomy, " ", "") }-facet-sublist')"
								type="button"
							>{ $taxonomy }</button>
							<div class="w3-padding w3-hide" id="{ string($f) }-{ replace($taxonomy, " ", "") }-facet-sublist">
								{
									(: dropped unused $name := exptit:printTitle(...), see BetMasWeb#3 :)
									for $i in $input
									let $sortkey := q:sortingkey($i)
									order by $sortkey
									return $i/node()
								}
							</div>
						</div>
					) else if ($f = "changeWhen") then (
						for $input in $inputs
						let $val := $input/*:input/@value
						let $taxonomy := substring-before($val, "-")
						group by $taxonomy
						order by xs:gYear($taxonomy) descending
						return <div class="w3-row w3-left-align">
							<button
								class="w3-button w3-block w3-left-align w3-gray"
								onclick="openAccordion('{ string($f) }-{ replace($taxonomy, " ", "") }-facet-sublist')"
								type="button"
							>{ $taxonomy }</button>
							<div class="w3-padding w3-hide" id="{ string($f) }-{ replace($taxonomy, " ", "") }-facet-sublist">
								{
									for $i in $input
									let $sortkey := q:sortingkey($i)
									order by $sortkey
									return $i/node()
								}
							</div>
						</div>
					) else if ($f = "titleRef") then (
						for $input in $inputs
						let $sortkey := q:sortingkey($input)
						let $first := substring($sortkey, 1, 1)
						group by $first
						order by $first
						return <div class="w3-row w3-left-align">
							<button
								class="w3-button w3-block w3-left-align w3-gray"
								onclick="openAccordion('{ string($f) }-{ $first }-facet-sublist')"
								type="button"
							>{ upper-case($first) }</button>
							<div class="w3-padding w3-hide" id="{ string($f) }-{ $first }-facet-sublist">
								{
									for $i in $input
									let $sortkey := q:sortingkey($i)
									order by $sortkey
									return $i/node()
								}
							</div>
						</div>
					) else (
						for $input in $inputs
						let $sortkey := q:sortingkey($input)
						order by $sortkey
						return $input/node()
					)
				}
			</div>
		</div>
};

(:~
 : Sort key for as/newSearch's alphabetical option lists. Atomizes $input
 : directly rather than stepping into //text() - most callers pass a node
 : (whose atomized string-value is the same descendant-text concatenation
 : //text() would join), but q:selectors' "rels" branch feeds it
 : exptit:printTitleID()'s return value directly, which is a plain
 : xs:string for a tombstoned/deleted record ("PRSxxxxx was permanently
 : deleted") - //text() on an atomic value throws XPTY0004.
 :
 : @param $input a node or atomic value to derive a sort key from
 :)
declare function q:sortingkey($input as item()*) as xs:string {
	string-join($input)
		=> replace("ʾ", "")
		=> replace("ʿ", "")
		=> replace("\s", "")
		=> translate("ƎḤḪŚṢṣḫḥǝʷāṖ", "EHHSSshhewaP")
		=> lower-case()
};

declare function q:facetName($f) {
	switch ($f)
		case "keywords" return
			"Keywords"
		case "languages" return
			"Languages"
		case "changeWho" return
			"Author of changes"
		case "changeWhen" return
			"Date of changes"
		case "script" return
			"Script"
		case "condition" return
			"Condition"
		case "form" return
			"Form"
		case "material" return
			"Material"
		case "height" return
			"Height"
		case "width" return
			"Width"
		case "depth" return
			"Depth"
		case "scribe" return
			"Scribe"
		case "donor" return
			"Donor"
		case "msItemsCount" return
			"N. of content units"
		case "msPartsCount" return
			"N. of Codicological Units"
		case "handsCount" return
			"N. of Hands"
		case "sealCount" return
			"N. of Seals"
		case "QuireCount" return
			"N. of Quires"
		case "AdditionsCount" return
			"N. of Additions"
		case "AdditionsType" return
			"Types of Addition"
		case "titleRef" return
			"Contents"
		case "titleType" return
			"Complete/Incomplete contents"
		case "ExtraCount" return
			"N. of Extras"
		case "ExtraType" return
			"Types of Extra"
		case "leafs" return
			"N. of leaves"
		case "origDateNotBefore" return
			"Date of production (not before)"
		case "origDateNotAfter" return
			"Date of production (not after)"
		case "origplace" return
			"Place of origin"
		case "repository" return
			"Repository"
		case "collection" return
			"Collection"
		case "rulingpattern" return
			"Ruling Pattern"
		case "artThemes" return
			"Art Themes (in decorations)"
		case "artkeywords" return
			"Art Keywords (in decorations)"
		case "bindingkeywords" return
			"Keywords (in binding)"
		case "rubricationkeywords" return
			"Keywords (in rubrication)"
		case "decoType" return
			"Type of Decoration"
		case "calendarType" return
			"Type of calendar used"
		case "images" return
			"Images Availability"
		case "writtenLines" return
			"Written Lines"
		case "columns" return
			"Columns"
		case "authors" return
			"Authors"
		case "textDivs" return
			"Text parts"
		case "sawsVersionOf" return
			"Versions"
		case "sex" return
			"Gender"
		case "name" return
			"Personal Name in language"
		case "group" return
			"Group"
		case "faith" return
			"Faith"
		case "sameAs" return
			"Alignment"
		case "personSameAs" return
			"Alignment"
		case "placetype" return
			"Type of place"
		case "settlement" return
			"Settlement"
		case "region" return
			"Region"
		case "country" return
			"Country"
		case "witness" return
			"Witnesses"
		case "thereistext" return
			"Text"
		case "thereistranscription" return
			"Transcription"
		case "reltype" return
			"Relation Names"
		case "bindingMaterial" return
			"Binding Material"
		case "tabot" return
			"Tābots"
		case "occupation" return
			"Occupation Type"
		case "persDateNotBefore" return
			"Date Not Before"
		case "persDateNotAfter" return
			"Date Not After"
		case "persDateWhen" return
			"Date point"
		case "eth" return
			"Ethnic group"
		case "presenceOfPunctuation" return
			"Presence of Punctuation"
		case "origPlace" return
			"Place of Origin"
		default return
			"Item type"
};

(:~
 : Helper function: create a lucene query from the user input
 :)

declare function q:create-query($query-string as xs:string?, $mode as xs:string) {
	let $query-string := if ($query-string) then
		q:sanitize-lucene-query($query-string)
	else
		""
	(: strip out full stop if in the query :)
	let $query-string := replace(normalize-space($query-string), "\.", "")
	let $query := (: this filters queries to fields so that they are not passed as xml fragment :) if (
		$mode = "none" or contains($query-string, ":")
	) then
		$query-string
	(: If the query contains any operator used in standard lucene searches or regex searches, pass it on to the query parser; :)
	else if (
		functx:contains-any-of(
			$query-string,
			("AND", "OR", "NOT", "+", "-", "!", "~", "^", ".", "?", "*", "|", "{", "[", "(", "<", "@", "#", "&amp;")
		) and
			($mode eq "any")
	) then
		let $luceneParse := q:parse-lucene($query-string)
		let $luceneXML := parse-xml($luceneParse)
		let $lucene2xml := q:lucene2xml($luceneXML/node(), $mode)
		return $lucene2xml
	(: otherwise the query is performed by selecting one of the special options (any, all, phrase, near, fuzzy, wildcard or regex) :)
	else
		let $query-string := tokenize($query-string, "\s")
		let $last-item := $query-string[last()]
		let $query-string := if ($last-item castable as xs:integer) then
			string-join(subsequence($query-string, 1, count($query-string) - 1), " ")
		else
			string-join($query-string, " ")
		let $query := <query>
			{
				if ($mode eq "any") then
					<bool>
						{
							for $term in tokenize($query-string, "\s")
							return <term occur="should">{ $term }</term>
						}
					</bool>
				else if ($mode eq "all") then
					<bool>
						{
							for $term in tokenize($query-string, "\s")
							return <term occur="must">{ $term }</term>
						}
					</bool>
				else if ($mode eq "phrase") then
					<phrase>{ $query-string }</phrase>
				else if ($mode eq "near-unordered") then
					<near
						ordered="no"
						slop="{
							if ($last-item castable as xs:integer) then
								$last-item
							else
								5
						}"
					>{ $query-string }</near>
				else if ($mode eq "near-ordered") then
					<near
						ordered="yes"
						slop="{
							if ($last-item castable as xs:integer) then
								$last-item
							else
								5
						}"
					>{ $query-string }</near>
				else if ($mode eq "fuzzy") then
					<fuzzy
						max-edits="{
							if ($last-item castable as xs:integer and number($last-item) < 3) then
								$last-item
							else
								2
						}"
					>{ $query-string }</fuzzy>
				else if ($mode eq "wildcard") then
					<wildcard>{ $query-string }</wildcard>
				else if ($mode eq "regex") then
					<regex>{ $query-string }</regex>
				else (
				)
			}
		</query>
		return $query
	return $query
};

(: This functions provides crude way to avoid the most common errors with paired expressions and apostrophes. :)
(: TODO: check order of pairs :)
declare %private function q:sanitize-lucene-query($query-string as xs:string) as xs:string {
	let $query-string := replace($query-string, "'", "''") (: escape apostrophes :)
	(: Remove colons – Lucene fields are not supported. :)
	let $query-string := translate($query-string, ":", " ")
	(: if there is an uneven number of quotation marks, delete all quotation marks. :)
	let $query-string := if (functx:number-of-matches($query-string, '"') mod 2) then
		$query-string
	else
		replace($query-string, '"', " ")
	(: if there is an uneven number of parentheses, delete all parentheses. :)
	let $query-string := if (
		(functx:number-of-matches($query-string, "\(") + functx:number-of-matches($query-string, "\)")) mod 2 eq 0
	) then
		$query-string
	else
		translate($query-string, "()", " ")
	(: if there is an uneven number of brackets, delete all brackets. :)
	let $query-string := if (
		(functx:number-of-matches($query-string, "\[") + functx:number-of-matches($query-string, "\]")) mod 2 eq 0
	) then
		$query-string
	else
		translate($query-string, "[]", " ")
	(: if there is an uneven number of braces, delete all braces. :)
	let $query-string := if (
		(functx:number-of-matches($query-string, "\{") + functx:number-of-matches($query-string, "\}")) mod 2 eq 0
	) then
		$query-string
	else
		translate($query-string, "{}", " ")
	(: if there is an uneven number of angle brackets, delete all angle brackets. :)
	let $query-string := if (
		(functx:number-of-matches($query-string, "<") + functx:number-of-matches($query-string, ">")) mod 2 eq 0
	) then
		$query-string
	else
		translate($query-string, "<>", " ")
	return $query-string
};

(: Function to translate a Lucene search string to an intermediate string mimicking the XML syntax,
with some additions for later parsing of boolean operators. The resulting intermediary XML search string will be parsed as XML with parse-xml().
Based on Ron Van den Branden, https://rvdb.wordpress.com/2010/08/04/exist-lucene-to-xml-syntax/ :)
(: TODO:
The following cases are not covered:
1)
<query><near slop="10"><first end="4">snake</first><term>fillet</term></near></query>
as opposed to
<query><near slop="10"><first end="4">fillet</first><term>snake</term></near></query>

w(..)+d, w[uiaeo]+d is not treated correctly as regex.
 :)
declare %private function q:parse-lucene($string as xs:string) {
	(: replace all symbolic booleans with lexical counterparts :)
	if (matches($string, "[^\\](\|{2}|&amp;{2}|!) ")) then
		let $rep := replace(replace(replace($string, "&amp;{2} ", "AND "), "\|{2} ", "OR "), "! ", "NOT ")
		return q:parse-lucene($rep)
	else (: replace all booleans with '<AND/>|<OR/>|<NOT/>' :) if (matches($string, "[^<](AND|OR|NOT) ")) then
		let $rep := replace($string, "(AND|OR|NOT) ", "<$1/>")
		return q:parse-lucene($rep)
	else (: replace all '+' modifiers in token-initial position with '<AND/>' :) if (
		matches($string, "(^|[^\w&quot;])\+[\w&quot;(]")
	) then
		let $rep := replace($string, "(^|[^\w&quot;])\+([\w&quot;(])", "$1<AND type=_+_/>$2")
		return q:parse-lucene($rep)
	else (: replace all '-' modifiers in token-initial position with '<NOT/>' :) if (
		matches($string, "(^|[^\w&quot;])-[\w&quot;(]")
	) then
		let $rep := replace($string, "(^|[^\w&quot;])-([\w&quot;(])", "$1<NOT type=_-_/>$2")
		return q:parse-lucene($rep)
	else (: replace parentheses with '<bool></bool>' :) (: NB: regex also uses parentheses! :) if (
		matches($string, "(^|[\W-[\\]]|>)\(.*?[^\\]\)(\^(\d+))?(<|\W|$)")
	) then
		let $rep := (: add @boost attribute when string ends in ^\d :)
		(: if (matches($string, '(^|\W|>)\(.*?\)(\^(\d+))(<|\W|$)'))
                            then replace($string, '(^|\W|>)\((.*?)\)(\^(\d+))(<|\W|$)', '$1<bool boost=_$4_>$2</bool>$5')
                            else :) replace($string, "(^|\W|>)\((.*?)\)(<|\W|$)", "$1<bool>$2</bool>$3")
		return q:parse-lucene($rep)
	else (: replace quoted phrases with '<near slop="0"></bool>' :) if (
		matches($string, "(^|\W|>)(&quot;).*?\2([~^]\d+)?(<|\W|$)")
	) then
		let $rep := (: add @boost attribute when phrase ends in ^\d :)
		(: if (matches($string, '(^|\W|>)(&quot;).*?\2([\^]\d+)?(<|\W|$)'))
                                then replace($string, '(^|\W|>)(&quot;)(.*?)\2([~^](\d+))?(<|\W|$)', '$1<near boost=_$5_>$3</near>$6')
                                (\: add @slop attribute in other cases :\)
                                else :) replace(
			$string,
			"(^|\W|>)(&quot;)(.*?)\2([~^](\d+))?(<|\W|$)",
			"$1<near slop=_$5_>$3</near>$6"
		)
		return q:parse-lucene($rep)
	else (: wrap fuzzy search strings in '<fuzzy max-edits=""></fuzzy>' :) if (
		matches($string, "[\w-[<>]]+?~[\d.]*")
	) then
		let $rep := replace($string, "([\w-[<>]]+?)~([\d.]*)", "<fuzzy max-edits=_$2_>$1</fuzzy>")
		return q:parse-lucene($rep)
	else (: wrap resulting string in '<query></query>' :)
		concat("<query>", replace(normalize-space($string), "_", '"'), "</query>")
};

(: Function to transform the intermediary structures in the search query generated through q:parse-lucene() and parse-xml()
to full-fledged boolean expressions employing XML query syntax.
Based on Ron Van den Branden, https://rvdb.wordpress.com/2010/08/04/exist-lucene-to-xml-syntax/ :)
declare %private function q:lucene2xml($node as item(), $mode as xs:string) {
	typeswitch ($node)
		case element(query) return
			element {node-name($node)} { element bool { $node/node()/q:lucene2xml(., $mode) } }
		case element(AND) return
			()
		case element(OR) return
			()
		case element(NOT) return
			()
		case element() return
			let $name := if (($node/self::phrase | $node/self::near)[not(@slop > 0)]) then
				"phrase"
			else
				node-name($node)
			return element {$name} {
				$node/@*,
				if (
					($node/following-sibling::*[1] | $node/preceding-sibling::*[1])[self::AND or
						self::OR or
						self::NOT or
						self::bool]
				) then
					attribute occur {
						if ($node/preceding-sibling::*[1][self::AND]) then
							"must"
						else if ($node/preceding-sibling::*[1][self::NOT]) then
							"not"
						else if ($node[self::bool] and $node/following-sibling::*[1][self::AND]) then
							"must"
						else if ($node/following-sibling::*[1][self::AND or self::OR or self::NOT][not(@type)]) then
							"should" (: must? :)
						else
							"should"
					}
				else (
				),
				$node/node()/q:lucene2xml(., $mode)
			}
		case text() return
			if ($node/parent::*[self::query or self::bool]) then
				for $tok at $p in tokenize($node, "\s+")[normalize-space()]
				(: Here the query switches into regex mode based on whether or not characters used in regex expressions are present in $tok. :)(: It is not possible reliably to distinguish reliably between a wildcard search and a regex search, so switching into wildcard searches is ruled out here. :)(: One could also simply dispense with 'term' and use 'regex' instead - is there a speed penalty? :)
				let $el-name := if (matches($tok, "((^|[^\\])[.?*+()\[\]\\^|{}#@&amp;<>~]|\$$)") or $mode eq "regex") then
					"regex"
				else
					"term"
				return element {$el-name} {
					attribute occur {
						(: if the term follows AND :)
						if ($p = 1 and $node/preceding-sibling::*[1][self::AND]) then
							"must"
						else (: if the term follows NOT :) if ($p = 1 and $node/preceding-sibling::*[1][self::NOT]) then
							"not"
						else (: if the term is preceded by AND :) if (
							$p = 1 and $node/following-sibling::*[1][self::AND][not(@type)]
						) then
							"must"
						(: if the term follows OR and is preceded by OR or NOT, or if it is standing on its own :)
						else
							"should"
					},
					if (matches($tok, "((^|[^\\])[.?*+()\[\]\\^|{}#@&amp;<>~]|\$$)")) then
						(: regex searches have to be lower-cased :)
						attribute boost { lower-case(replace($tok, "(.*?)(\^(\d+))(\W|$)", "$3")) }
					else (
					),
					(: regex searches have to be lower-cased :)
					lower-case(normalize-space(replace($tok, "(.*?)(\^(\d+))(\W|$)", "$1")))
				}
			else
				normalize-space($node)

		default return
			$node
};

(:~
 : Shared row for the "#fields" field-scoped search inputs - was
 : hardcoded to always show "AND" selected and never echoed a submitted
 : search string, so a reload of e.g. ?title-field=foo&title-operator-field=OR
 : silently reset both to their defaults.
 :
 : @param $value the field's submitted search string, if any
 : @param $operator the field's submitted operator ("AND"/"OR"); anything but "OR" is treated as the "AND" default
 :)
declare function q:fieldinputTemplate(
	$name as xs:string,
	$parm as xs:string,
	$value as xs:string*,
	$operator as xs:string*
) as element() {
	<div class="w3-row">
		<label class="w3-col" style="width:10%">{ $name }</label>
		<br />
		<select class="w3-select w3-col" name="{ $parm }-operator-field" style="width:10%">
			<option value="AND">
				{
					if ($operator = "OR") then (
					) else
						attribute selected { "selected" }
				}AND</option>
			<option value="OR">
				{
					if ($operator = "OR") then
						attribute selected { "selected" }
					else (
					)
				}OR</option>
		</select>
		<input
			class="w3-input w3-col "
			name="{ $parm }-field"
			placeholder="type here the text you want to search into tei:{ $parm }"
			style="width:80%"
			value="{ $value }" />
	</div>
};

declare function q:fieldInputSignature(
	$node as node(),
	$model as map(*),
	$signature-field as xs:string*,
	$signature-operator-field as xs:string*
) {
	q:fieldinputTemplate("Signature", "signature", $signature-field, $signature-operator-field)
};

declare function q:fieldInputDecoDesc(
	$node as node(),
	$model as map(*),
	$decoDesc-field as xs:string*,
	$decoDesc-operator-field as xs:string*
) {
	q:fieldinputTemplate("Decorations", "decoDesc", $decoDesc-field, $decoDesc-operator-field)
};

declare function q:fieldInputHandDesc(
	$node as node(),
	$model as map(*),
	$handDesc-field as xs:string*,
	$handDesc-operator-field as xs:string*
) {
	q:fieldinputTemplate("Palaeography", "handDesc", $handDesc-field, $handDesc-operator-field)
};

declare function q:fieldInputBinding(
	$node as node(),
	$model as map(*),
	$binding-field as xs:string*,
	$binding-operator-field as xs:string*
) {
	q:fieldinputTemplate("Binding", "binding", $binding-field, $binding-operator-field)
};

declare function q:fieldInputSupportDesc(
	$node as node(),
	$model as map(*),
	$supportDesc-field as xs:string*,
	$supportDesc-operator-field as xs:string*
) {
	q:fieldinputTemplate("Support", "supportDesc", $supportDesc-field, $supportDesc-operator-field)
};

declare function q:fieldInputMsContent(
	$node as node(),
	$model as map(*),
	$msContent-field as xs:string*,
	$msContent-operator-field as xs:string*
) {
	q:fieldinputTemplate("Contents", "msContent", $msContent-field, $msContent-operator-field)
};

declare function q:fieldInputText(
	$node as node(),
	$model as map(*),
	$text-field as xs:string*,
	$text-operator-field as xs:string*
) {
	q:fieldinputTemplate("Text / Transcription", "text", $text-field, $text-operator-field)
};

declare function q:fieldInputColophon(
	$node as node(),
	$model as map(*),
	$colophon-field as xs:string*,
	$colophon-operator-field as xs:string*
) {
	q:fieldinputTemplate(
		"Colophon (as recorded in the catalogue record)",
		"colophon",
		$colophon-field,
		$colophon-operator-field
	)
};

declare function q:fieldInputIncipit(
	$node as node(),
	$model as map(*),
	$incipit-field as xs:string*,
	$incipit-operator-field as xs:string*
) {
	q:fieldinputTemplate(
		"Incipit (as recorded in the catalogue record)",
		"incipit",
		$incipit-field,
		$incipit-operator-field
	)
};

declare function q:fieldInputExplicit(
	$node as node(),
	$model as map(*),
	$explicit-field as xs:string*,
	$explicit-operator-field as xs:string*
) {
	q:fieldinputTemplate(
		"Explicit (as recorded in the catalogue record)",
		"explicit",
		$explicit-field,
		$explicit-operator-field
	)
};

declare function q:fieldInputAdditions(
	$node as node(),
	$model as map(*),
	$additions-field as xs:string*,
	$additions-operator-field as xs:string*
) {
	q:fieldinputTemplate("Additions", "additions", $additions-field, $additions-operator-field)
};

declare function q:fieldInputTitle(
	$node as node(),
	$model as map(*),
	$title-field as xs:string*,
	$title-operator-field as xs:string*
) {
	q:fieldinputTemplate("Titles", "title", $title-field, $title-operator-field)
};

declare function q:fieldInputPlace(
	$node as node(),
	$model as map(*),
	$place-field as xs:string*,
	$place-operator-field as xs:string*
) {
	q:fieldinputTemplate("Place", "place", $place-field, $place-operator-field)
};

declare function q:fieldInputPerson(
	$node as node(),
	$model as map(*),
	$person-field as xs:string*,
	$person-operator-field as xs:string*
) {
	q:fieldinputTemplate("Person / Group", "person", $person-field, $person-operator-field)
};

declare %templates:wrap function q:charts($node as node()*, $model as map(*)) {
	if ($q:searchType = "clavis" or $q:searchType = "linkeddata") then (
	) else if (count($model("hits")) = 0) then (
	) else
		let $mss := $model("hits")[@type eq "mss"]
		return if (count($mss) = 0) then (
		) else if (count($mss) gt 300) then
			<div
				class="w3-row"
			>
                        There are are more than 300 different manuscripts to chart among the results of this search. This is a bit too much. Please, refine your query or try and use the on-demand version of this functionality.
                    </div>
		else (
			<div class="w3-row">
				{ "There are " }
				<span class="w3-tag w3-gray">{ count($mss) }</span>
				{ " manuscripts among the results of this search." }
			</div>,
			<div class="w3-container w3-margin w3-padding">
				{ try { charts:chart($mss) } catch * { util:log("info", $err:description) } }
			</div>
		)
};

declare %templates:wrap function q:compare($node as node()*, $model as map(*)) {
	if ($q:searchType = "clavis" or $q:searchType = "linkeddata") then (
	) else
		let $matchingmss := $model("hits")[@type = "mss"]
		return if (count($matchingmss) = 0) then (
			<p>There are no manuscripts among the results of this query.</p>
		) else if (count($matchingmss) gt 100) then
			<div
				class="w3-row"
			>
                    There are are more than 100 different manuscripts to compare among the results of this search. This is a bit too much. Please, refine your query or try and use the on-demand version of this functionality.
                </div>
		else (
			<p class="w3-panel w3-card-2">They are <span class="w3-tag w3-gray">
					{ count($matchingmss) }
				</span> manuscripts which can be put side by side.</p>,
			<div class="w3-bar">
				<button class="w3-bar-item w3-button" onclick="document.getElementById('mscomps').scrollBy(-200,0)">
					<i class="fas fa-arrow-left" />
				</button>
				<button class="w3-bar-item w3-button w3-right" onclick="document.getElementById('mscomps').scrollBy(200,0)">
					<i class="fas fa-arrow-right" />
				</button>
			</div>,
			<div class=" w3-container" id="mscomps" style="overflow: auto; scroll-behavior: smooth;">
				{
					for $manuscript in $matchingmss
					let $msid := string(root($manuscript)/t:TEI/@xml:id)
					let $notbefores :=
						for $nbef in root($manuscript)/t:TEI//@notBefore
						return number(substring($nbef, 1, 4))
					let $notafters :=
						for $naft in root($manuscript)/t:TEI//@notBefore
						return number(substring($naft, 1, 4))
					let $minnotBefore := min($notbefores)
					let $maxnotAfter := min($notafters)
					order by $minnotBefore
					return <div class="w3-cell">
						<div class="w3-card-2 w3-margin w3-padding" style="width:250px;word-wrap: break-word;">
							<header class="w3-red w3-padding">
								<a href="{ $config:appUrl }/{ $msid }">
									{ exptit:printTitleID($msid) }
								</a>
                                        ({ string($minnotBefore) }-{
									string($maxnotAfter)
								})</header>
							<div class="w3-container" style="max-height:60vh; overflow-y:auto">
								<ul class="nodot">
									{
										for $msitem at $p in
											root($manuscript)/t:TEI//t:msItem
											(: store in a variable the ref in the title or nothing :)
										let $title := if ($msitem/t:title[@ref]) then
											$msitem/t:title[1]/@ref
										else
											""
										let $placement := locus:placement($msitem)
										order by $p
										return <li
											style="{
												if (matches($msitem/@xml:id, "\d+\.\d+\.\d+")) then
													"text-indent: 4%;"
												else if (matches($msitem/@xml:id, "\d+\.\d+")) then
													"text-indent: 2%;"
												else (
												)
											}"
										>
											{ string($msitem/@xml:id) }
											{
												if ($msitem/t:title/@type) then (
													" (" || string($msitem/t:title[1]/@type) || ")"
												) else (
												)
											},
                                                        {
												if ($msitem/t:title[not(@ref)]/text()) then (
													normalize-space(string-join(string:tei2string($msitem/t:title/node()))), $placement
												) (: normally print the title of the referred item :) else (
													<span>
														<a class="itemtitle" data-value="{ $title }" href="{ $config:appUrl }/{ $title }">
															{
																if ($title = "") then
																	<span class="w3-tag w3-pale-red">{ "no ref in title" }</span>
																else
																	try { exptit:printTitle($title) } catch * { $title }
															}
														</a>
														{ $placement }
													</span>
												)
											}
										</li>
									}
								</ul>
								<ul class="nodot">
									{
										for $additem at $p in
											root($manuscript)/t:TEI//t:additions//t:item
											(: store in a variable the ref in the title or nothing :)
										let $title := if ($additem//t:title[@ref]) then
											for $t in $additem//t:title/@ref
											return $t
										else
											""
										let $placement := locus:placement($additem)
										order by $p
										return <li>
											{ string($additem/@xml:id) }
											{
												if ($additem/t:desc/@type) then (
													" (" || string($additem/t:desc/@type) || ")"
												) else (
												)
											},
                                                        {
												for $t in $title
												return if ($additem/t:title[not(@ref)]/text()) then (
													normalize-space(string-join(string:tei2string($additem/t:title/node()))), $placement
												) (: normally print the title of the referred item :) else (
													<span>
														<a class="itemtitle" data-value="{ $t }" href="{ $config:appUrl }/{ $t }">
															{
																if ($t = "") then
																	<span class="w3-tag w3-pale-red">{ "no ref in title" }</span>
																else
																	try { exptit:printTitle($t) } catch * { $t }
															}
														</a>
														{ $placement }
													</span>
												)
											}
										</li>
									}
								</ul>
							</div>
						</div>
					</div>
				}
			</div>
		)
};

declare %templates:wrap function q:geobrowser($node as node()*, $model as map(*)) {
	if ($q:searchType = "clavis" or $q:searchType = "linkeddata") then (
	) else
		let $worksid := $model("hits")[@type = "work"]
		return if (count($worksid) = 0) then
			<div
				class="w3-row"
			>
                There are no textual units to map among the results of this search.
            </div>
		else if (count($worksid) gt 50) then
			<div
				class="w3-row"
			>
                    There are are more than 50 textual units to map among the results of this search. This is a bit too much. Please, refine your query or try and use the on-demand version of this functionality.
                </div>
		else
			let $kmlparam :=
				for $work at $p in $worksid/@xml:id
				return "kml" || $p || "=https://betamasaheft.eu/workmap/KML/" || string($work) || "?type=repo"
			let $worktitles :=
				for $work in $worksid/@xml:id
				return <a href="{ $config:appUrl }/{ string($work) }" target="_blank">{ exptit:printTitleID($work) }, </a>
			return (
				<div class="w3-container">
					<div class="w3-container alert alert-info">You can download the KML file visualized below in the <a
							href="https://geobrowser.de.dariah.eu"
						>Dariah-DE Geobrowser</a>.</div>
					<p>Map of the witnesses of { $worktitles } at their current location.</p>
					<p
					>For each textual unit a different color of dots is given (i.e. a different KML file is loaded).
                            For each manuscript containing the selected textual units the point is placed at the current repository or at the place of origin according
                            to the selection. The default is the current repository.
                            If place of origin is selected and for the manuscript this information is not available (e.g. in cases where
                            this corresponds in fact to the current repository), the point will be made on the repository which is always available.
                            The dates given for each manuscript correspond to the most inclusive range possible from the origin dates given in the manuscript.
                            If a manuscript has a part from exactly 1550 and one dated 1789 to 1848, then the time span will be 1550 - 1848.</p>
					<iframe
						id="geobrowserMap"
						src="https://geobrowser.de.dariah.eu/embed/index.html?{ string-join($kmlparam, "&amp;") }"
						style="width: 100%; height: 1200px;" />
					<div
						class="w3-panel w3-card-2 w3-red"
					>You do not find all the information you would like to
                            have? <a
							href="https://betamasaheft.eu/Guidelines/?id=howto"
						>Help improve the data and contribute to the project editing the files!</a>
					</div>
				</div>
			)
};

declare %templates:wrap function q:voyant($node as node()*, $model as map(*)) {
	let $texts := $model("hits")[@type = "work"]
	let $ids :=
		for $hit in $texts
		return "input=https://betamasaheft.eu/works/" || string($hit/@xml:id) || ".xml"
	let $urls := string-join($ids, "&amp;")
	return <a href="{ concat("http://voyant-tools.org/?", $urls) }" target="_blank">
		<span class="w3-tooltip">Voyant
                <span
				class="w3-text"
			> limited to textual units and manuscripts </span>
		</span>
	</a>
};

declare %templates:wrap %templates:default("start", 1) %templates:default("per-page", 40) function q:results(
	$node as node()*,
	$model as map(*),
	$start as xs:integer,
	$per-page as xs:integer
) {
	(: produces a table of results. the header of the table is a row as the results.
first here is the header of the results table :)
	q:resultsTableHeader($model),
	(: here are the rows of the table :)
	for $hit at $p in subsequence($model("hits"), $start, $per-page)
	return if (($model("type") = "text") and ($model("qs") = "")) then
		q:resultswithoutmatch($hit, $p)
	else if ($model("type") = "text") then (
		q:resultswithmatch($hit, $p)
	) else if ($model("type") = "sparql") then
		q:sparqlRes($hit, $p)
	else if (
		$model("type") = "xpath" or
			$model("type") = "bmid" or
			$model("type") = "linkeddata" or
			$model("type") = "clavis" or
			$model("type") = "placeSearch" or
			$model("type") = "otherclavis"
	) then
		q:resultswithoutmatch($hit, $p)
	else (
	)
};

declare function q:resultsTableHeader($model) {
	if ($model("type") = "sparql") then (
	) (: the sparql results are passed to an XSLT which produces the header as well :) else if (
		$model("type") = "clavis" or
			$model("type") = "linkeddata" or
			$model("type") = "xpath" or
			$model("type") = "otherclavis"
	) then
		(: only return the status title and no KWIC sections :)
		<div class="w3-row w3-border-bottom w3-margin-bottom w3-gray">
			<div class="w3-third">
                    title
                </div>
			<!--   <div
                    class="w3-twothird">item-type specific options
                </div>-->
		</div>

	else
		(: results table header for results with KWIC matches :)
		<div class="w3-row w3-border-bottom w3-margin-bottom w3-gray">
			<div class="w3-third">
				<div class="w3-col" style="width:70%">
                        title
                    </div>
				<div class="w3-col" style="width:30%">
                        hits count
                    </div>
			</div>
			<div class="w3-twothird">
				<div class="w3-twothird">first three keywords in context</div>
				<!--  <div
                        class="w3-third">item-type specific options</div>-->
			</div>
		</div>
};

declare %templates:wrap function q:sparqlRes($hit, $p) {
	transform:transform($hit, "xmldb:exist:///db/apps/BetMasWeb/rdfxslt/sparqltable.xsl", ())
};

declare function q:matchescount($text) {
	let $expanded := kwic:expand($text)
	return count($expanded//exist:match)
};

(:~
 : if the smart sort function is selected then an enriched score will be used to
 : sort the results which multiplies the values or adds to them according to set rules
 :)
declare function q:enrichScore($text) {
	let $queryText := request:get-parameter("query", ())
	let $expanded := kwic:expand($text)
	let $score as xs:float := ft:score($text)
	let $tokvalues :=
		for $tokenInQuery in tokenize($queryText, "\s")
		return if ($text[contains(., $tokenInQuery)]) then
			5
		else
			0
	let $values := sum($tokvalues)
	let $matches :=
		for $m in $expanded//exist:match
		return $m
	let $countelnames := count($matches/parent::t:persName)
	let $countelplace := count($matches/parent::t:placeName)
	let $counttext := count($matches/ancestor::t:div)
	let $countelmsItem := count($matches/(ancestor::t:msItem | ancestor::t:msPart | ancestor::t:msDesc))
	(: doubles the full bill it the item type matches the most commonly used element for references to that entity. persName in person, placeName in place, etc. :)
	let $elementtypematch := if (
		(
			(($countelnames gt $countelplace) and ($countelnames gt $counttext) and ($countelnames gt $countelmsItem)) and
				string($text/ancestor-or-self::t:TEI/@type) = "pers"
		) or
			(
				(($countelmsItem gt $countelplace) and ($countelmsItem gt $counttext) and ($countelmsItem gt $countelnames)) and
					string($text/ancestor-or-self::t:TEI/@type) = "mss"
			)
	) then
		2
	else
		1
	let $scores :=
		for $match in $matches
		return if ($match/parent::t:idno) then
			$score * 5
		else if ($match/parent::t:title[parent::t:titleStmt]) then
			$score * 5
		else if ($match/parent::t:*[self::t:persName or self::t:placeName]) then
			$score * 4
		else
			$score
	(: the following two depend on the previous, so that they are incentives, and do not risk to overtake the previous measure :)
	let $relations := if ($elementtypematch = 2) then
		count($text//t:relation)
	else
		0
	let $numberofnodes := if ($relations gt 0) then (
		count($text//node()) div 100
	) else
		0
	let $occupationChange := if ($text//t:ab[node()]) then
		4
	else if ($text//t:occupation) then
		2
	else if ($text/ancestor::t:TEI//t:change[contains(., "complete")]) then
		1
	else
		0
	let $enrichedScore := $score +
		$values +
		$numberofnodes +
		$occupationChange +
		$relations +
		(sum($scores) * $elementtypematch)
	return format-number($enrichedScore, "0000")
};

(: outputs for a subsequence of results the rows of a table of results including KWIC for text and field searches :)
declare function q:resultswithmatch($text, $p) {
	let $queryText := request:get-parameter("query", ())

	let $expanded := kwic:expand($text)
	let $firstancestorwithID := ($expanded//exist:match/(ancestor::t:*[(@xml:id | @n)] | ancestor::t:text))[last()]
	let $firstancestorwithIDid := $firstancestorwithID/string(@xml:id)
	let $view := if ($firstancestorwithID[ancestor-or-self::t:text]) then
		"text"
	else
		"main"
	let $firstancestorwithIDanchor := if ($view = "main") then
		"#" || $firstancestorwithIDid
	else (
	)

	let $count := count($expanded//exist:match[not(ancestor::t:bibl)])
	let $root := root($text)
	let $item := $root/ancestor-or-self::t:TEI
	let $t := string($text/@type)
	let $id := data($root/t:TEI/@xml:id)
	let $collection := switch2:col($t)
	return <div class="w3-row w3-border-bottom w3-margin-bottom">
		<div class="w3-third">
			<div class="w3-row">
				<div class="w3-col" style="width:70%">{ q:resultitemlinks($collection, $item, $id, $root, $text) }</div>
				<div class="w3-col" style="width:30%">
					<span class="w3-badge">{ $count }</span>
                        in {
						for $match in distinct-values($expanded//exist:match[not(ancestor::t:bibl)]/parent::t:*/name())
						return (<code>{ string($match) }</code>, <br />)
					}
				</div>
			</div>
			<div class="w3-row">{ q:summary($text) }</div>
		</div>
		<div class="w3-rest">
			<div class="w3-rest">
				{
					for $match in subsequence($expanded//exist:match[not(ancestor::t:bibl)], 1, 3)
					let $matchancestorwithID := ($match/(ancestor::t:*[(@xml:id | @n)] | ancestor::t:text))[last()]
					let $matchancestorwithIDid := $matchancestorwithID/string(@xml:id)
					let $view := if ($matchancestorwithID[ancestor-or-self::t:text]) then
						"text"
					else
						"main"
					let $matchancestorwithIDanchor := if ($view = "main") then
						"#" || $matchancestorwithIDid
					else (
					)

					return let $matchref := replace(q:refname($match), ".$", "")
						let $ref := if ($view = "text" and $matchref != "") then
							"&amp;ref=" || $matchref
						else (
						)
						return <div class="w3-row w3-padding">
							<div class="w3-twothird w3-padding match">
								{ kwic:get-summary($match/parent::node(), $match, <config width="40" />) }
							</div>
							<div class="w3-third w3-padding" style="word-break: break-all;">
								<a
									href="{ $config:appUrl }/{ $collection }/{ $id }/{ $view }{ $matchancestorwithIDanchor }?hi={
										$queryText
									}{ $ref }"
								>
									{
										" in element " ||
											$match/parent::t:*/name() ||
											" within a " ||
											$matchancestorwithID/name() ||
											(
												if ($view = "text" and $matchref != "") then
													", at " || $matchref
												else if ($view = "main") then
													", with id " || $matchancestorwithIDid
												else (
												)
											)
									}
								</a>
							</div>
						</div>
				}
			</div>
			<!--         {q:resultslinkstoviews($t, $id, $collection)} -->
		</div>
	</div>
};

(: outputs for a subsequence of results the rows of a table of results without KWIC for clavis and xpath searches :)
declare function q:resultswithoutmatch($text, $p) {
	let $queryText := request:get-parameter("query", ())
	let $root := if ($q:searchType = "clavis") then
		$text("hit")
	else
		$text
	let $item := if ($q:searchType = "clavis") then
		$text("hit")
	else if ($root) then
		$root/ancestor-or-self::t:TEI
	else (
	)
	let $t := if ($q:searchType = "clavis" and $text("type") = "deleted") then
		"deleted"
	else
		$item/@type
	let $id := if ($q:searchType = "clavis" and $text("type") = "deleted") then
		"deleted"
	else
		data($item/@xml:id)
	let $collection := if ($q:searchType = "clavis" and $text("type") = "deleted") then
		"deleted"
	else
		switch2:col($t)
	return <div class="w3-row w3-border-bottom w3-margin-bottom">
		<div class="w3-row">
			<div class="w3-rest">
				<div class="w3-col" style="width:10%">
					{
						if ($q:searchType = "clavis" and $text("type") = "deleted") then
							<span class="w3-tag w3-black">DELETED</span>
						else (
						)
					}
				</div>
				<div class="w3-col links" style="width:85%">
					{
						if ($q:searchType = "clavis" and $text("type") = "deleted") then (
						) else
							q:resultitemlinks($collection, $item, $id, $root, $text)
					}
				</div>
				<div class="w3-row">{ q:summary($item) }</div>
			</div>
			<div class="w3-twothird">
				<div class="w3-container">
					{
						if ($q:searchType = "clavis" and $text("type") = "deleted") then
							<a href="{ $config:appUrl }/deleted.html">to see when {
									$text("hit")/text()
								} was deleted and why, click here for the list of deleted files</a>
						else (
						)
					(: q:resultslinkstoviews($t, $id, $collection) :)
					}
				</div>
			</div>
		</div>
	</div>
};

(: adds a summary to the result of the search
https://github.com/BetaMasaheft/Documentation/issues/1595

for persons

dates, description, names, occupation
for works

abstract, author, dates
for manuscripts

date, general title, number of leaves, number of quires

but there is already the format of the information given in the current list views to be merged with this to be generic enough.

 :)
declare function q:summary($item) {
	let $id := $item/@xml:id
	let $dates := (
		$item//t:date[not(parent::t:publicationStmt)][not(parent::t:bibl)],
		$item//t:origDate,
		$item//t:birth,
		$item//t:floruit,
		$item//t:death
	)
	return <div class="w3-container" style="max-height:200px;resize: both;overflow:auto">
		{
			switch ($item/@type)
				case "work" return
					q:summaryWork($item, $id)
				case "studies" return
					q:summaryWork($item, $id)
				case "mss" return
					q:summaryMss($item, $id)
				case "nar" return
					q:summaryWork($item, $id)
				case "auth" return
					q:summaryWork($item, $id)
				case "pers" return
					q:summaryPers($item, $id)
				case "place" return
					q:summaryPlace($item, $id)
				case "ins" return
					(q:summaryIns($item, $id), q:summaryPlace($item, $id))
				default return
					()
		}
	</div>
};

declare function q:summaryPers($item, $id) {
	<div class="w3-container">
		{
			if (starts-with($item/@xml:id, "E")) then
				"Ethnic "
			else (
			)
		}
		{
			if ($item//t:personGrp) then
				"Group"
			else (
			)
		}
		{
			if ($item//t:person/@sex = 1) then
				<i class="fas fa-mars" />
			else
				<i class="fas fa-venus" />
		}
		{
			if ($item//t:person/@sameAs) then
				<a href="{ $config:appUrl }/{ $item//t:person/@sameAs }"><span class="icon-large icon-vcard" /></a>
			else (
			)
		}
	</div>,
	<div class="w3-container">
		<h5>Names</h5>
		<ul class="nodot">
			{
				for $n in $item//t:persName[@xml:id]
				let $Nid := $n/@xml:id
				return <li>
					{ $n//text() }
					<sup>{ string($n/@xml:lang) }</sup>
					{
						if ($item//t:persName[@corresp]) then (
							let $corrsNs :=
								for $corrN in $item//t:persName[@corresp]
								let $corrNcorr := substring-after($corrN/@corresp, "#")
								return if ($corrNcorr = $Nid) then (
									$corrN//text(), <sup>{ string($corrN/@xml:lang) }</sup>
								) else (
								)
							return (
								" (",
								(
									for $c in $corrsNs
									return ($c, " ")
								),
								")"
							)
						) else (
						)
					}
				</li>
			}
		</ul>
	</div>,
	if ($item//t:floruit/@* or $item//t:birth/@* or $item//t:death/@*) then
		<div class="w3-container">
			<h5>Dates</h5>
			<ul class="nodot">
				{
					for $d in ($item//t:floruit | $item//t:birth | $item//t:death | $item//t:date[ancestor::t:person])
					return <li>{ $d/name() }: { try { viewItem:dates($d) } catch * { util:log("info", $err:description) } }</li>
				}
			</ul>
		</div>
	else (
	),
	if ($item//t:occupation) then
		<div class="w3-container">
			<h5>Occupation</h5>
			<ul class="nodot">
				{
					for $o in ($item//t:occupation)
					return <li>{ $o/text() } ({ string($o/@type) })</li>
				}
			</ul>
		</div>
	else (
	)
};

declare function q:summaryPlace($item, $id) {
	<div class="w3-container">
		{
			if ($item//t:place/@sameAs) then
				let $wd := substring-after($item//t:place/@sameAs, "wd:")
				return <a href="{ ("https://www.wikidata.org/wiki/" || $wd) }" target="_blank">{ $wd }</a>
			else (
			)
		}
		{
			if ($item//t:geo) then
				<a href="{ $config:appUrl }/{ ($id) }.json" target="_blank"><span class="glyphicon glyphicon-map-marker" /></a>
			else (
			)
		}
	</div>
};

declare function q:summaryIns($item, $id) {
	let $fullid := ("https://betamasaheft.eu/" || $id)
	let $mss := $q:col//t:repository[@ref = $fullid]
	return if (count($mss) ge 1) then
		<div class="w3-container">
                There are { count($mss) }
			<a
				href="{ $config:appUrl }/newSearch.html?searchType=text&amp;mode=any&amp;reporef={ $id }"
			> manuscripts at this repository</a>.
                <ul class="w3-ul">
				{
					for $m in $mss
					return <li>
						<a href="{ $config:appUrl }/{ string($m/ancestor::t:TEI/@xml:id) }" target="blank">
							{ exptit:printTitle($m) }
						</a>
					</li>
				}
			</ul>
		</div>
	else (
	)
};

declare function q:summaryWork($item, $id) {
	let $isVersion := $q:col//t:relation[@name = "saws:isVersionOf"][contains(@passive, $id)]
	let $anotherlang := $q:col//t:relation[@name = "saws:isVersionInAnotherLanguageOf"][contains(@passive, $id)]
	let $creator := $item//t:relation[@name = "dcterms:creator"]
	let $attributed := $item//t:relation[@name = "saws:isAttributedToAuthor"]

	return (
		if ($item//t:titleStmt/t:author or $creator or $attributed) then
			<div class="w3-container">
				<h5>Author attributions</h5>
				<ul class="nodot">
					{
						for $author in $item//t:titleStmt/t:author
						return <li>{ $author }</li>
					}
					{
						let $attributions :=
							for $r in ($creator, $attributed)
							let $rpass := $r/@passive
							return if (contains($rpass, " ")) then
								tokenize($rpass, " ")
							else
								$rpass
						for $author in distinct-values($attributions)
						let $id := replace($author, $config:BMurl, "")
						return <li>
							<a href="{ $config:appUrl }/{ $author }">
								{ try { exptit:printTitleID($id) } catch * { $author//t:titleStmt/t:title[1]/text() } }
							</a>
						</li>
					}
				</ul>
			</div>
		else (
		),
		if ($item//t:listWit/t:witness or $isVersion or $anotherlang) then
			<div class="w3-container">
				<h5>Manuscripts and versions</h5>
				<ul class="nodot">
					{
						for $witness in $item//t:listWit/t:witness
						let $corr := $witness/@corresp
						let $id := replace($corr, $config:BMurl, "")
						return <li><a href="{ $config:appUrl }/{ $corr }">{ exptit:printTitleID($id) }</a></li>
					}
				</ul>
				<ul class="nodot">
					{
						for $parallel in ($isVersion, $anotherlang)
						let $p := $parallel/@active
						let $id := replace($parallel, $config:BMurl, "")
						return <li><a href="{ $config:appUrl }/{ $p }">{ $id }</a></li>
					}
				</ul>
			</div>
		else (
		),
		if ($item//t:abstract) then
			<div class="w3-container">
				<h5>Abstract</h5>
				{ viewItem:TEI2HTML($item//t:abstract/node()[not(self::t:bibl)]) }
			</div>
		else (
		)
	)
};

declare function q:summaryMss($item, $id) {
	<div class="w3-container">
		<h5>Signatures</h5>
		{
			let $idnos :=
				for $shelfmark in $item//t:msIdentifier//t:idno
				return $shelfmark/text()
			return string-join($idnos, ", ")
		}
	</div>,
	<div class="w3-container">
		<h5>Short Description</h5>
        This { lower-case(($item//t:material/@key)[1]) || " " }
		{ lower-case(($item//t:objectDesc/@form)[1]) }
        is composed of {
			$item//t:extent/t:measure[@unit = "leaf"][not(@type = "blank")]
		} leaves.
        It has { count($item//t:msItem[not(t:msItem)]) } main content units in {
			if (count($item//t:msPart) = 0) then
				1
			else
				count($item//t:msPart)
		} codicological unit{
			if (count($item//t:msPart) gt 1) then
				"s"
			else
				""
		}.
        {
			if ($item//t:origDate or $item//t:date[@evidence eq "internal-date"]) then
				"Available dates of origin in the description: " ||
					(
						let $orig := $item//t:origDate
						let $internal := $item//t:date[@evidence eq "internal-date"]
						let $alldates := ($orig, $internal)
						let $formatdates :=
							for $d in $alldates
							return try { viewItem:dates($d) } catch * { util:log("info", $err:description) }
						return string-join($formatdates, " ")
					) ||
					". "
			else (
			)
		}
		{
			if ($item//t:handNote) then
				let $hands := count($item//t:handNote)
				return if ($hands gt 1) then
					"There are "
				else
					"There is " ||
						$hands ||
						" hand" ||
						(
							if ($hands gt 1) then
								"s"
							else (
							)
						) ||
						" described with " ||
						string-join(config:distinct-values(data($item//@script)), ", ") ||
						" script attested. "
			else (
			)
		}
        The description {
			if ($item//t:collation[descendant::t:item]) then
				" includes a collation of the quires."
			else
				" does not include a collation of the quires."
		}
	</div>
};

declare function q:dates($d) {
	if ($d/text()) then
		string-join($d//text(), " ")
	else
		let $atts :=
			for $att in $d/@*
			return ($att/name() || " " || $att/data())
		return string-join($atts, " ")
};

(: the following three functions are shared by results with and without matches :)
declare function q:statusBadge($item) {
	<span class="w3-tag">
		{
			if ($item//t:change[contains(., "complete")]) then (
				attribute style { "background-color:rgb(172, 169, 166, 0.4)" }, "complete"
			) else if ($item//t:change[contains(., "review")]) then (
				attribute style { "background-color:white" }, "reviewed"
			) else (
				attribute style { "background-color:rgb(213, 75, 10, 0.4)" }, "stub"
			)
		}
	</span>
};

declare function q:resultitemlinks($collection, $item, $id, $root, $text) {
	q:statusBadge($item),
	<span class="w3-tag w3-gray">{ $collection }</span>,
	<span class="w3-tag w3-gray" style="word-break: break-all; text-align: left;">{ $id }</span>,
	(: <span
        class="w3-tag w3-red"><a
            href="{$config:appUrl}/{('' || $id || '.xml')}"
            target="_blank">TEI</a></span>,
    <span
        class="w3-tag w3-red"><a
            href="{$config:appUrl}/{$id}.pdf"
            target="_blank">PDF</a></span>, :)
	<br />,
	<a href="{ $config:appUrl }/{ $collection }/{ $id }/main" target="_blank">
		<b>
			{
				if (starts-with($id, "corpus")) then
					$root//t:titleStmt/t:title[1]/text()
				else
					try { exptit:printTitleID($id) } catch * { console:log(($text, $id, $err:description)) }
			}
		</b>
	</a>,
	<br />,
	if ($q:searchType = "clavis" or $q:searchType = "linkeddata") then (
	) else (
		if ($text//t:facsimile/t:graphic/@url) then
			<a href="{ $config:appUrl }/{ $text//t:facsimile/t:graphic/@url }" target="_blank"><i class="far fa-image" /></a>
		else if ($text//t:msIdentifier/t:idno[@facs]) then
			<a href="{ $config:appUrl }/manuscripts/{ $id }/viewer" target="_blank"><i class="far fa-image" /></a>
		else (
		)
	),
	if ($collection = "works" and (contains($q:searchType, "clavis"))) then
		apptable:clavisIds($item)
	else if ($collection = "works" and (not(contains($q:searchType, "clavis")))) then
		apptable:clavisIds($text)
	else (
	)
};

declare function q:resultslinkstoviews($t, $id, $collection) {
	<div class="w3-third">
		{
			switch ($t)
				case "mss" return
					(
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/IndexPlaces?entity={ $id }"
							role="button"
						>places</a>,
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/IndexPersons?entity={ $id }"
							role="button"
						>persons</a>
					)
				case "pers" return
					()
				case "ins" return
					(
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/newSearch.html?searchType=text&amp;mode=any&amp;reporef={ $id }"
							role="button"
						>manuscripts</a>
					)
				case "place" return
					(
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/manuscripts/place/list?place={ $id }"
							role="button"
						>manuscripts</a>
					)
				case "nar" return
					(<a class="w3-button w3-small w3-gray" href="{ $config:appUrl }/collate" role="button">collate</a>)
				case "work" return
					(
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/compare?workid={ $id }"
							role="button"
						>compare</a>,
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/workmap?worksid={ $id }"
							role="button"
						>map of mss</a>,
						<a class="w3-button w3-small w3-gray" href="{ $config:appUrl }/collate" role="button">collate</a>,
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/IndexPlaces?entity={ $id }"
							role="button"
						>places</a>,
						<a
							class="w3-button w3-small w3-gray"
							href="{ $config:appUrl }/IndexPersons?entity={ $id }"
							role="button"
						>persons</a>
					)
				default return
					<a
						class="w3-button w3-small w3-gray"
						href="{ $config:appUrl }/authority-files/list?keyword={ $id }"
						role="button"
					>with this keyword</a>
		}
		<a
			class="w3-button w3-small w3-gray"
			href="{ $config:appUrl }/{ $collection }/{ $id }/analytic"
			role="button"
		>relations</a>
		<div class="w3-container" style="max-height:200px;resize: both;overflow:auto">
			{
				let $item := $q:col/id($id)[self::t:TEI]
				let $log := if (count($item) gt 1) then
					for $i in $item
					return util:log("INFO", base-uri($i))
				else (
				)
				return switch ($t)
					case "pers" return
						for $i in $item
						return item2:RestPersRole($i, $collection)
					case "work" return
						(<h4>List of computed witnesses</h4>, item2:witList($item))
					case "mss" return
						(<h4>List of related persons</h4>, item2:persList($item))
					default return
						()
			}
		</div>
	</div>
};

(:~
 : copied from  dts: to format and select the references
 :)
declare function q:refname($n) {
	(: has to recurs each level of ancestor of the node which
   has a valid position in the text structure :)
	let $refname := if ($n[name() = "ab"] or $n[name() = "match"]) then (
	) else
		q:rn($n)
	let $this := normalize-space($refname)
	let $ancestors :=
		for $a in $n/ancestor::t:div[@xml:id or @n or @corresp][ancestor::t:div[@type]]
		return q:rn($a)
	let $all := ($ancestors, $this)
	return string-join($all, ".")
};

(:~
 : copied and adapted from dts and called by q:refname to format
 : a single reference starting from a match
 :)
declare function q:rn($n) {
	if ($n[name() = "exist:match"]) then (
	) else if ($n/preceding-sibling::t:cb) then (
		string($n/preceding-sibling::t:pb[@n][1]/@n) || string($n/preceding-sibling::t:cb[@n][1]/@n)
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

declare function q:queryinput($node as node(), $model as map(*), $query as xs:string*) {
	<textarea
		class="w3-input w3-border diacritics"
		id="sparql"
		name="query"
		placeholder="type here..."
		style="height:100px"
		type="search"
	>{ $query }</textarea>
};

declare function q:elements($node as node(), $model as map(*)) {
	let $control := <select
		xmlns="http://www.w3.org/1999/xhtml"
		class="w3-select"
		id="element"
		multiple="multiple"
		name="element"
	>
		<option value="title">Titles</option>
		<option value="persName">Person names</option>
		<option value="placeName">Place names</option>
		<option value="ref">References</option>
		<option value="ab">Texts</option>
		<option value="l">Lines</option>
		<option value="p">Paragraphs</option>
		<option value="note">Notes</option>
		<option value="incipit">Incipits</option>
		<option value="explicit">Explicits</option>
		<option value="colophon">Colophons</option>
		<option value="q">Quotes</option>
		<option value="occupation">Occupation</option>
		<option value="roleName">Role</option>
		<option value="summary">Summaries</option>
		<option value="abstract">Abstracts</option>
		<option value="desc">Descriptions</option>
		<option value="relation">Relations</option>
		<option value="foliation">Foliation</option>
		<option value="origDate">Origin Dates</option>
		<option value="measure">Measures</option>
		<option value="floruit">Floruit</option>
	</select>
	return templates:form-control($control, $model)
};

declare function q:rangeindexlabel($nodeName) {
	$q:paramargs/rangeindex[@name = $nodeName]/@label/string()
};

declare function q:rangeindexlookup($rangeindexname) {
	(: this tries to take all, keeping the total number of keys high :)
	for $k in q:rangeindexRawKeys($rangeindexname, 10000)
	return q:sortedoptions($rangeindexname, $k?key, ($k?freq, $k?docs, $k?pos))
};

declare function q:sortedoptions($rangeindexname, $key, $count) {
	(: let $t := util:log('info', $key)
let $t2 := util:log('info', $count) :)
	let $formatoptions := q:formatOption($rangeindexname, $key, $count)
	(: let $t3 := util:log('info', $formatoptions) :)
	let $options :=
		for $option in $formatoptions
		return if (starts-with($key, $config:BMurl) and contains($key, "#")) then
			try {
				let $id := replace($key, $config:BMurl, "")
				let $subid := substring-after($key, "#")
				let $mainid := substring-before($key, "#")
				group by $MAIN := $mainid
				return <optgroup label="{ $MAIN/text() }">
					{
						for $o in $option
						let $sorting := q:sortingkey($o)
						order by $sorting
						return $o
					}
				</optgroup>
			} catch * { $err:description }
		else
			let $sorting := q:sortingkey($option)
			order by $sorting
			return $option
	return $options
};

declare function q:formatOption($rangeindexname, $key, $count) {
	let $keywordsindexes := $q:paramargs/rangeindex[@keywords = "yes"]/@name/string()
	return if ($rangeindexname = "ident") then
		<option value="{ $key }">{ $q:languages/id($key)/text() } ({ $count[2] })</option>
	else if ($rangeindexname = "changewho") then
		<option value="{ $key }">{ editors:editorKey(substring-after($key, "#")) } ({ $count[2] })</option>

	else if (starts-with($key, $config:BMurl)) then
		let $id := replace($key, $config:BMurl, "")
		let $title := ($q:lists//t:item[@xml:id = $id] | $q:lists//t:item[@corresp = $id])/text()
		let $titlesel := if ($title) then
			$title
		else
			try { exptit:printTitleID($id) } catch * { util:log("INFO", $err:description) }
		return <option value="{ $key }">{ normalize-space($titlesel) } ({ $count[2] })</option>
	else if (starts-with($key, "#")) then
		let $id := replace($key, "#", "")
		let $t := $q:lists//t:item[@xml:id = $id]
		let $title := string-join($t/text())
		return <option value="{ $key }">{ normalize-space($title) } ({ $count[2] })</option>
	else if ($rangeindexname = $keywordsindexes) then
		let $k := string($key)
		let $cat := $q:tax/id($k)[self::t:category]
		return <option value="{ $key }">
			{ $cat/t:catDesc/text() }
                                    ({ $count[2] })</option>
	else if ($rangeindexname = "sex") then
		<option value="{ $key }">
			{
				switch ($key)
					case "1" return
						"Male"
					default return
						"Female"
			} ({ $count[2] })</option>
	else
		<option value="{ $key }">{ $key } ({ $count[2] })</option>
};

(:~
 : Shared shape behind every "#includeXXX" facet guard: skips a
 : section's corpus-scanning lookup entirely when inactive, rather than
 : rendering it and hiding it via CSS - active filter or not, that
 : lookup would otherwise tax every newSearch.html request. Same
 : reasoning as app:include-facet-form (modules/app.xqm), different
 : return shape: always returns an id-carrying element, an empty
 : placeholder when inactive rather than nothing at all, since
 : loadFacetFragment() (resources/js/selectForm.js) needs a stable
 : anchor to test presence against for its own live-fetch fallback.
 :
 : @param $formfile the form fragment's path, e.g. "forms/formTabot.html"
 : @param $anchor-id the placeholder id when inactive, matching $formfile's own root id when active
 : @param $active whether this section has a real filter value to restore
 : @return $formfile's included content when $active, an empty placeholder otherwise
 :)
declare %private function q:include-facet-form(
	$node as node(),
	$model as map(*),
	$formfile as xs:string,
	$anchor-id as xs:string,
	$active as xs:boolean
) as element() {
	if ($active) then
		lib:include($node, $model, $formfile)
	else
		(:
		 : empty id-carrying placeholder - loadFacetFragment()
		 : (resources/js/selectForm.js) needs a stable anchor to test
		 : presence against and replace when live-fetching
		 :)
		<div id="{ $anchor-id }" />
};

(:~
 : True if any of $values has a real (non-blank) submitted value - the
 : shared activity check behind every q:includeXXX section guard below.
 :)
declare %private function q:any-active($values as xs:string*) as xs:boolean {
	exists($values[normalize-space(.) != ""])
};

(:~
 : Reveals "#generalRangeIndexes" when ident/termkey/changewho is submitted.
 :)
declare function q:includeGeneralRangeIndexesFilters(
	$node as node(),
	$model as map(*),
	$ident as xs:string*,
	$termkey as xs:string*,
	$changewho as xs:string*
) as element() {
	q:include-facet-form(
		$node,
		$model,
		"forms/formGeneralRangeIndexes.html",
		"generalRangeIndexes",
		q:any-active(($ident, $termkey, $changewho))
	)
};

(:~
 : Reveals "#mssRangeIndexes" when any $q:paramargs form="m" field
 : (minus "persrole", its own facet below) is submitted. Field names come
 : from $model("mssFieldValues") - see q:manuscripts-field-values - not
 : positional params, so this list has one source (paramargs.xml)
 : instead of two kept in sync by hand.
 :)
declare function q:includeMssRangeIndexesFilters($node as node(), $model as map(*)) as element() {
	let $values := $model("mssFieldValues")
	let $indexnames := $q:paramargs/rangeindex[@form = "m"]/@name/string()[not(. = "persrole")]
	return q:include-facet-form(
		$node,
		$model,
		"forms/formMssRangeIndexes.html",
		"mssRangeIndexes",
		q:any-active($indexnames!$values(.))
	)
};

(:~
 : Reveals "#mssPersRoles" - and runs its unindexed per-role corpus scan
 : (q:MssPersRoles) - when there's real evidence of a manuscripts
 : production-role search. "author" alone isn't enough: it's shared with
 : $q:works-filter-params' own "author" (q:WorkAuthors, an unrelated
 : work-authorship search), so a pure Works search submitting only
 : "author" must not trigger this scan. Requires either an unambiguous
 : role name, or "author" together with "mss" explicitly in work-types.
 :)
declare function q:includeMssPersRoles($node as node(), $model as map(*)) as element() {
	let $values := $model("mssFieldValues")
	return q:include-facet-form(
		$node,
		$model,
		"forms/formMssPersRoles.html",
		"mssPersRoles",
		q:mss-pers-roles-active($values)
	)
};

(:~
 : Reveals "#rolesLookup" when persrole is submitted.
 :)
declare function q:includeRoles($node as node(), $model as map(*), $persrole as xs:string*) as element() {
	q:include-facet-form($node, $model, "forms/formRoles.html", "rolesLookup", q:any-active($persrole))
};

(:~
 : Reveals "#worksRangeIndexes" when divtype/divsubtype/witnesstext is submitted.
 :)
declare function q:includeWorksRangeIndexesFilters(
	$node as node(),
	$model as map(*),
	$divtype as xs:string*,
	$divsubtype as xs:string*,
	$witnesstext as xs:string*
) as element() {
	q:include-facet-form(
		$node,
		$model,
		"forms/formWorksRangeIndexes.html",
		"worksRangeIndexes",
		q:any-active(($divtype, $divsubtype, $witnesstext))
	)
};

(:~
 : Reveals "#workAuthors" when author is submitted.
 :)
declare function q:includeWorkAuthors($node as node(), $model as map(*), $author as xs:string*) as element() {
	q:include-facet-form($node, $model, "forms/formWorkAuthors.html", "workAuthors", q:any-active($author))
};

(:~
 : Reveals "#personsRangeIndexes" when persontype/occtype/faithtype is submitted.
 :)
declare function q:includePersonsRangeIndexesFilters(
	$node as node(),
	$model as map(*),
	$persontype as xs:string*,
	$occtype as xs:string*,
	$faithtype as xs:string*
) as element() {
	q:include-facet-form(
		$node,
		$model,
		"forms/formPersonsRangeIndexes.html",
		"personsRangeIndexes",
		q:any-active(($persontype, $occtype, $faithtype))
	)
};

(:~
 : Reveals "#placesRangeIndexes" when regiontext/settlementtext/countrytext/placetype is submitted.
 :)
declare function q:includePlacesRangeIndexesFilters(
	$node as node(),
	$model as map(*),
	$regiontext as xs:string*,
	$settlementtext as xs:string*,
	$countrytext as xs:string*,
	$placetype as xs:string*
) as element() {
	q:include-facet-form(
		$node,
		$model,
		"forms/formPlacesRangeIndexes.html",
		"placesRangeIndexes",
		q:any-active(($regiontext, $settlementtext, $countrytext, $placetype))
	)
};

(:~
 : Reveals "#tabotLookup" when tabot is submitted.
 :)
declare function q:includeTabot($node as node(), $model as map(*), $tabot as xs:string*) as element() {
	q:include-facet-form($node, $model, "forms/formTabot.html", "tabotLookup", q:any-active($tabot))
};

declare function q:generalRangeIndexesFilters($node as node(), $model as map(*)) {
	let $indexnames := $q:paramargs/rangeindex[@form = "g"]/@name/string()
	return q:datalist($indexnames)
};

declare function q:MssRangeIndexesFilters($node as node(), $model as map(*)) {
	let $indexnames := $q:paramargs/rangeindex[@form = "m"]/@name/string()[not(. = "persrole")]
	(: ('TEIrepo', 'TEIscript', 'TEIsupport', 'materialkey', 'TEIdecoMat', 'custEventsubtype') :)
	return q:datalist($indexnames)
};

declare function q:MssPersRoles($node as node(), $model as map(*)) {
	let $roles := q:rangeindexRawKeys("persrole", 1000)?key
	for $role in $roles
	let $elements := $q:col//t:persName[@role eq $role][not(@ref eq "PRS00000")][not(@ref eq "PRS0000")]
	let $keywords := distinct-values($elements/@ref)
	let $label := switch ($role)
		case "translator" return
			"Translators"
		case "sponsor" return
			"Sponsors"
		case "scribe" return
			"Scribes"
		case "presentCustodian" return
			"Present Custodians"
		case "patron" return
			"Patrons"
		case "owner" return
			"Owners"
		case "other" return
			"Persons with another, unspecified, role"
		case "mainCollector" return
			"Main Collectors"
		case "illustrator" return
			"Illustrators"
		case "bequeather" return
			"Bequeathers"
		case "author" return
			"Authors"
		case "donor" return
			"Donors"
		default return
			$role
	return <div class="w3-container">
		<label for="{ $role }">{ $label }<span class="w3-badge">{ count($keywords) }</span></label>
		<input class="w3-input w3-border" id="{ $role }" list="{ $role }-list" name="{ $role }" />
		<datalist id="{ $role }-list" style="width:100%">{ q:selectors($role, $keywords, "rels") }</datalist>
	</div>
};

declare function q:WorksRangeIndexesFilters($node as node(), $model as map(*)) {
	let $indexnames := $q:paramargs/rangeindex[@form = "w"]/@name/string()
	return q:datalist($indexnames)
};

declare function q:WorkAuthors($node as node(), $model as map(*)) {
	let $attributions :=
		for $rel in
			($q:col//t:relation[@name eq "saws:isAttributedToAuthor"], $q:col//t:relation[@name eq "dcterms:creator"])
		let $r := $rel/@passive
		return if (contains($r, " ")) then
			tokenize($r, " ")
		else
			$r
	let $keywords := distinct-values($attributions)
	return q:formcontrol("author", $keywords, "false", "rels")
};

declare function q:PersonsRangeIndexesFilters($node as node(), $model as map(*)) {
	let $indexnames := $q:paramargs/rangeindex[@form = "pr"]/@name/string()
	(: ('TEIpersOcc', 'occupationtext', 'faithtext', 'faithtype', 'persrole') :) return q:datalist($indexnames)
};

declare function q:PlacesRangeIndexesFilters($node as node(), $model as map(*)) {
	let $indexnames := $q:paramargs/rangeindex[@form = "pl"]/@name/string()
	(: ('TEIplName', 'placetype') :) return q:datalist($indexnames)
};

declare function q:tabot($node as node(), $model as map(*)) {
	let $tabots := $q:col//t:ab[@type eq "tabot"]
	let $personTabot := distinct-values($tabots//t:persName/@ref)
	let $thingsTabot := distinct-values($tabots//t:ref/@corresp)
	let $alltabots := ($personTabot, $thingsTabot)
	return q:formcontrol("tabot", $alltabots, "false", "rels")
};

declare function q:target-ins($node as node(), $model as map(*)) {
	q:datalist("repositorytext")
};

declare function q:roles($node as node(), $model as map(*)) {
	q:datalist("persrole")
};

declare function q:contents($node as node(), $model as map(*)) {
	let $indexes := ("titletext", "itemtype")
	return q:datalist($indexes)
};

declare function q:datalist($indexnames) {
	let $indexesSelection := $q:TEIrangeFields[. = $indexnames]
	for $rangeindexname in $indexesSelection
	let $label := q:rangeindexlabel($rangeindexname)
	let $nodeName := $rangeindexname
	let $lookup := q:rangeindexlookup(string($rangeindexname))
	return <div class="w3-container">
		<label for="{ $nodeName }">{ $label }<span class="w3-badge">{ count($lookup) }</span></label>
		<input class="w3-input w3-border" id="{ $nodeName }" list="{ $nodeName }-list" name="{ $nodeName }" />
		<datalist id="{ $nodeName }-list" style="width:100%">
			{
				for $option in $lookup
				return $option
			}
		</datalist>
	</div>
};

(:~
 : builds the form control according to the data specification and is called by all
 : the functions building the search form. these are in turn called by a html div called by a javascript function.
 : retold from user perspective the initial form in as.html uses the controller template model with the template search.html, which calls
 : a javascirpt filters.js which on click loads with AJAX the selected form*.html file.
 : Each of these contains a call to a function app:NAMEofTHEform which will call app:formcontrol which will call app:selectors
 :)
declare function q:formcontrol($nodeName as xs:string, $path, $group, $type) {
	if ($group = "true") then (
		let $values :=
			for $i in $path
			return if (contains($i, " ")) then
				tokenize($i, " ")
			else if ($i = " " or $i = "") then (
			) else
				functx:trim(normalize-space($i))
		let $nodes := distinct-values($values)
		return <div class="w3-container">
			<label for="{ $nodeName }">
				{
					if ($nodeName = "tabot") then
						"Tābots"
					else (
						$nodeName || "s"
					)
				}
				<span class="w3-badge">{ count($nodes[. != ""][. != " "]) }</span>
			</label>
			{ q:selectors($nodeName, $nodes, $type) }
		</div>
	) else (
		let $nodes :=
			for $node in $path
			return $node
		return <div class="w3-container">
			<label for="{ $nodeName }">{ $nodeName }s <span class="w3-badge">{ count($path) }</span></label>
			{ q:selectors($nodeName, $nodes, $type) }
		</div>
	)
};

(:~
 : determins what the selectors for various form controls will look like, is called by app:formcontrol()
 :)
declare function q:selectors($nodeName, $nodes, $type) {
	<select class="w3-select w3-border" id="{ $nodeName }" multiple="multiple" name="{ $nodeName }">
		{
			if ($type = "keywords") then (
				for $group in $nodes/t:category[t:desc]
				let $label := $group/t:desc/text()

				return for $n in $group//t:catDesc
					let $id := $n/text()
					let $title := exptit:printTitle($id)
					return <option value="{ $id }">{ $title[1] }</option>
			) else if ($type = "name") then (
				for $n in $nodes[. != ""][. != " "]
				let $id := string($n/@xml:id)
				let $title := exptit:printTitle($id)
				let $sortkey := q:sortingkey($title)
				order by $sortkey
				return <option value="{ $id }">{ $title }</option>
			) else if ($type = "rels") then (
				for $n in $nodes[. != ""][. != " "]
				(: let $t := util:log('info', $n) :)(:
				 : the data carries the canonical prefix ($config:BMurl),
				 : not the host this instance is served from
				 :)
				let $id := if (starts-with($n, $config:BMurl)) then
					substring-after($n, $config:BMurl)
				else if ($config:appUrl != "" and starts-with($n, $config:appUrl)) then
					substring-after($n, ($config:appUrl || "/"))
				else
					$n
				(: let $t := util:log('info', $id) :)
				let $title := exptit:printTitleID($id)
				(: let $t := util:log('info', $title) :)
				let $sortkey := q:sortingkey($title[1])
				order by $sortkey
				return <option value="{ $n }">{ $title }</option>
			) else if ($type = "hierels") then (
				for $n in $nodes[. != ""][. != " "][not(starts-with(., "#"))]
				let $cleanid := if (contains($n, "#")) then (
					substring-before($n, "#")
				) else
					$n
				group by $work := $cleanid
				let $record := $q:col/id($work)
				let $titlework := exptit:printTitle($record)
				let $sortkey := q:sortingkey($titlework)
				order by $sortkey
					(: try{
                                        if ($exptit:col/id($work))
                                        then exptit:printTitle($exptit:col/id($work))
                                        else $work}
(\:                                        this has to stay because optgroup requires label and this cannot be computed from the javascript as in other places:\)
                                    catch* {
                                        ('while trying to create a list for the filter ' ||$nodeName || ' I got '|| $err:code ||': '||$err:description || ' about ' || $work),
                                         $work} :)
				return if (count($n) = 1) then
					<option value="{ $work }">{ $titlework }</option>
				else (
					<optgroup label="{ $titlework }">
						{
							for $subid in $n
							return <option value="{ $subid }">
								{
									if (contains($subid, "#")) then
										substring-after($subid, "#")
									else
										"all"
								}
							</option>
						}
					</optgroup>
				)
			) else if ($type = "institutions") then (
				let $institutions := $q:col-in//t:TEI/@xml:id
				for $institutionId in $nodes[. eq $institutions]
				return <option value="{ $institutionId }">{ exptit:printTitleID($institutionId) }</option>
			) else if ($type = "sex") then (
				for $n in $nodes[. != ""][. != " "]
				let $key := replace(functx:trim($n), "_", " ")
				order by $n
				return <option value="{ string($key) }">
					{
						switch ($key)
							case "1" return
								"Male"
							default return
								"Female"
					}
				</option>
			) else (
				(: type is values :)
				for $n in $nodes[. != ""][. != " "]
				let $thiskey := replace(functx:trim($n), "_", " ")
				let $title := if (
					$nodeName = "keyword" or $nodeName = "placetype" or $nodeName = "country" or $nodeName = "settlement"
				) then
					exptit:printTitleID($thiskey)
				else if ($nodeName = "language") then
					$q:languages//t:item[@xml:id eq $thiskey]/text()
				else
					$thiskey
				order by $n
				return <option value="{ $thiskey }">
					{
						if ($thiskey = "Printedbook") then
							"Printed Book"
						else
							$title
					}
				</option>
			)
		}
	</select>
};
