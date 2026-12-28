# Свой сервер: запуск, проверка, выкладка

Чтобы писать приложение, это не нужно: общий сервер уже работает, адрес в [README](../README.md).

- [Запуск у себя](#запуск-у-себя)
- [Приложение и локальный сервер](#приложение-и-локальный-сервер)
- [Проверка](#проверка)
- [Выложить свой сервер](#выложить-свой-сервер)
- [Письма](#письма)
- [Изменить таблицы](#изменить-таблицы), [каталог](#изменить-каталог), [карту](#изменить-карту)
- [Сервер для показа](#сервер-для-показа)
- [GitHub Actions](#github-actions)
- [Swagger и GraphiQL](#swagger-и-graphiql)
- [Если что-то не работает](#если-что-то-не-работает)
- [Где что лежит](#где-что-лежит)

## Запуск у себя

Нужны Docker и Supabase CLI версии 3.8 или новее. Docker Desktop должен быть запущен.

```bash
brew install supabase
```

```bash
SUPABASE_AUTH_EMAIL_SMTP_ENABLED=false supabase start
```

Первый запуск долгий: скачиваются образы Docker. Таблицы и каталог создаются сами. Переменная в начале команды оставляет письма на твоём компьютере, без неё сервер попробует отправить их через Brevo. В конце команда покажет адреса и ключи:

| Что | Где |
| --- | --- |
| Адрес для приложения | `http://127.0.0.1:54321` |
| Ключ для `apikey` | `Publishable`, начинается с `sb_publishable_` |
| Панель с таблицами | http://127.0.0.1:54323 |
| Все письма сервера | http://127.0.0.1:54324 |

Так удобно проверять сброс пароля: письмо сразу появляется в этом ящике.

```bash
supabase stop
```

Данные сохранятся до следующего запуска. Начать с чистой базы — `supabase db reset`.

## Приложение и локальный сервер

- **Адрес.** Для симулятора — `http://127.0.0.1:54321`, для iPhone — IP твоего Mac: `http://192.168.x.x:54321`.
- **http.** Локальный сервер работает без https, поэтому в Info.plist нужно разрешение: `NSAppTransportSecurity` → `NSAllowsLocalNetworking = YES`.
- **Фото и карта.** На локальном сервере их нет, запросы вернут ошибку. Если нужны, выполни шаги 5 и 6 из раздела [«Выложить свой сервер»](#выложить-свой-сервер), только в командах замени `--remote` на `--local`.

## Проверка

```bash
supabase test db
```

18 тестов базы: кто что видит, повторная отправка, запоздавшие правки, чистка удалённого.

```bash
URL=http://127.0.0.1:54321 KEY=sb_publishable_... SKIP_FILES=1 ./scripts/check.sh
```

Скрипт проходит путь приложения по сети: каталог, GraphQL, регистрация, поездка, личный файл, удаление аккаунта. Нужен `jq`. Для выложенного сервера убери `SKIP_FILES=1`, тогда проверятся ещё фото и карта.

Проверить письмо:

```bash
CHECK_EMAIL=1 EMAIL=твоя_почта URL=https://PROJECT_REF.supabase.co KEY=sb_publishable_... ./scripts/check.sh
```

Скрипт заведёт аккаунт с этой почтой и в конце сотрёт его, поэтому почта не должна быть занята на сервере.

## Выложить свой сервер

Банковская карта не нужна, бесплатно можно держать два проекта. `PROJECT_REF` — 20 букв из адреса проекта.

1. На [supabase.com](https://supabase.com) создай проект, регион Frankfurt. Пароль базы сохрани в менеджере паролей.
2. Настрой почту, см. [Письма](#письма).
3. Войди и привяжи папку к проекту:
   ```bash
   supabase login
   ```
   ```bash
   supabase link PROJECT_REF
   ```
4. Выложи базу с каталогом, настройки и функцию удаления аккаунта. Каждая команда покажет изменения и спросит подтверждение, ответь `y`:
   ```bash
   supabase db push --remote --include-seed
   ```
   ```bash
   supabase config push
   ```
   ```bash
   supabase functions deploy delete-account --use-api
   ```
5. Скачай фото и карту с общего сервера, в репозитории их нет:
   ```bash
   ./scripts/download-files.sh
   ```
6. Загрузи их к себе:
   ```bash
   for d in photos/*/; do supabase storage cp -r "${d%/}" ss:///catalog/ --remote --experimental --yes; done
   ```
   ```bash
   supabase storage cp maps/dev/rome-v1.pmtiles ss:///maps/rome-v1.pmtiles --content-type application/octet-stream --remote --experimental
   ```
7. Возьми публичный ключ в **Settings → API Keys** и запусти [проверку](#проверка).

Секретный ключ `sb_secret_…` нигде не нужен. Не клади его ни в приложение, ни в репозиторий.

## Письма

Встроенная почта Supabase шлёт 2 письма в час и только участникам проекта, поэтому нужен свой SMTP. Подойдёт [Brevo](https://www.brevo.com): бесплатно, 300 писем в день.

1. **Senders, domains & dedicated IPs → Senders → Add a sender**: укажи свою почту и подтверди её.
2. **SMTP & API → SMTP → Generate a new SMTP key**. Ключ начинается с `xsmtpsib-`. Ключ со вкладки API не подойдёт.
3. Создай в корне файл `.env`, в репозиторий он не попадёт:
   ```
   SMTP_USER=логин со страницы SMTP
   SMTP_PASS=ключ
   SMTP_SENDER=почта из шага 1
   ```
4. Выложи настройки: `supabase config push`.

Без своего домена письма иногда попадают в спам.

## Изменить таблицы

Готовые миграции не редактируй, они уже выложены. Любое изменение — новый файл:

```bash
supabase migration new название
```

Проверь его у себя: `supabase db reset` и `supabase test db`. Потом выложи: `supabase db push --remote`.

Если поменялись поля, поправь `docs/openapi.yaml`, он нужен для Swagger. Если поменялся каталог, обнови ещё и схему для Apollo:

```bash
npx -p @apollo/rover rover graph introspect "$URL/graphql/v1" --header "apikey:$KEY" > schema.graphqls
```

## Изменить каталог

Места, фото и часы лежат в `supabase/seed.sql`. `id` места не меняй: на него ссылаются маршруты пользователей. Правки применяются так:

```bash
supabase db query --remote -f supabase/seed.sql
```

`supabase db push --include-seed` годится только для первого раза: изменённый файл она помечает как загруженный, но не выполняет.

Фото нужно в двух размерах, до 1 МБ каждое. Положи их в `photos/{место}/` и загрузи командой из [шага 6](#выложить-свой-сервер):

```bash
sips -Z 1600 -s format jpeg -s formatOptions 80 original.jpg --out 1-full.jpg
```

```bash
sips -Z 400 -s format jpeg -s formatOptions 80 original.jpg --out 1-thumb.jpg
```

Бери снимки с открытой лицензией, например с [Wikimedia Commons](https://commons.wikimedia.org), и записывай автора, лицензию и ссылку.

## Изменить карту

Карта вырезается из свежей сборки OpenStreetMap. Дату последней возьми на [maps.protomaps.com/builds](https://maps.protomaps.com/builds), утилита ставится командой `brew install pmtiles`.

```bash
pmtiles extract https://build.protomaps.com/ГГГГММДД.pmtiles rome-v2.pmtiles --bbox=12.35,41.78,12.65,42.00 --maxzoom=12
```

Без `--maxzoom=12` получится полная карта, около 23 МБ. Узнай размер и контрольную сумму:

```bash
wc -c rome-v2.pmtiles && shasum -a 256 rome-v2.pmtiles
```

Загрузи файл под новым именем и впиши путь, размер, сумму и новую версию в строку Рима в `supabase/seed.sql`. Приложение увидит, что версия выросла, и предложит обновить карту.

## Сервер для показа

Для финального показа есть отдельный чистый сервер: `https://xqfiisjsawftrzyimpql.supabase.co`, ключ `sb_publishable_9eS6183D4xldCnuD5UURWA_hflZ0y77`. На нём полная карта и закрыто описание схемы GraphQL. Для разработки бери общий сервер из [README](../README.md).

Выкладывается он теми же командами, только с его адресом: `--remote=PROJECT_REF`. Отличий два.

Карта другая, полная. Скачать её можно с самого сервера для показа:

```bash
curl --create-dirs -o maps/demo/rome-v1.pmtiles https://xqfiisjsawftrzyimpql.supabase.co/storage/v1/object/public/maps/rome-v1.pmtiles
```

```bash
supabase storage cp maps/demo/rome-v1.pmtiles ss:///maps/rome-v1.pmtiles --content-type application/octet-stream --remote=PROJECT_REF --experimental
```

После каждого `seed.sql` нужен ещё один файл, он вписывает размер и сумму полной карты и закрывает схему:

```bash
supabase db query --remote=PROJECT_REF -f supabase/demo.sql
```

## GitHub Actions

Файл `.github/workflows/supabase.yml` делает две вещи:

- в каждом pull request с изменениями сервера поднимает его с нуля и запускает обе проверки;
- раз в три дня обращается к обоим серверам, потому что бесплатный Supabase засыпает после недели без запросов.

Адреса и публичные ключи лежат в **Settings → Secrets and variables → Actions → Variables**: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `DEMO_SUPABASE_URL`, `DEMO_SUPABASE_PUBLISHABLE_KEY`.

Если в репозитории 60 дней нет изменений, GitHub выключает запуск по расписанию. Включить снова — вкладка **Actions → Supabase → Enable workflow**.

## Swagger и GraphiQL

Это две обычные страницы из папки `docs`, их показывает GitHub Pages. После каждого изменения в `main` они обновляются сами, обычно за минуту. Запросы с них идут на общий сервер.

Чтобы страницы работали с твоим сервером, поменяй адрес и ключ в `docs/openapi.yaml`, `docs/index.html` и `docs/graphiql/index.html`.

## Если что-то не работает

- **Сервер не отвечает, в панели Supabase написано Paused** — он уснул. Нажми **Restore project** и подожди пару минут.
- **`supabase start` пишет про Docker** — Docker не запущен.
- **`no pgTAP tests found` или `BOOT_ERROR` на локальном сервере** — Docker не видит папку проекта. Перенеси её в домашнюю папку и запусти сервер заново.
- **Локально письмо отвечает `500` и `Error sending recovery email`** — сервер запущен без `SUPABASE_AUTH_EMAIL_SMTP_ENABLED=false`. Останови его и запусти с ней.
- **`delete-account` отвечает `401`** — открой **Settings → JWT Keys**. Если текущий ключ HS256, нажми **Migrate JWT secret**, затем **Rotate keys**.
- **Письмо ведёт на `127.0.0.1:3000`** — в запросе нет `redirect_to=tripmate://auth/reset`.
- **Письма не приходят** — посмотри журнал отправки в Brevo: **Transactional → Logs**. Там же видно, если Brevo отклонил отправителя.
- **`HostedMutationConsentRequiredError`** — команда запущена не из обычного терминала. Добавь `--yes`.

## Где что лежит

```
supabase/migrations   таблицы, права, правила синхронизации, хранилища
supabase/seed.sql     каталог Рима
supabase/demo.sql     отличия сервера для показа
supabase/functions    удаление аккаунта
supabase/tests        тесты базы
supabase/config.jsonc настройки входа и писем
scripts               проверка сервера, загрузка фото и карты
schema.graphqls       схема GraphQL для Apollo
docs/openapi.yaml     описание REST для Swagger
docs/index.html       страница Swagger
docs/graphiql         страница GraphiQL
```
