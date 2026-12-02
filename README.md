# Cursor project basis

Starter kit for Elixir integration-test workspaces: Cursor rules, a minimal Mix app, and a local dependency stack (Postgres, RabbitMQ, Toxiproxy, WireMock, sample `app`). No product apps are vendored here — you copy `.cursor/rules` into a real project and grow `lib/` / `test/` / stubs as needed.

## Architecture

Three layers share one Compose network. The Mix app talks to WireMock (and later Postgres/RabbitMQ) over HTTP/TCP; chaos tests optionally route DB/AMQP through Toxiproxy.

```mermaid
flowchart TB
  subgraph cursor [Cursor workspace]
    rules[".cursor/rules"]
    mix["Mix app\nlib/ · test/ · config/"]
  end

  subgraph compose [docker compose]
    app[app :80]
    wm[WireMock :8080]
    db[(Postgres :5432)]
    rmq[RabbitMQ :5672]
    tx[Toxiproxy]
    dz[dockerize]
  end

  rules -.->|guide| mix
  mix -->|"HTTP"| app
  mix -->|"HTTP stubs\nReq"| wm
  app -->|"/api/"| wm
  mix -.->|"optional Repo"| tx
  mix -.->|"optional AMQP"| tx
  tx -->|"15432"| db
  tx -->|"25672"| rmq
  dz -->|"wait"| db
  dz -->|"wait"| rmq
  dz -->|"wait /version"| tx
  dz -->|"wait /__admin"| wm
  dz -->|"wait /health"| app
```

| Layer | Role |
|-------|------|
| **Cursor** | Portable rules (Elixir idioms, testing/GWT, docs-cache, WireMock, Toxiproxy chaos). Installed into other repos with `make install`. |
| **Mix (`integration_tests`)** | Thin Elixir library + ExUnit. Unit tests always run; `@tag :integration` suites hit live Compose services (excluded by default). HTTP via `:req` only. |
| **Compose deps** | Shared infrastructure only — no product app containers. Host ports are offset so they do not clash with other local stacks. |

### Runtime data paths

1. **Happy-path HTTP** — tests call WireMock directly (`WIREMOCK_URL`, default `http://localhost:8089`) or the sample `app` front door (`APP_URL`, default `http://localhost:8088`; `/api/` proxies to WireMock).
2. **Direct data plane** — apps/tests may use Postgres `db:5432` and RabbitMQ `rabbitmq:5672` on the Compose network (host: `5433` / `5673`).
3. **Chaos plane** — point Repo/AMQP at Toxiproxy listen ports (`toxiproxy:15432`, `toxiproxy:25672`). Disable or add toxics via the HTTP API to simulate dependency failure. See `.cursor/rules/toxiproxy-chaos-testing.mdc`.

### ExUnit layout

| Path | What |
|------|------|
| `test/integration_tests_test.exs` | Fast unit + doctest |
| `test/support/data_case.ex` | SQL Sandbox ownership (`async` OK) |
| `test/support/integration_case.ex` | Truncate wipe via `DatabaseCleaner` |
| `lib/integration_tests/database_cleaner.ex` | `TRUNCATE … RESTART IDENTITY` (+ deadlock retry) |
| `test/wiremock/blog_test.exs` | WireMock `/blog` probes (`@moduletag :integration`) |
| `test/sample/app_test.exs` | Sample `app` front door + `/api/` proxy (`@moduletag :integration`) |
| `test/sample/postgres_toxiproxy_test.exs` | Sample Postgres cut via Toxiproxy (`@moduletag :toxiproxy`) |
| `test/support/toxiproxy.ex` / `toxiproxy_case.ex` | HTTP Toxiproxy helper + case (`async: false`) |
| `test/support/wiremock.ex` | Req helpers for WireMock (`get!`, `post!`) |
| `test/integration_tests/*_test.exs` | DB cleaner example (`@moduletag :db`) |
| `mix test` | Excludes `:integration`, `:db`, `:toxiproxy` |
| `mix test.all` | Creates/migrates DB, includes `:integration` + `:db` (not chaos) |
| `make test-chaos` | Repo via Toxiproxy Postgres port; `--only toxiproxy` |

**Cleaning strategies**

- **Sandbox** (`DataCase`) — per-test transaction rollback; use for in-process Repo tests.
- **Truncate** (`IntegrationCase` → `DatabaseCleaner.clean_database/2`) — hard wipe of public tables (keeps `schema_migrations`); use when connections escape the test process.

### Layout on disk

```
.cursor/rules/          # always-on + Elixir / testing / docs / WireMock / Toxiproxy
config/                 # Mix config (wiremock_url, env splits)
lib/                    # application code
priv/repo/migrations/   # Ecto migrations (sample `posts` table)
test/                   # ExUnit (+ support/, wiremock/)
docker/app/             # sample app service (conf + html)
docker/toxiproxy.json   # postgres + rabbitmq proxies
docker/wiremock/        # mappings/ + files/ templates
docker-compose.yml
Makefile  mix.exs
```

## Quick start

```bash
make setup                 # mix deps.get
mix test                   # unit only (no Compose)
make up && make wait       # start deps
make test-all              # ecto + WireMock + DB cleaner suites
make test-chaos            # Postgres cut via Toxiproxy (`:toxiproxy`)
```

Install Cursor assets into another project:

```bash
make install DEST=/path/to/project
```

## Compose reference

```bash
make up | make wait | make down
```

### Ports & credentials

| Service | Host default | Env override | Notes |
|---------|--------------|--------------|--------|
| Postgres | `5433` | `POSTGRES_PORT` | user/pass `postgres` / `postgres`, db `app` |
| RabbitMQ AMQP | `5673` | `RABBITMQ_PORT` | `guest` / `guest` |
| RabbitMQ UI | `15673` | `RABBITMQ_MGMT_PORT` | http://localhost:15673 |
| Toxiproxy API | `8475` | `TOXIPROXY_API_PORT` | container `8474` |
| Toxiproxy → Postgres | `15433` | `TOXIPROXY_POSTGRES_PORT` | listen `15432` → `db:5432` |
| Toxiproxy → RabbitMQ | `25673` | `TOXIPROXY_RABBITMQ_PORT` | listen `25672` → `rabbitmq:5672` |
| WireMock | `8089` | `WIREMOCK_PORT` | container `8080` |
| app (sample) | `8088` | `APP_PORT` | static `/` + `/api/` → WireMock |


```bash
docker compose exec db psql -U postgres -d app
curl -s http://localhost:8475/proxies | jq .
curl -s -X POST http://localhost:8475/proxies/postgres \
  -H 'Content-Type: application/json' -d '{"enabled":false}'
```

### Sample `app` service

http://localhost:8088 — static index; `/health`; `/api/*` reverse-proxies WireMock.

```bash
curl -s http://localhost:8088/health
curl -s http://localhost:8088/api/blog/hello
```

### WireMock examples (`/blog/...`)

| Method | Path | Shows |
|--------|------|--------|
| `GET` | `/blog/hello` | Inline `jsonBody` |
| `GET` | `/blog/posts` | Query params + `bodyFileName` (`val … or=`) |
| `GET` | `/blog/posts/{postId}` | Path template (`request.path.postId`) |
| `GET` | `/blog/posts/missing` | Shared error body + `transformerParameters` |
| `POST` | `/blog/posts` | `matchesJsonSchema`, `jsonPath`, `randomValue`, `now` |

Admin: http://localhost:8089/__admin/

## Docs cache

Optional local docs under `.docs-cache/` (see `docs-cache` rule). Prefer Grep there before fetching remotes.
