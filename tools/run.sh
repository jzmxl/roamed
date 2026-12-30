#!/bin/bash
# Rebuilds the map from Natural Earth. Needs the three GeoJSON files named in prepare.py and `npm i mapshaper earcut` in the geo folder.
set -e; G=$1; T="$(cd "$(dirname "$0")" && pwd)"; python3 "$T/prepare.py" "$G"; cd "$G"
npx mapshaper-xl 6gb -i regions.geojson -clean -dissolve rid copy-fields=cid -simplify weighted interval=${2:-1100} keep-shapes -filter-islands min-area=6km2 keep-shapes -clean -o r.json format=geojson precision=0.0001
npx mapshaper-xl 6gb -i r.json -dissolve cid -o c.json format=geojson precision=0.0001
npx mapshaper-xl 6gb -i r.json -lines cid -o l.json format=geojson precision=0.0001
npx mapshaper -i lakes.geojson -simplify interval=1500 keep-shapes -o lk.json format=geojson
node "$T/mesh.mjs" "$G" "$T/../ios/Resources"
