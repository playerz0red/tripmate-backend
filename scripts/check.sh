#!/usr/bin/env bash
set -euo pipefail

: "${URL:?Задай URL проекта}" "${KEY:?Задай KEY, публичный ключ}"

[ -z "${CHECK_EMAIL:-}" ] || : "${EMAIL:?Для CHECK_EMAIL задай EMAIL, свою настоящую почту}"
EMAIL=${EMAIL:-tripmate-check-$(date +%s)-$RANDOM@gmail.com}
PASSWORD=${PASSWORD:-check-$(openssl rand -hex 8)}
ROME=00000000-0000-4000-8000-000000000001
TMP=$(mktemp -d)
TOKEN=""
cleanup() {
  [ -z "$TOKEN" ] || curl -s -o /dev/null -X POST "$URL/functions/v1/delete-account" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" || true
  rm -rf "$TMP"
}
trap cleanup EXIT

ok() { printf '✓ %s\n' "$1"; }
fail() { printf '✗ %s\n' "$1"; [ -s "$TMP/body" ] && head -c 600 "$TMP/body"; echo; exit 1; }

call() {
  local method=$1 path=$2; shift 2
  local auth=()
  [ -n "$TOKEN" ] && auth=(-H "Authorization: Bearer $TOKEN")
  CODE=$(curl -sS -o "$TMP/body" -w '%{http_code}' -X "$method" "$URL$path" -H "apikey: $KEY" ${auth[@]+"${auth[@]}"} "$@")
}
expect() { [ "$CODE" = "$1" ] || fail "$2: ждали $1, пришло $CODE"; }
has() { jq -e "$1" "$TMP/body" > /dev/null || fail "$2"; }
JSON=(-H "Content-Type: application/json")

call GET "/rest/v1/places?select=name_ru,place_photos(thumb_path),place_hours(weekday)&city_id=eq.$ROME&limit=100"
expect 200 "Каталог"
has 'length >= 40 and all(.[]; (.place_photos | length) > 0 and (.place_hours | length) > 0)' "В каталоге меньше 40 мест или есть место без фото или часов"
ok "Гость читает каталог: $(jq length "$TMP/body") мест, у каждого есть фото и часы"

call DELETE "/rest/v1/places?id=eq.$ROME"
expect 401 "Гость меняет каталог"
ok "Гость не может менять каталог"

QUERY='{ placeCollection(first: 1) { edges { node { nameRu photos { edges { node { fullPath } } } hours { edges { node { weekday } } } } } } }'
call POST "/graphql/v1" "${JSON[@]}" -d "$(jq -n --arg q "$QUERY" '{query: $q}')"
expect 200 "GraphQL"
has '(.errors | not) and (.data.placeCollection.edges[0].node | (.photos.edges | length) > 0 and (.hours.edges | length) > 0)' "GraphQL не вернул место с фото и часами"
PHOTO=$(jq -r '.data.placeCollection.edges[0].node.photos.edges[0].node.fullPath' "$TMP/body")
ok "GraphQL отдаёт место, фото и часы одним запросом"

if [ -z "${SKIP_FILES:-}" ]; then
  call GET "/storage/v1/object/public/catalog/$PHOTO"
  expect 200 "Фото $PHOTO"
  ok "Фото каталога открывается"

  call GET "/rest/v1/cities?id=eq.$ROME&select=map_path,map_size_bytes,map_sha256"
  MAP=$(jq -r '.[0].map_path' "$TMP/body") SIZE=$(jq -r '.[0].map_size_bytes' "$TMP/body") SHA=$(jq -r '.[0].map_sha256' "$TMP/body")
  call GET "/storage/v1/object/public/maps/$MAP" -H "Range: bytes=0-99"
  expect 206 "Карта частями"
  call GET "/storage/v1/object/public/maps/$MAP"
  expect 200 "Карта целиком"
  [ "$(wc -c < "$TMP/body" | tr -d ' ')" = "$SIZE" ] || { : > "$TMP/body"; fail "Размер карты не совпал с map_size_bytes"; }
  [ "$(openssl dgst -sha256 -r "$TMP/body" | cut -d' ' -f1)" = "$SHA" ] || { : > "$TMP/body"; fail "Сумма карты не совпала с map_sha256"; }
  ok "Карта отдаётся частями, размер и сумма совпадают"
