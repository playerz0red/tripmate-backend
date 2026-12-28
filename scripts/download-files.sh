#!/usr/bin/env bash
set -euo pipefail

URL=https://sfxxrujcbjibgiotypjr.supabase.co
KEY=sb_publishable_Q8p-4jNL0qTkYGAxzjFB8A_1uLctV52
FILES=$URL/storage/v1/object/public

cd "$(dirname "$0")/.."

paths=$(curl -fsS "$URL/rest/v1/place_photos?select=full_path,thumb_path" -H "apikey: $KEY" | jq -r '.[][]')
echo "$paths" | xargs -P 6 -I {} curl -fsS --create-dirs -o "photos/{}" "$FILES/catalog/{}"

map=$(curl -fsS "$URL/rest/v1/cities?select=map_path&map_path=not.is.null&limit=1" -H "apikey: $KEY" | jq -r '.[0].map_path')
curl -fsS --create-dirs -o "maps/dev/$map" "$FILES/maps/$map"

echo "Фото: $(echo "$paths" | wc -l | tr -d ' '), карта: $map"
