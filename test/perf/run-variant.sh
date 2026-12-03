#!/usr/bin/env bash
# Time one catalog.xqm variant on a throwaway eXist container.
# Uploads the module, restarts the container (cold JVM + caches), then runs the
# bake-shape harness once cold and 5 more times (2 primes + 3 measured warm).
# Usage: run-variant.sh NAME path/to/catalog.xqm OUTDIR
# Env: CONTAINER (default betmas-profile), PORT (default 8092)
set -euo pipefail
name=$1 module=$2 out=$3
container=${CONTAINER:-betmas-profile}
port=${PORT:-8092}
if [ "$port" = 8082 ]; then
	echo "refusing to run against :8082 (shared stack); use the throwaway profile container on :8092" >&2
	exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
export EXISTDB_SERVER=http://127.0.0.1:$port/exist EXISTDB_USER=admin EXISTDB_PASS=

xst upload "$module" /db/apps/BetMasWeb/modules/ >/dev/null
docker cp "$here/sample.xml" "$container:/tmp/sample.xml"
docker cp "$here/record-label-timing.xq" "$container:/tmp/q.xq"
docker restart "$container" >/dev/null
until [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/exist/rest/db")" = 200 ]; do sleep 5; done

for i in cold 1 2 3 4 5; do
	docker exec "$container" java org.exist.start.Main client --no-gui -u admin -P "" -F /tmp/q.xq \
		>"$out/$name-$i.out" 2>/dev/null
done
python3 "$here/summarize.py" times "$out/$name-cold.out"
python3 "$here/summarize.py" mean 2 "$out/$name-"{1,2,3,4,5}.out
