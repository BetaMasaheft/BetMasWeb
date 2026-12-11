xquery version "3.1";

(: refactoring of the former XSLT library into an Xquery module with typeswitch :)
module namespace viewItem = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/viewItem";

declare namespace t = "http://www.tei-c.org/ns/1.0";
declare namespace s = "http://www.w3.org/2005/xpath-functions";
declare namespace b = "betmas.biblio";
declare namespace d = "betmas.domlib";
declare namespace dts = "https://w3id.org/dts/api#";
declare namespace number = "roman.numerals.funct";
declare namespace output = "http://www.w3.org/2010/xslt-xquery-serialization";

import module namespace config = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/config" at "xmldb:exist:///db/apps/BetMasWeb/modules/config.xqm";
import module namespace exptit = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/exptit" at "xmldb:exist:///db/apps/BetMasWeb/modules/exptit.xqm";
import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";
import module namespace switch2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/switch2" at "xmldb:exist:///db/apps/BetMasWeb/modules/switch2.xqm";
import module namespace item2 = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/item2" at "xmldb:exist:///db/apps/BetMasWeb/modules/item.xqm";
import module namespace iiifut = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/iiif-util" at "xmldb:exist:///db/apps/BetMasWeb/modules/iiif-util.xqm";
import module namespace http = "http://expath.org/ns/http-client";
import module namespace functx = "http://www.functx.com";
import module namespace zc = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/zc" at "xmldb:exist:///db/apps/BetMasWeb/modules/zoteroCache.xqm";
import module namespace templates = "http://exist-db.org/xquery/html-templating";

declare option output:method "html5";
declare option output:indent "yes";
declare option output:encoding "utf-8";

(: to preserve white spaces in mixed content the option in conf.xml preserve-white-space needs to be set to yes! :)

declare variable $viewItem:coll := collection("/db/apps/expanded");

declare variable $viewItem:catalog-backend := catalog:backend("view-item");

declare variable $viewItem:bibl-backend := catalog:backend("bibl");

declare variable $viewItem:prefixDef := doc("/db/apps/lists/listPrefixDef.xml");

declare variable $viewItem:domlib := doc("/db/apps/lists/domlib.xml");

declare variable $viewItem:editors := doc("/db/apps/lists/editors.xml")//t:list;

declare variable $viewItem:lang := doc("/db/apps/lists/languages.xml")//t:list;

(:~
 : Expand-derived catalogue blocks marked @subtype='computed' are for indexing only.
 :)
declare %private function viewItem:is-computed-catalogue($node as element()) as xs:boolean {
	exists($node[@subtype = "computed"])
};

declare %private function viewItem:catalogue-dimensions($node as element()) as element(t:dimensions)* {
	$node/t:dimensions[not(@xml:lang)][not(viewItem:is-computed-catalogue(.))]
};