fi

call POST "/auth/v1/signup" "${JSON[@]}" -d "$(jq -n --arg e "$EMAIL" --arg p "$PASSWORD" '{email: $e, password: $p, data: {display_name: "Анна"}}')"
expect 200 "Регистрация"
has '.access_token and .user.id' "Регистрация не вернула токен"
TOKEN=$(jq -r .access_token "$TMP/body") REFRESH=$(jq -r .refresh_token "$TMP/body") USER_ID=$(jq -r .user.id "$TMP/body")
ok "Регистрация"

call GET "/rest/v1/profiles?select=display_name"
has '. == [{"display_name": "Анна"}]' "Профиль не создан"
ok "Профиль создан вместе с пользователем"

TRIP=$(uuidgen | tr '[:upper:]' '[:lower:]')
trip() {
  jq -n --arg id "$TRIP" --arg title "$1" --arg at "$2" '[{id: $id, title: $title, destination_name: "Рим", country_code: "IT", latitude: 41.89, longitude: 12.48, time_zone: "Europe/Rome", start_date: "2027-05-14", end_date: "2027-05-18", currency: "EUR", edited_at: $at}]'
}
UPSERT=("${JSON[@]}" -H "Prefer: resolution=merge-duplicates,return=representation")
call POST "/rest/v1/trips" "${UPSERT[@]}" -d "$(trip Отпуск 2026-01-02T10:00:00Z)"
expect 201 "Поездка"
call POST "/rest/v1/trips" "${UPSERT[@]}" -d "$(trip Отпуск 2026-01-02T10:00:00Z)"
expect 200 "Повтор поездки"
call POST "/rest/v1/trips" "${UPSERT[@]}" -d "$(trip Старое 2026-01-01T10:00:00Z)"
has 'length == 1 and .[0].title == "Отпуск"' "Запоздавшая правка затёрла новую"
ok "Поездка: повтор не создаёт дубль, старая правка не затирает новую"

base64 -d > "$TMP/test.jpg" <<< "/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AKp//2Q=="
call POST "/storage/v1/object/user-media/$USER_ID/covers/test.jpg" -H "Content-Type: image/jpeg" --data-binary "@$TMP/test.jpg"
expect 200 "Личный файл"
call GET "/storage/v1/object/authenticated/user-media/$USER_ID/covers/test.jpg"
expect 200 "Чтение своего файла"
call POST "/storage/v1/object/user-media/$USER_ID/other/test.jpg" -H "Content-Type: image/jpeg" --data-binary "@$TMP/test.jpg"
[ "$CODE" != 200 ] || fail "Файл попал в чужую папку"
ok "Личный файл загружается, в лишнюю папку сервер не пускает"

call POST "/auth/v1/token?grant_type=refresh_token" "${JSON[@]}" -d "$(jq -n --arg r "$REFRESH" '{refresh_token: $r}')"
expect 200 "Обновление токена"
TOKEN=$(jq -r .access_token "$TMP/body")
ok "Токен обновляется"

if [ -n "${CHECK_EMAIL:-}" ]; then
  call POST "/auth/v1/recover?redirect_to=tripmate://auth/reset" "${JSON[@]}" -d "$(jq -n --arg e "$EMAIL" '{email: $e}')"
  expect 200 "Письмо для сброса пароля"
  ok "Письмо для сброса пароля отправлено на $EMAIL, проверь ящик"
fi

call POST "/functions/v1/delete-account"
expect 204 "Удаление аккаунта"
call POST "/functions/v1/delete-account"
expect 204 "Повторное удаление"
call GET "/rest/v1/trips?select=id"
has '. == []' "Поездка осталась после удаления аккаунта"
TOKEN=""
call POST "/auth/v1/token?grant_type=password" "${JSON[@]}" -d "$(jq -n --arg e "$EMAIL" --arg p "$PASSWORD" '{email: $e, password: $p}')"
expect 400 "Вход после удаления"
ok "Аккаунт удалён вместе с данными, повторный запрос безопасен"

echo "Всё работает: $URL"
