xquery version "3.1";

declare namespace sm = "http://exist-db.org/xquery/securitymanager";

declare variable $target external;

(: Create the groups needed in this app :)
for $group in ("Editors", "Cataloguers")
where not(sm:group-exists($group))
return sm:create-group($group),
(: Create logging collection. TODO: remove the use of it :)
if (not(xmldb:collection-available("/db/apps/log"))) then
	xmldb:create-collection("/db/apps", "log")
else (
),
(: Create placeholders. The real corpus (betmas-data image, or a dev
   instance with expanded.xar installed) already has /db/apps/expanded/*,
   so this is normally a no-op; on a bare instance (e.g. install-smoke CI,
   no data package involved) xmldb:create-collection requires each parent
   to exist first, so walk the path down instead of assuming it's there. :)
if (not(xmldb:collection-available("/db/apps/expanded"))) then
	xmldb:create-collection("/db/apps", "expanded")
else (
),
for $name in ("authority-files", "manuscripts", "institutions", "narratives", "persons", "places", "studies", "works")
let $col := "/db/apps/expanded/" || $name
return (
	if (not(xmldb:collection-available($col))) then
		xmldb:create-collection("/db/apps/expanded", $name)
	else (
	),
	if (not(xmldb:collection-available($col || "/new"))) then
		xmldb:create-collection($col, "new")
	else (
	)
),
(:~
 : Titles-off defaults: pin catalog backends into services.xml at package
 : install. BetMasInitInstance finish.xq still overwrites this document from
 : runtime env on full-stack first boot; the Web CI image never re-runs
 : finish, so without this write catalog:backend() would stay on legacy and
 : empty title[@type=full] would break label serve paths.
 :)
let $backend-envs := (
	"CATALOG_BACKEND_EXPTIT",
	"CATALOG_BACKEND_LABEL",
	"CATALOG_BACKEND_LABELS",
	"CATALOG_BACKEND_INSTITUTIONS",
	"CATALOG_BACKEND_TEXTPARTS",
	"CATALOG_BACKEND_BIBL",
	"CATALOG_BACKEND_WEB_LIST",
	"CATALOG_BACKEND_VIEW_ITEM",
	"CATALOG_BACKEND_API_TITLES",
	"CATALOG_BACKEND_API_REST"
)
let $services-uri := $target || "/services.xml"
let $existing := if (doc-available($services-uri)) then
	doc($services-uri)/services
else
	<services />
let $merged := <services>
	{
		$existing/service[not(@env = $backend-envs)],
		for $env in $backend-envs
		return <service env="{ $env }">catalog</service>
	}
</services>
return (xmldb:store($target, "services.xml", $merged), sm:chmod(xs:anyURI($services-uri), "rw-r--r--"))
(:
 TODO: in a cronjob persist users to a volume
 When running this finish, sync users to the database
 :) 