(:~
 : templates:apply lookup function for this module, referenced by name
 : (viewItem:lookup#2) at each of this module's templates:apply call
 : sites instead of each writing its own copy - see
 : config:template-lookup-resolve for why the function-lookup() probe
 : still has to be written locally per module rather than shared in
 : config.xqm too.
 :)
declare function viewItem:lookup($functionName as xs:string, $arity as xs:integer) as function(*)? {
	config:template-lookup-resolve(
		"viewItem.xqm",
		$functionName,
		$arity,
		try { function-lookup(xs:QName($functionName), $arity) } catch * { () }
	)
};

declare %private function viewItem:imagesID($locus, $callorid, $att, $ancID) {
	let $id := concat("images", replace(normalize-space(string-join($att)), " ", "_"), $ancID)
	return if ($callorid = "call") then
		concat("document.getElementById(&#34;", $id, "&#34;).style.display=&#34;block&#34;")
	else
		$id
};

declare %private function viewItem:parseRef($FromToTarget) {
	let $regex := "(\d+)([r|v])?([A-Za-z]+)?(\d+)?"
	let $analyse := analyze-string($FromToTarget, $regex)
	return (
		for $s in $analyse//s:non-match
		return $s,
		for $s in $analyse//s:match
		return (
			$s/s:group[@nr = "1"]/text(),
			$s/s:group[@nr = "2"]/text(),
			$s/s:group[@nr = "3"]/text(),
			if ($s/s:group[@nr = "4"]) then
				concat(" l.", $s/s:group[@nr = "4"]/text())
			else (
			)
		)
	)
};

declare %private function viewItem:breakdownRef($FromToTarget) {
	let $regex := "(\d+)([r|v])?([A-Za-z]+)?(\d+)?"
	let $analyse := analyze-string($FromToTarget, $regex)
	return (
		for $s in $analyse//s:non-match
		return $s,
		for $s in $analyse//s:match
		return <ref>
			<folio>{ $s/s:group[@nr = "1"]/text() }</folio>
			{
				if ($s/s:group[@nr = "2"]) then
					<side>{ $s/s:group[@nr = "2"]/text() }</side>
				else (
				)
			}
			{
				if ($s/s:group[@nr = "3"]) then
					<col>{ $s/s:group[@nr = "3"]/text() }</col>
				else (
				)
			}
			{
				if ($s/s:group[@nr = "4"]) then
					<line>{ $s/s:group[@nr = "4"]/text() }</line>
				else (
				)
			}
		</ref>
	)
};

declare %private function viewItem:mainID($node) {
	string($node/ancestor::t:TEI/@xml:id)
};

declare %private function viewItem:locus($this) {
	let $tei := $this/ancestor::t:TEI
	return if ((count($this/ancestor::t:msItem) gt 2) and (count($tei//t:msItem) gt 100)) then
		"f." ||
			string($this/@from) ||
			(
				if ($this/@to) then
					concat("-", string($this/@to))
				else (
				)
			) ||
			substring-after($this/@target, "#")
	else
		let $parent := $this/parent::t:*
		let $mainID := viewItem:mainID($this)
		let $anc := ($this/ancestor::t:*[@xml:id])[1]
		let $ancID := replace($anc/@xml:id, "\.", "_")
		let $prevTextNode := $this/preceding-sibling::text()
		let $clean := replace(string-join($prevTextNode), "\s", "")
		let $lowerPrefix := matches($clean, "[^\.]$") or
			matches($clean, " ca.") or
			matches($clean, " e.g.") or
			matches($clean, " cp.") or
			matches($clean, " esp.")
		let $isInNote := exists($this/ancestor::t:note[parent::t:msItem])

		let $unit := string(($tei/t:teiHeader//t:extent/t:measure[@type != "blank"]/@unit)[1])
		(: do not generate links in note :)
		let $hasTranskribus := if ($isInNote) then
			false()
		else
			(: Quantified form on purpose: as a predicate the optimizer rewrote this into a
			   collection-wide range lookup, run once per locus element. :)
			some $d in $tei/t:text/t:div satisfies contains($d/@xml:id, "ranskribus")
		let $hasEdition := if ($isInNote) then
			false()
		else
			some $d in $tei/t:text/t:div satisfies ($d/@type = "edition" and exists($d/descendant::t:ab[descendant::text()]))
		let $plural := contains(string($this/@target), " ") or $this/@to
		let $base := if ($unit = "page") then (
			if ($plural) then
				"pp."
			else
				"p."
		) else (
			if ($plural) then
				"ff."
			else
				"f."
		)
		let $prefix := if ($lowerPrefix) then
			concat($base, " ")
		else
			concat(upper-case(substring($base, 1, 1)), substring($base, 2), " ")
		let $targetSeq := viewItem:makeSequence($this/@target)
		return if ($isInNote) then (
			$prefix,
			if ($this/@target) then
				string-join(
					for $t in $targetSeq
					return substring-after($t, "#"),
					", "
				)
			else if ($this/@from and $this/@to) then
				concat($this/@from, "–", $this/@to)
			else if ($this/@from) then
				string($this/@from)
			else
				string($this)
		) else
			let $excerpt := $parent[self::t:ab][not(@type = ("CruxAnsata", "ChiRho", "coronis", "ruling", "pricking"))]

			return (
				if ($excerpt) then
					"(Excerpt from "
				else (
				),
				if ($this[not(text())]) then
					if (contains(string($this/@target), " ")) then
						let $targets :=
							for $t at $p in $targetSeq
							return (
								<a href="{ viewItem:entityHref($t) }">
									{ viewItem:choosefacsorlb(($this, $t), $ancID) }
									{ viewItem:parseRef(concat(substring-after($t, "#"), " ")) }
								</a>,
								if ($p = count($targetSeq)) then (
								) else
									", "
							)
						return ($prefix, $targets)
					else if ($this/@target) then (
						$prefix,
						<a href="{ viewItem:entityHref($this/@target) }">
							{ viewItem:choosefacsorlb($this, $ancID) }
							{ viewItem:parseRef(concat(substring-after($this/@target, "#"), " ")) }
						</a>
					) else (
						$prefix,
						<a href="#{ $this/@from }">{ viewItem:choosefacsorlb($this, $ancID) }{ viewItem:parseRef($this/@from) }</a>,
						"–",
						<a href="#{ $this/@to }">
							{ viewItem:choosefacsorlb(($this, string($this/@to)), $ancID) }
							{ viewItem:parseRef($this/@to) }
						</a>
					)
				else (
					if ($this/@target) then
						<a href="{ viewItem:entityHref($this/@target) }">
							{ viewItem:choosefacsorlb($this, $ancID) }
							{ $this/text() }
						</a>
					else
						<a href="#{ $this/@from }">{ viewItem:choosefacsorlb($this, $ancID) }{ $this/text() }</a>
				),
				if ($this/@cert = "low") then
					" (?)"
				else (
				),
				(: and not($text = 'only')"  ????? :)
				if ($this/@facs) then
					try { viewItem:matchingFacs($this) } catch * { util:log("info", $err:description) }
				else if ($hasTranskribus) then
					(: 'matches lb' :)
					viewItem:matchinglb($this)
				else (
				),
				if ($hasEdition) then
					let $to := if ($this/@to) then (
						"-" || string($this/@to)
					) else (
					)
					let $refs := (
						concat(string($this/@from), $to),
						for $t in $targetSeq
						return substring-after($t, "#")
					)
					for $r in $refs[not(. = "")]
					return <a class="locusReference" href="{ $config:appUrl }/{ $mainID }.{ $r }" target="_blank">
						<i aria-hidden="true" class="far fa-file-lines" />
					</a>
				else (
				),
				if ($excerpt) then (
					")", <br />
				) else (
				),
				" "
			)
};

declare %private function viewItem:gallery($item) {
	let $descs := $item//t:place//t:desc[@facs]
	let $mid := viewItem:mainID($descs)[1]
	return for $desc in $descs
		let $facs := $desc/@facs
		let $n := $desc/@n
		let $modalid := viewItem:imagesID($desc, "id", $facs, $mid)
		return <div>
			<button
				aria-label="View images for { exptit:printTitle($mid) }"
				class="w3-button w3-red"
				onclick="document.getElementById('{ $modalid }').style.display='block'"
				style="vertical-align: top;width:160px;height:32;"
			>Images</button>
			<div class="w3-modal" id="{ $modalid }">
				<!-- Modal content-->
				<div class="w3-modal-content">
					<header class="w3-container">
						<h4>Images for { exptit:printTitle($mid) }</h4>
						<button
							class="w3-button w3-gray w3-display-topright"
							onclick="document.getElementById('{ $modalid }').style.display='none'"
						>Close</button>
					</header>
					<div class="w3-container">
						{
							let $manifest := if (starts-with($facs, "http")) then
								$facs
							else
								concat($config:appUrl, "/api/iiif/", $mid, "/manifest")
							let $openseadragonjsid := "openseadragon" || replace($facs, " ", "_") || $mid
							let $tileSources := string-join(
								for $i in 1 to xs:integer($n)
								let $img := concat($config:appUrl, "/iiif/", $facs, format-number($i, "000"), ".tif/info.json")
								return '"' || $img || '"',
								","
							)
							let $openseadragonjs := "OpenSeadragon({" ||
								'id: "' ||
								$openseadragonjsid ||
								'",' ||
								'prefixUrl: "../resources/js/external/openseadragon/images/",' ||
								"preserveViewport: true," ||
								"visibilityRatio: 1," ||
								"minZoomLevel: 1," ||
								"defaultZoomLevel: 1," ||
								"sequenceMode: true," ||
								"tileSources: [" ||
								$tileSources ||
								"]" ||
								"});"
							return (
								<p class="w3-panel w3-red">
									<a href="{ $manifest }" target="_blank">
										<img src="{ config:appBase() }/resources/images/iiif.png" width="20px" />
									</a>
								</p>,
								<div id="{ $openseadragonjsid }" />,
								<script type="text/javascript">{ $openseadragonjs }</script>
							)
						}
					</div>
				</div>
			</div>
		</div>
};

declare function viewItem:matchingFacs($locus) {
	let $anc := ($locus/ancestor::t:*[@xml:id or @id][1])
	let $ancID := replace(
		if ($anc/@xml:id) then
			$anc/@xml:id
		else
			$anc/@id,
		"\.",
		"_"
	)
	let $mainID := viewItem:mainID($locus)
	let $modalid := viewItem:imagesID($locus, "id", $locus/@facs, $mainID)
	let $idandanchor := $mainID || "#" || $ancID
	return <div class="w3-modal" id="{ $modalid }">
		<div class="w3-modal-content">
			<header class="w3-container">
				<h4>Images relevant for { exptit:printTitle($idandanchor) }, from {
						string($locus/ancestor::t:TEI//t:msIdentifier/t:idno/@facs)
					}
				</h4>
				<div>
					{
						if ($locus/@target) then (
							"You are viewing a sequence of images including ", $locus/text()
						) else (
							"You are viewing a sequence of images from f.", string($locus/@from), "to f. ", string($locus/@to)
						)
					}
				</div>
				<button
					class="w3-button w3-gray w3-display-topright"
					onclick="document.getElementById('{ $modalid }').style.display='none'"
				>Close</button>
			</header>
			<div class="w3-container">
				{
					let $MainFacs := string($locus/ancestor::t:TEI//t:msIdentifier/t:idno/@facs)
					let $mid := string(
						if ($locus/parent::t:witness) then
							$locus/parent::t:witness/@corresp
						else
							$mainID
					)
					let $manifest := if (starts-with($MainFacs, "http")) then
						$MainFacs
					else
						"https://betamasaheft.eu/api/iiif/" || $mid || "/manifest"

					let $fc := if (contains($locus/@facs, " ")) then
						substring-before($locus/@facs, " ")
					else
						$locus/@facs
					let $rawPage := replace($fc, "[a-z\s]", "")
					let $fcc := if (empty($rawPage) or normalize-space($rawPage) eq "") then
						"1"
					else if (string-length(translate($rawPage, "0123456789", "")) eq 0) then
						format-number(xs:integer($rawPage), "###")
					else
						string($rawPage)
					let $calculatedCanvas := try {
						iiifut:calculate-canvas($MainFacs, $fcc, $mid, "https://betamasaheft.eu")
					} catch * { <error>{ $err:description }</error> }
					let $firstCanv := if (string-length($calculatedCanvas) gt 0) then
						"?FirstCanv=" || encode-for-uri($calculatedCanvas)
					else (
					)

					let $mirador := "https://betamasaheft.eu/manuscripts/" || $mid || "/viewer" || $firstCanv

					(: Passing downstream functions as higher-order arguments to maintain scope parameters :)
					let $tilesources := iiifut:tile-sources($MainFacs, $locus, viewItem:locusrv#1, viewItem:makeSequence#1)

					let $openseadragonjsid := "openseadragon" || replace($locus/@facs, " ", "_") || $mainID
					let $openseadragonjs := 'OpenSeadragon({
                           id: "openseadragon' ||
						$openseadragonjsid ||
						'",
                           prefixUrl: "../resources/js/external/openseadragon/images/",
                           preserveViewport: true,
                           visibilityRatio:    1,
                           minZoomLevel:       1,
                           defaultZoomLevel:   1,' ||
						(
							if (($locus/@from and $locus/@to) or $locus/@target[contains(., " ")]) then
								" sequenceMode: true, "
							else (
							)
						) ||
						"tileSources:   [" ||
						$tilesources ||
						" ]
                        });"
					return (
						<p class="w3-panel w3-red">
							<a href="{ $manifest }" target="_blank">
								<img src="{ config:appBase() }/resources/images/iiif.png" width="20px" />
							</a>
							<a href="{ $mirador }" target="_blank">Open with Mirador Viewer</a>
						</p>,
						<div id="{ $openseadragonjsid }" />,
						<script type="text/javascript">{ $openseadragonjs }</script>
					)
				}
			</div>
		</div>
	</div>
};

declare %private function viewItem:matchinglb($locus) {
	let $mainID := viewItem:mainID($locus)
	let $modalid := viewItem:imagesID($locus, "id", $locus/@*, $mainID)
	let $iiifbase := $config:appUrl || "iiif/"
	let $values := ($locus/string(@from), $locus/string(@to), tokenize($locus/@target, "#"))
	let $ranges :=
		for $v in $values[string-length() ge 1]
		let $FromToTarget := replace($v, "\s", "")
		return <val><pos>{ $locus/position() }</pos>{ viewItem:breakdownRef($FromToTarget) }</val>
	return <div class="w3-modal" id="{ $modalid }">
		<!-- Modal content-->
		<div class="w3-modal-content">
			<header class="w3-container">
				<h4>Images relevant for { string-join($values[string-length() ge 1], ", ") }</h4>
				<button
					class="w3-button w3-gray w3-display-topright"
					onclick="document.getElementById('{ $modalid }').style.display='none'"
				>Close</button>
				<p>Click on the image to see the relevant page in Mirador viewer.</p>
			</header>
			<div class="w3-container">
				{
					let $file := $locus/ancestor::t:TEI
					let $location := tokenize($file//t:msIdentifier/t:idno/@facs/string(), "/")
					for $range in $ranges/*:val
					let $nextpos := (xs:integer($range/*:pos) + 1)
					let $prevpos := (xs:integer($range/*:pos) - 1)
					let $next := $ranges//*:val[*:pos = $nextpos]
					let $prev := $ranges//*:val[*:pos = $prevpos]
					let $f := $ranges//*:folio
					let $s := $ranges//*:side
					let $c := $ranges//*:col
					let $l := $ranges//*:line
					let $fs := ($f || $s)
					let $nf := $next//*:folio
					let $ns := $next//*:side
					let $nc := $next//*:col
					let $nl := $next//*:line
					let $nfs := ($nf || $ns)
					let $pf := $prev//*:folio
					let $ps := $prev//*:side
					let $pc := $prev//*:col
					let $pl := $prev//*:line
					let $pfs := ($pf || $ps)
					return if (($f = $pf) and ($s = $ps)) then (
					) else
						let $url := if (
							$l and
								$file//t:lb[@n = $l/text()][starts-with(@facs, "#facs_")][preceding-sibling::t:cb[1][@n =
									$c]][preceding-sibling::t:pb[1][@n = $fs]]
						) then
							let $matchingPageBreak := $file//t:lb[@n = $l/text()][starts-with(
								@facs,
								"#facs_"
							)][preceding-sibling::t:cb[1][@n = $c]][preceding-sibling::t:pb[1][@n = $fs]]
							let $nextMatchingPageBreak := $file//t:lb[@n = $nl/text()][starts-with(
								@facs,
								"#facs_"
							)][preceding-sibling::t:cb[1][@n = $nc]][preceding-sibling::t:pb[1][@n = $nfs]]
							let $matchingLine := $file//t:zone[@rendition = "Line"][@xml:id =
								substring-after($matchingPageBreak/@facs, "#")]
							let $m := substring-after($nextMatchingPageBreak/@facs, "#")
							let $nextMatchingLine := if ($f = $nf and ($c = $nc or $s = $ns)) then
								$file//t:zone[@rendition = "Line"][@xml:id = $m]
							else (
							)
							let $locationclean := string-join($location[position() lt last()], "/")
							let $filename := string($matchingLine/ancestor-or-self::t:surface[1]/t:graphic/@url)
							let $regionX := string($matchingLine/@ulx)
							let $regionY := string($matchingLine/@uly)
							let $regionW := (
								if ($nextMatchingLine) then
									$nextMatchingLine/@lrx
								else
									$matchingLine/@lrx
							) -
								$matchingLine/@ulx
							let $regionZ := (
								if ($nextMatchingLine) then
									$nextMatchingLine/@lry
								else
									$matchingLine/@lry
							) -
								$matchingLine/@uly
							let $region := string-join(($regionX, $regionY, $regionW, $regionZ), ",")
							return concat($iiifbase, $locationclean, "/", $filename, "/", $region, "/full/0/default.jpg")

						else if (
							$c and $file//t:cb[@n = $c][starts-with(@facs, "#facs_")][preceding-sibling::t:pb[1][@n = $fs]]
						) then
							let $matchingColumnBreak := $file//t:cb[@n = $c][starts-with(
								@facs,
								"#facs_"
							)][preceding-sibling::t:pb[1][@n = $fs]]
							let $nextMatchingColBreak := ($file//t:cb[@n = $nc][preceding-sibling::t:pb[1][@n = $nfs]])[1]
							let $m := substring-after($matchingColumnBreak[1]/@facs, "#")
							let $n := substring-after($nextMatchingColBreak[1]/@facs, "#")
							let $matchingCol := $file//t:zone[@rendition = "TextRegion"][@xml:id = $m]
							let $nextMatchingCol := if ($f = $nf and ($c = $nc or $s = $ns)) then
								$file//t:zone[@rendition = "TextRegion"][@xml:id = $n]
							else (
							)
							let $locationclean := string-join($location[position() lt last()], "/")
							let $filename := string($matchingCol/ancestor-or-self::t:surface[1]/t:graphic/@url)
							let $regionX := string($matchingCol/@ulx)
							let $regionY := string($matchingCol/@uly)
							let $regionW := (
								if ($nextMatchingCol) then
									$nextMatchingCol/@lrx
								else
									$matchingCol/@lrx
							) -
								$matchingCol/@ulx
							let $regionZ := (
								if ($nextMatchingCol) then
									$nextMatchingCol/@lry
								else
									$matchingCol/@lry
							) -
								$matchingCol/@uly
							let $region := string-join(($regionX, $regionY, $regionW, $regionZ), ",")
							return concat($iiifbase, $locationclean, "/", $filename, "/", $region, "/full/0/default.jpg")
						else if ($s and $file//t:pb[@n = $fs][starts-with(@facs, "#facs_")]) then
							let $matchingPageBreak := $file//t:pb[@n = $fs][starts-with(@facs, "#facs_")]
							let $m := substring-after($matchingPageBreak/@facs, "#")
							let $matchingImage := ($file//t:facsimile[@xml:id = $m] | $file//t:surface[@xml:id = $m])
							let $locationclean := string-join($location[position() lt last()], "/")
							let $filename := string($matchingImage/(self::t:surface | child::t:surface)/t:graphic/@url)
							return concat($iiifbase, $locationclean, "/", $filename, "/full/full/0/default.jpg")
						else (
						)

						let $FromToTarget := string-join($range//text()[not(parent::*:pos)])
						let $firstcanvas := concat(
							"https://betamasaheft.eu/manuscripts/",
							$mainID,
							"/viewer?FirstCanv=https://betamasaheft.eu/api/iiif/",
							$mainID,
							"/canvas/p",
							$f
						)
						return (
							<p>{ viewItem:parseRef($FromToTarget) }</p>,
							<a href="{ $firstcanvas }" target="_blank">
								<img alt="Extract from { $location } for { $FromToTarget }" src="{ $url }" style="max-width:100%" />
							</a>
						)
				}
			</div>
		</div>
	</div>
};

declare %private function viewItem:locusrv($att) {
	let $digits := replace($att, "^.*?(\d+).*$", "$1")
	return if ($digits castable as xs:integer) then
		$digits
	else (
	)
};

declare %private function viewItem:choosefacsorlb($locus, $ancID) {
	let $actualElement := $locus[1]
	let $TEI := $actualElement/ancestor::t:TEI
	let $msItemsCount := count($TEI//t:msItem)
	return if ($msItemsCount gt 100) then (
		attribute title { "Image link disabled for performance" }, attribute class { "w3-tooltip" }
	) else
		let $explicitPageToken := if (count($locus) gt 1) then
			string($locus[2])
		else (
		)
		return if ($actualElement/@facs and empty($explicitPageToken)) then
			attribute onclick { viewItem:imagesID($actualElement, "call", $actualElement/@facs, $ancID) }
		else if ($TEI//t:div[contains(@xml:id, "ranskribus")]) then
			attribute onclick { viewItem:imagesID($actualElement, "call", $actualElement/@*, "") }
		else if ($TEI//t:idno/@facs) then
			let $pageMS := if (string-length($explicitPageToken) gt 0) then
				viewItem:locusrv($explicitPageToken)
			else if ($actualElement/@from) then
				viewItem:locusrv($actualElement/@from)
			else if ($actualElement/@to) then
				viewItem:locusrv($actualElement/@to)
			else if ($actualElement/@target) then
				viewItem:locusrv($actualElement/@target)
			else
				"1"
			let $page := if (empty($pageMS) or normalize-space(string($pageMS)) eq "") then
				"1"
			else
				string($pageMS)
			let $MainFacs := string($TEI//t:msIdentifier/t:idno/@facs)
			let $id := $TEI/@xml:id
			let $canvas := try {
				if (starts-with($MainFacs, "http")) then
					iiifut:calculate-canvas($MainFacs, $page, $id, "https://betamasaheft.eu")
				else
					"https://betamasaheft.eu/api/iiif/" || $id || "/canvas/p" || $page
			} catch * { <error>{ $err:description }</error> }
			let $viewer := concat("https://betamasaheft.eu/manuscripts/", $id, "/viewer?FirstCanv=", $canvas)
			return (attribute title { "See viewer" }, attribute {"data-viewerurl"} { $viewer }, attribute target { "_blank" })
		else (
			attribute title { "No image available" }, attribute class { "w3-tooltip" }
		)
};

declare %private function viewItem:VisColl($collation) {
	let $xslt := "xmldb:exist:///db/apps/BetMasWeb/xslt/collationAlone.xsl"
	let $parameters := <parameters>
		<param name="mainID" value="{ string($collation/ancestor::t:TEI/@xml:id) }" />
		<param name="porterified" value="." />
		<param name="folio" value="1" />
		<param name="currentpos" value="1" />
		<param name="rend" value="." />
		<param name="from" value="." />
		<param name="to" value="." />
		<param name="prec" value="." />
		<param name="count" value="." />
		<param name="singletons" value="." />
		<param name="step1ed" value="." />
		<param name="step2ed" value="." />
		<param name="step3ed" value="." />
		<param name="Finalvisualization" value="." />
	</parameters>
	let $transformation := try { transform:transform($collation, $xslt, $parameters) } catch * {
		<error>{ $err:description }</error>
	}
	return if ($transformation/error) then
		<p>Sorry, an error happened and we could not transform the file you want to look at at the moment.</p>
	else
		$transformation
};

declare %private function viewItem:date($date) {
	if (matches($date, "\d{4}-\d{2}-\d{2}")) then
		format-date(xs:date($date), "[D]-[M]-[Y0001]", "en", "AD", ())
	else if (matches($date, "\d{4}-\d{2}")) then
		let $monthnumber := substring-after($date, "-")
		let $monthname := switch ($monthnumber)
			case "01" return
				"January"
			case "02" return
				"February"
			case "03" return
				"March"
			case "04" return
				"April"
			case "05" return
				"May"
			case "06" return
				"June"
			case "07" return
				"July"
			case "08" return
				"August"
			case "09" return
				"September"
			case "10" return
				"October"
			case "11" return
				"November"
			case "12" return
				"December"
			default return
				()
		return concat(replace(substring-after($date, "-"), $monthnumber, $monthname), " ", substring-before($date, "-"))
	else
		format-number($date, "####")
};

declare %private function viewItem:notBnotA($element) {
	let $prefix := if (not($element/@notBefore)) then
		"Before "
	else if (not($element/@notAfter)) then
		"After"
	else (
	)
	let $nB := if ($element/@notBefore) then
		viewItem:date($element/@notBefore)
	else (
	)
	let $minus := if ($element/@notBefore and $element/@notAfter) then
		"–"
	else (
	)
	let $nA := if ($element/@notAfter) then
		viewItem:date($element/@notAfter)
	else (
	)
	return $prefix || $nB || $minus || $nA
};

declare %private function viewItem:datepicker($element) {
	(
		if ($element/@notBefore or $element/@notAfter) then
			viewItem:notBnotA($element)
		else
			viewItem:date($element/@when),
		if ($element/@cert) then
			concat(" (certainty: ", $element/@cert, ")")
		else (
		)
	)
};

declare %private function viewItem:sup($t) {
	if ($t/@xml:lang) then
		<sup>{ string($t/@xml:lang) }</sup>
	else (
	)
};

declare %private function viewItem:correspTit($t, $id) {
	let $cors := $t/parent::t:titleStmt/t:title[substring-after(@corresp, "#") = $id]
	let $count := count($cors)
	for $corresp at $p in $cors
	return (
		viewItem:TEI2HTML($corresp),
		viewItem:sup($corresp),
		if ($p = $count) then (
		) else
			", "
	)
};

declare %private function viewItem:worktitle($t) {
	let $id := string($t/@xml:id)

	return <li property="http://purl.org/dc/elements/1.1/title">
		{
			attribute {"xml:id"} { $id },
			if ($t/@type) then
				concat(string($t/@type), ": ")
			else (
			),
			if ($t/@ref) then
				<a href="{ $config:appUrl }/{ viewItem:URI2ID($t/@ref) }" target="_blank">{ $t/text() }</a>
			else
				viewItem:TEI2HTML($t/node()),
			viewItem:sup($t),
			if ($t/parent::t:titleStmt/t:title[substring-after(@corresp, "#") = $id]) then (
				" (", viewItem:correspTit($t, $id), ")"
			) else (
			)
		}
	</li>
};

(:~
 : Authority place name list item. With a ref attribute, link body goes through
 : entity-html (catalog when empty — titles-off leftover).
 : Public for XQSuite.
 : @see viewItem:entity-html
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function viewItem:placename($name) {
	let $id := string($name/@xml:id)
	let $cors := $name/parent::t:place/t:placeName[substring-after(@corresp, "#") = $id]
	let $count := count($cors)
	return <li>
		{
			attribute {"xml:id"} { $id },
			if ($name/@type and not(contains($name/@type, "normalized"))) then
				concat(string($name/@type), ": ")
			else (
			),
			if ($name/@ref) then
				<a href="{ $config:appUrl }/{ viewItem:URI2ID($name/@ref) }" target="_blank">
					{ viewItem:entity-html($name, $name/node()) }
				</a>
			else
				viewItem:TEI2HTML($name/node()),
			viewItem:sup($name),
			if ($name/parent::t:place/t:placeName[@corresp]) then (
				" (",
				for $corresp at $p in $cors
				return (
					viewItem:TEI2HTML($corresp),
					viewItem:sup($corresp),
					if ($p = $count) then (
					) else
						", "
				),
				")"
			) else (
			)
		}
	</li>
};

(:~
 : Authority person name list item. With a ref attribute, link body goes through
 : entity-html (catalog when empty — titles-off leftover).
 : Public for XQSuite.
 : @see viewItem:entity-html
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function viewItem:persname($name) {
	let $id := string($name/@xml:id)
	let $parent := $name/parent::t:person | $name/parent::t:persGroup
	let $cors := $parent/t:persName[substring-after(@corresp, "#") = $id]
	let $count := count($cors)
	return <li>
		{
			attribute {"xml:id"} { $id },
			if ($name/@type and not(contains($name/@type, "normalized"))) then
				concat(string($name/@type), ": ")
			else (
			),
			if ($name/@ref) then
				<a href="{ $config:appUrl }/{ viewItem:URI2ID($name/@ref) }" target="_blank">
					{ viewItem:entity-html($name, $name/node()) }
				</a>
			else
				viewItem:TEI2HTML($name/node()),
			viewItem:sup($name),
			if ($count ge 1) then (
				" (",
				for $corresp at $p in $cors
				return (
					viewItem:TEI2HTML($corresp),
					viewItem:sup($corresp),
					if ($p = $count) then (
					) else
						", "
				),
				")"
			) else (
			)
		}
	</li>
};

declare %private function viewItem:makeSequence($attribute) {
	let $string := normalize-space($attribute)
	return if (contains($string, " ")) then
		tokenize($string, " ")
	else
		string($attribute)
};

declare %private function viewItem:workAuthorList($parentname, $p, $a) {
	let $filename := viewItem:URI2ID($p)
	return (
		$parentname,
		<a class="persName" href="{ $config:appUrl }/{ $filename }">{ exptit:printTitle($p) }</a>,
		if ($a/@name = "saws:isAttributedToAuthor") then (
			" ", <span class="w3-tag w3-round-large w3-red">attributed</span>
		) else (
		),
		<a id="{ generate-id($a) }Ent{ $filename }relations"><span class="glyphicon glyphicon-hand-left" /></a>,
		".",
		if ($a/t:desc) then
			viewItem:TEI2HTML($a/t:desc)
		else (
		)
	)
};

declare %private function viewItem:URI2ID($string) {
	let $string := normalize-space(string-join($string)) => replace("\s", "")
	return (:
	 : the expanded data carries the canonical prefix ($expand:BMurl),
	 : not the host this instance is served from
	 :) if (starts-with($string, $config:BMurl)) then
		substring-after($string, $config:BMurl)
	else if ($config:appUrl != "" and starts-with($string, $config:appUrl)) then
		substring-after($string, ($config:appUrl || "/"))
	else
		$string
};

(:~
 : Link target on this deployment for an entity reference.
 :
 : Expanded data carries canonical data URIs ($config:BMurl || id), which
 : point at production; those and bare BM ids resolve against
 : $config:appUrl. Anything else (external URIs, CURIEs) is returned as is.
 :
 : A sequence is joined with spaces first, as the attribute value template
 : `href="{ $x/@ref }"` would.
 :
 : @param $ref @ref/@corresp/@active/@passive value(s) or a bare BM id
 : @return href for an html:a, or empty for an empty ref
 :)
declare function viewItem:entityHref($ref as item()*) as xs:string? {
	let $ref := normalize-space(string-join($ref!string(.), " "))
	return if ($ref = "") then (
	) else if (starts-with($ref, $config:BMurl)) then
		$config:appUrl || "/" || substring-after($ref, $config:BMurl)
	else if (matches($ref, "^\w+(#\S*)?$")) then
		$config:appUrl || "/" || $ref
	else
		$ref
};

declare %private function viewItem:ID2URI($string) {
	if (starts-with($string, $config:BMurl)) then
		$string
	else
		$config:BMurl || $string
};

declare %private function viewItem:workAuthLi($a, $aorp) {
	let $parentname := viewItem:parentLink($a)
	let $att := if ($aorp = "a") then
		$a/@active
	else
		$a/@passive
	let $ps := viewItem:makeSequence($att)
	return for $p in $ps
		return <li>{ viewItem:workAuthorList($parentname, $p, $a) }</li>
};

declare %private function viewItem:personAuthLi($a, $aorp) {
	let $parentname := viewItem:parentLink($a)
	let $att := if ($aorp = "a") then
		$a/@active
	else
		$a/@passive
	let $ps := viewItem:makeSequence($att)
	return for $p in $ps
		return <li>{ viewItem:persRelList($parentname, $p, $a) }</li>
};

declare %private function viewItem:persRelList($parentname, $p, $a) {
	let $filename := viewItem:URI2ID($p)
	return (
		$parentname,
		<a href="{ viewItem:TEI2HTML($p) }">{ exptit:printTitle($p) }</a>,
		<a id="{ generate-id($a) }Ent{ $filename }relations"><span class="glyphicon glyphicon-hand-left" /></a>,
		".",
		if ($a/t:desc) then
			viewItem:TEI2HTML($a/t:desc)
		else (
		)
	)
};

declare %private function viewItem:parentLink($node) {
	if ($node/ancestor::t:div[@xml:id]) then
		let $href := "/text/" ||
			string($node/ancestor::t:TEI/@xml:id) ||
			"#" ||
			string($node/ancestor::t:div[@xml:id][1]/@xml:id)
		return (
			<a class="page-scroll" href="{ $href }" target="_blank">
				{ exptit:printTitle($node/ancestor::t:div[@xml:id][1]/@xml:id) }
			</a>,
			": "
		)
	else (
	)
};

declare %private function viewItem:headercontext($node) {
	if ($node/ancestor::t:msPart[1]) then (
		" of codicological unit ",
		<a href="#{ $node/ancestor::t:msPart[1]/@xml:id }">{ substring-after($node/ancestor::t:msPart[1]/@xml:id, "p") }</a>
	) else (
	),
	" ",
	if ($node/ancestor::t:msItem[1]) then (
		", item ",
		<a href="#{ $node/ancestor::t:msItem[1]/@xml:id }">{ substring-after($node/ancestor::t:msItem[1]/@xml:id, "i") }</a>
	) else (
	),
	" ",
	if ($node/@corresp) then
		let $cors := viewItem:makeSequence($node/@corresp)
		let $file := $node/ancestor::t:TEI
		let $items :=
			for $c in $cors
			let $id := if (contains($c, "#")) then
				substring-after($c, "#")
			else
				viewItem:URI2ID($c)
			let $item := $file/t:*[@xml:id = $c]
			let $text := if ($item/text()) then
				$item/text()
			else if ($item/name() = "listWit") then
				viewItem:TEI2HTML($item)
			else
				exptit:printTitle($c)
			let $lang := if ($item/@xml:lang) then
				concat(" [", $file//t:language[@ident = $item/@xml:lang], "]")
			else (
			)
			return <a href="{ $config:appUrl }/{ viewItem:URI2ID($c) }">{ $text }{ $lang }</a>
		return ("(about:", $items, ")")
	else (
	)
};

declare %private function viewItem:biblioHeader($listBibl) {
	for $t in $listBibl/@type
	return concat(concat(upper-case(substring(string($t), 1, 1)), substring($t, 2), " "[not(last())]), " Bibliography"),
	viewItem:headercontext($listBibl)
};

declare %private function viewItem:bibliographyHeader($listBibl) {
	if ($listBibl/ancestor::t:note) then
		viewItem:TEI2HTML($listBibl)
	else if ($listBibl[not(parent::t:item) and not(ancestor::t:physDesc)]) then
		<p class="w3-text-white">
			{
				if ($listBibl/@type = "catalogue") then
					attribute id { string($listBibl/@type) }
				else (
				)
			}
			{ viewItem:biblioHeader($listBibl) }
		</p>
	else (
	)
};

(:~
 : One bibliography row in an item view. A miss prints the bare tag.
 : CATALOG_BACKEND_BIBL chooses the entry; this is not the view-item backend.
 :
 : @param $node the TEI bibl (or ptr wrapper) being rendered
 : @param $t bibliography key
 : @return an HTML row
 :)
declare %private function viewItem:bibl($node, $t) {
	<div class="w3-row">
		<div class="w3-col" style="width:85%">
			<span data-type="{ $node/t:seg/@type }" data-value="{ $t }">
				{
					let $bib := catalog:bibl($t, $viewItem:bibl-backend)/b:reference/*:div/node()
					return if (count($bib) ge 1) then
						$bib
					else
						string($t)
				}
				{
					let $crs :=
						for $cr in $node/t:citedRange
						return (string($cr/@unit) || " " || $cr/text())
					return " " || string-join($crs, ", ")
				}
				{ viewItem:TEI2HTML($node/t:note[@type = "about"]) }
				{ viewItem:TEI2HTML($node/t:ref[@target]) }
				{ viewItem:TEI2HTML($node/t:note[not(@type)]) }
			</span>
		</div>
		<div class="w3-rest">
			<span class="w3-bar-block w3-hide-small w3-hide-medium">
				<a
					class="w3-bar-item w3-button w3-tiny"
					href="{ viewItem:entityHref($node/@corresp) }"
					target="_blank"
				>Zotero</a>
				<a
					class="w3-bar-item w3-button w3-tiny"
					href="{ $config:appUrl }/bibliography?pointer={ $t }"
				>Other citations</a>
			</span>
		</div>
	</div>
};

declare %private function viewItem:bibliographyitem($node) {
	if ($node[not(@corresp) and not(t:ptr[@target])]) then
		<b style="color:red;">THIS BIBLIOGRAPHIC RECORD ({
				$node
			}) has no @corresp or t:ptr/@target. Please check the
            schema error report to fix it.</b>
	else if ($node[@corresp and not(t:ptr[@target])]) then (
		let $cors := viewItem:makeSequence($node/@corresp)
		for $c in $cors
		return <a href="{ viewItem:entityHref($c) }">{ exptit:printTitle($c) }</a>,
		$node/text(),
		viewItem:TEI2HTML($node/t:date),
		viewItem:TEI2HTML($node/t:note)
	) else if ($node/t:ptr/@target = "bm:EthioSpare" and $node/parent::t:listBibl[@type = "catalogue"]) then
		viewItem:EthioSpareFormatter($node)
	else
		let $t := $node/t:ptr/@target
		let $crs :=
			for $cr in $node/t:citedRange
			return (string($cr/@unit) || " " || $cr/text())
		return if ($node/parent::t:surrogates) then
			<p>{ viewItem:bibl($node, $t) }</p>
		else if ($node/parent::t:witness) then
			<span>
				{
					string-join(catalog:bibl($t, $viewItem:bibl-backend)/b:citation/node()) ||
						(
							if (exists($crs)) then
								"  " || string-join($crs, ", ")
							else
								""
						)
				}
			</span>
		else if ($node/parent::t:listBibl[not(ancestor::t:note)]) then
			<li class="bibliographyItem">{ viewItem:bibl($node, $t) }<hr /></li>
		else
			string-join(catalog:bibl($t, $viewItem:bibl-backend)/b:citation/node()) ||
				(
					if (exists($crs)) then
						"  " || string-join($crs, ", ")
					else
						""
				)
};

declare %private function viewItem:EthioSpareFormatter($node) {
	let $t := $node/t:ptr/@target
	let $TEI := $node/ancestor::t:TEI
	let $BMsignature := $TEI//t:idno[preceding-sibling::t:collection[. = "Ethio-SPaRe"]]
	let $domliblist := $viewItem:domlib//item[signature = $BMsignature]/domlib
	let $cataloguer := if ($TEI//t:editor[@role = "cataloguer"]) then
		$TEI//t:editor[@role = "cataloguer"]/text()
	else if ($TEI//t:editor[not(@role = "generalEditor")]) then
		$TEI//t:editor[not(@role = "generalEditor")]/text()
	else
		let $resp := substring-after(($TEI//t:change[contains(., "created")]/@who)[1], "#")
		return string-join(
			distinct-values(($TEI//t:editor[@key = $resp]/text() | $TEI//t:respStmt[@xml:id = $resp]/t:name/text())),
			", "
		)
	let $repository := $TEI//t:repository/text()
	let $date :=
		for $d in $TEI//t:origDate
		return viewItem:dates($d)
	let $title := $TEI//t:titleStmt/t:title[1]/text()
	return (
		<a href="https://mycms-vs03.rrz.uni-hamburg.de/domlib/receive/{ $domliblist }">MS { $repository }, Ethio-SPaRe {
				$BMsignature
			}
            , catalogued by { $cataloguer }
		</a>,
		" in ",
		catalog:bibl($t, $viewItem:bibl-backend)/b:reference/node()
	)
};

declare %private function viewItem:relation($node) {
	(
		<a href="{ viewItem:reflink($node/@active) }">{ exptit:printTitle($node/@active) }</a>,
		" ",
		<a href="{ viewItem:reflink($node/@ref) }"><code>{ string($node/@name) }</code></a>,
		" ",
		<a href="{ viewItem:reflink($node/@passive) }">{ exptit:printTitle($node/@passive) }</a>,
		" ",
		viewItem:TEI2HTML($node/t:desc)
	)
};

declare %private function viewItem:publicationStmt($node) {
	<div class="w3-container w3-small w3-responsive" id="publicationStmt" style="overflow-x:auto;">
		<h3>Publication Statement</h3>
		{
			for $n in $node/node()
			return <div class="w3-row">
				<div class="w3-col" style="width:80px;">{ $n/name() }</div>
				<div class="w3-col" style="width:110px;">
					{
						for $att in $n/@*
						return $att/name() || "=" || $att/data()
					}
				</div>
				<div class="w3-rest" style="overflow-x:auto; vertical-align: text-top; text-align: left;">
					{ viewItem:TEI2HTML($n) }
				</div>
			</div>
		}
	</div>
};

declare %private function viewItem:ref($ref) {
	let $text := normalize-space(string($ref))
	return if ($ref/@cRef) then
		if (starts-with($ref/@cRef, "urn:cts")) then
			<a href="http://data.perseus.org/citations/{ $ref/@cRef }">
				<i class="fas fa-angle-double-right" />
				{
					if ($text) then
						$text
					else
						"ref"
				}
				<i class="fas fa-angle-double-right" />
			</a>
		else
			<a class="reference" href="{ $config:appUrl }/{ substring-after($ref/@cRef, "betmas:") }" target="_blank">
				{
					if ($text) then
						$text
					else
						"[link]"
				}
				<i aria-hidden="true" class="far fa-file-lines" />
			</a>
	else if ($ref/@corresp) then
		for $c in viewItem:makeSequence($ref/@corresp)
		let $id := viewItem:URI2ID($c)
		let $relsid := generate-id($ref)
		return (
			<a href="{ $config:appUrl }/{ $id }">
				{
					if ($text) then
						$text
					else
						exptit:printTitle($c)
				}
			</a>,
			<a id="{ $relsid }Ent{ $id }relations"><span class="glyphicon glyphicon-hand-left" /></a>
		)
	else if ($ref/@target) then
		for $t in viewItem:makeSequence($ref/@target)
		return if (starts-with($t, "#")) then
			let $anchor := substring-after($t, "#")
			let $node := $ref/ancestor::t:TEI/id($anchor)
			let $tei := $ref/ancestor::t:TEI/@xml:id
			return if ($text) then
				<a href="{ $config:appUrl }/{ $tei }#{ $anchor }">{ $text }</a>
			else if (count($node) = 1) then
				<a href="{ $t }">{ viewItem:switchsubids($anchor, $node) }</a>
			else
				$anchor || " not found in this file"
		else if (starts-with($t, "http")) then
			<a href="{ viewItem:entityHref($t) }">
				{
					if ($text) then
						$text
					else
						$t
				}
			</a>
		else
			<a href="{ $config:appUrl }/{ $t }">
				{
					if ($text) then
						$text
					else
						"[link]"
				}
			</a>
	else (
	)
};

declare %private function viewItem:certainty($certainty) {
	let $match := util:eval(concat("$certainty/", $certainty/@match))/name()
	let $resp := viewItem:editorName($certainty/@resp)
	let $statement := if ($certainty[@cert and not(@resp) and not(@assertedValue)]) then
		concat(" is ", $certainty/@cert, ".")
	else if ($certainty[@resp and @assertedValue]) then
		concat(" is ", $certainty/@assertedValue, " according to ", $resp)
	else if ($certainty[not(@resp) and @assertedValue]) then
		concat(" is low. It might alternatively be ", $certainty/@assertedValue, ".")
	else if ($certainty[@resp and not(@assertedValue)]) then
		concat(" is low according to ", $resp)
	else
		" is not set."
	let $desc := if ($certainty/t:desc) then (
		": ", viewItem:TEI2HTML($certainty/t:desc)
	) else (
	)
	return <span class="w3-tooltip">
		<sup>[!]</sup>
		<span class="w3-text">The certainty about the { string($certainty/@locus) } of { $match }
			{ $statement }
			{ $desc }
		</span>
	</span>
};

declare %private function viewItem:footnoteptr($node) {
	let $target := $node/@target
	let $t := substring-after($node/@target, "#")
	let $note := $node/ancestor::t:TEI//t:note[@xml:id = $t]
	return <sup><a href="{ viewItem:entityHref($node/@target) }" id="pointer{ $t }">{ string($note/@n) }</a></sup>
};

declare %private function viewItem:footnote($node) {
	<dl style="font-size:smaller;">
		{
			let $t := substring-after($node/@xml:id, "#")
			return (
				<dt>
					<i><a href="#pointer{ $t }" id="{ $node/@xml:id }">{ string($node/@n) })
                        </a></i>
				</dt>,
				<dd>{ viewItem:TEI2HTML($node/node()) }</dd>
			)
		}
	</dl>
};

declare %private function viewItem:date-like($date) {
	if ($date/@calendar) then
		let $id := generate-id($date)
		return (
			viewItem:dates($date),
			viewItem:time($date),
			<a class="popup" id="date{ $id }calendar" onclick="popup('dateInfo{ $id }')">
				<i aria-hidden="true" class="far fa-calendar-plus" />
			</a>
		)
	else (
		viewItem:dates($date), viewItem:time($date)
	)
};

declare %private function viewItem:time($date) {
	let $cal := $date/@calendar
	return <sup class="w3-tooltip">
		<i class="fas fa-right-left" />
		<span class="w3-text">
			{
				for $att in
					(
						$date/@notBefore |
							$date/@notAfter |
							$date/@when |
							$date/@notBefore-custom |
							$date/@notAfter-custom |
							$date/@when-custom
					)
				return <time
					data-calendar="{
						if ($cal) then
							$cal
						else
							"western"
					}"
				>
					{
						if (string-length($att) = 4) then
							attribute data-year { number($att) }
						else if (string-length($att) = 7) then (
							attribute data-year { number(substring($att, 1, 4)) },
							attribute data-month { number(substring($att, 6, 2)) }
						) else if (starts-with($att, "--")) then (
							attribute data-month { number(substring($att, 3, 2)) },
							attribute data-day { number(substring($att, 6, 2)) }
						) else (
							attribute data-year { number(substring($att, 1, 4)) },
							attribute data-month { number(substring($att, 6, 2)) },
							attribute data-day { number(substring($att, 9, 2)) }
						)
					}
					{ $att/name() }: { $att/string() }
				</time>
			}
		</span>
	</sup>
};

declare %private function viewItem:witness($witness) {
	<li>
		<a
			href="{
				if ($witness/@type = "external" and $witness/@facs) then
					$witness/@facs
				else
					viewItem:entityHref($witness/@corresp)
			}"
			property="http://purl.org/dc/elements/1.1/source"
			resource="{ $witness/@corresp }"
		>
			{
				if ($witness/@xml:id) then
					attribute id { $witness/@xml:id }
				else (
				)
			}
			{
				if ($witness/@facs) then
					attribute data-location { $witness/@facs }
				else (
				)
			}
			{
				if ($witness/t:ptr/@target) then
					attribute data-manifest { $witness/t:ptr/@target }
				else (
				)
			}
			{
				if ($witness/@corresp) then
					let $corresp := ($witness/@corresp)[1]
					let $witid := viewItem:URI2ID($corresp)
					let $frag := if (contains($corresp, "#")) then
						concat(" (item ", substring-after($corresp, "#"), ")")
					else
						""
					return ($witness//text())[1] || $frag
				else (
				)
			}
		</a>
		{
			if ($witness/@type) then
				" (" || string($witness/@type) || ")"
			else (
			)
		}
		{
			if ($witness/@cert = "low") then
				"?"
			else (
			)
		}
		{
			if ($witness/@facs and not($witness/@type = "external")) then
				<a href="{ $witness/@facs }"> [link]</a>
			else (
			)
		}
	</li>
};

declare %private function viewItem:summary($node) {
	if ($node/parent::t:decoDesc) then (
	) else
		let $id := string(($node/ancestor::t:*[@xml:id])[1]/@xml:id)
		return (
			<h3>Summary { viewItem:headercontext($node) }</h3>,
			<div class="w3-bar w3-gray">
				<button
					class="w3-bar-item w3-button w3-half"
					onclick="openSummary('extracted{ $id }')"
				>
                    Extracted
                </button>
				<button
					class="w3-bar-item w3-button w3-half"
					onclick="openSummary('given{ $id }')"
				>
                    Given
                </button>
			</div>,
			<div class="summaryText" id="given{ $id }">
				{
					if ($node/ancestor::t:TEI//@form = "Inscription") then
						attribute style { "display:none;" }
					else (
					)
				}
				{ viewItem:TEI2HTML($node/node()) }
			</div>,
			<div class="summaryText" id="extracted{ $id }">
				{
					if ($node/ancestor::t:TEI//@form = "Inscription") then
						attribute style { "display:none;" }
					else (
					)
				}
				<ol class="summary">
					{
						if ($node/ancestor::t:msPart or $node/ancestor::t:msFrag) then
							for $item in $node/ancestor::t:msPart//t:msItem[not(parent::t:msItem)]
							order by $item/position()
							return viewItem:summaryitems($item)
						else
							for $item in $node/ancestor::t:msDesc//t:msItem[not(parent::t:msItem)]
							order by $item/position()
							return viewItem:summaryitems($item)
					}
				</ol>
			</div>
		)
};

declare %private function viewItem:summaryitems($item) {
	let $totalItems := count($item/ancestor::t:TEI//t:msItem)
	let $locus := $item/t:locus
	return <li>
		<a class="page-scroll" href="#{ $item/@xml:id }">{ string($item/@xml:id) }</a>
		{
			(: Always-on empty "()" when locus is missing looks like a bug. :)
			if (exists($locus)) then (
				" (", viewItem:TEI2HTML($locus), "), "
			) else
				" "
		}
		{ string-join($item/t:title//text(), " ") }
		{
			if ($totalItems gt 100 and $item/ancestor::t:msItem) then (
			) else if ($item/t:msItem) then
				<ol class="summary">
					{
						for $subitem in $item/t:msItem
						order by $subitem/position()
						return viewItem:summaryitems($subitem)
					}
				</ol>
			else (
			)
		}
	</li>
};

declare %private function viewItem:namedEntity($entity) {
	(
		switch ($entity/name())
			case "title" return
				viewItem:namedEntityTitle($entity)
			case "persName" return
				viewItem:namedEntityPerson($entity)
			default return
				viewItem:namedEntityPlace($entity),
		" ",
		viewItem:lefthand($entity),
		" ",
		if ($entity/@evidence) then
			concat(" (", $entity/@evidence, ")")
		else (
		),
		" ",
		if ($entity/@cert = "low") then
			"?"
		else (
		)
	)
};

declare %private function viewItem:cae($entity) {
	let $mainid := $entity/@ref
	let $id := if (not(contains($mainid, "NAR") or contains($mainid, "STU") or contains($mainid, "IHA"))) then
		viewItem:URI2ID($mainid)
	else (
	)
	return if ($id) then
		"CAe " ||
			substring($id, 4, 4) ||
			(
				if (contains($id, "#")) then
					" " || substring-after($id, "#")
				else (
				)
			)
	else (
	)
};

declare %private function viewItem:lefthand($entity) {
	let $id := viewItem:URI2ID($entity/@ref)
	return <span xmlns="http://www.w3.org/1999/xhtml" class="popup" id="{ generate-id($entity) }Ent{ $id }relations">
		<span class="far fa-hand-point-left" />
	</span>
};

(:~
 : Named-entity HTML: catalog when `$nodes` is empty, otherwise render or
 : resolve via `entity-display-nonempty`.
 :
 : eXist 6.4 NPEs if a function both (1) takes a post-store empty/`except`
 : sequence as a parameter and (2) *statically* calls a function whose body
 : mentions `TEI2HTML` — even on the untaken branch. This gate therefore
 : reaches the nonempty path only through `function-lookup`, so the empty
 : parameter frame never closes over that call graph. Call sites pass their
 : selected children once; no per-site empty branch.
 :
 : @param $entity TEI element with optional ref attribute
 : @param $nodes caller-selected children (may be empty after except)
 : @return TEI2HTML items, catalog label, or empty
 : @see viewItem:entity-display-nonempty
 : @see viewItem:entity-catalog-label
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/323
 :)
declare %private function viewItem:entity-html($entity as element(), $nodes as node()*) as item()* {
	if (empty($nodes)) then
		viewItem:entity-catalog-label($entity)
	else
		function-lookup(xs:QName("viewItem:entity-display-nonempty"), 2)($entity, $nodes)
};

(:~
 : Non-empty named-entity fragment: TEI2HTML when there is non-whitespace text,
 : otherwise catalog for the entity ref attribute.
 :
 : Public so `entity-html` can `function-lookup` it (private functions are
 : invisible to lookup). Prefer `entity-html` at call sites — do not call this
 : with a post-store empty sequence.
 :
 : @param $entity TEI element with optional ref attribute
 : @param $nodes non-empty node sequence
 : @return TEI2HTML items, catalog label, or empty
 : @see viewItem:entity-html
 : @see viewItem:TEI2HTML
 : @see viewItem:entity-catalog-label
 :)
declare function viewItem:entity-display-nonempty($entity as element(), $nodes as node()+) as item()* {
	if ($nodes/descendant-or-self::text()[normalize-space(.)]) then
		viewItem:TEI2HTML($nodes)
	else
		viewItem:entity-catalog-label($entity)
};

(:~
 : Catalog label for the entity ref attribute, or empty when ref/id is missing.
 :
 : @param $entity TEI element with optional ref attribute
 : @return catalog label items, or empty
 : @see catalog:label
 : @see viewItem:URI2ID
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare %private function viewItem:entity-catalog-label($entity as element()) as item()* {
	let $id := viewItem:URI2ID($entity/@ref)
	return if ($id) then
		catalog:label($id, $viewItem:catalog-backend)
	else (
	)
};

(:~
 : Plain-string label: baked text first, else catalog for the ref attribute.
 :
 : @param $entity TEI element with optional ref attribute and/or text
 : @return normalized label string (may be empty)
 : @see viewItem:entity-catalog-label
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare %private function viewItem:entity-label-string($entity as element()?) as xs:string {
	(: Empty title / persName selections (e.g. msItem with no t:title) must not XPTY0004. :)
	if (empty($entity)) then
		""
	else
		let $baked := normalize-space(string-join($entity//text()))
		return if ($baked) then
			$baked
		else
			normalize-space(string-join(viewItem:entity-catalog-label($entity)))
};

declare %private function viewItem:namedEntityTitle($entity) {
	if ((count($entity/ancestor::t:msItem) gt 2) and (count($entity/ancestor::t:TEI//t:msItem) gt 100)) then (
		viewItem:entity-label-string($entity),
		if (matches($entity/@ref, "LIT")) then
			<a xmlns="http://www.w3.org/1999/xhtml" href="{ $config:appUrl }/{ viewItem:URI2ID($entity/@ref) }">({
					viewItem:cae($entity)
				})</a>
		else (
		)
	) else (
		let $nodes := $entity/node()
		return (
			<a
				xmlns="http://www.w3.org/1999/xhtml"
				href="{ $config:appUrl }/{ viewItem:URI2ID($entity/@ref) }"
				target="_blank"
			>{ viewItem:entity-html($entity, $nodes) }</a>,
			if (matches($entity/@ref, "LIT")) then (
				" (" || viewItem:cae($entity) || ")"
			) else (
			)
		)
	)
};

declare %private function viewItem:namedEntityTitleNoLink($entity) {
	(: msItem accordion passes $msItem/t:title; many records have no direct title. :)
	let $el := ($entity[. instance of element()])[1]
	return if (empty($el)) then (
	) else
		let $text := viewItem:entity-label-string($el)
		return (
			concat(substring($text, 1, 30), "..."),
			(" (" || viewItem:cae($el) || ")"),
			" ",
			if ($el/@evidence) then
				concat(" (", $el/@evidence, ")")
			else (
			),
			" ",
			if ($el/@cert = "low") then
				"?"
			else (
			),
			" / "
		)
};

declare %private function viewItem:namedEntityPerson($entity) {
	let $nodes := $entity/node()
	return (
		if ($entity/@ref) then
			<a xmlns="http://www.w3.org/1999/xhtml" href="{ viewItem:reflink($entity/@ref) }">
				{ viewItem:entity-html($entity, $nodes) }
			</a>
		else
			viewItem:TEI2HTML($nodes),
		" ",
		if ($entity/@role) then
			<sup>{ concat("(", $entity/@role, ")") }</sup>
		else (
		)
	(: ,
viewItem:TEI2HTML($entity/t:note) :) )
};

(:~
 : Person named-entity as a non-anchor span (notes rendered as siblings).
 : Same empty-persistent except rule as namedEntityPlace (#323):
 : `node()[not(self::…)]` throws boolean-to-node-set on ref-only elems.
 : Selected nodes go through `entity-html` (empty → catalog).
 : Public for XQSuite (same reason as namedEntityPlace).
 : @see viewItem:entity-html
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/323
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function viewItem:namedEntityPersonNoLink($entity) {
	let $nodes := $entity/node() except $entity/t:note
	return (
		(
			<span
				xmlns="http://www.w3.org/1999/xhtml"
				class="persName"
				property="http://purl.org/dc/elements/1.1/relation"
				resource="{ viewItem:reflink($entity/@ref) }"
			>{ viewItem:entity-html($entity, $nodes) }</span>,
			if ($entity/@role) then
				string($entity/@role)
			else (
			)
		),
		" ",
		viewItem:TEI2HTML($entity/t:note),
		" ",
		if ($entity/@evidence) then
			concat(" (", $entity/@evidence, ")")
		else (
		),
		" ",
		if ($entity/@cert = "low") then
			"?"
		else (
		)
	)
};

(:~
 : Render a place-like named entity (placeName, country, region, settlement).
 : Nested geo elements that themselves go through namedEntityPlace are rendered
 : as *siblings* of the link, not inside it: feeding them through TEI2HTML of
 : `$entity/node()` while already inside namedEntityPlace StackOverflows on
 : in-document nodes (eXist re-entrant `$entity/node()` includes self), and
 : nested `<a>` would be invalid HTML anyway.
 : Inline children use `except` rather than `node()[not(self::…)]`: on empty
 : persistent placeNames (ref only, no text — common once enrich-titles is off)
 : the filter form throws "cannot convert xs:boolean('true') to a node set".
 : Inline nodes go through `entity-html` (empty → catalog; see that xqdoc).
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/273
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/323
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function viewItem:namedEntityPlace($entity) {
	let $nested := $entity/(t:country | t:region | t:settlement | t:placeName)
	let $inline := $entity/node() except
		$entity/(t:note | t:certainty | t:country | t:region | t:settlement | t:placeName)
	return (
		if ($entity/@type and not($entity/ancestor::t:div[@type = "edition"])) then
			concat($entity/@type, ": ")
		else (
		),
		<a xmlns="http://www.w3.org/1999/xhtml" href="{ viewItem:reflink($entity/@ref) }">
			{ viewItem:entity-html($entity, $inline) }
		</a>,
		if (exists($nested)) then (
			" ", viewItem:TEI2HTML($nested)
		) else (
		),
		let $idref := viewItem:URI2ID($entity/@ref)
		return if (contains($idref, "pleiades")) then
			let $pleiadesid := substring-after($idref, "pleiades:")
			return <span
				xmlns="http://www.w3.org/1999/xhtml"
				class="pelagios popup"
				data-href="https://pleiades.stoa.org/places/{ $pleiadesid }"
				data-pelagiosID="{ encode-for-uri(concat("http://pleiades.stoa.org/places/", $pleiadesid)) }"
				data-value="{ $pleiadesid }"
			>↗</span>
		else if (contains($idref, "wd")) then
			<span
				xmlns="http://www.w3.org/1999/xhtml"
				class="pelagios popup"
				data-href="https://www.wikidata.org/wiki/{ replace($idref, "wd:", "") }"
				data-pelagiosID="{ encode-for-uri(replace($idref, "wd:", "http://www.wikidata.org/entity/")) }"
				data-value="{ $entity/@ref }"
			>↗</span>
		else
			<span
				xmlns="http://www.w3.org/1999/xhtml"
				class="pelagios popup"
				data-href="{ viewItem:entityHref($idref) }"
				data-pelagiosID="{ encode-for-uri(concat("http://betamasaheft.eu/places/", $idref)) }"
				data-value="{ $idref }"
			>↗</span>,
		" ",
		viewItem:TEI2HTML($entity/t:note),
		" ",
		viewItem:TEI2HTML($entity/t:certainty),
		" ",
		if (
			not($entity/ancestor::t:div[@type = "edition"]) and
				$entity[@when | @notBefore | @notAfter | @when-custom | @notBefore-custom | @notAfter-custom]
		) then
			if ($entity/@when) then (
				" (information recorded on: " || viewItem:date($entity/@when) || ")"
			) else if ($entity/@notBefore) then (
				" After: " || viewItem:date($entity/@notBefore)
			) else if ($entity/@notAfter) then (
				" Before: " || viewItem:date($entity/@notAfter)
			) else (
			)
		else (
		),
		" ",
		if ($entity/@type = "qushat") then
			" qušat "
		else if ($entity/@type = "warada") then
			" waradā "
		else (
		)
	)
};

(:~
 : Resolve a CURIE to a URI via $viewItem:prefixDef, or return $ref
 : unchanged if unresolvable. Anchors matchPattern to the whole suffix so
 : fn:replace can't re-prefix underscore-separated runs (the ecrm
 : P129_is_about → …/P129_http://…/is_http://…/about failure mode).
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/127
 :)
declare function viewItem:reflink($ref) {
	let $ref := viewItem:URI2ID($ref)
	return if (contains($ref, ":")) then
		let $prefix := substring-before($ref, ":")
		let $suffix := substring-after($ref, ":")
		let $prefixDef := $viewItem:prefixDef//t:prefixDef[@ident = $prefix]
		return if (count($prefixDef) = 1) then
			let $pattern := "^" || string($prefixDef/@matchPattern) || "$"
			return if (matches($suffix, $pattern)) then
				replace($suffix, $pattern, string($prefixDef/@replacementPattern))
			else
				string($ref)
		else
			string($ref)
	else
		string($ref)
};

declare function viewItem:msItem($msItem) {
	let $mainID := viewItem:mainID($msItem)
	let $id := string($msItem/@xml:id)
	let $root := root($msItem)
	let $msItemsCount := count($root//t:msItem)

	let $trimid := if ($msItem/parent::t:msContents) then
		concat(replace($id, "\.", "-"), "N", $msItem/position())
	else
		replace($id, "\.", "-")
	return <div
		class="w3-container msItem"
		id="{ $id }"
		resource="{ $config:appUrl }/{ $mainID }/msitem/{ $id }"
		style="scroll-margin-top: 64px;"
		typeof="{ $config:appUrl }/msitem https://w3id.org/sdc/ontology#UniCont"
	>
		<button
			class="w3-button w3-gray contentItem "
			onclick="openAccordion('item{ $trimid }')"
			resource="{ $config:appUrl }/{ $mainID }/msitem/{ $id }"
			style="max-width:100%"
		>
			{ viewItem:namedEntityTitleNoLink($msItem/t:title) } Item { $id }
			{
				if ($msItem/t:msItem) then
					<span
						about="{ $config:appUrl }/{ $mainID }/msitem/{ $id }"
						class="w3-badge w3-margin-left"
						property="http://www.cidoc-crm.org/cidoc-crm/P57_has_number_of_parts"
					>{ count($msItem/t:msItem) }</span>
				else (
				)
			}
		</button>
		<div class="w3-hide msItemContent" id="item{ $trimid }">
			<div class="w3-container">
				<hr class="msItems w3-left-align" />
				{
					let $anchor := concat("#", $id)
					let $matchingDiv := $root//t:div[@corresp = $anchor]
					return if ($matchingDiv) then
						let $number := if ($matchingDiv/@n) then
							$matchingDiv/@n
						else
							1
						return <a
							class="w3-button w3-gray w3-small"
							href="/manuscripts/{ $mainID }/text?per-page=1&amp;start={ $number }"
							role="button"
						>Transcription</a>
					else (
					)
				}
				{
					let $hasManyChildren := exists($msItem/t:msItem[11])
					return if (($msItemsCount gt 100) and ($hasManyChildren)) then (
						viewItem:TEI2HTML($msItem/node()[not(name() = "msItem")]),
						<div>
							<a
								class="w3-button msitemloader w3-yellow"
								data-mainid="{ $mainID }"
								data-msitem="{ replace($msItem/@xml:id, "\.", "-") }"
								data-start="1"
							>Click here to load content items.</a>
							<div id="msitemloadcontainer{ replace($msItem/@xml:id, "\.", "-") }" />
						</div>
					) else if (count($msItem/t:msItem) gt 0) then (
						viewItem:TEI2HTML($msItem/node()[not(name() = "msItem")]),
						for $m in $msItem/t:msItem
						let $innerMsItem := viewItem:msItem($m)
						return <div
							class="w3-container"
							id="contentItem{ replace($m/@xml:id, "\.", "-") }"
							rel="http://purl.org/dc/terms/hasPart"
						>{ $innerMsItem }</div>
					) else
						viewItem:TEI2HTML($msItem/node())
				}
			</div>
		</div>
	</div>
};

declare %private function viewItem:figure($figure as element(t:figure)) {
	let $link := $figure/t:graphic/@url
	let $height := $figure/t:graphic/@height
	let $url := concat("https://betamasaheft.eu/iiif/", $link, "/info.json")
	let $uri := concat("https://betamasaheft.eu/iiif/", $link)
	let $mainID := $figure/ancestor::t:TEI/@xml:id
	let $id := concat($mainID, "graphic")
	return (: if the link ends with .svg :) if (matches($link, "\.svg$")) then
		<div
			id="{ $id }"
			style="height:{
				if ($height) then
					$height
				else
					"100%"
			}"
		>
			{ doc($link) }
			<div class="caption w3-margin-left w3-tiny">{ viewItem:TEI2HTML($figure/t:graphic/t:desc) }</div>
		</div>

	else if (contains($link, "http")) then
		<div id="{ $id }">
			<span><a href="{ $link }"><img src="{ $link }" style="height:{ $height }" /></a></span>
			<div class="caption w3-margin-left w3-tiny">{ viewItem:TEI2HTML($figure/t:graphic/t:desc) }</div>
		</div>
	else if ($figure/t:graphic/@n) then
		let $n := $figure/t:graphic/@n
		let $urls :=
			for $f in 1 to $n
			return '"' || replace($url, "/info.json", concat(format-number(., "000"), ".tif/info.json")) || '"'
		return <div id="{ $id }">
			<div id="openseadragon{ $id }" style="height:300px" />
			<div class="caption w3-margin-left w3-tiny">{ viewItem:TEI2HTML($figure/t:graphic/t:desc) }</div>
			<script type="text/javascript">
				{
					'OpenSeadragon({
                           id: "openseadragon' ||
						$id ||
						'",
                           prefixUrl: "resources/js/external/openseadragon/images/",
                           preserveViewport: true,
                           visibilityRatio:    1,
                           minZoomLevel:       1,
                           defaultZoomLevel:   1,
                        sequenceMode :true,
                        tileSources:   [' ||
						string-join($urls, ", ") ||
						"]
                           });"
				}
			</script>
		</div>
	else
		<div id="{ $id }">
			<div id="{ $id }" style="height:300px">
				<a href="{ $uri || "/full/1424,/0/default.jpg" }">
					<img src="{ $uri || "/full/356,/0/default.jpg" }" style="height:300px" />
				</a>
			</div>
			<div class="caption w3-margin-left w3-tiny">{ viewItem:TEI2HTML($figure/t:graphic/t:desc) }</div>
			<!--       <script
                    type="text/javascript">
                    {
                        'OpenSeadragon({
                           id: "openseadragon' || $id || '",
                           prefixUrl: "resources/js/external/openseadragon/images/",
                           preserveViewport: true,
                           visibilityRatio:    1,
                           minZoomLevel:       1,
                           defaultZoomLevel:   1,
                        sequenceMode :true,
                        tileSources:   ['
                        || $url ||
                        ']
                           });'
                    }
                </script>-->
		</div>
};

declare %private function viewItem:supportDesc($node) {
	(
		<h2>Physical Description { viewItem:headercontext($node) }</h2>,
		if ($node/parent::t:objectDesc/@form) then (
			<h3>Form of support { viewItem:headercontext($node) }</h3>,
			<p>
				{
					if ($node//t:material/@key) then
						for $m in $node//t:material
						let $mk := string($m/@key)
						return <span
							class="w3-tag w3-gray"
							property="http://www.cidoc-crm.org/cidoc-crm/P46_is_composed_of"
							resource="{ $config:appUrl }/material/{ $mk }"
						>{ concat(upper-case(substring($mk, 1, 1)), substring($mk, 2), " ") }</span>
					else (
					)
				}
				<span class="w3-tag w3-red" typeof="{ $config:appUrl }/{ $node/parent::t:objectDesc/@form }">
					{ string($node/parent::t:objectDesc/@form) }
				</span>
			</p>
		) else (
		),
		viewItem:TEI2HTML($node/node())
	)
};

declare %private function viewItem:layoutDesc($node) {
	<div rel="http://purl.org/dc/terms/hasPart">
		<h3>Layout { viewItem:headercontext($node) }</h3>
		{ viewItem:TEI2HTML($node/t:summary) }
		{
			for $l in $node/t:layout[not(viewItem:is-computed-catalogue(.))]
			order by $l/position()
			return viewItem:layout($l)
		}
	</div>
};

declare %private function viewItem:palaeography($node) {
	<div rel="http://purl.org/dc/terms/hasPart">
		<h3>Palaeography { viewItem:headercontext($node) }</h3>
		{
			for $h in $node/t:handNote
			return <li class="nodot" id="{ $h/@xml:id }">
				{ <h4>Hand { substring-after($h/@xml:id, "h") }</h4> }
				{
					if ($h/@corresp) then
						<p>Hand of <a href="{ viewItem:entityHref($h/@corresp) }">{ substring-after($h/@corresp, "#") }</a></p>
					else (
					)
				}
				{ viewItem:headercontext($node) }
				{
					if ($h/t:persName[@role = "scribe"]) then
						<p>Scribe: { viewItem:TEI2HTML($h/t:persName[@role = "scribe"]) }</p>
					else (
					)
				}
				{ <p>Script: { string($h/@script) }</p> }
				{ <p>{ viewItem:TEI2HTML($h/t:seg[@type = "script"]) }</p> }
				{
					if ($h/t:seg[@type = "ink"]) then
						<p>Ink: { viewItem:TEI2HTML($h/t:seg[@type = "ink"]) }</p>
					else (
					)
				}
				{
					if ($h/t:seg[@type = "rubrication"]) then
						<p>Rubrication: { viewItem:TEI2HTML($h/t:seg[@type = "rubrication"]) }</p>
					else (
					)
				}
				{
					if ($h/t:date) then
						<p>Date: { viewItem:TEI2HTML($h/t:date) }</p>
					else (
					)
				}
				{ viewItem:TEI2HTML($h/node()[empty(self::t:seg)][empty(self::t:list)]) }
				{
					if ($h/t:list[@type = "abbreviations"]) then (
						<h4>Abbreviations</h4>, <ul>{ viewItem:TEI2HTML($h/t:list[@type = "abbreviations"]/node()) }</ul>
					) else (
					)
				}
			</li>
		}
	</div>
};

declare %private function viewItem:layoutdimensionunit($dim) {
	(<span class="lead">{ $dim/text() }</span>, string-join($dim/parent::t:*/@unit))
};

declare %private function viewItem:layout($node) {
	if (viewItem:is-computed-catalogue($node)) then (
	) else
		let $pos := index-of($node/parent::*/t:layout[not(viewItem:is-computed-catalogue(.))], $node)[1]
		return <div id="layout{ $pos }" resource="{ $config:appUrl }/{ $node/ancestor::t:TEI/@xml:id }#layout{ $pos }">
			<h4>Layout note { $pos }
				{
					if ($node/t:locus) then (
						"(", viewItem:TEI2HTML($node/t:locus), ")"
					) else (
					)
				}
			</h4>
			{
				if ($node/@columns) then
					<p>Number of columns: { string($node/@columns) }</p>
				else (
				)
			}
			{
				if ($node/@writtenLines) then
					<p>Number of lines: {
							if (contains($node/@writtenLines, " ")) then
								replace($node/@writtenLines, " ", "-")
							else
								string($node/@writtenLines)
						}
					</p>
				else (
				)
			}
			{
				if (viewItem:catalogue-dimensions($node)) then
					<div class="w3-responsive">
						<table class="w3-table w3-hoverable">
							<tr>
								<td>H</td>
								<td>{ viewItem:layoutdimensionunit(viewItem:catalogue-dimensions($node)/t:height) }</td>
							</tr>
							<tr><td>W</td><td>{ viewItem:layoutdimensionunit(viewItem:catalogue-dimensions($node)/t:width) }</td></tr>
							{
								if (viewItem:catalogue-dimensions($node)[not(@type = "margin")]/t:dim[@type = "intercolumn"]) then
									<tr>
										<td>Intercolumn</td>
										<td>
											{
												viewItem:layoutdimensionunit(
													viewItem:catalogue-dimensions($node)[not(@type = "margin")]/t:dim[@type = "intercolumn"]
												)
											}
										</td>
									</tr>
								else (
								)
							}
							{
								if (viewItem:catalogue-dimensions($node)[@type = "margin"]/t:dim[@type]) then (
									<tr><td><b>Margins</b></td><td /></tr>,
									for $margin in viewItem:catalogue-dimensions($node)[@type = "margin"]/t:dim[@type]
									return <tr><td>{ string($margin/@type) }</td><td>{ viewItem:layoutdimensionunit($margin) }</td></tr>
								) else (
								)
							}
						</table>
					</div>
				else (
				)
			}
			{
				if ($node/t:note) then
					viewItem:TEI2HTML($node/t:note)
				else (
				) (: ,
            let $topmargin := if ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'top'][1]/text()) then
                ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'top'][1])
            else
                ('0')
            let $bottomargin := if ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'bottom'][1]/text()) then
                ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'bottom'][1])
            else
                ('0')
            let $rightmargin := if ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'right'][1]/text()) then
                ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'right'][1])
            else
                ('0')
            let $leftmargin := if ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'left'][1]/text()) then
                ($node/t:dimensions[not(@xml:lang)][@type = 'margin'][1]/t:dim[@type = 'left'][1])
            else
                ('0')
            let $textwidth := $node/t:dimensions[not(@xml:lang)][not(@type)][1]/t:width[1][not(contains(text(), '-'))]
            let $heighText := $node/t:dimensions[not(@xml:lang)][not(@type)][1]/t:height[1][not(contains(text(), '-'))]
            let $totalHeight := if ($node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer' and @unit = 'mm'][not(contains(text(), '-'))]/t:height/text() or
            $node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer'][not(contains(text(), '-'))]/t:height[@unit = 'mm']/text()) then
                (max($node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer']/t:height))
            else
                0
            let $totalwidth := if ($node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer' and @unit = 'mm'][not(contains(text(), '-'))]/t:width/text() or
            $node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer'][not(contains(text(), '-'))]/t:width[@unit = 'mm']/text())
            then
                (max($node/ancestor::t:TEI//t:dimensions[not(@xml:lang)][@type = 'outer']/t:width))
            else
                0
            let $computedheight := number($heighText) + number($bottomargin) + number($topmargin)
            let $computedwidth := number($textwidth) + number($rightmargin) + number($leftmargin)
            let $currentMsPart := if ($node/ancestor::t:msPart[1]) then
                substring-after($node/ancestor::t:msPart[1]/@xml:id, 'p')
            else
                ' main part'
            return
            if ($node/t:dimensions)
            then
                (<button
                    type="button"
                    class="w3-button w3-gray"
                    onclick="openAccordion('layoutreport{$currentMsPart}')">Layout
                    report</button>,
                <div
                    class="report w3-container w3-hide"
                    id="layoutreport{$currentMsPart}">
                    <p>Ms {concat(exptit:printTitle($node/ancestor::t:TEI/@xml:id), $currentMsPart)}</p>
                    {
                        if (number($computedheight) gt number($totalHeight))
                        then
                            <span>has a sum of layout height of {$computedheight}mm which is greater than the
                                object height of {$totalHeight}mm </span>

                        else
                            ()
                    }
                    {
                        if (number($computedwidth) gt number($totalwidth))
                        then
                            <span>has a sum of layout width of {$computedwidth}mm which is greater than the
                                object height of {$totalwidth}mm </span>

                        else
                            ()
                    }
                    {
                        if (not((number($computedheight) gt number($totalHeight)) or (number($computedwidth) gt number($totalwidth)))) then
                            <span> looks ok for measures computed width is:
                                {$computedwidth}mm, object width
                                is: {$totalwidth}mm, computed height
                                is: {$computedheight}mm and object
                                height is: {$totalHeight}mm.
                                {
                                    if (number($topmargin) = 0 or number($bottomargin) = 0 or
                                    number($rightmargin) = 0 or number($leftmargin) = 0 or
                                    number($totalHeight) = 0 or number($totalwidth) = 0)
                                    then
                                        <span>but the following values are recognized as empty:
                                            {
                                                if (number($topmargin) = 0) then
                                                    'top margin'
                                                else
                                                    ()
                                            }
                                            {
                                                if (number($bottomargin) = 0) then
                                                    'bottom margin'
                                                else
                                                    ()
                                            }
                                            {
                                                if (number($rightmargin) = 0) then
                                                    'right margin'
                                                else
                                                    ()
                                            }
                                            {
                                                if (number($leftmargin) = 0) then
                                                    'left margin'
                                                else
                                                    ()
                                            }
                                            {
                                                if (number($totalHeight) = 0) then
                                                    'object height'
                                                else
                                                    ()
                                            }
                                            {
                                                if (number($totalwidth) = 0) then
                                                    'object width'
                                                else
                                                    ()
                                            }</span>
                                    else
                                        ()
                                }</span>
                        else
                            ()
                    }
                </div>
                )
                else
                () :)
			}
			{
				if ($node//t:ab[@type = "ruling"]) then (
					<h5>Ruling { viewItem:headercontext($node) }</h5>,
					<ul>
						{
							for $ruling in $node//t:ab[@type = "ruling"]
							return <li>
								{
									if ($ruling/@subtype) then
										"(Subtype: " || string($ruling/@subtype) || ")"
									else (
									)
								}
								{
									if ($ruling/@subtype = "pattern") then
										let $regex := "(([A-Z\d\-]+)/([A-Z\d\-]+)/([A-Z\d\-]+)/([A-Z\d\-]+))"
										let $analyze := analyze-string($ruling, $regex)
										for $m in $analyze/node()
										return if ($m/name() = "match") then
											let $muzerelle := "http://palaeographia.org/muzerelle/regGraph2.php?F="
											let $formula := $m/s:group[@nr = "1"]//text()
											return <a href="{ concat($muzerelle, string-join($formula)) }" target="_blank">{ $formula }</a>
										else
											$m/text()
									else
										viewItem:TEI2HTML($ruling/node())
								}
							</li>
						}
					</ul>
				) else (
				)
			}
			{
				if ($node//t:ab[@type = "pricking"]) then (
					<h5>Pricking { viewItem:headercontext($node) }</h5>,
					<ul>
						{
							for $ruling in $node//t:ab[@type = "pricking"]
							return <li>
								{
									if ($ruling/@subtype) then
										"(Subtype: " || string($ruling/@subtype) || ")"
									else (
									)
								}
								{ viewItem:TEI2HTML($ruling/node()) }
							</li>
						}
					</ul>
				) else (
				)
			}
			{
				if (
					$node//t:ab[@type != "pricking"][@type != "ruling"][@type != "punctuation"][@type != "CruxAnsata"][@type !=
						"ChiRho"][@type != "coronis"]
				) then (
					<h5>Other { viewItem:headercontext($node) }</h5>,
					<ul>
						{
							for $ruling in
								$node//t:ab[@type != "pricking"][@type != "ruling"][@type != "punctuation"][@type !=
									"CruxAnsata"][@type != "ChiRho"][@type != "coronis"]
							return <li>
								{
									if ($ruling/@subtype) then
										"(Subtype: " || string($ruling/@subtype) || ")"
									else (
									)
								}
								{ viewItem:TEI2HTML($ruling/node()) }
							</li>
						}
					</ul>
				) else (
				)
			}
			{
				if ($node//t:ab[not(@type)]) then (
					<h5 style="color:red;">
						<code>ab</code> element without <code>@type</code> in layout { viewItem:headercontext($node) }
					</h5>,
					<ul>
						{
							for $ruling in $node//t:ab[not(@type)]
							return <li>
								<b style="color:red;">This ab element does not have a required type.</b>
								{
									if ($ruling/@subtype) then
										"(Subtype: " || string($ruling/@subtype) || ")"
									else (
									)
								}
								{ viewItem:TEI2HTML($ruling/node()) }
							</li>
						}
					</ul>
				) else (
				)
			}
			{
				if (
					$node//t:ab[@subtype = "Executed"] or $node//t:ab[@subtype = "Usage"] or $node//t:ab[@subtype = "Dividers"]
				) then (
					<h4>Punctuation { viewItem:headercontext($node) }</h4>,
					for $punctuation in
						($node//t:ab[@subtype = "Executed"] | $node//t:ab[@subtype = "Usage"] | $node//t:ab[@subtype = "Dividers"])
					return <p>{ string($punctuation/@subtype) || ": " }{ viewItem:TEI2HTML($punctuation/node()) }</p>
				) else (
				)
			}
			{
				if ($node//t:ab[@type = "punctuation"][not(@subtype)]) then
					for $n in $node//t:ab[@type = "punctuation"][not(@subtype)]
					return viewItem:TEI2HTML($n)
				else (
				)
			}
			{
				for $ab in ("CruxAnsata", "coronis", "ChiRho")
				return if ($node//t:ab[@type = $ab][not(@subtype)]) then (
					<h4>{ $ab }</h4>, <p>Yes { viewItem:TEI2HTML($node//t:ab[@type = $ab][not(@subtype)]) }</p>
				) else (
				)
			}
		</div>
};

declare %private function viewItem:ab($node as element(t:ab)) {
	if ($node/ancestor::t:div[@type = "edition"]) then
		<div class="w3-container">
			{
				if ($node/t:title/t:ref[1][@target]) then
					<h3><a href="{ string($node/t:title[1]/@target) }" target="_blank">{ string($node/t:title) }</a></h3>
				else (
				)
			}
			{
				if ($node/t:title/t:ref[1][@target]) then
					viewItem:TEI2HTML($node/node()[not(self::t:title)])
				else
					viewItem:TEI2HTML($node/node())
			}
		</div>
	else if ($node/ancestor::t:div[@subtype = "Psalmus"]) then
		<div class="w3-container">
			<h3><a href="{ $node/t:title/t:ref/@target }">{ viewItem:TEI2HTML($node/t:title) }</a></h3>
			{ viewItem:TEI2HTML($node/t:l) }
		</div>
	else
		<p>
			{
				if ($node/@type) then (
					<b>
						{
							if ($node/@type = "script") then
								string($node/parent::t:handNote/@script)
							else
								string($node/@type)
						}
					</b>,
					": "
				) else (
				)
			}
			{ viewItem:TEI2HTML($node/node()) }
		</p>
};

declare %private function viewItem:abbr($node as element(t:abbr)) {
	(
		viewItem:TEI2HTML($node/node()),
		if (not($node/ancestor::t:expand)) then
			"(- - -)"
		else (
		)
	)
};

declare %private function viewItem:acquisition($node as element(t:acquisition)) {
	(<h3>Acquisition</h3>, <p>{ viewItem:TEI2HTML($node/node()) }</p>)
};

declare %private function viewItem:adminInfo($node as element(t:adminInfo)) {
	(
		if ($node/t:note) then
			<h2>Administrative Information</h2>
		else (
		),
		viewItem:TEI2HTML($node/node())
	)
};

declare %private function viewItem:altIdentifier($node as element(t:altIdentifier)) {
	(
		<p>Also identified as</p>,
		for $idno in $node/t:idno
		return <span content="{ $idno/text() }" property="http://www.cidoc-crm.org/cidoc-crm/P1_is_identified_by">
			{ $idno/text() }
		</span>,
		viewItem:TEI2HTML($node/node()[not(self::t:idno)])
	)
};

declare %private function viewItem:cit($node as element(t:cit)) {
	("“", viewItem:TEI2HTML($node/node()), "”")
};

declare %private function viewItem:custEvent($node) {
	if ($node/@type = "restorations") then
		<p class="w3-large">
            This manuscript has {
				if ($node/@subtype = "none") then
					"no"
				else
					string($node/@subtype)
			} restorations.</p>
	else (
	)
};

declare %private function viewItem:collectionelement($node) {
	<p>Collection: { $node/text() }</p>
};

declare %private function viewItem:handDesc($node) {
	<div resource="{ $config:appUrl }/{ $node/ancestor::t:TEI/@xml:id }/hand/{ $node/@xml:id }">
		{
			attribute typeof {
				if ($node/@script) then (
					$config:appUrl || "/scripts/" || string($node/@script)
				) else (
				),
				$config:appUrl || "/hand",
				"https://w3id.org/sdc/ontology#UniMain"
			}
		}
		<h6 id="{ $node/@xml:id }" style="scroll-margin-top: 64px;">Hand { viewItem:headercontext($node) }
			{
				if ($node/@corresp) then (
					"(",
					for $c in viewItem:makeSequence($node/@corresp)
					let $type := switch ($c)
						case starts-with(., "#q") return
							"quire"
						case starts-with(., "#a") return
							"addition"
						case starts-with(., "#i") return
							"content item"
						case starts-with(., "#b") return
							"binding"
						case starts-with(., "#d") return
							"decoration"
						default return
							$c
					return (
						<a href="{ $c }">{ $type }{ substring-after($c, "#") }</a>,
						<span
							property="http://purl.org/dc/terms/relation"
							resource="https://betamasaheft/{ $node/ancestor::t:TEI/@xml:id }/{ $type }/{
								substring-after($c, "#")
							}" />
					),
					")"
				) else (
				)
			}
		</h6>
	</div>
};

(: taken out what repeated the palaeography section above :)

declare %private function viewItem:foliation($node as element(t:foliation)) {
	(<h3>Foliation { viewItem:headercontext($node) }</h3>, <p>{ viewItem:TEI2HTML($node/node()) }</p>)
};

declare %private function viewItem:condition($node as element(t:condition)) {
	(
		<h3>State of preservation { viewItem:headercontext($node) }</h3>,
		<p>{ string($node/@key) }</p>,
		<h4>Condition</h4>,
		<p>{ viewItem:TEI2HTML($node/node()) }</p>
	)
};

declare %private function viewItem:dimensions($node as element(t:dimensions)) {
	if (viewItem:is-computed-catalogue($node)) then (
	) else (
		<h5>Dimensions {
				if ($node/@type) then
					"(" || string($node/@type) || ")"
				else (
				)
			}
			{ viewItem:headercontext($node) }
		</h5>,
		<div class="w3-responsive">
			<table class="w3-table w3-hoverable">
				{
					if ($node[@type = "margin"]/t:dim[@type]) then (
						<tr><td><b>Margins</b></td><td /></tr>,
						for $margin in $node[@type = "margin"]/t:dim[@type]
						return <tr><td>{ string($margin/@type) }</td><td>{ viewItem:layoutdimensionunit($margin) }</td></tr>
					) else (
					)
				}
				{ (: for EMML with dim :)
					if ($node[not(contains(@type, "margin"))]/t:dim) then
						for $dim in $node/t:dim
						return <tr>{ string($dim) }</tr>
					else (
					)
				}
				{
					if ($node/t:height) then
						<tr><td>Height</td><td>{ viewItem:layoutdimensionunit($node/t:height) }</td></tr>
					else (
					)
				}
				{
					if ($node/t:width) then
						<tr><td>Width</td><td>{ viewItem:layoutdimensionunit($node/t:width) }</td></tr>
					else (
					)
				}
				{
					if ($node/t:depth) then
						<tr><td>Depth</td><td>{ viewItem:layoutdimensionunit($node/t:depth) }</td></tr>
					else (
					)
				}
				{
					if ($node[not(@type = "margin")]/t:dim[@type = "intercolumn"]) then
						<tr>
							<td>Intercolumn</td>
							<td>
								{
									viewItem:layoutdimensionunit(
										$node/t:dimensions[not(@xml:lang)][not(@type = "margin")]/t:dim[@type = "intercolumn"]
									)
								}
							</td>
						</tr>
					else (
					)
				}
			</table>
		</div>
	)
};

declare %private function viewItem:extent($node as element(t:extent)) {
	<h4>Extent { viewItem:headercontext($node) }</h4>,
	<div rel="http://purl.org/dc/terms/hasPart">
		<span content="{ $node/t:measure[1][@unit = "leaf"][not(@type)] }" property="{ $config:appUrl }/hasTotalLeaves" />
		{ viewItem:TEI2HTML($node/node()) }
	</div>
};

declare %private function viewItem:decoDesc($node) {
	<div id="deco" rel="http://purl.org/dc/terms/hasPart">
		<h2>Decoration { viewItem:headercontext($node) }</h2>
		<p>{ viewItem:TEI2HTML($node/t:summary) }</p>
		{
			if ($node/t:decoNote[@type = "rubrication"]) then (
				<h3>Rubrication</h3>,
				<ol>
					{
						for $r in $node/t:decoNote[@type = "rubrication"]
						return viewItem:decoNoteItem($node, $r)
					}
				</ol>
			) else (
			)
		}
		{
			if ($node/t:decoNote[@type = "frame"]) then (
				<h3>Frame notes</h3>,
				<ol>
					{
						for $r in $node/t:decoNote[@type = "frame"]
						return viewItem:decoNoteItem($node, $r)
					}
				</ol>
			) else (
			)
		}
		{
			if ($node/t:decoNote[@type = "miniature"]) then (
				<h3>Miniatures notes</h3>,
				<ol>
					{
						for $r in $node/t:decoNote[@type = "miniature"]
						return viewItem:decoNoteItem($node, $r)
					}
				</ol>
			) else (
			)
		}
		{
			if (
				$node/t:decoNote[not(ancestor::t:binding)][@type != "rubrication"][@type != "miniature"][@type != "frame"]
			) then (
				<h3>Other Decorations</h3>,
				<ol>
					{
						for $r in
							$node/t:decoNote[not(ancestor::t:binding)][@type != "rubrication"][@type != "miniature"][@type != "frame"]
						return viewItem:decoNoteItem($node, $r)
					}
				</ol>
			) else (
			)
		}
	</div>
};

declare %private function viewItem:decoNoteItem($node, $r) {
	<li
		id="{ $r/@xml:id }"
		resource="{ $config:appUrl }/{ $node/ancestor::t:TEI/@xml:id }/decoration/{ $node/@xml:id }"
		style="scroll-margin-top: 64px;"
	>
		{
			attribute typeof {
				for $type in $r//t:term/@key
				return ("http://betamasaheft.eu/ontology/" || $type),
				for $type in $r/@type
				return ("http://betamasaheft.eu/ontology/" || $type)
			}
		}
		{ string($r/@type) }:
        { viewItem:TEI2HTML($r/node()) }
	</li>
};

declare %private function viewItem:colophon($node as element(t:colophon)) {
	(
		<hr class="colophon" />,
		<h3 id="{ $node/@xml:id }" style="scroll-margin-top: 64px;">
			{
				if ($node/@type) then
					string($node/@type)
				else
					"Colophon"
			}
		</h3>,
		<p>{ viewItem:TEI2HTML($node/t:locus) }</p>,
		<p>
			{
				viewItem:TEI2HTML(
					$node/node()[not(self::t:note)][not(self::t:foreign)][not(self::t:listBibl)][not(self::t:locus)]
				)
			}
		</p>,
		if ($node/t:foreign) then
			for $t in $node/t:foreign
			return <p lang="{ $t/@xml:lang }">
				<b>Translation { viewItem:fulllang($t/@xml:lang) }: </b>
				{ viewItem:TEI2HTML($t/node()) }
			</p>
		else (
		),
		if ($node/t:note) then
			<p>{ viewItem:TEI2HTML($node/t:note) }</p>
		else (
		),
		if ($node/t:listBibl) then
			<p>{ viewItem:TEI2HTML($node/t:listBibl) }</p>
		else (
		)
	)
};

declare %private function viewItem:bindingDesc($node) {
	(
		<h3>Binding { viewItem:headercontext($node) }</h3>,
		if ($node/t:binding/@contemporary) then (
			<h4>
				{
					if ($node/t:binding/@contemporary = "true") then
						"Original: yes"
					else if ($node/t:binding/@contemporary = "false") then
						"Original: no"
					else
						concat("Origin: ", string($node/t:binding/@contemporary))
				}
			</h4>
		) else (
		),
		<p id='b1'>{ viewItem:TEI2HTML($node/t:binding/t:decoNote[@xml:id = "b1"]) }</p>,
		if ($node//t:decoNote[@type = "bindingMaterial"]) then (
			for $bo in $node/t:binding/t:decoNote[@type = "bindingMaterial"]
			return (
				<h4 id="{ $bo/@xml:id }">Binding material</h4>,
				for $m in $bo/t:material/@key
				return <p>{ string($m) }</p>,
				<p>{ viewItem:TEI2HTML($bo/node()) }</p>
			)
		) else (
		),
		for $b in $node/t:binding/t:decoNote[not(@type = "Other")][not(@type = "bindingMaterial")][not(@xml:id = "b1")]
		return (
			<h4 id="{ $b/@xml:id }">
				{
					if ($b/@type = "SewingStations") then
						"Sewing stations"
					else if ($b/@type) then
						functx:capitalize-first(string($b/@type))
					else (
					)
				}
			</h4>,
			viewItem:TEI2HTML($b/node())
		),
		if ($node/t:binding/t:decoNote[@type = "Other"]) then (
			<h4>More details</h4>,
			for $bo in $node/t:binding/t:decoNote[@type = "Other"]
			return <p>{ viewItem:TEI2HTML($bo/node()) }</p>
		) else (
		)
	)
};

declare %private function viewItem:accMat($node as element(t:accMat)) {
	(<h3>Accompanying Material</h3>, <p>{ viewItem:TEI2HTML($node/node()) }</p>)
};

declare %private function viewItem:revisionDesc($node) {
	<ul>
		{
			for $change in $node/t:change
			return <li>{ $change/text() }</li>
		}
	</ul>
};

declare %private function viewItem:additions($node) {
	<div id="additiones" rel="http://purl.org/dc/terms/hasPart">
		<h2>Additions { viewItem:headercontext($node) }</h2>
		{
			if ($node/t:note) then
				viewItem:TEI2HTML($node/t:note)
			else (
			)
		}
		<ol>
			{
				for $a in $node//t:item[starts-with(@xml:id, "a")]
				return viewItem:additionItem($a)
			}
		</ol>
		{
			if ($node//t:item[starts-with(@xml:id, "e")]) then (
				<h3>Extras { viewItem:headercontext($node) }</h3>,
				<ol>
					{
						for $a in $node//t:item[starts-with(@xml:id, "e")]
						return viewItem:additionItem($a)
					}
				</ol>
			) else (
			)
		}
	</div>
};

declare %private function viewItem:additionItem($a) {
	<li
		id="{ $a/@xml:id }"
		resource="{ $config:appUrl }/{ $a/ancestor::t:TEI/@xml:id }/addition/{ $a/@xml:id }"
		style="scroll-margin-top: 64px;"
	>
		{
			if ($a/t:desc/@type) then
				attribute typeof { "https://betamasaheft.eu/ontology/" || string($a/t:desc/@type) }
			else (
			)
		}
		<p>
			{ viewItem:TEI2HTML($a/t:locus) }
			{
				if ($a/t:desc/@type) then (
					" (Type: ",
					<a href="{ $config:appUrl }/authority-files/list?keyword={ $a/t:desc/@type }" target="_blank">
						{ string($a/t:desc/@type) }
					</a>,
					<a href="{ $config:appUrl }/additions?type={ $a/t:desc/@type }" target="_blank">
						<i class="far fa-hand-point-left" />
					</a>,
					") "
				) else (
				)
			}
		</p>
		{
			if ($a/@rend) then
				<p>{ string($a/@rend) }</p>
			else (
			)
		}
		{
			if ($a/t:desc) then
				<p>{ viewItem:TEI2HTML($a/t:desc) }</p>
			else (
			)
		}
		{
			if ($a/t:q) then
				viewItem:TEI2HTML($a/t:q)
			else (
			)
		}
		{
			if ($a/t:quote) then
				viewItem:TEI2HTML($a/t:quote)
			else (
			)
		}
		{
			if ($a/text()) then
				viewItem:TEI2HTML($a/text())
			else (
			)
		}
		{
			if ($a/t:note) then
				viewItem:TEI2HTML($a/t:note)
			else (
			)
		}
		{
			if ($a/t:listBibl) then
				viewItem:TEI2HTML($a/t:listBibl)
			else (
			)
		}
	</li>
};

declare %private function viewItem:desc($node as element(t:desc)) {
	if ($node[not(parent::t:relation)][not(parent::t:handNote)]) then
		<p>{ viewItem:TEI2HTML($node/node()) }</p>
	else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:ex($node as element(t:ex)) {
	"(" || $node/text() || ")"
};

declare %private function viewItem:explicit($node as element(t:explicit)) {
	<p lang="{ $node/@xml:lang }">
		<b>
			{
				if ($node/@type = "supplication") then
					"Supplication"
				else if ($node/@type = "subscriptio") then
					"Subscription"
				else
					"Explicit"
			}
			{ viewItem:lang-paren($node/@xml:lang) }:</b>
		{ viewItem:TEI2HTML($node/node()) }
	</p>
};

declare %private function viewItem:faith($node as element(t:faith)) {
	if ($node/text()) then
		$node/text()
	else if (count($node/ancestor::t:TEI//t:catDesc[. = string($node/@type)]) ge 1) then
		$node/ancestor::t:TEI//t:catDesc[. = string($node/@type)]/text()
	else if ($node/@type) then
		string($node/@type)
	else
		"Unknown"
};

declare %private function viewItem:filiation($node as element(t:filiation)) {
	<p><b>Filiation: </b>{ viewItem:TEI2HTML($node/node()) }</p>
};

declare %private function viewItem:forename($node as element(t:forename)) {
	$node/text() || " "
};

declare %private function viewItem:hi($node as element(t:hi)) {
	if ($node/@rend = "ligature") then
		<span class="rend" style="border-top:1px solid">{ viewItem:TEI2HTML($node/node()) }</span>
	else if ($node/@rend = "apices") then
		<sup class="rend">{ viewItem:TEI2HTML($node/node()) }</sup>
	else if ($node/@rend = "underline") then
		<u class="rend">{ viewItem:TEI2HTML($node/node()) }</u>
	else if ($node/@rend = "rubric") then
		<span class="rend rubric">{ viewItem:TEI2HTML($node/node()) }</span>
	else if ($node/@rend = "encircled") then
		<span class="rend encircled">{ viewItem:TEI2HTML($node/node()) }</span>
	else if ($node/@rend = "negative") then
		<span class="rend negative">{ viewItem:TEI2HTML($node/node()) }</span>
	else if ($node/@rend = "reversed") then
		<span class="rend reversed">{ viewItem:TEI2HTML($node/node()) }</span>
	else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:history($node as element(t:history)) {
	(<h2>Origin { viewItem:headercontext($node) }</h2>, <p>{ viewItem:TEI2HTML($node/node()) }</p>)
};

declare %private function viewItem:idno($node as element(t:idno)) {
	<span>{ $node/text() }</span>
};

declare %private function viewItem:incipit($node as element(t:incipit)) {
	<p lang="{ $node/@xml:lang }">
		<b>
			{
				if ($node/@type = "supplication") then
					"Supplication"
				else if ($node/@type = "inscriptio") then
					"Inscriptio"
				else
					"Incipit"
			}
			{ viewItem:lang-paren($node/@xml:lang) }:</b>
		{ viewItem:TEI2HTML($node/node()) }
	</p>
};

declare %private function viewItem:item($node as element(t:item)) {
	<li>{ viewItem:TEI2HTML($node/node()) }</li>
};

declare %private function viewItem:list($node as element(t:list)) {
	if ($node[ancestor::t:abstract or ancestor::t:desc]) then
		<ol>{ viewItem:TEI2HTML($node/node()) }</ol>
	else
		<ul>{ viewItem:TEI2HTML($node/node()) }</ul>
};

declare %private function viewItem:listBibl($node as element(t:listBibl)) {
	(<h4>{ viewItem:biblioHeader($node) }</h4>, <ul class="bibliographyList">{ viewItem:TEI2HTML($node/node()) }</ul>)
};

declare %private function viewItem:measureelement($node as element(t:measure)) {
	<span class="w3-tooltip">
		{
			if ($node/@xml:lang) then (
				attribute lang { $node/@xml:lang }, <span>{ $node/text() }</span>
			) else (: if (contains($node, '+')) then
                    viewItem:measure($node/text())
                else :) if (($node/@quantity)) then
				string($node/@quantity)
			else
				$node/text()
		}
        ({ string($node/@unit) }
		{
			if ($node/@type) then (
				", " || string($node/@type)
			) else (
			)
		})
        {
			if ($node/following-sibling::t:*[1][self::t:locus]) then
				": "
			else if ($node/following-sibling::t:measure[not(@xml:lang)][@unit = "leaf"][@type = "blank"]) then
				", "
			else
				"."
		}
		<span class="w3-text w3-tag">Entered as { $node/text() }</span>
	</span>
};

declare %private function viewItem:msContents($node as element(t:msContents)) {
	(
		<h3>Contents</h3>,
		<div class="accordion" id="contents">{ viewItem:TEI2HTML($node/node()[not(name() = "summary")]) }</div>
	)
};

declare %private function viewItem:note($node as element(t:note)) {
	if ($node/parent::t:placeName) then
		<div class="w3-panel w3-gray">
			{
				if ($node/t:p or $node/ancestor::t:app) then
					viewItem:TEI2HTML($node/node())
				else if (not($node/parent::*:fragment)) then
					<p>{ viewItem:TEI2HTML($node/node()) }</p>
				else
					<p>{ viewItem:TEI2HTML($node/node()) }</p>
			}
			{
				if ($node/@source) then
					<a href="{ $node/@source }">Source <i aria-hidden="true" class="fas fa-link" /></a>
				else (
				)
			}
		</div>
	else if ($node/parent::t:rdg) then (
		" ", <i>{ viewItem:TEI2HTML($node/node()) }</i>, " "
	) else if ($node[@xml:id][@n]) then
		viewItem:footnote($node)
	else
		<span> ({ viewItem:TEI2HTML($node/node()) }) </span>
};

declare %private function viewItem:nationality($node as element(t:nationality)) {
	if ($node/node()) then
		viewItem:TEI2HTML($node/node())
	else
		string($node/@type)
};

declare %private function viewItem:origplace($node as element(t:origPlace)) {
	(
		<p><b>Original Location: </b>{ viewItem:TEI2HTML($node/node()) }</p>,
		<p>{ viewItem:TEI2HTML($node/parent::t:origin/t:provenance) }</p>
	)
};

declare %private function viewItem:provenance($node as element(t:provenance)) {
	(<h3>Provenance</h3>, <p>{ viewItem:TEI2HTML($node/node()) }</p>)
};

declare %private function viewItem:ptr($node as element(t:ptr)) {
	if ($node[starts-with(@target, "#")]) then
		viewItem:footnoteptr($node)
	else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:qelement($node as element(t:q)) {
	if ($node/parent::t:desc) then
		<span lang="{ $node/@xml:lang }">
			{
				if ($node/ancestor::t:decoNote) then
					"Legend: "
				else (
				)
			}
			{
				if ($node/text()) then (
					"(", string($node/@xml:lang), ") "
				) else (
					"Text in ", viewItem:fulllang($node/@xml:lang)
				)
			}
			{ viewItem:TEI2HTML($node/node()) }
		</span>
	else
		<p lang="{ $node/@xml:lang }">
			{
				if ($node/ancestor::t:decoNote) then
					"Legend: "
				else (
				)
			}
			{
				if ($node/text()) then (
					"(", string($node/@xml:lang), ") "
				) else (
					"Text in ", viewItem:fulllang($node/@xml:lang)
				)
			}
			{ viewItem:TEI2HTML($node/node()) }
		</p>
};

(:~
 : Manuscript repository chip. Link body via entity-html (catalog when empty).
 : Public for XQSuite.
 : @see viewItem:entity-html
 : @see https://github.com/BetaMasaheft/BetMasWeb/issues/313
 :)
declare function viewItem:repository($node as element(t:repository)) {
	<a
		class="w3-tag w3-gray w3-margin-top"
		href="{ viewItem:entityHref($node/@ref) }"
		property="http://www.cidoc-crm.org/cidoc-crm/P55_has_current_location"
		resource="{ $node/@ref }"
		role="button"
		target="_blank"
	>{ viewItem:entity-html($node, $node/node()) }</a>
};

declare %private function viewItem:roleName($node as element(t:roleName)) {
	if ($node[not(parent::t:persName)]) then
		<a
			xmlns="http://www.w3.org/1999/xhtml"
			class="AttestationsWithSameRole"
			data-value="{ string($node) }"
			href="/xpath.html?xpath=%24config%3Acollection-root%2F%2Ft%3AroleName%5Bcontains%28.%2C%27{
				$node/text()
			}%27%29%5D"
		>{ concat(string($node), " ") }<sup>{ string($node/@type) }</sup></a>
	else
		<span xmlns="http://www.w3.org/1999/xhtml" class="w3-tooltip">
			{ concat(string($node), " ") }
			<span class="w3-text"><sup>role: { string($node/@type) }</sup></span>
		</span>
};

declare %private function viewItem:rs($node as element(t:rs)) {
	if ($node/@type = "inline") then
		<img alt="Region of image from { $node/t:graphic/@url }" src="{ $node/t:graphic/@url }" />
	else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:rubric($node as element(t:rubric)) {
	<p lang="{ $node/@xml:lang }"><b>Rubric { string($node/@xml:lang) }: </b>{ viewItem:TEI2HTML($node/node()) }</p>
};

declare %private function viewItem:sealDesc($node as element(t:sealDesc)) {
	(<h3>Seals { viewItem:headercontext($node) }</h3>, viewItem:TEI2HTML($node/node()))
};

declare %private function viewItem:seg($node as element(t:seg)) {
	if ($node/@ana) then
		<span class="{ substring-after($node/@ana, "#") }">{ viewItem:TEI2HTML($node/node()) }</span>
	else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:surname($node as element(t:surname)) {
	$node/text() || " "
};

declare %private function viewItem:signatures($node as element(t:signatures)) {
	(
		$node/text(),
		if ($node/t:note) then (
			"-", viewItem:TEI2HTML($node/t:note)
		) else (
		)
	)
};

declare %private function viewItem:surrogates($node as element(t:surrogates)) {
	(<h2>Surrogates</h2>, viewItem:TEI2HTML($node/node()))
};

declare %private function viewItem:textLang($node as element(t:textLang)) {
	<p>
		<b>Language of the text: </b>
		<span property="http://purl.org/dc/elements/1.1/language">
			{
				if ($node/@xml:lang) then
					viewItem:fulllang($node/@xml:lang)
				else
					viewItem:fulllang($node/@mainLang)
			}
		</span>
		{
			if ($node/@otherLangs) then (
				" and ", viewItem:fulllang($node/@otherLangs)
			) else (
			)
		}
	</p>
};

declare %private function viewItem:term($node as element(t:term)) {
	let $term := if ($node/text()) then
		viewItem:TEI2HTML($node/node())
	else
		string($node/@key)
	return <b>
		{ $term }
		<a href="{ viewItem:entityHref($node/@key) }" target="_blank">
			<sup><i aria-hidden="true" class="fas fa-info-circle" /></sup>
		</a>
	</b>
};

declare %private function viewItem:watermark($node as element(t:watermark)) {
	if ($node/parent::t:support[t:material[@key = "parchment"]]) then (
	) else (
		<h3>Watermark</h3>,
		<p>
			{
				if ($node != "") then
					viewItem:TEI2HTML($node/node())
				else
					"No"
			}
		</p>
	)
};

declare %private function viewItem:label($node as element(t:label)) {
	if ($node/parent::t:div[@subtype = "Psalmus"]) then (
	) else
		viewItem:TEI2HTML($node/node())
};

declare %private function viewItem:lb($node as element(t:lb)) {
	if ($node/parent::t:ab) then (
		if ($node/@break) then
			"|"
		else (
			" |", <sup id="{ viewItem:DTSpartID($node) }">{ $node/@n }</sup>, " "
		)
	) else if ($node[ancestor::t:ab][parent::t:placeName or parent::t:persName or parent::t:w]) then (
		if ($node/@break) then
			"|"
		else (
			" |", <sup id="{ viewItem:DTSpartID($node) }">{ $node/@n }</sup>, " "
		)
	) else if ($node[parent::t:l][not(parent::t:ab)] and $node/preceding-sibling::text()) then (
		<br />
	) else if (
		$node[not(parent::t:ab)][not(parent::t:l)][not(parent::t:w)][not(parent::t:persName)][not(parent::t:placeName)]
	) then (
		let $line := $node/@n
		return (
			<br />,
			if (number($node/@n) and $node/@n mod number(5) = 0 and not($node/@n = 0)) then (
				string($node/@n), <span style="padding-left: 5em;" />
			) else
				<span style="padding-left: 5em;" />
		)
	) else (
	)
};

declare %private function viewItem:cb($node as element(t:cb)) {
	("|", <sup id="{ viewItem:DTSpartID($node) }">{ $node/@n }</sup>)
};

declare %private function viewItem:handShift($node as element(t:handShift)) {
	<sub><a href="{ $node/@new }">{ substring-after($node/@new, "#") }</a></sub>
};

declare %private function viewItem:surplus($node as element(t:surplus)) {
	let $content := viewItem:TEI2HTML($node/node())
	let $resp := viewItem:tipResp($node/@resp, "resp:")
	return <span class="w3-tooltip">
		{ "{", $content, "}" }
		{
			if ($resp) then
				<span class="w3-text w3-tag w3-small">{ $resp }</span>
			else (
			)
		}
	</span>
};

declare %private function viewItem:space($node as element(t:space)) {
	let $resp := viewItem:tipResp($node/@resp, "resp:")
	return <span class="w3-tooltip">
		{
			if ($node/@reason = "rubrication") then
				concat("(", $node/@quantity, " ", $node/@unit, " left for rubrication and never filled)")
			else
				concat("(", $node/@quantity, " ", $node/@unit, " unfilled space)")
		}
		{
			if ($resp) then
				<span class="w3-text w3-tag w3-small">{ $resp }</span>
			else (
			)
		}
	</span>
};

declare %private function viewItem:choice($node as element(t:choice)) {
	let $id := generate-id($node)
	let $sic := $node/t:sic[1]
	let $corr := $node/t:corr[1]
	let $orig := $node/t:orig
	let $sicHTML := viewItem:TEI2HTML($sic)
	let $corrHTML := string-join(viewItem:TEI2HTML($corr), "")
	let $resp := ($node/@resp, $corr/@resp)[1]
	return <span class="w3-tooltip">
		{
			if ($sic and $corr) then (
				<b>{ $corrHTML }</b>,
				<script type="text/javascript">
					{
						"$('#" ||
							$id ||
							"').on('click', function() {
            $(this).html($(this).html() == '" ||
							$corrHTML ||
							"' ? '" ||
							concat($sicHTML, "(!)") ||
							"' : '" ||
							$corrHTML ||
							"');
            });"
					}
				</script>
			) else if ($sic and $orig) then (
				"{", $orig/string(), "}"
			) else (
				viewItem:TEI2HTML($node/node())
			)
		}
		<span class="w3-text w3-tag w3-small">
			{
				if ($resp) then (
					$sicHTML, " ", viewItem:tipResp($resp, "corrected by")
				) else (
					$sicHTML, "(!)"
				)
			}
		</span>
	</span>
};

declare %private function viewItem:unclear($node as element(t:unclear)) {
	<span
		style="background-color:hsla(50, 20%, 50%, 0.2); opacity: 0.6; text-decoration-line: underline; text-decoration-style: wavy; text-decoration-color: gray;"
	>[{ viewItem:TEI2HTML($node/node()) }?]</span>
};

declare %private function viewItem:sic($node as element(t:sic)) {
	<span class="w3-tooltip">
		{ viewItem:TEI2HTML($node/node()) }(!)
            <span class="w3-text w3-tag w3-small CorrResp">
			{
				if ($node/@resp) then
					viewItem:tipResp($node/@resp, "sic by")
				else (
				)
			}
		</span>
	</span>
};

declare %private function viewItem:del($node as element(t:del)) {
	let $content := if (empty($node)) then
		concat($node/@extent, " ", $node/@unit)
	else
		viewItem:TEI2HTML($node/node())
	let $renderers := map {
		"erasure": function ($c) { ("〚", $c, "〛") },
		"strikethrough": function ($c) { <strike>{ $c }</strike> },
		"expunctuated": function ($c) { <span style="border-bottom:1px dotted #000; padding:1px;">{ $c }</span> },
		"encircled": function ($c) { <span class="w3-border w3-round-xxlarge">{ $c }</span> },
		"overUnderlined":
			function ($c) {
				<span style="border-top:1px dotted #000; border-bottom:1px dotted #000; padding:1px;">{ $c }</span>
			},
		"effaced": function ($c) { <span class="w3-gray">{ $c }</span> }
	}
	let $rendKey := head(
		for $k in map:keys($renderers)
		return if (contains($node/@rend, $k)) then
			$k
		else (
		)
	)
	let $renderer := if ($rendKey) then
		$renderers($rendKey)
	else
		function ($c) { $c }
	return <span class="w3-tooltip">
		{ $renderer($content) }
		<span class="w3-text w3-tag w3-small CorrResp">
			{
				if ($node/@resp) then
					viewItem:tipResp($node/@resp, "corrected by")
				else (
				)
			}
		</span>
	</span>
};

declare %private function viewItem:supplied($node as element(t:supplied)) {
	let $reason := string($node/@reason)
	let $content := viewItem:TEI2HTML($node/node())
	let $renderers := map {
		"undefined": function ($c) { ("[", $c, "(?)]") },
		"lost": function ($c) { ("[", $c, "]") },
		"omitted": function ($c) { ("<", $c, ">") },
		"explanation": function ($c) { (" <<", $c, ">>") },
		"subaudible": function ($c) { ("(", $c, ")") }
	}
	let $renderer := if (map:contains($renderers, $reason)) then
		$renderers($reason)
	else if ($reason) then
		function ($c) { ("(", $reason, ": ", $c, ")") }
	else
		function ($c) { ("[", $c, "]") }
	return <span class="w3-tooltip">
		{ $renderer($content) }
		<span class="w3-text w3-tag w3-small SupResp">{ viewItem:tipResp($node/@resp, "supplied by") }</span>
	</span>
};

declare function viewItem:tipResp($resp as attribute()?, $label as xs:string) as xs:string? {
	let $ids := tokenize(string($resp), "\s+")
	return if (empty($ids)) then (
	) else
		concat(
			$label,
			" ",
			string-join(
				for $r in $ids
				return if (starts-with($r, "PRS") or starts-with($r, "ETH")) then
					string-join(exptit:printTitle($r), ", ")
				else if (starts-with($r, "bm:")) then
					string-join(catalog:bibl($r, $viewItem:bibl-backend)/b:citation, ", ")
				else
					viewItem:editorName($r),
				", "
			)
		)
};

declare %private function viewItem:orig($node as element(t:orig)) {
	<span class="undeciphrable">{ viewItem:TEI2HTML($node/node()) }</span>
};

declare %private function viewItem:add($node as element(t:add)) {
	let $id := generate-id($node)
	return if ($node/parent::t:rdg) then (
		viewItem:TEI2HTML($node/preceding-sibling::t:lem/node()[1]), " add. ", viewItem:TEI2HTML($node/node())
	) else if ($node/@place = "overstrike" and $node/preceding-sibling::t:del) then (
		"{", viewItem:TEI2HTML($node/node()), "}"
	) else if ($node/@hand and not($node/@place)) then (
		"/",
		<span class="w3-tooltip">
			{ viewItem:TEI2HTML($node/node()) }
			<span class="w3-text">Note added {
					if ($node/@hand) then
						concat("by ", substring-after($node/@hand, "#"))
					else
						""
				}
			</span>
		</span>,
		"/"
	) else if ($node/@place = "margin" and $node/ancestor::t:TEI[@type = "work"]) then (
		<span class="w3-tooltip">
			{ viewItem:TEI2HTML($node/node()) }
			<span class="w3-text">Note added {
					if ($node/@hand) then
						concat("by ", substring-after($node/@hand, "#"))
					else
						""
				}
                                at { upper-case(string($node/@place)) } according to TEI definitions.</span>
		</span>
	) else (
		<span class="w3-tooltip">
			{ viewItem:TEI2HTML($node/node()) }
			<span class="w3-text">Note added {
					if ($node/@hand) then
						concat("by ", substring-after($node/@hand, "#"))
					else
						""
				} at {
					if ($node/@place) then
						upper-case(string($node/@place))
					else
						"unknown location"
				} according to TEI definitions.</span>
		</span>
	)
};

declare %private function viewItem:gap($node as element(t:gap)) {
	let $reason := string($node/@reason)
	let $quantity := if ($node/@quantity) then
		xs:integer($node/@quantity)
	else (
	)
	let $extent := $node/@extent
	let $unit := string($node/@unit)
	let $renderers := map {
		"illegible":
			function ($n) {
				if ($quantity) then
					string-join(
						for $i in 1 to $quantity
						return "+",
						""
					)
				else if ($extent) then
					if ($extent = "unknown") then
						"[...]"
					else
						string-join(
							for $i in 1 to xs:integer($extent)
							return "▧",
							""
						)
				else
					"[...]"
			},
		"omitted":
			function ($n) {
				if ($quantity) then
					string-join(
						for $i in 1 to $quantity
						return ".",
						""
					)
				else
					". . . . ."
			},
		"lost":
			function ($n) {
				if ($quantity) then
					concat("[c. ", $quantity, " ", $unit, " lost]")
				else
					"[…]"
			},
		"ellipsis": function ($n) { "(…)" }
	}
	let $renderer := if (map:contains($renderers, $reason)) then
		$renderers($reason)
	else
		function ($n) { () }
	let $resp := viewItem:tipResp($node/@resp, "omission by")
	return <span class="w3-tooltip">
		{ $renderer($node) }
		{
			if ($resp) then
				<span class="w3-text w3-tag w3-small OmissionResp">{ $resp }</span>
			else (
			)
		}
	</span>
};

declare %private function viewItem:pb($node as element(t:pb)) {
	if ($node/ancestor::t:div[@type = "edition"] or $node/ancestor::dts:fragment) then (
		" |", <sup id="{ viewItem:DTSpartID($node) }">{ $node/@n }</sup>, " ", viewItem:imagelink($node)
	) else (
		<hr id="part{ $node/@n }" />, <p>{ viewItem:imagelink($node) }</p>
	)
};

declare %private function viewItem:imagelink($node) {
	if (starts-with($node/@facs, "http") and $node/ancestor::t:TEI[@type = "work"]) then (
		(: in this case the edition of a work points to a witness which is external and whose coordinates are explicitly provided

e.g. LIT2170Peripl :)
		let $corresp := substring-after($node/@corresp, "#")
		let $manifest := $node/ancestor::t:TEI//t:witness[@xml:id = $corresp]/t:ptr/@target
		let $location := $node/ancestor::t:TEI//t:witness[@xml:id = $corresp]/@facs
		return <span
			class="imageLink"
			data-canvas="{ $node/@facs }"
			data-location="{ $location }"
			data-manifest="{ $manifest }" />
	) else (
		(: in this case there is a pb in the transcription, so it should be a manuscript.
        The manifest should be the one available for the manuscript
        Here there are several cases
        - the manifest is external
        - the @facs points at a facsimile/zone element from transkribus
        - there is no facs in the pb, but there is a manifest, so the page may be guessed.

        THIS IS NOT DONE YET!
        :)
		<span class="imageLink" />
	)
};

declare %private function viewItem:lg($node as element(t:lg)) {
	<div class="w3-container">
		{
			if ($node/@type) then
				string($node/@type) ||
					(
						if ($node/@n) then
							"  " || string($node/@n)
						else (
						)
					)
			else (
			)
		}
		<br />
		{ viewItem:TEI2HTML($node/node()) }
	</div>
};

declare %private function viewItem:l($node as element(t:l)) {
	if ($node/ancestor::t:div[@subtype = "Psalmus"]) then
		<div class="w3-container"><p><sup>{ $node/@n }</sup>{ viewItem:TEI2HTML($node) }</p></div>
	else (
		<sup>
			{
				if ($node/t:ref[1][@target]) then
					<a href="{ string($node/t:ref[1]/@target) }" target="_blank">{ string($node/@n) }</a>
				else if ($node/@n) then
					string($node/@n)
				else
					" "
			}
		</sup>,
		viewItem:TEI2HTML($node/node()[not(self::t:ref)]),
		<br />
	)
};

declare %private function viewItem:app($node as element(t:app)) {
	if ($node/parent::t:lem) then (
	) else (
		viewItem:TEI2HTML($node/t:lem/node()),
		<sup id="{ $node/ancestor::t:div[@type = "textpart"][1]/@n }appNote{ generate-id($node) }">
			<a href="#{ $node/ancestor::t:div[@type = "textpart"][1]/@n }appPointer{ generate-id($node) }">
				{ count($node/parent::t:*/t:app[. << $node]) + 1 }
			</a>
		</sup>,
		" "
	)
};

declare %private function viewItem:wit($node) {
	let $listWit := $node/ancestor::t:TEI//t:listWit
	for $w in viewItem:makeSequence($node/@wit)
	let $trimmedid := substring-after($w, "#")
	let $witness := $listWit//t:witness[@xml:id = $trimmedid]
	return <span>
		{
			if ($node/@resp) then (
				attribute data-resp { string($node/@resp) }, attribute class { "w3-tooltip RdgRespMs" }
			) else (
				attribute class { "w3-tooltip" }
			)
		}
		{ $trimmedid }
		<span class="w3-text">{ <a href="{ viewItem:entityHref($witness/@corresp) }">{ $witness/t:idno/text() }</a> }</span>
	</span>
};

declare %private function viewItem:lem($node as element(t:lem)) {
	let $resp := $node/@resp
	let $listWit := $node/ancestor::t:TEI//t:listWit
	return (viewItem:TEI2HTML($node/node()), " ", viewItem:wit($node), " ")
};

declare %private function viewItem:rdg($node as element(t:rdg)) {
	let $resp := $node/@resp
	let $has-rdg-text := exists($node/*) or normalize-space(string-join($node//text())) != ''
	let $has-lem-text := normalize-space(string-join($node/../t:lem//text())) != ""
	let $cause := $node/@cause
	return (
		<b>
			{
				if ($node/@xml:lang) then
					attribute lang { $node/@xml:lang }
				else (
				)
			}
			{ viewItem:wit($node) }
		</b>,
		if ($node/@xml:lang) then (
			" Cfr. " || string($node/@xml:lang)
		) else (
		),
		if ($has-rdg-text) then
			if ($cause = "addition") then (
				viewItem:TEI2HTML($node/preceding-sibling::t:lem/node()[1]), " add. ", viewItem:TEI2HTML($node/node())
			) else (
				" ", viewItem:TEI2HTML($node/node())
			)
		else if ($has-lem-text) then
			" om."
		else (
		)
	)
};

(: refactoring structures found in divEdition.xsl :)
declare function viewItem:div($node as element(t:div)) {
	if ($node[@type = "apparatus"]) then
		<div class="row-fluid" id="apparatus">
			<hr />
			{
				for $app at $p in $node/t:app
				return (
					<a href="{ $app/@from }">{ concat(substring-after($app/@from, "#"), ", ", $app/@loc, " ") }</a>,
					viewItem:TEI2HTML($app),
					if ($p != count($node/t:app)) then
						" | "
					else (
					)
				)
			}
		</div>
	else if ($node[parent::t:body][not(@type = "apparatus")]) then (
		<div
			class="w3-row"
			id="{
				if ($node/@xml:id) then
					$node/@xml:id
				else
					$node/@type
			}"
		>
			{
				if (contains($node/@xml:id, "ranskribus")) then
					attribute style { "color:gray;" }
				else (
				)
			}
			<head>
				{
					if ($node/@corresp) then
						<a href="{ viewItem:entityHref($node/@corresp) }">
							{ replace(substring-after($node/@corresp, "#"), "_", " ") }
							{
								if ($node/@subtype) then
									", " ||
										string($node/@subtype) ||
										(
											if ($node/@n) then
												": " || string($node/@n)
											else (
											)
										)
								else (
								)
							}
						</a>
					else (
					)
				}
			</head>
			<br />
			{ viewItem:TEI2HTML($node/node()) }
		</div>,
		<br />
	) else if ($node[@type = "textpart"] | $node[@type = "edition"][not(child::t:div)]) then
		<div id="{ viewItem:DTSpartID($node) }">
			{
				if (not($node/descendant::t:pb) and not($node/parent::t:div[@type = "textpart"])) then
					viewItem:TEI2HTML($node/preceding::t:pb[1])
				else (
				)
			}
			{
				let $text := string($node/ancestor::t:TEI/@xml:id)
				return if ($node/child::t:div[@type = "textpart"]) then (
					viewItem:titletemplate($node, $text),
					for $child in $node/node()[not(self::t:label)]
					return if ($child/self::t:div) then
						viewItem:div($child)
					else
						viewItem:TEI2HTML($child)
				) else (
					<div
						class="{
							if ($node/parent::t:div[@type = "textpart"]) then
								"subtextpart"
							else (
							)
						} w3-row"
						id="div-{ viewItem:DTSpartID($node) }"
					>
						{
							if ($node/ancestor-or-self::t:div[@xml:lang][1]) then
								attribute lang { string($node/ancestor-or-self::t:div[@xml:lang][1]/@xml:lang) }
							else (
							)
						}
						{ viewItem:titletemplate($node, $text) }
					</div>,
					<div id="text-{ $node/@xml:id }">
						{
							if ($node/t:ab//t:app) then
								attribute class { "w3-twothird w3-padding chapterText" }
							else
								attribute class { "w3-container w3-padding chapterText" }
						}
						{ viewItem:TEI2HTML($node/node()[not(self::t:label)]) }
					</div>,
					if ($node/t:ab//t:app) then
						<div class="w3-third row apparata ">
							{
								let $tot := count($node/t:ab//t:app[not(@type)])
								for $app at $p in $node/t:ab//t:app[not(@type)]
								order by $p
								return viewItem:applisting($app, $p)
							}
							<hr />
							{
								for $app in $node/t:ab//t:app[@type]
								group by $type := $app/@type
								return (
									<span class="badge">{ $type }</span>,
									for $a at $p in $app
									return viewItem:applisting($a, $p)
								)
							}
						</div>
					else (
					),
					<div id="AllQuotations{ $node/@n }" />
				)
			}
		</div>
	else
		<div class="w3-container">
			{
				for $child in $node/node()
				return if ($child/self::t:div) then
					viewItem:div($child)
				else
					viewItem:TEI2HTML($child)
			}
		</div>
};

declare %private function viewItem:titletemplate($div, $text) {
	let $depth := count($div/ancestor-or-self::t:div[@type = "textpart"])
	let $lab := if ($div/t:label) then
		switch ($depth)
			case 1 return
				<h3 class="w3-margin-0"><b>{ viewItem:TEI2HTML($div/t:label/node()) }</b></h3>
			case 2 return
				<h4 class="w3-margin-0"><b>{ viewItem:TEI2HTML($div/t:label/node()) }</b></h4>
			default return
				<h5 class="w3-margin-0"><b>{ viewItem:TEI2HTML($div/t:label/node()) }</b></h5>
	else (
	)
	return <div class="w3-bar">
		<div class="w3-bar-item">
			<i>
				{ $lab }
				{
					if ($div/parent::t:div[@type = "edition"]/@resp) then
						let $r := $div/parent::t:div[@type = "edition"]/@resp
						return (
							"Edition by ",
							if (starts-with($r, "#")) then (
								let $bmbiblid := substring-after($r, "#")
								let $bibl := $div/ancestor::t:TEI//t:bibl[@xml:id = $bmbiblid]
								let $t := string($bibl/t:ptr/@target)
								return catalog:bibl($t, $viewItem:bibl-backend)/b:reference/node()
							) else (
							)
						)
					else (
						viewItem:editorName($div/parent::t:div[@type = "edition"]/@resp)
					)
				}
				{
					if ($div/@subtype) then (
						(" (section type:", string($div/@subtype), ") "),
						if ($div/@n) then (
							": ", string($div/@n)
						) else (
						),
						" "
					) else (
					)
				}
				{
					if ($div/@corresp) then (
						" (",
						(
							if (starts-with($div/@subtype, "#")) then (
								let $id := substring-after($div/@subtype, "#")
								let $match := $div/ancestor::t:TEI//t:*[@xml:id = $id]
								return (viewItem:TEI2HTML($match/t:title), <a href="{ viewItem:entityHref($div/@corresp) }">{ $id }</a>)
							) else (
								<a href="{ viewItem:entityHref($div/@corresp) }">
									{ exptit:printTitle(string($div/@corresp)) }
									<span class="glyphicon glyphicon-share" />
								</a>
							)
						),
						")"
					) else (
					)
				}
				{
					if ($div/@corresp and $div/ancestor::t:TEI/@type = "work") then
						<span class="parallelversions  w3-tooltip">
							<a
								class="parallelversion w3-red"
								data-textid="{ $text }"
								data-unit="{ $div/@corresp }"
							>
                                Versions
                            </a>
							<span class="w3-tag w3-text">See parallel versions if any is available</span>
						</span>

					else (
					)
				}
			</i>
		</div>
		{
			if ($div/t:ab[descendant::text()]) then (
				<div class="ugaritcontrols w3-tooltip w3-bar-item w3-button w3-padding-small w3-gray w3-right">
					<a
						class="ugarit  w3-small"
						href="https://alignment.alpheios.net/"
					>
                        Alignment
                    </a>
					<span
						class="w3-text w3-tag"
					>Start a translation alignment with Alpheios Alignment. You can also add morphological annotations there. See <a
							href="https://github.com/BetaMasaheft/alpheiosannotations"
						>instructions in GitHub</a>. </span>
				</div>,
				if ($div/@corresp) then
					<div class="parallelversions w3-tooltip w3-bar-item w3-button w3-padding-small w3-gray w3-right">
						<a
							class="parallelversion  w3-small"
							data-textid="{ $text }"
							data-unit="{ $div/@corresp }"
						>
                            Versions
                        </a>
						<span class="w3-text w3-tag">See parallel versions if any is available</span>
					</div>
				else (
				),
				<div class="quotations w3-tooltip w3-bar-item w3-button w3-padding-small w3-gray w3-right">
					<a
						class="quotations  w3-small"
						data-textid="{ $text }"
						data-unit="{ $div/@n }"
						id="quotations{ $div/@n }"
					>
                        Quotations
                    </a>
					<span class="w3-text w3-tag">Check for marked up quotations of a passage in this section</span>
				</div>,
				<a
					class="w3-button w3-padding-small w3-gray w3-right w3-bar-item"
					href="#"
					onclick="document.getElementById('textHelp').style.display='block'"
				><i aria-hidden="true" class="fas fa-info-circle" /></a>
			) else (
			)
		}
		<a class="page-scroll w3-button w3-padding-small w3-right w3-bar-item w3-gray" href="#transcription">back to top</a>
	</div>
};

declare %private function viewItem:applisting($app, $p) {
	<span id="{ string($app/ancestor::t:div[@type = "textpart"][1]/@n) }appPointer{ $p }">
		<a href="#{ string($app/ancestor::t:div[@type = "textpart"][1]/@n) }appnote{ $p }">{ $p }</a>
		{ ") " }
		{ viewItem:TEI2HTML($app/t:lem) }
		{ "] : " }
		{
			let $rdgs := $app/*:rdg
			for $r at $pos in $rdgs
			return (
				try { viewItem:rdg($r) } catch * { $err:description },
				if ($pos < count($rdgs)) then
					" "
				else (
				)
			)
		}
		{ viewItem:TEI2HTML($app/t:note) }
		{ " | " }
	</span>
};

declare %private function viewItem:DTSpartID($node) {
	if (count($node/t:ab/t:cb) ge 1) then
		string($node/preceding::t:pb[@n][1]/@n) || string($node/@n)
	else if ($node/@xml:id) then
		string($node/@xml:id)
	else if ($node/@n) then
		string($node/@n)
	else if ($node/@corresp) then
		string($node/@corresp)
	else if ($node/@subtype) then
		string($node/@subtype)
	else
		concat("tei:", $node/name(), "[", $node/position(), "]")
};

(: as element(t:handDesc) :)

declare function viewItem:TEI2HTML($nodes) {
	for $node in $nodes
	(: let $test := util:log('info',$node/name()) :)
	return typeswitch ($node)
		(: clears all comments :)
		case comment() return
			()
		(: decides what to do for each named element, ordered alphabetically :)
		case element(t:ab) return
			viewItem:ab($node)
		case element(t:abbr) return
			viewItem:abbr($node)
		case element(t:accMat) return
			viewItem:accMat($node)
		case element(t:acquisition) return
			viewItem:acquisition($node)
		case element(t:add) return
			viewItem:add($node)
		case element(t:additions) return
			viewItem:additions($node)
		case element(t:adminInfo) return
			viewItem:adminInfo($node)
		case element(t:altIdentifier) return
			viewItem:altIdentifier($node)
		case element(t:app) return
			viewItem:app($node)
		case element(t:bibl) return
			viewItem:bibliographyitem($node)
		case element(t:bindingDesc) return
			viewItem:bindingDesc($node)
		case element(t:birth) return
			viewItem:date-like($node)
		case element(t:cb) return
			viewItem:cb($node)
		case element(t:certainty) return
			viewItem:certainty($node)
		case element(t:choice) return
			viewItem:choice($node)
		case element(t:cit) return
			viewItem:cit($node)
		case element(t:citeStructure) return
			()
		case element(t:classDecl) return
			()
		case element(t:collation) return
			viewItem:VisColl($node)
		case element(t:collection) return
			viewItem:collectionelement($node)
		case element(t:colophon) return
			viewItem:colophon($node)
		case element(t:condition) return
			viewItem:condition($node)
		case element(t:country) return
			viewItem:namedEntity($node)
		case element(t:custEvent) return
			viewItem:custEvent($node)
		case element(t:date) return
			viewItem:date-like($node)
		case element(t:death) return
			viewItem:date-like($node)
		case element(t:decoDesc) return
			viewItem:decoDesc($node)
		case element(t:del) return
			viewItem:del($node)
		case element(t:desc) return
			viewItem:desc($node)
		case element(t:dimensions) return
			viewItem:dimensions($node)
		case element(t:div) return
			viewItem:div($node)
		case element(t:ex) return
			viewItem:ex($node)
		case element(t:explicit) return
			viewItem:explicit($node)
		case element(t:extent) return
			viewItem:extent($node)
		case element(t:facsimile) return
			()
		case element(t:faith) return
			viewItem:faith($node)
		case element(t:figure) return
			viewItem:figure($node)
		case element(t:filiation) return
			viewItem:filiation($node)
		case element(t:foliation) return
			viewItem:foliation($node)
		case element(t:floruit) return
			viewItem:date-like($node)
		case element(t:forename) return
			viewItem:forename($node)
		case element(t:gap) return
			viewItem:gap($node)
		case element(t:handDesc) return
			viewItem:palaeography($node)
		case element(t:handShift) return
			viewItem:handShift($node)
		case element(t:hi) return
			viewItem:hi($node)
		case element(t:history) return
			viewItem:history($node)
		case element(t:idno) return
			viewItem:idno($node)
		case element(t:incipit) return
			viewItem:incipit($node)
		case element(t:item) return
			viewItem:item($node)
		case element(t:layoutDesc) return
			viewItem:layoutDesc($node)
		case element(t:lem) return
			viewItem:lem($node)
		case element(t:list) return
			viewItem:list($node)
		case element(t:listBibl) return
			viewItem:listBibl($node)
		case element(t:label) return
			viewItem:label($node)
		case element(t:lb) return
			viewItem:lb($node)
		case element(t:lg) return
			viewItem:lg($node)
		case element(t:l) return
			viewItem:l($node)
		case element(t:locus) return
			viewItem:locus($node)
		case element(t:measure) return
			viewItem:measureelement($node)
		case element(t:metamark) return
			()
		case element(t:msContents) return
			viewItem:msContents($node)
		case element(t:msDesc) return
			viewItem:manuscriptStructure($node)
		case element(t:msFrag) return
			viewItem:codicologicalUnit($node)
		case element(t:msItem) return
			viewItem:msItem($node)
		case element(t:msPart) return
			viewItem:codicologicalUnit($node)
		case element(t:nationality) return
			viewItem:nationality($node)
		case element(t:note) return
			viewItem:note($node)
		case element(t:orig) return
			viewItem:orig($node)
		case element(t:origDate) return
			viewItem:date-like($node)
		case element(t:origin) return
			viewItem:TEI2HTML($node/node()[not(self::t:provenance)])
		case element(t:origPlace) return
			viewItem:origplace($node)
		case element(t:p) return
			(: Hide sentinel baked by pre-#89-drop expands (prod xi:include fallback). :)
			if (normalize-space($node) = "Canonical taxonomy unavailable.") then (
			) else
				<p>{ viewItem:TEI2HTML($node/node()) }</p>
		case element(t:pb) return
			viewItem:pb($node)
		case element(t:persName) return
			viewItem:namedEntity($node)
		case element(t:placeName) return
			viewItem:namedEntity($node)
		case element(t:provenance) return
			viewItem:provenance($node)
		case element(t:ptr) return
			viewItem:ptr($node)
		case element(t:q) return
			viewItem:qelement($node)
		case element(t:rdg) return
			viewItem:rdg($node)
		case element(t:region) return
			viewItem:namedEntity($node)
		case element(t:relation) return
			viewItem:relation($node)
		case element(t:ref) return
			viewItem:ref($node)
		case element(t:repository) return
			viewItem:repository($node)
		case element(t:revisionDesc) return
			viewItem:revisionDesc($node)
		case element(t:roleName) return
			viewItem:roleName($node)
		case element(t:rs) return
			viewItem:rs($node)
		case element(t:rubric) return
			viewItem:rubric($node)
		case element(t:sealDesc) return
			viewItem:sealDesc($node)
		case element(t:seg) return
			viewItem:seg($node)
		case element(t:settlement) return
			viewItem:namedEntity($node)
		case element(t:sic) return
			viewItem:sic($node)
		case element(t:signatures) return
			viewItem:signatures($node)
		case element(t:space) return
			viewItem:space($node)
		case element(t:summary) return
			viewItem:summary($node)
		case element(t:supplied) return
			viewItem:supplied($node)
		case element(t:supportDesc) return
			viewItem:supportDesc($node)
		case element(t:surname) return
			viewItem:surname($node)
		case element(t:surrogates) return
			viewItem:surrogates($node)
		case element(t:surplus) return
			viewItem:surplus($node)
		case element(t:table) return
			viewItem:table($node)
		case element(t:textLang) return
			viewItem:textLang($node)
		case element(t:term) return
			viewItem:term($node)
		case element(t:title) return
			viewItem:namedEntity($node)
		case element(t:unclear) return
			viewItem:unclear($node)
		case element(t:witness) return
			viewItem:witness($node)
		case element(t:watermark) return
			viewItem:watermark($node)
		(: default passthrough for elments not specified :)
		case text() return
			viewItem:tokenize-text($node)
		case element() return
			viewItem:TEI2HTML($node/node())

		default return
			$node
};

declare %private function viewItem:tokenize-text($node) {
	let $tei := $node/ancestor::t:TEI
	let $isInsideMsItem := exists($node/ancestor::t:msItem)
	return if ($isInsideMsItem and $tei and count($tei//t:msItem) gt 100) then
		$node
	else
		let $lang := string(($node/ancestor-or-self::t:*[@xml:lang][1])/@xml:lang)
		return if (contains($node, "፡") and not($lang = "am") and not($lang = "ti")) then
			let $tokens := tokenize(normalize-space($node), "\s")
			let $count := count($tokens)
			(: Strip trailing XML pretty-print newlines/indentation, keep genuine inline spaces :)
			let $cleanEnd := replace(string($node), "[\r\n]+\s*$", "")
			let $endsMidWord := not(matches($cleanEnd, "[፡።፣፤፥፦፧፨፠ ]$"))
			for $w at $pos in $tokens
			let $isSplitEnd := ($pos = $count and $endsMidWord)
			let $class := concat(
				"word",
				if ($isSplitEnd) then
					" is-split-end"
				else
					""
			)
			return (<span class="{ $class }">{ $w }</span>)
		else
			$node
};

declare %private function viewItem:standards($item) {
	(: :  viewItem:zotero($item),: :)
	viewItem:keywords($item, switch2:col($item/@type)),
	(: :if ($item//t:editionStmt) then
        <div
            class="w3-container w3-small"
            id="editionStmt">
            <h3>Edition Statement</h3>
            {viewItem:TEI2HTML($item//t:editionStmt)}
        </div>
    else
        (),: :)
	<button class="w3-button w3-gray w3-bar-item" onclick="openAccordion('pub')">Publication Statement</button>,
	<ul class="w3-bar-item w3-hide" id="pub">{ viewItem:publicationStmt($item//t:publicationStmt) }</ul>,
	<button class="w3-button w3-gray w3-bar-item" onclick="openAccordion('enc')">Encoding Description</button>,
	<ul class="w3-bar-item w3-hide" id="enc">{ viewItem:TEI2HTML($item//t:encodingDesc/node()) }</ul>
};

declare %templates:wrap function viewItem:workSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "relsA": $relsA, "relsP": $relsP, "rels": ($relsA | $relsP)}
};

declare function viewItem:workTitles($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if (count($item//t:titleStmt/t:title) ge 1) then (
		<h2>Titles</h2>,
		<ul>
			{
				for $t in $item//t:titleStmt/t:title[not(@type = "full")][@xml:id]
				order by $t/@xml:id , string-join($t/text())
				return viewItem:worktitle($t)
			}
			{
				for $t in $item//t:titleStmt/t:title[not(@type = "full")][not(@xml:id or @corresp)]
				order by string-join($t/text())
				return viewItem:worktitle($t)
			}
		</ul>
	) else (
	)
};

declare function viewItem:workAuthorship($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $relsA := $model("relsA")
	let $relsP := $model("relsP")
	let $attributed := $relsA[@name = "saws:isAttributedToAuthor"]
	let $attributedp := $relsP[@name = "saws:isAttributedAuthorOf"]
	let $creator := $relsA[@name = "dcterms:creator"]
	return if (count($item//t:author[not(parent::t:bibl)] | $attributed | $attributedp | $creator) ge 1) then (
		<h2>Authorship</h2>,
		<ul>
			{
				for $aut in ($attributed | $creator)
				return viewItem:workAuthLi($aut, "p")
			}
			{
				for $aut in ($attributedp)
				return viewItem:workAuthLi($aut, "a")
			}
			{
				for $aut in $item//t:author[not(parent::t:bibl)]
				return <li>{ $aut }</li>
			}
		</ul>
	) else (
	)
};

declare function viewItem:workTranslator($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $relsA := $model("relsA")
	let $relsP := $model("relsP")
	let $translator := $relsP[@name = "betmas:isAuthorOfEthiopicTranslation"]
	let $translatora := $relsA[@name = "betmas:isAuthorOfEthiopicTranslation"]
	return if (count($translator | $translatora) ge 1) then (
		<h2>Translator</h2>,
		<ul>
			{
				for $a in ($translator)
				return viewItem:workAuthLi($a, "a")
			}
			{
				for $a in ($translatora)
				return viewItem:workAuthLi($a, "p")
			}
			{
				for $a in $item//t:author[not(parent::t:bibl)]
				return <li>{ $a }</li>
			}
		</ul>
	) else (
	)
};

declare function viewItem:workGeneralDescription($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $rels := $model("rels")
	let $id := $model("id")
	return if ((count($rels) ge 1) or $item//t:abstract) then (
		<h2>General description</h2>, viewItem:TEI2HTML($item//t:abstract), viewItem:relsinfoblock($rels, $id)
	) else (
	)
};

declare function viewItem:workExtent($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:extent) then
		<p>{ viewItem:TEI2HTML($item//t:extent) }</p>
	else (
	)
};

(:~
 : Landing-page incipit/snippet for works. Incipits are almost always a
 : textpart div; TEI2HTML on that element would take viewItem:div's full
 : edition/textpart branch (chapterText, titletemplate, AllQuotations).
 : Render the ab (or bare) content instead so choice/surplus markup and
 : Geʿez word spans stay, without textpart chrome inside the snippet.
 :
 : @param $node unused template hook
 : @param $model must contain "item" (the TEI)
 : @return a small Incipit/Snippet paragraph, or empty
 :)
declare function viewItem:workSnippet($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $edition := ($item//t:div[@type = "edition"][1])
	let $incipit := ($edition//t:div[@subtype = "incipit"][1])
	let $text := if (normalize-space(string-join($edition/*//text()))) then
		normalize-space(string-join($edition/*//text()[not(ancestor::t:label) and not(ancestor::t:note)]))
	else (
	)
	return if ($incipit) then
		let $content := if ($incipit/t:ab) then
			$incipit/t:ab/node()
		else
			$incipit/node()
		return <p class="w3-small"><b>Incipit: </b>{ viewItem:TEI2HTML($content) }</p>
	else if ($text and contains($text, "፡")) then
		<p class="w3-small"><b>Snippet: </b>{ string-join(subsequence(tokenize($text, "፡"), 1, 8), "፡") } ...
        </p>
	else (
	)
};

declare function viewItem:workCreationDate($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:creation) then (
		for $b in $item//t:creation[@when or @notBefore or @notAfter]
		return <p>Creation date: { viewItem:datepicker($b) }</p>,
		<p>
			{ viewItem:TEI2HTML($item//t:creation) }
			{
				if ($item//t:creation/@evidence) then
					"(" || string($item//t:creation/@evidence) || ")"
				else (
				)
			}
		</p>
	) else (
	)
};

declare function viewItem:workWitnesses($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:listWit) then (
		<h2>Witnesses</h2>,
		<p
			class="alert alert-info"
		>The following manuscripts are reported in this record as witnesses of the source of the information or the edition here encoded.
                            Please check the <a
				href="#computedWitnesses"
			>box on the right</a> for a live updated list of manuscripts pointing to this record.</p>,
		if ($item//t:listWit/@rend = "edition") then
			<b>Manuscripts used in the edition</b>
		else if ($item//t:listWit) then (
		) else (
		),
		<ul>{ viewItem:TEI2HTML($item//t:listWit[not(parent::t:listWit)]) }</ul>
	) else (
	)
};

declare function viewItem:workSourceDescP($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:sourceDesc/t:p) then
		viewItem:TEI2HTML($item//t:sourceDesc/t:p)
	else (
	)
};

declare function viewItem:workClavisBibliography($node as node(), $model as map(*)) {
	for $b in $model("item")//t:listBibl[@type = "clavis"]
	return <div id="clavisbibliography">
		{ viewItem:bibliographyHeader($b) }
		<ul class="bibliographyList">{ viewItem:TEI2HTML($b) }</ul>
	</div>
};

declare function viewItem:workBibliography($node as node(), $model as map(*)) {
	for $b in $model("item")//t:listBibl[not(@type = "clavis")]
	return <div id="bibliography">
		{ viewItem:bibliographyHeader($b) }
		<ul class="bibliographyList">{ viewItem:TEI2HTML($b) }</ul>
	</div>
};

declare function viewItem:workStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare function viewItem:workVoyantLink($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := $model("id")
	return if ($item//t:div[@type = "edition"]//t:ab//text()) then
		<a
			class="w3-button w3-gray"
			href="http://voyant-tools.org/?input={ $config:appUrl }/works/{ $id }.xml"
			target="_blank"
		>Voyant</a>
	else (
	)
};

declare function viewItem:workAttestationsButton($node as node(), $model as map(*)) {
	<button
		class="w3-button w3-red"
		data-id="{ $model("id") }"
		data-value="work"
		id="showattestations"
	>Show attestations</button>
};

declare function viewItem:workResp($node as node(), $model as map(*)) {
	viewItem:resp($model("item"))
};

declare function viewItem:work($item) {
	templates:apply(
		config:resolve("templates/itemWork.html"),
		viewItem:lookup#2,
		map {"item": $item},
		config:template-apply-config()
	)
};

declare %private function viewItem:resp($item) {
	<div class="w3-hide">
		{
			for $r in distinct-values($item//@resp)
			return <span id="{ $r }Name">{ $viewItem:editors//t:item[@xml:id = $r]/text() }</span>
		}
	</div>
};

declare %private function viewItem:relsinfoblock($rels, $id) {
	<p>
		{
			let $notFormrly := $rels[not(@name = "betmas:formerlyAlsoListedAs")][not(
				@name = "betmas:isAuthorOfEthiopicTranslation"
			)][@name = "saws:isAttributedToAuthor"][@name = "dc:creator"]
			return if (count($notFormrly) ge 1) then (
				"See ",
				for $r in $notFormrly
				return viewItem:TEI2HTML($r)
			) else (
			)
		}
	</p>,
	<p class="w3-tiny">For a table of all relations from and to this record,
        please go to the <a
			class="w3-tag w3-gray"
			href="{ $config:appUrl }/{ switch2:col(switch2:switchPrefix($id)) }/{ $id }/analytic"
		>Relations</a> view.
        In the Relations boxes on the right of this page, you can also find all available relations grouped by name.
    </p>
};

(:~
 : Templated replacement for viewItem:narrative - a real html-templating
 : conversion, not a thin adapter: templates/itemNarrative.html declares
 : the page structure declaratively, and these functions back its
 : data-template slots. viewItem:narrativeSetup computes $id/$uri/$rels
 : once from $model("item") and merges them back into $model (the
 : documented "return a map, framework recurses into your own children
 : with it merged in" idiom) so the sibling sections below don't each
 : recompute the same corpus-wide relation scan independently.
 :)
declare %templates:wrap function viewItem:narrativeSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "rels": ($relsA | $relsP)}
};

declare %templates:wrap function viewItem:narrativeBody($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("item")//t:body)
};

declare function viewItem:narrativeWitnesses($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:witness) then (
		<h2>Witnesses</h2>,
		<p>(check also the dynamic list in the box)</p>,
		<ul>{ viewItem:TEI2HTML($item//t:listWit) }</ul>
	) else (
	)
};

declare function viewItem:narrativeBibliography($node as node(), $model as map(*)) {
	for $b in $model("item")//t:listBibl
	return <div id="bibliography"><h3>{ viewItem:bibliographyHeader($b) }</h3>{ viewItem:TEI2HTML($b) }</div>
};

declare function viewItem:narrativeRelsInfo($node as node(), $model as map(*)) {
	viewItem:relsinfoblock($model("rels"), $model("id"))
};

declare function viewItem:narrativeStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare %templates:wrap function viewItem:personSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "relsA": $relsA, "relsP": $relsP, "rels": ($relsA | $relsP)}
};

declare function viewItem:personNames($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $prs := $item//(t:personGrp | t:person)/t:persName
	return if (count($prs) ge 1) then (
		<h2>Names</h2>,
		<ul>
			{
				for $t in $prs[@xml:id]
				order by $t/@xml:id , string-join($t/text())
				return viewItem:persname($t)
			}
			{
				for $t in $prs[not(@xml:id or @corresp)]
				order by string-join($t/text())
				return viewItem:namedEntity($t)
			}
		</ul>
	) else (
	)
};

declare function viewItem:personHistorySections($node as node(), $model as map(*)) {
	let $item := $model("item")
	return (
		viewItem:divofperson($item, "birth"),
		viewItem:divofperson($item, "education"),
		viewItem:divofperson($item, "floruit"),
		viewItem:divofperson($item, "death")
	)
};

declare function viewItem:personGroupOf($node as node(), $model as map(*)) {
	let $membera := $model("relsA")[@name = "snap:Group"]
	return if (count($membera) ge 1) then (
		<h4>Group of</h4>,
		<ul class="w3-small">
			{
				for $m in ($membera)
				return viewItem:workAuthLi($m, "p")
			}
		</ul>
	) else (
	)
};

declare function viewItem:personMemberOf($node as node(), $model as map(*)) {
	let $memberp := $model("relsP")[@name = "snap:Group"]
	return if (count($memberp) ge 1) then (
		<h4>Member of</h4>,
		<ul class="w3-small">
			{
				for $m in ($memberp)
				return viewItem:workAuthLi($m, "a")
			}
		</ul>
	) else (
	)
};

declare function viewItem:personAuthorOf($node as node(), $model as map(*)) {
	let $relsA := $model("relsA")
	let $relsP := $model("relsP")
	let $attributed := $relsP[@name = "saws:isAttributedToAuthor"]
	let $attributedp := $relsA[@name = "saws:isAttributedAuthorOf"]
	let $creator := $relsP[@name = "dcterms:creator"]
	return if (count($attributed | $attributedp | $creator) ge 1) then (
		<h4>Author of</h4>,
		<ul class="w3-small">
			{
				for $aut in ($attributed | $creator)
				return viewItem:workAuthLi($aut, "a")
			}
			{
				for $aut in ($attributedp)
				return viewItem:workAuthLi($aut, "p")
			}
		</ul>
	) else (
	)
};

declare function viewItem:personTranslatorOf($node as node(), $model as map(*)) {
	let $relsA := $model("relsA")
	let $relsP := $model("relsP")
	let $translator := $relsA[@name = "betmas:isAuthorOfEthiopicTranslation"]
	let $translatora := $relsP[@name = "betmas:isAuthorOfEthiopicTranslation"]
	return if (count($translator | $translatora) ge 1) then (
		<h4>Translator of</h4>,
		<ul class="w3-small">
			{
				for $a in ($translator)
				return viewItem:workAuthLi($a, "p")
			}
			{
				for $a in ($translatora)
				return viewItem:workAuthLi($a, "a")
			}
		</ul>
	) else (
	)
};

declare function viewItem:personNotes($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:person/t:note) then
		for $n in $item//t:person/t:note
		return <div class="w3-container">
			<h4>
				{
					if ($n/@type) then
						viewItem:capitalize-first($n/@type)
					else
						"Notes"
				}
			</h4>
			{ viewItem:TEI2HTML($n) }
		</div>
	else (
	)
};

declare function viewItem:personRelsInfo($node as node(), $model as map(*)) {
	viewItem:relsinfoblock($model("rels"), $model("id"))
};

declare function viewItem:personAttestationsButton($node as node(), $model as map(*)) {
	<button
		class="w3-button w3-red w3-large"
		data-id="{ $model("id") }"
		data-value="person"
		id="showattestations"
	>Show attestations</button>
};

declare %templates:wrap function viewItem:personSidebarHeading($node as node(), $model as map(*)) {
	let $item := $model("item")
	return (
		"Names ",
		switch ($item//t:person/@sex)
			case "1" return
				<i class="fas fa-mars" />
			case "2" return
				<i class="fas fa-venus" />
			default return
				(),
		if ($item//t:person/@sameAs) then
			<a href="{ viewItem:reflink($item//t:person/@sameAs) }"><span class="icon-large icon-vcard" /></a>
		else (
		)
	)
};

declare %templates:wrap function viewItem:personSidebarNamesList($node as node(), $model as map(*)) {
	let $item := $model("item")
	return for $name in $item//(t:personGrp | t:person)/t:persName[not(@corresp)]
		let $nameid := $name/@xml:id
		return <li>
			{
				if ($nameid) then
					attribute id { $nameid }
				else (
				)
			}
			{
				if ($name/@type) then
					string($name/@type) || ": "
				else (
				)
			}
			{ viewItem:TEI2HTML($name/t:roleName) }
			{
				(:
				 : except — not node()[not(self::…)]: empty persistent persNames (#323).
				 : entity-html — catalog when empty (#313 / empty-persistent NPE).
				 :)
				let $inline := $name/node() except $name/t:roleName
				return if ($name/@ref) then
					<a href="{ $name/@ref }" target="_blank">{ viewItem:entity-html($name, $inline) }</a>
				else (
					viewItem:TEI2HTML($inline), " "
				)
			}
			{ viewItem:sup($name) }
			{
				if ((count($nameid) gt 1) and $item//t:persName[matches(@corresp, $nameid)]) then (
					"(",
					let $corrnames :=
						for $corrname in $item//t:persName[matches(@corresp, $nameid)]
						order by string-join($corrname/text())
						return ($corrname/text(), viewItem:sup($corrname))
					return viewItem:joinmixed($corrnames),
					")"
				) else (
				)
			}
		</li>
};

declare function viewItem:personSidebarDates($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//(t:floruit | t:birth | t:death)/@*) then (
		<h3>Dates </h3>,
		for $b in $item//t:birth[@when or @notBefore or @notAfter]
		return <p>Birth: { viewItem:datepicker($b) }</p>,
		for $b in $item//t:floruit[@when or @notBefore or @notAfter]
		return <p>Period of activity: { viewItem:datepicker($b) }</p>,
		for $b in $item//t:death[@when or @notBefore or @notAfter]
		return <p>Death: { viewItem:datepicker($b) }</p>
	) else (
	)
};

declare function viewItem:personSidebarOccupation($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:occupation) then (
		<h3>Occupation</h3>,
		for $o in $item//t:occupation
		return <p class="lead" property="http://data.snapdrgn.net/ontology/snap#occupation">{ viewItem:date-like($o) }</p>
	) else (
	)
};

declare function viewItem:personSidebarOther($node as node(), $model as map(*)) {
	let $item := $model("item")
	return for $othernodes in ("residence", "faith", "nationality")
		return viewItem:divofperson($item, $othernodes)
};

declare function viewItem:personSidebarSuccessor($node as node(), $model as map(*)) {
	let $successor := $model("relsA")[@name = "betmas:isSuccessorOf"]
	return if (count($successor) ge 1) then (
		<h6 />,
		<ul class="w3-small nodot">
			{
				for $aut in ($successor)
				return <li>Predecessor: { viewItem:personAuthLi($aut, "p") }</li>
			}
		</ul>
	) else (
	)
};

declare function viewItem:personSidebarPredecessor($node as node(), $model as map(*)) {
	let $predecessor := $model("relsA")[@name = "betmas:isPredecessorOf"]
	return if (count($predecessor) ge 1) then (
		<h6 />,
		<ul class="w3-small nodot">
			{
				for $aut in ($predecessor)
				return <li>Successor: { viewItem:personAuthLi($aut, "p") }</li>
			}
		</ul>
	) else (
	)
};

declare function viewItem:personSidebarSubjectOf($node as node(), $model as map(*)) {
	let $about := $model("relsP")[@name = "ecrm:P129_is_about"]
	let $subject := $model("relsA")[@name = "ecrm:P129i_is_subject_of"]
	return if (count($about | $subject) ge 1) then (
		<h6>Subject of</h6>,
		<ul class="w3-small">
			{
				for $aut in ($about)
				return viewItem:workAuthLi($aut, "a")
			}
			{
				for $aut in ($subject)
				return viewItem:workAuthLi($aut, "p")
			}
		</ul>
	) else (
	)
};

declare %templates:wrap function viewItem:personBibliographyHeader($node as node(), $model as map(*)) {
	viewItem:bibliographyHeader($model("item")//t:listBibl)
};

declare function viewItem:personBibliographyList($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("item")//t:listBibl)
};

declare function viewItem:personStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare function viewItem:personResp($node as node(), $model as map(*)) {
	viewItem:resp($model("item"))
};

declare function viewItem:person($item) {
	templates:apply(
		config:resolve("templates/itemPerson.html"),
		viewItem:lookup#2,
		map {"item": $item},
		config:template-apply-config()
	)
};

(:~
 : Templated replacement for the old inline viewItem:place body - real
 : html-templating conversion, not a thin adapter, matching the shape
 : used for viewItem:narrative. viewItem:place itself becomes a thin
 : templates:apply trigger (below); templates/itemPlace.html declares the
 : structure and these functions back its data-template slots.
 : viewItem:placeSetup computes the relations scan once and merges it
 : into $model, same model-sharing shape as narrative's setup function.
 :
 : The template's own root wrapper (viewItem:placeRoot) is deliberately
 : NOT %templates:wrap - viewItem:place's original return value is a raw
 : sequence (an optional <script>, the MainData div, then whatever
 : viewItem:resp returns), not one wrapped element, so the root just
 : dispatches to its children and vanishes at runtime.
 :)
declare function viewItem:placeRoot($node as node(), $model as map(*)) {
	(:
	 : Filters out whitespace-only text nodes between the template file's
	 : own top-level siblings (script/MainData div/resp div) before
	 : processing - the original code built this as a flat XQuery
	 : sequence with no such nodes; a stored, human-readably-indented
	 : template file introduces them as literal children that
	 : templates:process would otherwise pass through unchanged.
	 :
	 : NOTE: `[not(self::text()[normalize-space(.) = ""])]` (a nested
	 : self::-based predicate) silently mis-filters on this node sequence
	 : in this eXist version - drops elements it shouldn't, keeps only one
	 : of several. Confirmed via isolated testing, not assumed. `. instance
	 : of text() and normalize-space(.) = ""` is the working equivalent -
	 : use that shape here, not the self::-predicate one, if this needs
	 : touching again.
	 :)
	templates:process($node/node()[not(. instance of text() and normalize-space(.) = "")], $model)
};

declare function viewItem:placeFigureScript($node as node(), $model as map(*)) {
	if ($model("item")//t:figure) then
		<script
			src="{ config:appBase() }/resources/js/external/openseadragon/openseadragon.min.js"
			type="text/javascript" />
	else (
	)
};

declare %templates:wrap function viewItem:placeSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "rels": ($relsA | $relsP)}
};

declare %templates:wrap function viewItem:placeNamesHeading($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := $model("id")
	return (
		"Names",
		if ($item//t:place/@sameAs) then
			for $sa in viewItem:makeSequence($item//t:place/@sameAs)
			let $url := viewItem:reflink($sa)
			return <a href="{ $url }"><span class="icon-large icon-globe" /></a>
		else (
		),
		if ($id = "INS0880WHU") then
			<a href="{ $config:appUrl }/tweed.html"><span class="w3-tag w3-red">Tweed Collection</span></a>
		else (
		)
	)
};

declare %templates:wrap function viewItem:placeNamesList($node as node(), $model as map(*)) {
	let $item := $model("item")
	return (
		for $t in $item//t:place/t:placeName[@xml:id]
		order by $t/@xml:id , string-join($t/text())
		return viewItem:placename($t),
		for $t in $item//t:place/t:placeName[not(@xml:id or @corresp)]
		order by string-join($t/text())
		return viewItem:namedEntity($t)
	)
};

declare function viewItem:placeOsm($node as node(), $model as map(*)) {
	viewItem:osm($model("item"))
};

declare function viewItem:placeGallery($node as node(), $model as map(*)) {
	let $item := $model("item")
	return if ($item//t:place//t:desc/@facs) then
		try { viewItem:gallery($item) } catch * { util:log("info", $err:description) }
	else (
	)
};

declare function viewItem:placeSections($node as node(), $model as map(*)) {
	let $item := $model("item")
	return (
		viewItem:divofplacepath($item, "//t:ab[@type = 'description']", "General information", 3),
		viewItem:divofplacepath($item, "//t:location[@type='relative']", "Location", 3),
		viewItem:divofplacepath($item, "//t:ab[@type = 'appellations'][child::*]", "Appellations", 3),
		viewItem:divofplacepath($item, "//t:date[@type = 'foundation']", "Foundation date", 3),
		viewItem:divofplacepath($item, "//t:desc[@type = 'foundation']", "Foundation story", 3),
		viewItem:divofplacepath($item, "//t:ab[@type = 'history']", "History", 3),
		viewItem:divofplacepath($item, "//t:ab[@type = 'tabot']", "Tābots", 3),
		viewItem:TEI2HTML($item//t:listBibl),
		viewItem:divofplacepath(
			$item,
			"//t:note[not(descendant::t:ab)][not(descendant::t:listBibl)][not(parent::t:placeName)][not(@source)][not(starts-with(@type,'tag'))][not(starts-with(@type,'url'))]",
			"Other",
			3
		)
	)
};

declare function viewItem:placeAttestationsButton($node as node(), $model as map(*)) {
	<button
		class="w3-button w3-red w3-large"
		data-id="{ string($model("item")/@xml:id) }"
		data-value="place"
		id="showattestations"
	>Show attestations</button>
};

(:~
 : Faithfully preserves the original's call shape - relsinfoblock's
 : second argument is $item here, not $id like every other collection
 : type's equivalent call (narrative, auth all pass $id). Left as-is,
 : not "fixed", since this is a mechanical conversion, not a bugfix.
 :)
declare function viewItem:placeRelsInfo($node as node(), $model as map(*)) {
	viewItem:relsinfoblock($model("rels"), $model("item"))
};

declare function viewItem:placeStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare function viewItem:placeResp($node as node(), $model as map(*)) {
	viewItem:resp($model("item"))
};

declare function viewItem:place($item) {
	templates:apply(
		config:resolve("templates/itemPlace.html"),
		viewItem:lookup#2,
		map {"item": $item},
		config:template-apply-config()
	)
};

declare %private function viewItem:joinmixed($sequence) {
	for $c at $p in $sequence
	return (
		$c,
		if ($p = count($sequence)) then
			""
		else
			", "
	)
};

declare %templates:wrap function viewItem:authSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "rels": ($relsA | $relsP)}
};

declare %templates:wrap function viewItem:authSourceDesc($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("item")//t:sourceDesc)
};

declare %templates:wrap function viewItem:authAbstract($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("item")//t:abstract)
};

declare function viewItem:authRelsInfo($node as node(), $model as map(*)) {
	viewItem:relsinfoblock($model("rels"), $model("id"))
};

declare function viewItem:authBibliography($node as node(), $model as map(*)) {
	let $listBibl := $model("item")//t:listBibl
	return <div id="bibliography">
		<h3>{ viewItem:bibliographyHeader($listBibl) }</h3>
		{ viewItem:TEI2HTML($listBibl) }
	</div>
};

declare function viewItem:authKeywordButton($node as node(), $model as map(*)) {
	<button class="w3-button w3-red">
		<a
			href="{ $config:appUrl }/authority-files/list?keyword={ $model("id") }"
			target="_blank"
		>List of entities using the keyword</a>
	</button>
};

declare function viewItem:authAttestationsButton($node as node(), $model as map(*)) {
	<button
		class="w3-button w3-red"
		data-id="{ $model("id") }"
		data-value="term"
		id="showattestations"
	>Show attestations</button>
};

declare function viewItem:authStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare function viewItem:auth($item) {
	templates:apply(
		config:resolve("templates/itemAuth.html"),
		viewItem:lookup#2,
		map {"item": $item},
		config:template-apply-config()
	)
};

declare function viewItem:corpus($item) {
	viewItem:documents($item)
};

declare %templates:wrap function viewItem:manuscriptSetup($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := string($item/@xml:id)
	let $uri := viewItem:ID2URI($id)
	let $relsP := $viewItem:coll//t:relation[contains(@passive, $uri)]
	let $relsA := $viewItem:coll//t:relation[contains(@active, $uri)]
	return map {"id": $id, "rels": ($relsA | $relsP)}
};

declare function viewItem:manuscriptIdentifierSpan($node as node(), $model as map(*)) {
	<span content="{ $model("id") }" property="http://www.cidoc-crm.org/cidoc-crm/P48_has_preferred_identifier" />
};

declare function viewItem:manuscriptDescription($node as node(), $model as map(*)) {
	let $item := $model("item")
	let $id := $model("id")
	let $rels := $model("rels")
	return <div
		class="w3-container"
		id="description"
		typeof="http://lawd.info/ontology/AssembledWork { $config:appUrl }/mss"
	>
		{
			if ($item//t:date[@evidence = "internal-date"] or $item//t:origDate[@evidence = "internal-date"]) then
				<h1><span class="label label-primary">Dated</span></h1>
			else (
			)
		}
		<div class="btn-group" id="maintoogles">
			<div class="w3-bar">
				{
					if ($item//t:collection[. = "Tweed Collection"]) then
						<a
							class="w3-bar-item  w3-hide-medium w3-hide-small w3-button w3-red"
							href="{ $config:appUrl }/tweed.html"
						>Tweed Collection</a>
					else (
					)
				}
				<button
					class="w3-bar-item w3-button w3-red"
					data-id="{ $id }"
					data-value="mss"
					id="showattestations"
				>Show attestations</button>
				<a class="w3-bar-item  w3-hide-medium w3-hide-small w3-button w3-gray" id="togglecodicologicalInformation">
					<span class="showHideText">Hide</span> codicological information</a>
				<a class="w3-bar-item w3-hide-medium w3-hide-small w3-button w3-gray" id="toggletextualcontents">
					<span class="showHideText">Hide</span> contents</a>
			</div>
		</div>
		<div class="w3-third"><h2>General description</h2></div>
		<div class="w3-third" />
		<div class="w3-container" id="allattestations" />
		<div class="w3-third  w3-padding">
			<h4 class="toptitle" property="http://purl.org/dc/elements/1.1/title">
				{ $item//t:titleStmt/t:title[not(@type = "full")]/text() }
			</h4>
		</div>
		<span
			content="{ count($item//t:msContents/t:msItem) }"
			property="http://www.cidoc-crm.org/cidoc-crm/P57_has_number_of_parts" />
		<div class="w3-third  w3-padding">
			<h4>Number of Codicological units: <span class="label label-default">
					{
						if (count($item//(t:msPart | t:msFrag)) ge 1) then
							count($item//(t:msPart | t:msFrag))
						else
							1
					}
				</span>
			</h4>
		</div>
		{ viewItem:relsinfoblock($rels, $id) }
		<div class="w3-container" id="generalphysical">{ viewItem:TEI2HTML($item//t:msDesc) }</div>
		<img id="loadingRole" src="{ config:appBase() }/resources/Loading.gif" style="display: none;" />
		<div id="roleAttestations" />
	</div>
};

declare function viewItem:manuscriptStandards($node as node(), $model as map(*)) {
	viewItem:standards($model("item"))
};

declare function viewItem:manuscriptCalendarTables($node as node(), $model as map(*)) {
	viewItem:calendartables($model("item"))
};

declare function viewItem:manuscript($item) {
	templates:apply(
		config:resolve("templates/itemManuscript.html"),
		viewItem:lookup#2,
		map {"item": $item},
		config:template-apply-config()
	)
};

declare %private function viewItem:divofperson($item, $element) {
	if ($element = "persName") then (
	) else
		let $path := "$item//(t:person | t:personGrp)/t:" || $element
		let $this := util:eval($path)
		return if (count($this) ge 1) then
			<div class="w3-container" id="{ $element }">
				<h4>
					{
						if ($element = "floruit") then
							"Period of Activity"
						else
							viewItem:capitalize-first($element)
					}
				</h4>
				<p>{ viewItem:TEI2HTML($this) }</p>
			</div>
		else (
		)
};

declare %private function viewItem:divofmanuscript($msDesc, $element, $label) {
	let $this := $msDesc/t:*[name() = $element]
	return if (count($this) ge 1) then
		<div class="w3-container w3-margin-bottom" id="{ $this/@xml:id }{ $label }">{ viewItem:TEI2HTML($this) }</div>
	else (
	)
};

declare %private function viewItem:divofmanuscriptpath($msDesc, $path, $label) {
	let $this := util:eval(concat("$msDesc", $path))
	return if (count($this) ge 1) then
		<div class="w3-container w3-margin-bottom" id="{ $this/@xml:id }{ $label }">
			{
				if (ends-with($path, "msContents")) then
					viewItem:msContents($this)
				else
					viewItem:TEI2HTML($this)
			}
		</div>
	else (
	)
};

declare %private function viewItem:divofplacepath($place, $path, $label, $level) {
	if ($path = "//t:placeName") then (
	) else
		let $this := util:eval(concat("$place", $path))
		return if (count($this) ge 1) then (
			if ($level = 2) then
				<h2>{ $label }</h2>
			else
				<h3>{ $label }</h3>,
			<p class="w3-container w3-margin-bottom">{ viewItem:TEI2HTML($this) }</p>
		) else (
		)
};

declare %private function viewItem:partofmanuscript($item, $path) {
	let $this := util:eval(concat("$item", $path))
	return if (count($this) ge 1) then
		viewItem:TEI2HTML($this)
	else (
	)
};

declare %private function viewItem:manuscriptStructure($msDesc) {
	(: replaces msselements.xsl :)
	(
		<div class="w3-twothird well" id="textualcontents{ $msDesc/@xml:id }">
			<div class="w3-half">{ viewItem:divofmanuscript($msDesc, "history", "history") }</div>
			<div class="w3-half">{ viewItem:partofmanuscript($msDesc, "/t:msContents/t:summary") }</div>
			{ viewItem:divofmanuscriptpath($msDesc, "/t:msContents", "content") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc/t:additions", "additiones") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc/t:decoDesc", "decorations") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:additional", "additionals") }
		</div>,
		<div class="w3-third w3-border-left" id="codicologicalInformation{ $msDesc/@xml:id }">
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc//t:objectDesc/t:supportDesc", "dimensions") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc//t:bindingDesc", "binding") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc//t:accMat", "accompanying material") }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc//t:sealDesc", "seals") }
			{
				viewItem:divofmanuscriptpath($msDesc, "/t:physDesc//t:objectDesc/t:layoutDesc", "layout")
			(: dimensions again! :) }
			{ viewItem:divofmanuscriptpath($msDesc, "/t:physDesc/t:handDesc", "hands") }
			{
				let $isPart := $msDesc/self::t:msPart
				let $TEI := $msDesc/ancestor::t:TEI
				return if ($TEI//t:persName[@role]) then
					if ($isPart) then
						viewItem:persWithRole($isPart)
					else
						viewItem:persWithRole($TEI)
				else (
				)
			}
		</div>,
		viewItem:divofmanuscriptpath($msDesc, "/t:msPart", "parts"),
		viewItem:divofmanuscriptpath($msDesc, "/t:msFrag", "fragments")
	)
};

declare function viewItem:persWithRole($ms) {
	<div class="w3-panel w3-red w3-card-4 w3-margin-bottom" id="perswithrole_{ $ms/@xml:id }">
		{
			for $ref in distinct-values($ms//t:persName[@role][@ref != "PRS00000"][@ref != "PRS0000"][@ref != "PRS000"]/@ref)
			let $allpersons := $ms//t:persName[@role][@ref = $ref]
			let $roles := distinct-values($allpersons/@role)
			let $person := $allpersons[1]
			return (
				<a xmlns="http://www.w3.org/1999/xhtml" class="persName" href="{ viewItem:entityHref($ref) }">
					{
						viewItem:TEI2HTML($person/t:choice),
						viewItem:TEI2HTML($person/t:roleName),
						viewItem:TEI2HTML($person/t:hi),
						exptit:printTitle($ref)
					}
				</a>,
				concat(" (", string-join($roles, ", "), ")"),
				<br />
			)
		}
	</div>
};

declare %private function viewItem:codicologicalUnit($mspart) {
	<div class="w3-container w3-margin-bottom" id="{ $mspart/@xml:id }">
		<div class="w3-container w3-margin-bottom"><h2>Codicological Unit { substring($mspart/@xml:id, 1) }</h2></div>
		<div class="w3-twothird" id="textualcontents{ $mspart/@xml:id }">
			<div class="w3-panel w3-card-2 w3-margin-right">{ viewItem:TEI2HTML($mspart/t:msIdentifier) }</div>
		</div>
		{ viewItem:manuscriptStructure($mspart) }
	</div>
};

declare %private function viewItem:calendartables($item) {
	for $date in $item//t:date[@calendar] | $item//t:origDate[@calendar]
	let $id := generate-id($date)
	return <div class="w3-hide">
		<div class="w3-responsive w3-hide popuptext" id="dateInfo{ $id }">
			<table class="w3-table w3-hoverable">
				<thead><tr><th>info</th><th>value</th></tr></thead>
				<tbody>
					<tr><td>Standard date</td><td>{ viewItem:dates($date) }</td></tr>
					<tr><td>Date in current calendar</td><td>{ viewItem:dates-custom($date) }</td></tr>
					<tr><td>Calendar</td><td>{ string($date/@calendar) }</td></tr>
					{
						if ($date/@dur) then
							<tr><td>Duration</td><td>{ string($date/@dur) }</td></tr>
						else (
						)
					}
					{
						if ($date/@type) then
							<tr><td>Date type</td><td>{ string($date/@type) }</td></tr>
						else (
						)
					}
					{
						if ($date/@evidence) then
							<tr><td>Evidence</td><td>{ string($date/@evidence) }</td></tr>
						else (
						)
					}
					{
						if ($date/@cert) then
							<tr><td>Certainty</td><td>{ string($date/@cert) }</td></tr>
						else (
						)
					}
					{
						if ($date/@resp) then
							<tr><td>Attribution</td><td>{ viewItem:tipResp($date/@resp, "attributed by") }</td></tr>
						else (
						)
					}
				</tbody>
			</table>
		</div>
	</div>
};

declare function viewItem:main($item) {
	(: replaces the switch in items.xql, redirecting to distinct xslts :)
	let $type := $item/@type
	return switch ($type)
		case "work" return
			viewItem:work($item)
		case "studies" return
			viewItem:work($item)
		case "nar" return
			templates:apply(
				config:resolve("templates/itemNarrative.html"),
				viewItem:lookup#2,
				map {"item": $item},
				config:template-apply-config()
			)
		case "pers" return
			viewItem:person($item)
		case "place" return
			viewItem:place($item)
		case "ins" return
			viewItem:place($item)
		case "auth" return
			viewItem:auth($item)
		case "mss" return
			viewItem:manuscript($item)
		default return
			viewItem:corpus($item)
};

declare function viewItem:relations($rels) {
	(: replaces relation.xsl :)
	viewItem:TEI2HTML($rels)
};

(:~
 : Same eXist whitespace-filtering quirk documented on viewItem:placeRoot
 : - `. instance of text() and normalize-space(.) = ""` is the working
 : shape, not a nested self::-based predicate.
 :)
declare function viewItem:documentsRoot($node as node(), $model as map(*)) {
	templates:process($node/node()[not(. instance of text() and normalize-space(.) = "")], $model)
};

declare function viewItem:documentsResume($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:note[@type = "résumé"])
};

declare %templates:wrap function viewItem:documentsDate($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:date)
};

declare %templates:wrap function viewItem:documentsGezQ($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:q[@xml:lang = "gez"])
};

declare %templates:wrap function viewItem:documentsOtherQ($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:q[not(@xml:lang = "gez")])
};

declare %templates:wrap function viewItem:documentsFootnotes($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:note[@n][@xml:id])
};

declare function viewItem:documentsOtherNotes($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:note[not(@n)][not(@xml:id)][not(@type = "résumé")])
};

declare function viewItem:documentsBibliography($node as node(), $model as map(*)) {
	viewItem:TEI2HTML($model("doc")//t:listBibl)
};

declare function viewItem:documents($doc) {
	(: replaces documents.xsl :)
	templates:apply(
		config:resolve("templates/itemDocuments.html"),
		viewItem:lookup#2,
		map {"doc": $doc},
		config:template-apply-config()
	)
};

declare function viewItem:q($q) {
	(: replaces q.xsl :)
	<div class="w3-container w3-gray">{ viewItem:TEI2HTML($q) }</div>,
	for $n in $q//t:note
	return <div class="w3-container">{ viewItem:TEI2HTML($n) }</div>
};

declare function viewItem:dates-custom($date) {
	if ($date/@notBefore-custom and $date/@notAfter-custom) then (
		viewItem:date($date/@notBefore-custom) || "-" || viewItem:date($date/@notAfter-custom)
	) else if ($date/@notAfter-custom and not($date/@notBefore-custom)) then (
		"Before " || viewItem:date($date/@notAfter-custom)
	) else if (not($date/@notAfter-custom) and $date/@notBefore-custom) then (
		"After " || viewItem:date($date/@notBefore-custom)
	) else if ($date/@when-custom) then
		string($date/@when-custom)
	else (
		"no *-custom attributes"
	)
};

declare function viewItem:dates($date) {
	(: replaces dates.xsl expects origDate, floruit, death or birth returns a string :)
	let $dates := if ($date/@when) then
		string($date/@when)
	else if ($date/(@from | @to)) then
		if ($date/@from and $date/@to) then (
			viewItem:date($date/@from) || "-" || viewItem:date($date/@to)
		) else if ($date/@from and not($date/@to)) then (
			"Before " || viewItem:date($date/@to)
		) else if (not($date/@from) and $date/@to) then (
			"After " || viewItem:date($date/@from)
		) else (
		)
	else if ($date/(@notBefore | @notAfter)) then
		if ($date/@notBefore and $date/@notAfter) then (
			viewItem:date(string($date/@notBefore)) || "-" || viewItem:date(string($date/@notAfter))
		) else if ($date/@notAfter and not($date/@notBefore)) then (
			"Before " || viewItem:date($date/@notAfter)
		) else if (not($date/@notAfter) and $date/@notBefore) then (
			"After " || viewItem:date($date/@notBefore)
		) else (
		)
	else (
	)
	let $evidence := if ($date/@evidence = "lettering") then
		" (dating on palaeographic grounds)"
	else if ($date/@evidence) then
		concat(" (", $date/@evidence, ")")
	else (
	)
	let $cert := if ($date/@cert = "low") then
		"?"
	else (
	)
	let $resp := viewItem:tipResp($date/@resp, "according to")
	let $formatortext := if (count($date/node()) gt 1) then
		viewItem:TEI2HTML($date/node())
	else if ($date/text()) then
		$date/text()
	else
		$dates
	return ($formatortext, $evidence, $cert, $resp)
};

(:~
 : Text tab body: an edition (or DTS fragment) rendered with TEI2HTML, plus
 : its help modal.
 :
 : Very large fragments are not rendered in full: a Transkribus
 : transcription of more than 120 folia shows a notice only, and a text of
 : more than 35 textparts and 2000 words (counted by ፡) shows its first 35
 : textparts. The navigation bar narrows down to the rest.
 :
 : @param $frag t:div[@type='edition'], dts:fragment or t:ab
 : @return xhtml:div
 :)
declare function viewItem:textfragment($frag) {
	<div>
		<div id="transcription{ $frag/descendant-or-self::*[@xml:id][1]/@xml:id }" style="word-break: keep-all;">
			{
				if (count($frag/t:div) = 0) then
					attribute class { "w3-container chapterText" }
				else (
				),
				if ($frag[@subtype = "transkribus"] and (count($frag/t:div[@subtype = "folio"]) gt 120)) then
					<div>
						<p class="w3-text-red">
							This manuscript transcription has {
								count($frag/t:div[@subtype = "folio"])
							} folia,
							which is too much to show. Please, use the navigation bar on the left to narrow down.
						</p>
						{ viewItem:TEI2HTML($frag/t:note) }
					</div>
				else
					let $textgez := normalize-space(string-join($frag/*//text()))
					let $gezwords := if ($textgez) then
						count(tokenize($textgez, "፡"))
					else
						0
					return if ((count($frag/t:div[@type = "textpart"]) gt 35) and $gezwords gt 2000) then
						<div>
							<p class="w3-text-red">
								This text is too long to show. Only the first 35 of
								{
									count($frag/t:div[@type = "textpart"])
								} sections are shown.
								Please, use the navigation bar on the left to narrow down.
							</p>
							{ viewItem:TEI2HTML($frag/t:note) }
							{
								for $item in subsequence($frag/t:div[@type = "textpart"], 1, 35)
								return viewItem:TEI2HTML($item)
							}
						</div>
					else
						try { viewItem:TEI2HTML($frag) } catch * { util:log("info", $err:description) }
			}
			<div class="w3-modal" id="textHelp{ $frag/descendant-or-self::*[@xml:id][1]/@xml:id }">
				<div class="w3-modal-content">
					<header class="w3-container w3-red">
						<h2>Text visualization help</h2>
						<span
							class="w3-button w3-display-topright"
							onclick="document.getElementById('textHelp{
								$frag/descendant-or-self::*[@xml:id][1]/@xml:id
							}').style.display='none'"
						><i class="fas fa-times" /></span>
					</header>
					<div
						class="w3-container w3-margin"
					>
                        Page breaks are indicated with a line and the number of the page break.
                        Column breaks are indicated with a pipe (|) followed by the name of the column.
                        <p
						>In the text navigation bar:</p>
						<ul class="nodot">
							<li
							>References are relative to the current level of the view. If you want to see further navigation levels, please click the arrow to open in another page.</li>
							<li
							>Each reference available for the current view can be clicked to scroll to that point. alternatively you can view the section clicking on the arrow.</li>
							<li
							>Using a hyphen between references, like LIT3122Galaw.1-2 you can get a view of these two sections only</li>
							<li
							>Clicking on an index will call the list of relevant annotated entities and print a parallel navigation aid. This is not limited to the context but always refers to the entire text.
                                Also these references can either be clicked if the text is present in the context or can be opened clicking on the arrow, to see them in another page.</li>
						</ul>
						<p>In the text:</p>
						<ul class="nodot">
							<li>Click on ↗ to see the related items in Pelagios.</li>
							<li>Click on <i
									class="far fa-hand-point-left" />
                                to see the which entities within Beta maṣāḥǝft point to this identifier.</li>
							<li><sup>[!]</sup> contains additional information related to uncertainties in the encoding.</li>
							<li>Superscript digits refer to notes in the apparatus which are displayed on the right.</li>
							<li>to return to the top of the page, please use the back to top button</li>
						</ul>
					</div>
				</div>
			</div>
		</div>
		<script src="{ config:appBase() }/resources/js/pelagios.js" type="text/javascript" />
		<img src="{ config:appBase() }/resources/Loading.gif" style="display: none;" />
		<div class="w3-container" id="versions" />
		{
			if ($frag//t:pb[@facs]) then (
				<div class="w3-container" />,
				<script type="text/javascript">
					{ "var data = [{collectionUri: '" || concat("/api/iiif/witnesses/", $frag/ancestor::t:TEI/@xml:id) || "'}]" }
				</script>,
				<script src="{ config:appBase() }/resources/js/editionmirador.js" type="text/javascript" />
			) else (
			)
		}
		<div class="w3-container" id="roleAttestations{ $frag/descendant-or-self::*[@xml:id][1]/@xml:id }" />
		<div class="w3-hide">
			{
				for $r in distinct-values($frag//@resp)
				return <span id="{ $r }Name">{ viewItem:editorName($r) }</span>
			}
		</div>
	</div>
};

declare %private function viewItem:editorName($ref) {
	if (string-length($ref) != 2) then (
	) else (
		try {
			if ($viewItem:editors//t:item[@xml:id = $ref]) then
				string-join($viewItem:editors//t:item[@xml:id = $ref])
			else
				string($ref)
		} catch * { util:log("info", concat("failed parsing with viewItem:editorName ", $ref)) }
	)
};

declare function viewItem:textfragmentbibl($this, $id) {
	(: replaces textfragmentbibl.xsl :)
	if ($this//t:listBibl) then
		<div class="w3-container" id="bibliographyText{ $id }">{ viewItem:TEI2HTML($this//t:listBibl) }</div>
	else (
	),
	for $r in distinct-values($this//@resp)
	return <span id="{ $r }Name">{ viewItem:editorName($r) }</span>
};

declare function viewItem:table($t as element(t:table)) {
	<table class="w3-table w3-bordered">
		<thead class="w3-light-gray">
			{
				for $header in $t/t:row[@role = "label"]
				return <tr>
					{
						for $cell in $header/t:cell
						return <th
							rowspan="{
								if ($cell/@rows) then
									string($cell/@rows)
								else
									"1"
							}"
						>{ viewItem:TEI2HTML($cell) }</th>
					}
				</tr>
			}
		</thead>
		<tbody>
			{
				for $row in $t/t:row[not(@role = "label")]
				return let $cells := $row/t:cell
					return <tr>
						{
							for $cell in $cells
							return <td
								rowspan="{
									if ($cell/@rows) then
										string($cell/@rows)
									else
										"1"
								}"
							>{ viewItem:TEI2HTML($cell) }</td>
						}
					</tr>
			}
		</tbody>
	</table>
};

declare function viewItem:worknav($item) {
	(
		<a class="w3-bar-item page-scroll" href="#description">Description</a>,
		if ($item//t:placeName) then
			<a
				class="w3-bar-item page-scroll"
				href="{ $config:appUrl }/IndexPlaces?entity={ string($item/@xml:id) }"
			>Places Index</a>
		else (
		),
		if ($item//t:persName) then
			<a
				class="w3-bar-item page-scroll"
				href="{ $config:appUrl }/IndexPersons?entity={ string($item/@xml:id) }"
			>Persons Index</a>
		else (
		),
		if ($item//t:body[t:div[@type = "edition"][t:ab or t:div[@type = "textpart"]]]) then
			<a class="w3-bar-item page-scroll w3-red" href="{ $config:appUrl }/works/{ $item/@xml:id }/text">Text</a>
		else (
		),
		if ($item//t:body[t:div[@type = "translation"][t:ab or t:div[@type = "textpart"]]]) then
			<a class="w3-bar-item page-scroll w3-red" href="{ $config:appUrl }/works/{ $item/@xml:id }/text">Translation</a>
		else (
		),
		<a class="w3-bar-item page-scroll" href="#bibliography">Bibliography</a>
	)
};

declare function viewItem:personnav($item) {
	(
		<a
			class="w3-bar-item page-scroll"
			href="{ $config:appUrl }/IndexPersons?pointer={ string($item/@xml:id) }"
		>Persons Index</a>,
		<a class="w3-bar-item page-scroll" href="#general">General</a>,
		if ($item//t:birth) then
			<a class="w3-bar-item page-scroll" href="#birth">Birth</a>
		else (
		),
		if ($item//t:floruit) then
			<a class="w3-bar-item page-scroll" href="#floruit">Floruit</a>
		else (
		),
		if ($item//t:death) then
			<a class="w3-bar-item page-scroll" href="#death">Death</a>
		else (
		)
	)
};

declare function viewItem:placenav($item) {
	(
		<a
			class="w3-bar-item page-scroll"
			href="{ $config:appUrl }/IndexPlaces?pointer={ string($item/@xml:id) }"
		>Places Index</a>,
		<a class="w3-bar-item page-scroll" href="#general">General</a>,
		<a class="w3-bar-item page-scroll" href="#description">Description</a>,
		<a class="w3-bar-item page-scroll" href="#map">Map</a>
	)
};

declare function viewItem:authnav($item) {
	(
		<a class="w3-bar-item page-scroll" href="#general">General</a>,
		<a class="w3-bar-item page-scroll" href="#description">Description</a>,
		<a class="w3-bar-item page-scroll" href="#authors">Authors</a>
	)
};

declare function viewItem:manuscriptnav($item) {
	(
		if ($item//t:placeName) then
			<a
				class="w3-bar-item page-scroll"
				href="{ $config:appUrl }/IndexPlaces?entity={ string($item/@xml:id) }"
			>Places Index</a>
		else (
		),
		if ($item//t:persName) then
			<a
				class="w3-bar-item page-scroll"
				href="{ $config:appUrl }/IndexPersons?entity={ string($item/@xml:id) }"
			>Persons Index</a>
		else (
		),
		<a class="w3-bar-item page-scroll" href="#general">General</a>,
		<a class="w3-bar-item page-scroll" href="#description">Description</a>,
		<a class="w3-bar-item page-scroll" href="#generalphysical">Physical Description</a>,
		if ($item//t:msPart or $item//t:msFrag) then
			<div class="w3-bar-item">
            Main parts
            <ul>
					{
						for $part in ($item//t:msPart, $item//t:msFrag)
						return <li>
							<a class="page-scroll" href="#{ $part/@xml:id }">Codicological unit { substring($part/@xml:id, 1) }</a>
						</li>
					}
				</ul>
			</div>
		else (
		),
		if ($item//t:additional//t:listBibl) then
			<a class="w3-bar-item page-scroll" href="#catalogue">Catalogue</a>
		else (
		),
		if ($item//t:body[t:div]) then
			<a class=" w3-bar-item page-scroll" href="#transcription">Transcription </a>
		else (
		),
		<a class="w3-bar-item page-scroll" href="#footer">Authors</a>,
		<button class="w3-button w3-red w3-bar-item" onclick="openAccordion('NavByIds')">Show more links</button>,
		<ul class="w3-bar-item w3-hide" id="NavByIds">
			{
				for $node at $p in
					$item//t:*[not(self::t:TEI)][not(self::t:category)][not(self::t:editor)][not(self::t:calendar)][@xml:id]
				let $anchor := string($node/@xml:id)
				order by $p
				return <li>
					<a class="page-scroll" href="#{ $anchor }">
						{
							if ($anchor = "ms") then
								"General manuscript description"
							else if (starts-with($anchor, "p") and matches($anchor, "^\w\d+$")) then
								"Codicological Unit " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (starts-with($anchor, "f") and matches($anchor, "^\w\d+$")) then
								"Fragment " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (starts-with($anchor, "t") and matches($anchor, "\w\d+")) then
								"Title " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (matches($anchor, "^b\d+$")) then
								"Binding " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (matches($anchor, "^a\d+$")) then
								"Additio " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (matches($anchor, "^e\d+$")) then
								"Extra " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (matches($anchor, "^d\d+$")) then
								"Decoration " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (starts-with($anchor, "coloph") and matches($anchor, "coloph")) then
								"Colophon " || substring-after($anchor, "coloph") || string-join(viewItem:headercontext($node))
							else if (contains($anchor, "_i") and matches($anchor, "\w\d+")) then
								"Item " ||
									substring-after(
										$anchor,
										"_i"
									) (: || string-join(viewItem:headercontext($node)) || string-join($node/t:title//text()) :)
							else if (starts-with($anchor, "q") and matches($anchor, "\w\d+")) then
								"Quire " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else if (starts-with($anchor, "h") and matches($anchor, "\w\d+")) then
								"Hand " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
							else
								$node/name()
						}
					</a>
				</li>
			}
		</ul>
	)
};

declare function viewItem:switchsubids($anchor, $node) {
	if ($anchor = "ms") then
		" General manuscript description"
	else if (starts-with($anchor, "p") and matches($anchor, "^\w\d+$")) then
		" Codicological Unit " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (starts-with($anchor, "f") and matches($anchor, "^\w\d+$")) then
		" Fragment " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (starts-with($anchor, "t") and matches($anchor, "\w\d+")) then
		" Title " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (matches($anchor, "^b\d+$")) then
		" Binding " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (matches($anchor, "^a\d+$")) then
		" Additio " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (matches($anchor, "^e\d+$")) then
		" Extra " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (matches($anchor, "^d\d+$")) then
		" Decoration " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (starts-with($anchor, "coloph") and matches($anchor, "coloph")) then
		" Colophon " || substring-after($anchor, "coloph") || string-join(viewItem:headercontext($node))
	else if (contains($anchor, "_i") and matches($anchor, "\w\d+")) then (
		" Item " || substring-after($anchor, "_i")
	(: || string-join(viewItem:headercontext($node)) ,
                                            if(count($node/t:title) ge 1) then viewItem:TEI2HTML($node/t:title[1]) else () :) ) else if (
		starts-with($anchor, "q") and matches($anchor, "\w\d+")
	) then
		" Quire " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else if (matches($anchor, "^h\d+$")) then
		" Hand " || substring($anchor, 1) || string-join(viewItem:headercontext($node))
	else
		$node/name()
};

declare function viewItem:categoryname($item, $type) {
	" " || $item//t:category[@xml:id = $type]/t:catDesc/text()
};

declare function viewItem:nav($item) {
	let $type := $item/@type
	return switch ($type)
		case "work" return
			viewItem:worknav($item)
		case "studies" return
			viewItem:worknav($item)
		case "nar" return
			viewItem:authnav($item)
		case "pers" return
			viewItem:personnav($item)
		case "place" return
			viewItem:placenav($item)
		case "ins" return
			viewItem:placenav($item)
		case "auth" return
			viewItem:authnav($item)
		case "mss" return
			viewItem:manuscriptnav($item)
		default return
			()
};

declare function viewItem:capitalize-first($arg as xs:string?) as xs:string? {
	concat(upper-case(substring(string($arg), 1, 1)), substring($arg, 2))
};

declare %private function number:RomanToInteger($romannumber, $followingvalue) {
	if (ends-with($romannumber, "CM")) then
		900 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 900)
	else if (ends-with($romannumber, "M")) then
		1000 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 1000)
	else if (ends-with($romannumber, "CD")) then
		400 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 400)
	else if (ends-with($romannumber, "D")) then
		500 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 500)
	else if (ends-with($romannumber, "XC")) then
		90 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 90)
	else if (ends-with($romannumber, "C")) then
		(
			if (100 ge number($followingvalue)) then
				100
			else
				-100
		) +
			number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 100)
	else if (ends-with($romannumber, "XL")) then
		40 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 40)
	else if (ends-with($romannumber, "L")) then
		50 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 50)
	else if (ends-with($romannumber, "IX")) then
		9 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 9)
	else if (ends-with($romannumber, "X")) then
		(
			if (10 ge number($followingvalue)) then
				10
			else
				-10
		) +
			number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 10)
	else if (ends-with($romannumber, "IV")) then
		4 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 2), 4)
	else if (ends-with($romannumber, "V")) then
		5 + number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 5)
	else if (ends-with($romannumber, "I")) then
		(
			if (1 ge number($followingvalue)) then
				1
			else
				-1
		) +
			number:RomanToInteger(substring($romannumber, 1, string-length($romannumber) - 1), 1)
	else
		0
};

declare %private function viewItem:analyseMeasure($measure) {
	let $regex1 := "\s*(\d+)\s*\+\s*(\d+)\s*\+\s*(\d+)\s*"
	let $regex2 := "\s*(\d+)\s*\+\s*(\d+)\s*"
	let $regex3 := "\s*([ivx|IVX]+)\s*\+\s*(\d{1,3})\s*\+\s*([ivx|IVX]+)\s*"
	let $regex4 := "\s*([ivx|IVX]+)\s*\+\s*(\d{1,3})\s*"
	let $regex5 := "\s*(\d{1,3})\s*\+\s*([ivx|IVX]+)\s*"
	let $regex6 := ".*\((.*)\)"

	return if (matches($measure, $regex1)) then
		let $analyse := analyze-string($measure, $regex1)
		return (
			for $m in $analyse/s:match
			return (
				<beginning>{ $m/s:group[@nr = "1"] }</beginning>,
				<text>{ $m/s:group[@nr = "2"] }</text>,
				<end>{ $m/s:group[@nr = "3"] }</end>
			),
			for $n in $analyse/s:not-match
			return $n
		)
	else if (matches($measure, $regex2)) then
		let $analyse := analyze-string($measure, $regex2)
		return (
			for $m in $analyse/s:match
			return let $values := <vals>
					<val>{ $m/s:group[@nr = "1"]/text() }</val>
					<val>{ $m/s:group[@nr = "2"]/text() }</val>
				</vals>
				let $max := max($values//*:val)
				let $min := min($values//*:val)
				return (
					if ($min = xs:integer($m/s:group[@nr = "1"]/text())) then
						<beginning>{ $min }</beginning>
					else (
					),
					<text>{ $max }</text>,
					if ($min = xs:integer($m/s:group[@nr = "2"]/text())) then
						<end>{ $min }</end>
					else (
					)
				),
			for $n in $analyse/s:not-match
			return $n
		)
	else if (matches($measure, $regex3)) then
		let $analyse := analyze-string($measure, $regex3)
		return (
			for $m in $analyse/s:match
			return (
				<beginning>{ format-number(number:RomanToInteger($m/s:group[@nr = "1"]/text(), 0), "####") }</beginning>,
				<text>{ $m/s:group[@nr = "2"]/text() }</text>,
				<end>{ format-number(number:RomanToInteger($m/s:group[@nr = "3"]/text(), 0), "####") }</end>
			),
			for $n in $analyse/s:not-match
			return $n
		)
	else if (matches($measure, $regex4)) then
		let $analyse := analyze-string($measure, $regex4)
		return (
			for $m in $analyse/s:match
			return (
				<beginning>{ format-number(number:RomanToInteger($m/s:group[@nr = "1"]/text(), 0), "####") }</beginning>,
				<text>{ $m/s:group[@nr = "2"]/text() }</text>
			),
			for $n in $analyse/s:not-match
			return $n
		)
	else if (matches($measure, $regex5)) then
		let $analyse := analyze-string($measure, $regex5)
		return (
			for $m in $analyse/s:match
			return (
				<text>{ $m/s:group[@nr = "1"]/text() }</text>,
				<end>{ format-number(number:RomanToInteger($m/s:group[@nr = "2"]/text(), 0), "####") }</end>
			),
			for $n in $analyse/s:not-match
			return $n
		)
	else if (matches($measure, $regex6)) then
		let $analyse := analyze-string($measure, $regex6)
		return (
			for $m in $analyse/s:match
			return viewItem:analyseMeasure($m/s:group[@nr = "1"]/text())
		)
	else
		$measure
};

declare %private function viewItem:measure($measure) {
	let $parsedMeasure := viewItem:analyseMeasure($measure)
	let $totalprotectives := if ($parsedMeasure//*:beginning and $parsedMeasure//*:end) then
		xs:integer($parsedMeasure//*:beginning/data()) + xs:integer($parsedMeasure//*:end/data())
	else if ($parsedMeasure//*:beginning and not($parsedMeasure//*:end)) then
		xs:integer($parsedMeasure//*:beginning/data())
	else if ($parsedMeasure//*:end and not($parsedMeasure//*:beginning)) then
		xs:integer($parsedMeasure//*:end/data())
	else (
	)
	let $seq := (
		if ($parsedMeasure//*:beginning) then
			if (xs:integer($parsedMeasure//*:beginning/data()) gt 1) then
				" i-" || lower-case(viewItem:n2roman($parsedMeasure//*:beginning/data()))
			else
				"i"
		else (
		),
		"+",
		format-number($parsedMeasure//*:text/data(), "####"),
		if ($parsedMeasure//*:end) then (
			"+",
			if ((xs:integer($parsedMeasure//*:end/data()) gt 1) and $parsedMeasure//*:beginning) then
				viewItem:smallroman(($parsedMeasure//*:beginning/data() + 1)) || "-" || viewItem:smallroman($totalprotectives)
			else
				viewItem:smallroman($totalprotectives)
		) else (
		)
	)
	return string-join($seq)
};

declare %private function viewItem:smallroman($val) {
	lower-case(viewItem:n2roman($val))
};

(: return the concatenation of strings by continuous reduction :)
declare function viewItem:n2roman($num as xs:integer) as xs:string {
	(: the basis of transformation is a series of strings for components :)
	let $values := (
		<value char="I" num="1" />,
		<value char="IV" num="4" />,
		<value char="V" num="5" />,
		<value char="IX" num="9" />,
		<value char="X" num="10" />,
		<value char="XL" num="40" />,
		<value char="L" num="50" />,
		<value char="XC" num="90" />,
		<value char="C" num="100" />,
		<value char="CD" num="400" />,
		<value char="D" num="500" />,
		<value char="CM" num="900" />,
		<value char="M" num="1000" />
	)
	return (: as long as we have a number, keep going :) if ($num) then
		(: reduce by the largest number that has a string value :)

		for $val in $values[@num <= $num][fn:last()]
		return (: using the highest value :) fn:concat($val/@char, viewItem:n2roman($num - xs:integer($val/@num)))
	(: nothing left :)
	else
		""
};

declare %private function viewItem:fulllang($lang) {
	try { $viewItem:lang//t:item[@xml:id = $lang]/text() } catch * { util:log("INFO", $lang) }
};

(:~
 : " (Language)" for incipit/explicit headings, or empty when lang is missing/unknown.
 :)
declare %private function viewItem:lang-paren($lang) as xs:string? {
	let $label := normalize-space(string(viewItem:fulllang($lang)))
	return if ($label) then
		concat(" (", $label, ")")
	else (
	)
};

declare %private function viewItem:keywordtag($x) {
	<span class="w3-tag w3-gray">
		<a href="{ $config:appUrl }/newSearch.html?searchType=text&amp;mode=any&amp;termkey={ $x }" target="_blank">
			{ exptit:printTitleID($x) }
		</a>
	</span>
};

declare %private function viewItem:keywordgroup($keys) {
	if ($keys) then
		<div class="w3-row">
			{
				for $x in distinct-values($keys)
				return viewItem:keywordtag($x)
			}
		</div>
	else (
	)
};

declare %private function viewItem:keywordgroupauth($keys) {
	if ($keys) then
		<div class="w3-row">
			{
				for $x in $keys
				let $auth := string($x/@passive)
				return viewItem:keywordtag($x)
			}
		</div>
	else (
	)
};

declare %private function viewItem:keywordgroupmulti($keys) {
	if ($keys) then
		<div class="w3-row">
			{
				if (contains($keys, " ")) then
					for $x in tokenize($keys, " ")
					return viewItem:keywordtag($x)
				else
					let $type := $keys
					return viewItem:keywordtag($type)
			}
		</div>
	else (
	)
};

(:~
 : returns a selector with values which can be searched. a javascript will pick the selected one and send it to the restxq to get related items
 :)
declare function viewItem:keywords($file, $collection) {
	let $id := string($file/@xml:id)
	let $classes :=
		for $class in $file//t:term/@key
		return $config:appUrl || "/" || $class
	let $options := switch ($collection)
		(: decides on the basis of the collection what is relevant to match related records :)
		case "manuscripts" return
			(
				viewItem:keywordgroup($file//t:term/@key),
				viewItem:keywordgroup($file//t:supportDesc/t:material/@key),
				viewItem:keywordgroup($file//t:handNote[@script]/@script),
				viewItem:keywordgroup($file//t:objectDesc/@form)
			)
		case "works" return
			(viewItem:keywordgroup($file//t:term/@key))
		case "studies" return
			(viewItem:keywordgroup($file//t:term/@key))
		case "narratives" return
			(viewItem:keywordgroup($file//t:term/@key))
		case "places" return
			(
				viewItem:keywordgroup($file//t:term/@key),
				viewItem:keywordgroup($file//t:settlement/@ref),
				viewItem:keywordgroup($file//t:region/@ref),
				viewItem:keywordgroup($file//t:country/@ref),
				viewItem:keywordgroupmulti($file//t:place/@type)
			)
		case "institutions" return
			(
				viewItem:keywordgroup($file//t:term/@key),
				viewItem:keywordgroup($file//t:settlement/@ref),
				viewItem:keywordgroup($file//t:region/@ref),
				viewItem:keywordgroup($file//t:country/@ref),
				viewItem:keywordgroupmulti($file//t:place/@type)
			)
		case "persons" return
			(
				viewItem:keywordgroup($file//t:term/@key),
				viewItem:keywordgroup($file//t:roleName/@type),
				viewItem:keywordgroup($file//t:faith/@type),
				viewItem:keywordgroup($file//t:occupation/@type)
			)
		default return
			viewItem:keywordgroup($file//t:term/@key)
	return if (count($options) gt 1) then
		<div class="w3-container" id="keywordslist"><h3>Keywords</h3>{ $options }</div>
	else (
	)
};

declare function viewItem:zotero($file) {
	let $id := string($file/@xml:id)
	return <div class="w3-container" id="zoterolink">
		<h3>Check for additional bibliography</h3>
		<div>
			<a
				href="{
					concat(
						"https://api.zotero.org/groups/358366/items?tag=",
						$id,
						"&amp;format=bib&amp;style=hiob-ludolf-centre-for-ethiopian-studies-with-url-doi&amp;linkwrap=1"
					)
				}  target='_blank'"
			>Click on this link to view bibliography mentioning this record</a>
		</div>
	</div>
};

declare function viewItem:osm($item) {
	let $coor := string($item//t:location/t:geo)
	let $geo := tokenize($coor, ",")
	let $geo1 := substring-before($coor, " ")
	let $geo2 := substring-after($coor, " ")
	let $marker := concat("=", $geo1, "%2C", $geo2)
	return if ($item//t:location/t:geo) then
		<div class="w3-container w3-padding float">
			<iframe
				height="350"
				src="https://www.openstreetmap.org/export/embed.html?bbox=33.68408203125001%2C11.646856393732364%2C42.857666015625%2C16.883403464236842&amp;layer=mapnik&amp;marker={
					$geo1
				}%2C{ $geo2 }"
				style="border: 1px solid black"
				width="425" />
			<br />
			<small>
				<a
					href="https://www.openstreetmap.org/?mlat={ $geo1 }&amp;mlon={ $geo2 }#map=8/{ $geo1 }/{ $geo2 }"
				>Show a larger map</a>
			</small>
		</div>
	else (
	)
};
