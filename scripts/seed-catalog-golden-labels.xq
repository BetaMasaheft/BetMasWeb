xquery version "3.1";

(:~
 : Emits test/xqs/catalog-golden-labels.xml from the live catalog.
 :
 : Re-seeding is deliberate: edit the id lists below, run this against a stack
 : whose corpus you trust, hand-check every row, and commit the diff.
 :
 : EXISTDB_SERVER=http://127.0.0.1:8082/exist EXISTDB_USER=admin EXISTDB_PASS= \
 : xst execute -f scripts/seed-catalog-golden-labels.xq > test/xqs/catalog-golden-labels.xml
 :
 : Fix a bad row by choosing a different id, never by editing the expected
 : value: the value is whatever the catalog produces. The script refuses to emit
 : an empty label, a "No item:" notice or a "More than 1" notice; one error
 : lists every rejected row. The "Re-seed golden labels" workflow runs this over
 : REST (docs/GOLDEN-LABELS.md).
 : Sentinels that describe a true data gap (for example "No location record")
 : are legitimate and are pinned on purpose.
 :
 : Records use catalog:record-label; institutions use
 : catalog:institutions("catalog") — the same two resolvers
 : test/xqs/ts-catalog-golden-labels.xqm compares.
 :)
declare namespace t = "http://www.tei-c.org/ns/1.0";

import module namespace catalog = "https://www.betamasaheft.uni-hamburg.de/BetMasWeb/catalog" at "xmldb:exist:///db/apps/BetMasWeb/modules/catalog.xqm";

(: Manuscripts whose repository settlement is a listed wd: reference. :)
declare variable $wd-institution-tops as xs:string* := (
	"EMIP02916",
	"BLorient4849",
	"BerOrOct236",
	"BAVborget22",
	"IVEf953",
	"BDLpoc8",
	"EMIP02033",
	"GotD317",
	"BDLlaudor204"
);

(: LOC settlement ref, Paris baseline, UNESCO / EQM series. :)
declare variable $baselines as xs:string* := ("AG00001", "BNFet32", "DimmaUnesco1017", "EQMhag96");

(: True data gaps: the sentinel text is the expected value. :)
declare variable $true-gaps as xs:string* := ("RIE286", "EMML1480", "EMML1843");

(: Cardinality corners: several idno elements; a place record without a t:place. :)
declare variable $corners as xs:string* := ("RIE7751dasi", "LOC6533DabraSahayQwe");

(: Further manuscripts across repositories (largest holdings first). :)
declare variable $manuscripts as xs:string* := (
	"EMML100",
	"BNFabb100",
	"BNFet374",
	"IHA0123",
	"IHA0745",
	"EMIP00743",
	"EMIP01300",
	"DTEG002",
	"EYQG018",
	"CBD902",
	"ADSfragm20",
	"Je208e"
);

declare variable $works as xs:string* := (
	"LIT1367Exodus",
	"LIT1133Apolog",
	"LIT1556Gorgor",
	"LIT2830RepCh114",
	"LIT3508Epistle",
	"LIT3861KingList",
	"LIT4671MiracleQi",
	"LIT5487MiracleVisitation6",
	"LIT6310CCR5",
	"LIT7161MRWomb",
	"LIT0473IHA"
);

declare variable $persons as xs:string* := (
	"ETH1002Aadaa",
	"PRS0004IHA",
	"PRS10376Yohanne",
	"PRS11575Beht",
	"PRS12787GabraEgziabeher",
	"PRS1934IHA",
	"PRS2628Bel",
	"PRS3324DamteAs",
	"PRS4654GidayWa",
	"PRS5983KidanaW"
);

declare variable $places as xs:string* := (
	"LOC0006IHA",
	"LOC1165AddiKr",
	"LOC1652AyneMa",
	"LOC2138Cay",
	"LOC2629Deggwe",
	"LOC3080Ferheb",
	"LOC3112FuriMa",
	"LOC3595Gota",
	"LOC4081Kidana",
	"LOC6020Transk",
	"LOC6505Zuqnin"
);

declare variable $ins-records as xs:string* := (
	"INS0037YA",
	"INS0148RQM",
	"INS0302SanStefano",
	"INS0366TM",
	"INS0437Saint_Catherine_Monastery",
	"INS0509MuseumZafar",
	"INS0576AGV",
	"INS0774LUC",
	"INS0906BetaGo",
	"INS0974LeipzigUB"
);

declare variable $narratives as xs:string* := (
	"NAR0002feasts",
	"NAR0018SOdokiya",
	"NAR0048Alazar",
	"NAR0078Abrokoros",
	"NAR0095TranslatioTimotewos",
	"NAR0110SenMinas",
	"NAR0125SenBaptist",
	"NAR0140SenBabnuda",
	"NAR0170SenHabakkuk",
	"NAR0200SenLanginos"
);

declare variable $studies as xs:string* := (
	"STU0002Historia",
	"STU0003HistoriaTrEn",
	"STU0004HistoriaTrFr",
	"STU0005Dictionnaire",
	"STU0006Abrege",
	"STU0007Abregevers",
	"STU0008Lex",
	"STU0009AmharicGram",
	"STU0010Topographia",
	"STU0011CCRChurch"
);

(: Repositories of the manuscripts above plus two small ones; labels from the institutions list. :)
declare variable $institution-ids as xs:string* := (
	"INS0447EMIP",
	"INS00001BL",
	"INS0333SBB",
	"INS0003BAV",
	"INS0301IV",
	"INS0312BDL",
	"INS0880WHU",
	"INS0405Gottorf",
	"INS0303BNF",
	"INS0336EAG",
	"INS0037YA",
	"INS0437Saint_Catherine_Monastery"
);

declare variable $record-ids as xs:string* := (
	$wd-institution-tops,
	$baselines,
	$true-gaps,
	$corners,
	$manuscripts,
	$works,
	$persons,
	$places,
	$ins-records,
	$narratives,
	$studies
);

declare function local:rejected($label as xs:string) as xs:boolean {
	$label = "" or starts-with($label, "No item:") or starts-with($label, "More than 1 ")
};

let $institutions := catalog:institutions("catalog")
let $rows := (
	for $id in $record-ids
	return <row id="{ $id }" kind="record">{ normalize-space(string(catalog:record-label($id))) }</row>,
	for $id in $institution-ids
	return <row id="{ $id }" kind="institution">{ normalize-space(string(($institutions[@xml:id = $id])[1])) }</row>
)
(: Every rejected row is reported in one error, so one failed run lists them all. :)
let $rejected := $rows[local:rejected(string(.))]
return if (exists($rejected)) then
	error(
		xs:QName("local:bad-label"),
		"Seed guards rejected " ||
			count($rejected) ||
			" row(s). Choose another id for each:&#10;" ||
			string-join($rejected!("REJECTED " || @id || " | label is '" || string(.) || "'"), "&#10;")
	)
else
	<goldenLabels xmlns="http://www.tei-c.org/ns/1.0">
		{
			text { "&#10;&#9;" },
			comment {
				" Expected labels pinned from catalog:record-label and catalog:institutions('catalog'). Generated by scripts/seed-catalog-golden-labels.xq; do not edit values by hand. "
			},
			for $row in $rows
			return (text { "&#10;&#9;" }, <item corresp="{ $row/@id }" kind="{ $row/@kind }">{ string($row) }</item>),
			text { "&#10;" }
		}
	</goldenLabels>
