# GraphQL

Через GraphQL удобно брать каталог: поиск и карточку места с фото и часами одним запросом. Вход, файлы и отправка своих данных — через REST, см. [API.md](API.md) и [SYNC.md](SYNC.md).

| Что | Где |
| --- | --- |
| Запросы | `POST https://sfxxrujcbjibgiotypjr.supabase.co/graphql/v1` |
| GraphiQL — попробовать в браузере | https://playerz0red.github.io/tripmate-backend/graphiql/ |
| Схема | файл [schema.graphqls](../schema.graphqls) в этом репозитории |

Заголовок нужен один — `apikey` с публичным ключом. Токен для каталога не нужен.

В примерах `$URL` и `$KEY` — адрес и ключ, как их задать, написано в [README](../README.md#с-чего-начать).

## Попробовать

```bash
curl "$URL/graphql/v1" -H "apikey: $KEY" -H "Content-Type: application/json" \
  -d '{"query":"{ placeCollection(first: 3) { edges { node { nameRu rating } } } }"}'
```

Удобнее открыть [GraphiQL](https://playerz0red.github.io/tripmate-backend/graphiql/): запросы из этой страницы там уже написаны, осталось нажать ▶. По полям есть подсказки, а слева открывается описание схемы.

## Поиск

```graphql
query SearchPlaces($text: String!, $after: Cursor) {
  placeCollection(
    first: 10
    after: $after
    filter: { or: [{ nameRu: { ilike: $text } }, { nameEn: { ilike: $text } }] }
    orderBy: [{ rating: DescNullsLast }, { id: AscNullsLast }]
  ) {
    edges {
      node {
        id nameRu kindRu rating ticketPrice ticketCurrency
        photos(first: 1, orderBy: [{ position: AscNullsLast }]) {
          edges { node { thumbPath } }
        }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
```

Слово передавай в процентах: `{"text": "%навона%"}`. Регистр не важен. `%%` вернёт все места.

Фильтры добавляются в `filter` через запятую и работают вместе:

| Фильтр | Как написать |
| --- | --- |
| Категория | `category: { eq: "food" }` — `attraction`, `food` или `museum` |
| Рейтинг от | `rating: { gte: "4.5" }` |
| Бесплатно | `ticketPrice: { eq: "0" }` |

## Карточка места

```graphql
query PlaceDetails($id: UUID!) {
  placeCollection(filter: { id: { eq: $id } }) {
    edges {
      node {
        id nameRu kindRu descriptionRu address latitude longitude
        rating reviewsCount ticketPrice ticketCurrency
        visitMinMinutes visitMaxMinutes
        photos(first: 20, orderBy: [{ position: AscNullsLast }]) {
          edges { node { fullPath width height author license sourceUrl } }
        }
        hours(first: 30, orderBy: [{ weekday: AscNullsLast }, { opensAt: AscNullsLast }]) {
          edges { node { weekday opensAt closesAt } }
        }
      }
    }
  }
}
```

Проверь на Колизее: `{"id": "00000000-0000-4000-8000-000000000102"}`. Если такого места нет, придёт пустой список `edges` без ошибки.

Что значат поля и как читать часы работы — в [API.md](API.md#поля-места). Полный адрес фото — `https://sfxxrujcbjibgiotypjr.supabase.co/storage/v1/object/public/catalog/` и значение `fullPath`.

## Страницы

Возьми `pageInfo.endCursor` и передай его в `after`. Когда `hasNextPage` равен `false`, данных больше нет. За раз приходит не больше 30 записей, даже если попросить больше.

## На что обратить внимание

- **Часть чисел приходит строкой**: `rating` — `"4.7"`, `ticketPrice` — `"18.000"`, `mapSizeBytes` — `"2819227"`. В REST те же поля приходят числом. `latitude` и `longitude` — обычные числа.
- **`UUID`, `Cursor`, `Time` и `Datetime`** — тоже строки.
- **Подсказки по полям работают только на учебном сервере.** На сервере для показа описание схемы закрыто, сами запросы работают так же.
- **Ошибка приходит с кодом `200`** и полем `errors`. Проверяй его в каждом ответе.
- **Свои поездки и траты отправляй через REST**, в `schema.graphqls` их нет.

## Apollo iOS

Скачай [schema.graphqls](../schema.graphqls), положи в проект и укажи в `apollo-codegen-config.json` как схему. Адрес сервера — `https://sfxxrujcbjibgiotypjr.supabase.co/graphql/v1`, заголовок `apikey` добавляй к каждому запросу.
