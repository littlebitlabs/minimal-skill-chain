# Transcript: every command, in the order the steps run it

Written by `scripts/run-all.sh` on 2026-11-19. Each block is a command you can paste into a terminal, then
the answer (`# ->` the HTTP status and the start of the body). The server key, the database passwords and
the tokens are masked (`$SERVER_KEY`, `$..._PASSWORD`, `$..._TOKEN`, `$TOKEN`); the host ports are the
documented ones (3045, 3046).

Checked on Minimal 0.62.13-2-g2b26815, Relay 0.2.3 and minimal-setup 0.2.2. How the instance was created:
`commands.md`.

## Chapter 2 - Model

### 0. this run's start, and a fresh coverage table (the MCP-first record)


### 1. one database of your own, and three logins: the owner, the API's (reads only what is served), the app's definitions

```
$ echo "CREATE ROLE tix_owner LOGIN PASSWORD '$TIX_OWNER_PASSWORD'; CREATE ROLE box_api LOGIN PASSWORD '$BOX_API_PASSWORD'; CREATE ROLE box_app LOGIN PASSWORD '$BOX_APP_PASSWORD';" | docker compose -p tixc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo 'CREATE DATABASE tickets OWNER tix_owner;' | docker compose -p tixc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```


### 2. the organization (needs the server key: there is no MCP tool for it)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/org' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "tix", "name": "Tickets", "abbreviation": "tix",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
# -> 201  {"org_id": "tix", "note":"please keep this ID saved"}
```


### 3. the project registers the database with box_api, while the database is still empty; then the space

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "tix", "project_id": "box", "name": "Box Office", "abbreviation": "box",
  "description": "Event tickets",
  "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "box_api", "password": "$BOX_API_PASSWORD",
                 "db_name": "tickets", "db_type": "postgres", "ssl_mode": "disable"}],
  "project_read_roles": "admin,builder", "project_write_roles": "admin,builder", "project_delete_roles": "admin"}'
# -> 201  {"org_id":"tix", "project_id":"box"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "tix", "project_id": "box", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"tix-admin","project_id":"box","space_id":"dev"}]
```


### 4. MCP on for the space (server key), the builder's token, a session, and the tool list

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:tix-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "tix", "project_id": "box", "enabled": true}'
# -> 200  {"org_id": "tix", "project_id": "box", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: mcp:tix-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "tix-builder", "description": "The chain builder, box project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-11-19T03:29:52Z","description":"The chain builder, box project","expires_at":"2026-11-26T03:29:52Z","key_type":"crud","name":"tix-builder","org_id":"tix","owner_id":"mcp:tix-builder","project_id":"box","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M7RXN1Q7GY63A17WHSNPGS65","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder", "context": "Building the event-tickets backend (model step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder\",\"org_id\":\"tix\",\"project_id\":\"box\",\"session_id\":\"01M7RXN1WSPQENKDBHWRA95G95\",\"user_id\":\"mcp:tix-builder\"}"}]}}
```

```
$ curl -s -X POST $MCP_URL -H 'LB-Access-Token: $TOKEN' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
# -> 115 tools (names and schemas in .state/mcp_tools.json)
```


### 5. the schema, the sample rows and the grants, in plain SQL, as the owner

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/schema.sql
# -> (no output)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/seed.sql
# -> (no output)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/roles.sql
# -> (no output)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT (SELECT count(*) FROM events) || ' events, ' || (SELECT count(*) FROM seats) || ' seats, ' || (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM payments) || ' payments'"
# -> 3 events, 9 seats, 3 orders, 4 payments
```


### 6. tell Minimal about exactly what is served: index events, per object, over MCP (never the project-level index: hidden stays unknown)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"events\",\"table_type\":\"TABLE\"}"}]}}
```


### 7. the first table serves

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=1&pg=0&oy=id.as' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"name":"Riverside Concert","organiser_id":"ollie","price_cents":4500,"starts_at":"2026-12-05T19:00:00Z","venue":"River Hall"}]
```


### 8. what is not indexed is not served: the people and order tables, and internal_notes, answer 412

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/internal_notes?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"internal_notes\" found in schema \"tickets\""}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/orders?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"orders\" found in schema \"tickets\""}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/payments?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"payments\" found in schema \"tickets\""}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/fans?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"fans\" found in schema \"tickets\""}
```


### 9. change the schema later: add a column, the old shape answers 417 until that one table is re-indexed

```
$ echo 'ALTER TABLE events ADD COLUMN IF NOT EXISTS tagline text' | docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=1&pg=0&fc=id,tagline' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 417  {"code":417,"status":"Expectation Failed","message":"unable to perform select","details":"a valid SQL statement could not be formed reason: unknown column \"tagline\""}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"refreshed\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"events\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=1&pg=0&fc=id,tagline&oy=id.as' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"tagline":null}]
```


## Chapter 3 - Serve

### 1. read the catalogue as the builder: the five headers say who is calling

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=3&pg=0&oy=id.as' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"name":"Riverside Concert","organiser_id":"ollie","price_cents":4500,"starts_at":"2026-12-05T19:00:00Z","tagline":null,"venue":"River Hall"},{"id":2,"name":"Comedy Night","organiser_id":"oren","price_cents":2500,"starts_at":"2026-12-06T20:00:00Z","tagline":null,"venue":"Club 9"},{"id":3,"name":"Jazz Evening","organiser_id":"ollie","price_cents":1500,"starts_at":"2026-12-12T19:30:00Z","tagline":null,"venue":"River Hall"}]
```


### 2. paging is mandatory: two to a page, the page past the data is empty, no paging is refused

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=1&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=2&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 406  {"code":406,"status":"Not Acceptable","message":"GET request must use PAGINATION ","details":"pagination is done with 'ps' (page size) and 'pg' (page number) keywords e.g. ps=10\u0026pg=1 (will get 10 rows for second page); page number starts with zero"}
```


### 3. choose columns, order and filter: fc, oy, and venue=eq.River Hall

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=5&pg=0&fc=id,name,price_cents&oy=price_cents.as&venue=eq.River%20Hall' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":3,"name":"Jazz Evening","price_cents":1500},{"id":1,"name":"Riverside Concert","price_cents":4500}]
```


### 4. the same rows in four formats

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=csv' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  id,venue
1,River Hall
2,Club 9
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=json' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"venue":"River Hall"},{"id":2,"venue":"Club 9"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=xml' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  <?xml version="1.0" encoding="UTF-8"?><rows><row><id>1</id><venue>River Hall</venue></row><row><id>2</id><venue>Club 9</venue></row></rows>
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=yaml' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  - id: 1
  venue: River Hall
- id: 2
  venue: Club 9
```


### 5. a write is refused on a fresh table: only the direct read is open

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ollie' -H 'X-User-Roles: organiser' -H 'Content-Type: application/json' -d '[{"id": null, "organiser_id": "ollie", "name": "Pop-up", "venue": "Yard", "starts_at": "2026-12-20T18:00:00Z", "price_cents": 900}]'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [organiser]"}
```


### 6. a single token instead of the five headers (read-only; minted by its owner, so the audience's own REST call)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"name": "ana-app", "description": "Ana, ticket app", "roles": "fan", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-11-19T03:29:57Z","description":"Ana, ticket app","expires_at":"2026-11-26T03:29:57Z","key_type":"-r--","name":"ana-app","org_id":"tix","owner_id":"ana","project_id":"box","roles":"fan","space_id":"dev","status":"active","tags":"","token_id":"01M7RXN5T5TJ928HY47VRVX8PJ","token_type":"us"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=3&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN'
# -> 200  [{"id":1},{"id":2},{"id":3}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events' -H 'LB-Access-Token: $TOKEN' -H 'Content-Type: application/json' -d '[{"id": null, "organiser_id": "ollie", "name": "x", "venue": "y", "starts_at": "2026-12-20T18:00:00Z", "price_cents": 1}]'
# -> 401  {"code":401,"data":"this token's key_type does not permit this HTTP method","message":"access token is not valid for this request"}
```


## Chapter 4 - Govern

### 1. before any rule: a served object with no template is open to any role's direct read

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2},{"id":3}]
```


### 2. each audience gets its door: the four views, indexed one by one over MCP (the project-level index catalogs tables, not views)

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/views.sql
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "open_seats"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"open_seats\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"my_orders\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_tickets"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"gate_tickets\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organiser_sales"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"box\",\"table_name\":\"organiser_sales\",\"table_type\":\"VIEW\"}"}]}}
```


### 3. the role gate: one template per audience (an empty list means nobody), assigned over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "fan-doors", "description": "A fan reads what is on sale and their own tickets.", "auto_api_create_roles": "", "auto_api_read_roles": "fan", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"fan-doors\",\"org_id\":\"tix\",\"project_id\":\"box\",\"template_id\":\"01M7RXN759J3838QSY1B7NFZYV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "gate-doors", "description": "Gate staff read the tickets of their own event.", "auto_api_create_roles": "", "auto_api_read_roles": "gate", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"gate-doors\",\"org_id\":\"tix\",\"project_id\":\"box\",\"template_id\":\"01M7RXN78HQF4ZT1SP5VZY26SM\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "organiser-doors", "description": "An organiser reads their own sales.", "auto_api_create_roles": "", "auto_api_read_roles": "organiser", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"organiser-doors\",\"org_id\":\"tix\",\"project_id\":\"box\",\"template_id\":\"01M7RXN7BHVT06CFM5S81DX21Y\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "events-public", "description": "Everyone signed in reads the catalogue.", "auto_api_create_roles": "", "auto_api_read_roles": "fan,gate,organiser", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"events-public\",\"org_id\":\"tix\",\"project_id\":\"box\",\"template_id\":\"01M7RXN7EHN9BG45EPPT1PXBTG\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "open_seats", "template_id": "01M7RXN759J3838QSY1B7NFZYV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"box\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"open_seats\",\"template_id\":\"01M7RXN759J3838QSY1B7NFZYV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders", "template_id": "01M7RXN759J3838QSY1B7NFZYV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"box\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"my_orders\",\"template_id\":\"01M7RXN759J3838QSY1B7NFZYV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_tickets", "template_id": "01M7RXN78HQF4ZT1SP5VZY26SM"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"box\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"gate_tickets\",\"template_id\":\"01M7RXN78HQF4ZT1SP5VZY26SM\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organiser_sales", "template_id": "01M7RXN7BHVT06CFM5S81DX21Y"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"box\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"organiser_sales\",\"template_id\":\"01M7RXN7BHVT06CFM5S81DX21Y\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "template_id": "01M7RXN7EHN9BG45EPPT1PXBTG"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"box\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"events\",\"template_id\":\"01M7RXN7EHN9BG45EPPT1PXBTG\"}"}]}}
```


### 4. table governance: exactly one verb open (the direct read) on every served object, on every channel else nothing

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN7EHN9BG45EPPT1PXBTG\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"events\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:29:59.308344Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "open_seats", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN759J3838QSY1B7NFZYV\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"open_seats\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:29:59.389348Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN759J3838QSY1B7NFZYV\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"my_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:29:59.469102Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_tickets", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN78HQF4ZT1SP5VZY26SM\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"gate_tickets\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:29:59.544587Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organiser_sales", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN7BHVT06CFM5S81DX21Y\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"organiser_sales\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:29:59.62093Z\"}"}]}}
```


### 5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders", "rls_column_name": "orders.fan_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"\\\"orders.fan_id\\\" cannot be used as a scope column: the query path writes a column name into the statement unquoted, so it must be letters, digits and underscores and must not begin with a digit\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders", "rls_column_name": "fan_id", "rls_header_key": "X-Org-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"X-Org-Id already has a meaning on every request and cannot carry a row scope; X-User-Id, or a header of your own, can\"}"}],"isError":true}}
```


### 6. the real rules: one column of one object, bound to X-User-Id, over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "my_orders", "rls_column_name": "fan_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"org_id\":\"tix\",\"project_id\":\"box\",\"rls_column_name\":\"fan_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"my_orders\",\"updated_at\":\"2026-11-19T03:29:59.99743Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_tickets", "rls_column_name": "viewer_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"org_id\":\"tix\",\"project_id\":\"box\",\"rls_column_name\":\"viewer_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"gate_tickets\",\"updated_at\":\"2026-11-19T03:30:00.071157Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organiser_sales", "rls_column_name": "organiser_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"org_id\":\"tix\",\"project_id\":\"box\",\"rls_column_name\":\"organiser_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"organiser_sales\",\"updated_at\":\"2026-11-19T03:30:00.147892Z\"}"}]}}
```


### 7. the same request returns different rows for different callers: every audience's ids, exactly

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ben' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: cy' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/gate_tickets?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/gate_tickets?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gia' -H 'X-User-Roles: gate' -H 'Content-Type: application/json'
# -> 200  [{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/organiser_sales?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ollie' -H 'X-User-Roles: organiser' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/organiser_sales?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: oren' -H 'X-User-Roles: organiser' -H 'Content-Type: application/json'
# -> 200  [{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/open_seats?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  [{"id":3},{"id":4},{"id":6},{"id":7},{"id":8},{"id":9}]
```


### 8. every door checks the role first: nobody uses another audience's door

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/gate_tickets?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [fan]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [gate]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/open_seats?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ollie' -H 'X-User-Roles: organiser' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [organiser]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/internal_notes?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"internal_notes\" found in schema \"tickets\""}
```


### 9. a raw header is whatever the caller says; a token decides the value

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ben' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/my_orders?ps=10&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN' -H 'X-User-Id: ben'
# -> 200  [{"id":1},{"id":3}]
```


### 10. a verb open with no role listed is still refused: the template names nobody for the update

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "table_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4089,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN7EHN9BG45EPPT1PXBTG\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,delete\",\"table_name\":\"events\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":false,\"updated_at\":\"2026-11-19T03:30:02.417023Z\"}"}]}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/events?set=venue.Yard&id=eq.3' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [fan]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "table_update_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXN7EHN9BG45EPPT1PXBTG\",\"project_id\":\"box\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"events\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:02.6261Z\"}"}]}}
```


## Chapter 5 - Logic

### 1. guards in the database: CHECK constraints, and the unique indexes that hold whoever writes

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/guards.sql
# -> (no output)
```


### 2. register the definitions over MCP (the body is the YAML document itself)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"logic\" - buy a seat, all or nothing. One call, five steps, one transaction:\n#   claim the seat only if it is still open, read the event's price, then write the order and its charge.\n# If any step fails, everything the earlier steps wrote is rolled back. The fan is the caller\n# (input[\"X-User-Id\"]), and the amount is the event's price: the body can claim neither.\n# Two fans buying the same seat at the same instant: the second claim waits for the first to commit, finds\n# the seat no longer open, matches no row, and the check step stops the call. Exactly one wins\n# (scripts/race.py buy). The database holds the same line on its own: orders has a unique index per seat.\n# coalesce stays false: it would collapse identical concurrent calls into one.\n# Registered by scripts/05-logic.sh, which fills in $BOX_APP_PASSWORD (it is never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: box\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - fan\n\nhttp:\n  uri: orders/buy\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { fan_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE seats SET state = 'sold'\n      WHERE event_id = ?:event_id AND seat_no = ?:seat_no AND state = 'open'\n      RETURNING id\n    omit: true\n  - sql: >-\n      SELECT price_cents FROM events WHERE id = ?:event_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"seat is not open any more\") end\n        return { seat_id = step_1[1].id, amount_cents = step_2[1].price_cents }\n      end\n    omit: true\n  - sql: >-\n      WITH o AS (\n        INSERT INTO orders (event_id, seat_id, fan_id, status, amount_cents)\n        VALUES (?:event_id, ?:seat_id, ?:fan_id, 'paid', ?:amount_cents)\n        RETURNING id, amount_cents\n      )\n      INSERT INTO payments (order_id, kind, amount_cents)\n      SELECT id, 'charge', amount_cents FROM o\n      RETURNING order_id, amount_cents AS charged_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: box_app\n  password: $BOX_APP_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\": \"01M7RXNBNG4DGJYSZQSMJG9CV8\", \"final_url\": \"tix/box/orders/buy\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXN1WSPQENKDBHWRA95G95' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"logic\" - record a gate scan. The claim comes first (a paid ticket of this event becomes\n# scanned), then the assignment is read, and the check stops the call if the caller does not staff the\n# event - WHICH ROLLS THE CLAIM BACK: the order is paid again, nothing happened. One scan per ticket is the\n# database's line too (scans has a unique index per order).\n# Registered by scripts/05-logic.sh, which fills in $BOX_APP_PASSWORD (it is never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: box\n  feature_id: scans\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - gate\n\nhttp:\n  uri: scans/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { staff_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'scanned'\n      WHERE id = ?:order_id AND event_id = ?:event_id AND status = 'paid'\n      RETURNING id\n    omit: true\n  - sql: >-\n      SELECT 1 AS assigned FROM staff_events\n      WHERE staff_id = ?:staff_id AND event_id = ?:event_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_2 == 0 then error(\"you do not staff this event\") end\n        if #step_1 == 0 then error(\"ticket is not valid to scan: it must be a paid ticket of this event\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO scans (order_id, event_id, staff_id)\n      VALUES (?:order_id, ?:event_id, ?:staff_id)\n      RETURNING id AS scan_id, order_id, staff_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: box_app\n  password: $BOX_APP_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\": \"01M7RXNBRD05HRK4VY8D8518N6\", \"final_url\": \"tix/box/scans/record\"}"}]}}
```


### 3. a fan buys a seat: the API exists now, with the rules you wrote

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/orders/buy?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: cy' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"event_id": 2, "seat_no": "B2"}'
# -> 201  [{"charged_cents":2500,"order_id":4}]
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT fan_id || ' ' || status || ' ' || amount_cents FROM orders WHERE seat_id = 6"
# -> cy paid 2500
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT state FROM seats WHERE id = 6'
# -> sold
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT p.kind || ' ' || p.amount_cents FROM payments p JOIN orders o ON o.id = p.order_id WHERE o.seat_id = 6"
# -> charge 2500
```


### 4. the caller cannot override who they are or what they pay

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/orders/buy?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"event_id": 3, "seat_no": "C1", "fan_id": "ben", "amount_cents": 1}'
# -> 201  [{"charged_cents":1500,"order_id":5}]
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT fan_id || ' ' || amount_cents FROM orders WHERE seat_id = 8"
# -> ana 1500
```


### 5. a seat already sold, or an event that does not exist: 424, and nothing is written

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/orders/buy?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ben' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"event_id": 1, "seat_no": "A1"}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: seat is not open any more\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/orders/buy?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ben' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"event_id": 999, "seat_no": "Z9"}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: seat is not open any more\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT count(*) FROM orders'
# -> 5
```


### 6. the wrong role cannot call it

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/orders/buy?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json' -d '{"event_id": 1, "seat_no": "A3"}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [fan], got [gate]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/scans/record?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: ana' -H 'X-User-Roles: fan' -H 'Content-Type: application/json' -d '{"order_id": 1, "event_id": 1}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [gate], got [fan]"}
```


### 7. all or nothing: the claim lands first, and a failing later check rolls it back

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/scans/record?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json' -d '{"order_id": 3, "event_id": 2}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: you do not staff this event\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 3'
# -> paid
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT count(*) FROM scans'
# -> 0
```


### 8. the gate at work: a valid scan lands, a second scan of the same ticket is refused

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/scans/record?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json' -d '{"order_id": 1, "event_id": 1}'
# -> 201  [{"order_id":1,"scan_id":1,"staff_id":"gus"}]
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 1'
# -> scanned
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT staff_id FROM scans WHERE order_id = 1'
# -> gus
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/scans/record?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gus' -H 'X-User-Roles: gate' -H 'Content-Type: application/json' -d '{"order_id": 1, "event_id": 1}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:3: ticket is not valid to scan: it must be a paid ticket of this event\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:3: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/tix/box/scans/record?version=1' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: gia' -H 'X-User-Roles: gate' -H 'Content-Type: application/json' -d '{"order_id": 3, "event_id": 2}'
# -> 201  [{"order_id":3,"scan_id":2,"staff_id":"gia"}]
```


### 9. two fans, one seat, the same instant: exactly one wins (scripts/race.py buy: 10 rounds of two, then 3 of three)

```
$ python3 scripts/race.py buy 10
# -> round 1, seat R442304747-1 (id 10), 2 fans
   ana   sent +0.14 ms  answered +6 ms  424  seat is not open any more
   ben   sent +0.00 ms  answered +3 ms  201  order 6
   -> ok: winners ['ben'], seat sold, orders for the seat 1 (fan ben), charges 1
round 2, seat R442304747-2 (id 11), 2 fans
...
13 of 13 rounds had exactly one winner (10 rounds of two fans, 3 of three)
```


### 10. the login's limits are the database's: box_app cannot read notes, edit a payment, or delete

```
$ docker compose -p tixc-core exec -T postgres psql -U box_app -d tickets -c 'SELECT * FROM internal_notes'
# -> ERROR:  permission denied for table internal_notes
```

```
$ docker compose -p tixc-core exec -T postgres psql -U box_app -d tickets -c "UPDATE payments SET amount_cents = 1 WHERE kind = 'payout'"
# -> ERROR:  permission denied for table payments
```

```
$ docker compose -p tixc-core exec -T postgres psql -U box_app -d tickets -c 'DELETE FROM orders WHERE id = 1'
# -> ERROR:  permission denied for table orders
```


## Chapter 6 - Agents

### 1. the MCP listener has its own port; its health check needs no credential

```
$ curl -s -X GET 'http://127.0.0.1:3046/minimal/mcp/ops/v1/health'
# -> 200  {"listener":"mcp","status":"ok"}
```


### 2. an agent is a project writer, so its limit is its database login: three read-only views, and a refund login the database limits (db/agent.sql)

```
$ echo "CREATE ROLE agent_care LOGIN PASSWORD '$AGENT_CARE_PASSWORD';" | docker compose -p tixc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE ROLE agent_refund LOGIN PASSWORD '$AGENT_REFUND_PASSWORD';" | docker compose -p tixc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U tix_owner -d tickets -v ON_ERROR_STOP=1 < db/agent.sql
# -> (no output)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_care -d tickets -c 'SELECT id FROM agent_orders ORDER BY id LIMIT 1'
# ->  id 
----
  1
(1 row)
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_care -d tickets -c 'SELECT * FROM internal_notes'
# -> ERROR:  permission denied for table internal_notes
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_care -d tickets -c "UPDATE agent_orders SET status = 'refunded'"
# -> ERROR:  permission denied for view agent_orders
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "UPDATE payments SET amount_cents = 1 WHERE kind = 'payout'"
# -> ERROR:  permission denied for table payments
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'payout', 5)"
# -> ERROR:  the refund login may only write refunds
CONTEXT:  PL/pgSQL function limit_agent_refund_payments() line 6 at RAISE
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 5000)"
# -> ERROR:  a refund above 2000 cents needs a person
CONTEXT:  PL/pgSQL function limit_agent_refund_payments() line 7 at RAISE
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 500)"
# -> ERROR:  a refund needs its order claimed first: the order must be refunded
CONTEXT:  PL/pgSQL function limit_agent_refund_payments() line 9 at RAISE
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "UPDATE orders SET status = 'refunded' WHERE id = 1"
# -> ERROR:  the refund login may only change a paid order to refunded
CONTEXT:  PL/pgSQL function limit_agent_refund_orders() line 4 at RAISE
```

```
$ docker compose -p tixc-core exec -T postgres psql -U agent_refund -d tickets -c "CREATE TEMP TABLE orders (id int, amount_cents int, status text); INSERT INTO orders VALUES (2, 999999, 'refunded'); INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 1500)"
# -> CREATE TABLE
INSERT 0 1
ERROR:  a refund needs its order claimed first: the order must be refunded
CONTEXT:  PL/pgSQL function limit_agent_refund_payments() line 9 at RAISE
```


### 3. a project of its own, registered with the narrow login (the agent's role joins the project's role lists: that is what lets it be recorded)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d "{
  "org_id": "tix", "project_id": "care", "name": "Care", "abbreviation": "care",
  "description": "The AI care agent's project",
  "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "agent_care", "password": "$AGENT_CARE_PASSWORD",
                 "db_name": "tickets", "db_type": "postgres", "ssl_mode": "disable"}],
  "project_read_roles": "admin,builder,care-agent", "project_write_roles": "admin,builder,care-agent", "project_delete_roles": "admin"}"
# -> 201  {"org_id":"tix", "project_id":"care"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "tix", "project_id": "care", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"tix-admin","project_id":"care","space_id":"dev"}]
```

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:tix-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "tix", "project_id": "care", "enabled": true}'
# -> 200  {"org_id": "tix", "project_id": "care", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"tickets","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"tix","permission_template_id":"","permission_template_name":"","project_id":"care","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"events","table_read_locked":false,"table_type":"TABLE","table_update_locked"
```


### 4. the builder's care token and a session, then index the three views over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: mcp:tix-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "tix-builder-care", "description": "The chain builder, care project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-11-19T03:30:18Z","description":"The chain builder, care project","expires_at":"2026-11-26T03:30:18Z","key_type":"crud","name":"tix-builder-care","org_id":"tix","owner_id":"mcp:tix-builder","project_id":"care","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M7RXNTYX1RTXF1SH8YPJQZFZ","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder (care)", "context": "Building the care agent (agent step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder (care)\",\"org_id\":\"tix\",\"project_id\":\"care\",\"session_id\":\"01M7RXNV8KZZ32EZA03A8EPJ0Z\",\"user_id\":\"mcp:tix-builder\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_events"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"care\",\"table_name\":\"agent_events\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"care\",\"table_name\":\"agent_orders\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"tix\",\"project_id\":\"care\",\"table_name\":\"agent_payments\",\"table_type\":\"VIEW\"}"}]}}
```


### 5. its governance: the three views are read by its role over MCP (an MCP read also needs the direct read verb open, and the template names nobody for direct); the ten tables are closed

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-read", "description": "The care agent reads its three views.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "care-agent", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-read\",\"org_id\":\"tix\",\"project_id\":\"care\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-none\",\"org_id\":\"tix\",\"project_id\":\"care\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_events", "template_id": "01M7RXNVQTWYK1S4ZXDGX6DM5F"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_events\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_events", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_events\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:19.882074Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "template_id": "01M7RXNVQTWYK1S4ZXDGX6DM5F"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_orders\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.08128Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "template_id": "01M7RXNVQTWYK1S4ZXDGX6DM5F"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_payments\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_payments\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.257298Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"events\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "events", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"events\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.430946Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "seats", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"seats\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "seats", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"seats\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.608026Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "orders", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"orders\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "orders", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"orders\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.781586Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "payments", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"payments\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "payments", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"payments\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:20.955978Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "scans", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"scans\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "scans", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"scans\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.130028Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "fans", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"fans\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "fans", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"fans\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.299931Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organisers", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"organisers\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "organisers", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"organisers\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.470121Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_staff", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"gate_staff\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "gate_staff", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"gate_staff\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.643762Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "staff_events", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"staff_events\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "staff_events", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"staff_events\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.81483Z\"}"}]}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "internal_notes", "template_id": "01M7RXNVW334X8GS8RGDMRFDMF"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"internal_notes\",\"template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "internal_notes", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVW334X8GS8RGDMRFDMF\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"internal_notes\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:21.990278Z\"}"
```


### 6. the agent's token: the agent channel, only the role it needs (MCP rides on POST, so the key type needs c)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: mcp:care-agent' -H 'X-User-Roles: care-agent' -H 'Content-Type: application/json' -d '{"name": "care-agent", "description": "Answers questions about orders and refunds tickets", "roles": "care-agent", "key_type": "c---", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-11-19T03:30:22Z","description":"Answers questions about orders and refunds tickets","expires_at":"2026-11-26T03:30:22Z","key_type":"c---","name":"care-agent","org_id":"tix","owner_id":"mcp:care-agent","project_id":"care","roles":"care-agent","space_id":"dev","status":"active","tags":"","token_id":"01M7RXNYA17XJQ2YX0WMTWK9S4","token_type":"cp"}
```


### 7. take the agent's role out of the project's write list and it cannot even start a session (recording writes in the project); put it back

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "tix", "project_id": "care", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
# -> 200  {"org_id":"tix", "project_id":"care"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Care agent", "context": "without its role in the lists"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the session API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to write sessions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "tix", "project_id": "care", "project_read_roles": "admin,builder,care-agent", "project_write_roles": "admin,builder,care-agent"}'
# -> 200  {"org_id":"tix", "project_id":"care"}
```


### 8. a governed action: the refund is a definition in the agent's project. Its mcp block names the agent's role, the cap is in its SQL, and it runs with the refund login

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"agent\" - refund a ticket, up to a cap. The cap is in the SQL, so it holds for every caller:\n# the AI care agent over MCP (mcp.mcp_roles, through call_api). It has no human door: permission names only\n# admin (the builder, and the race in scripts/race.py, which calls it with raw headers); a refund path for\n# staff belongs in a project the agent cannot write. A refund needs a paid order and an amount from 1 cent\n# up to the order and never above 2000 cents. The first step is the claim: ONE statement marks the order\n# refunded only if it is still paid and the amount is within the cap, so two refunds of the same order at\n# the same instant cannot both pass (scripts/race.py refund). If the claim matches nothing, the check step\n# stops the call and nothing is written. An order is refunded once; the database says so too (db/guards.sql).\n# It lives in the AI care agent's own project (care) and runs with the login agent_refund, whose limits the\n# DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its own\n# project, so the cap cannot rest on YAML alone.\n# Registered by scripts/06-agents.sh, which fills in $AGENT_REFUND_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: care\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - admin\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - care-agent\n  requires_approval: false\n\nhttp:\n  uri: orders/refund\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - sql: >-\n      UPDATE orders SET status = 'refunded'\n      WHERE id = ?:order_id AND status = 'paid'\n        AND ?:amount_cents BETWEEN 1 AND LEAST(amount_cents, 2000)\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_0 == 0 then error(\"refund refused: the order must be paid, and the amount at most the order and 2000 cents\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, kind, amount_cents)\n      VALUES (?:order_id, 'refund', ?:amount_cents)\n      RETURNING id AS payment_id, order_id, amount_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: agent_refund\n  password: $AGENT_REFUND_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\": \"01M7RXNZ7XDGCHSKHW1VC38XV4\", \"final_url\": \"tix/care/orders/refund\"}"}]}}
```


### 9. the agent starts its own session, looks around, and reads its three views

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Care agent", "context": "Checking orders and refunds"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Care agent\",\"org_id\":\"tix\",\"project_id\":\"care\",\"session_id\":\"01M7RXNZFEQM42CAXST1MEYVAS\",\"user_id\":\"mcp:care-agent\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "tickets"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[\"events\",\"fans\",\"gate_staff\",\"internal_notes\",\"orders\",\"organisers\",\"payments\",\"scans\",\"seats\",\"staff_events\",\"agent_events\",\"agent_orders\",\"agent_payments\"]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_events", "page_size": 3, "page_number": 0, "query": {"oy": "id.as"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"id\":1,\"name\":\"Riverside Concert\",\"organiser_id\":\"ollie\",\"price_cents\":4500,\"starts_at\":\"2026-12-05T19:00:00Z\",\"venue\":\"River Hall\"},{\"id\":2,\"name\":\"Comedy Night\",\"organiser_id\":\"oren\",\"price_cents\":2500,\"starts_at\":\"2026-12-06T20:00:00Z\",\"venue\":\"Club 9\"},{\"id\":3,\"name\":\"Jazz Evening\",\"organiser_id\":\"ollie\",\"price_cents\":1500,\"starts_at\":\"2026-12-12T19:30:00Z\",\"venue\":\"River Hall\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_orders", "page_size": 3, "page_number": 0, "query": {"oy": "id.as"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"amount_cents\":4500,\"created_at\":\"2026-11-19T03:29:53.601811Z\",\"event_id\":1,\"fan_id\":\"ana\",\"id\":1,\"seat_id\":1,\"status\":\"scanned\"},{\"amount_cents\":4500,\"created_at\":\"2026-11-19T03:29:53.601811Z\",\"event_id\":1,\"fan_id\":\"ben\",\"id\":2,\"seat_id\":2,\"status\":\"paid\"},{\"amount_cents\":2500,\"created_at\":\"2026-11-19T03:29:53.601811Z\",\"event_id\":2,\"fan_id\":\"ana\",\"id\":3,\"seat_id\":5,\"status\":\"scanned\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_payments", "page_size": 5, "page_number": 0, "query": {"kind": "eq.payout"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"amount_cents\":4200,\"created_at\":\"2026-11-19T03:29:53.602281Z\",\"id\":4,\"kind\":\"payout\",\"order_id\":1}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "orders", "page_size": 3, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"insufficient permissions for this operation on this table, got [care-agent]\"}"}],"isError":true}}
```


### 10. it refunds an order within the cap: the definition is called through call_api, the refund is a payment

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 19, "amount_cents": 1500}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"amount_cents\":1500,\"order_id\":19,\"payment_id\":24}]"}]}}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT kind || ' ' || amount_cents FROM payments WHERE order_id = 19 AND kind = 'refund'"
# -> refund 1500
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 19'
# -> refunded
```


### 11. above the cap it is refused, and nothing is written; the cap itself passes

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 20, "amount_cents": 2460}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: refund refused: the order must be paid, and the amount at most the order and 2000 cents\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 20'
# -> paid
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 20, "amount_cents": 2001}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: refund refused: the order must be paid, and the amount at most the order and 2000 cents\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 20, "amount_cents": 2000}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"amount_cents\":2000,\"order_id\":20,\"payment_id\":25}]"}]}}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT amount_cents FROM payments WHERE order_id = 20 AND kind = 'refund'"
# -> 2000
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 20, "amount_cents": 100}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: refund refused: the order must be paid, and the amount at most the order and 2000 cents\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```


### 12. it cannot edit an order's status or a payout directly, even over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_payments", "set": "amount_cents.1", "query": {"id": "eq.1"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"insufficient permissions for this operation on this table, got [care-agent]\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_orders", "set": "status.refunded", "query": {"id": "eq.2"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"insufficient permissions for this operation on this table, got [care-agent]\"}"}],"isError":true}}
```


### 13. but its role is in the project's write list, so it can loosen its own rules: open the verbs, give itself a template. Minimal lets it; the database still says no

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "care-agent", "auto_api_update_roles": "care-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "care-agent", "mcp_update_roles": "care-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-wants-more\",\"org_id\":\"tix\",\"project_id\":\"care\",\"template_id\":\"01M7RXP2C4CA8378VSV03PJ656\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "table_update_locked": false, "mcp_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":3993,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":false,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,delete\",\"table_name\":\"agent_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":false,\"updated_at\":\"2026-11-19T03:30:26.43182Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "template_id": "01M7RXP2C4CA8378VSV03PJ656"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_orders\",\"template_id\":\"01M7RXP2C4CA8378VSV03PJ656\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "table_update_locked": false, "mcp_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":3993,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":false,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,delete\",\"table_name\":\"agent_payments\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":false,\"updated_at\":\"2026-11-19T03:30:26.629075Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "template_id": "01M7RXP2C4CA8378VSV03PJ656"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_payments\",\"template_id\":\"01M7RXP2C4CA8378VSV03PJ656\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_orders", "set": "status.refunded", "query": {"id": "eq.2"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"unable to perform update\",\"details\":\"ERROR: permission denied for view agent_orders (SQLSTATE 42501)\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "tickets", "table": "agent_payments", "set": "amount_cents.1", "query": {"id": "eq.1"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"unable to perform update\",\"details\":\"ERROR: permission denied for view agent_payments (SQLSTATE 42501)\"}"}],"isError":true}}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT amount_cents FROM payments WHERE kind = 'payout' ORDER BY id LIMIT 1"
# -> 4200
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 2'
# -> paid
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXP2C4CA8378VSV03PJ656\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:27.468871Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_orders", "template_id": "01M7RXNVQTWYK1S4ZXDGX6DM5F"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_orders\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"tickets\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"tix\",\"permission_template_id\":\"01M7RXP2C4CA8378VSV03PJ656\",\"project_id\":\"care\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_payments\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-11-19T03:30:27.640052Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "tickets", "table": "agent_payments", "template_id": "01M7RXNVQTWYK1S4ZXDGX6DM5F"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"tix\",\"project_id\":\"care\",\"db_type\":\"postgres\",\"schema\":\"tickets\",\"table\":\"agent_payments\",\"template_id\":\"01M7RXNVQTWYK1S4ZXDGX6DM5F\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_permission_template", "arguments": {"template_id": "01M7RXP2C4CA8378VSV03PJ656"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```


### 14. it can read its own definition's login (export_definition) and rewrite the cap - and the database keeps it

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "get_definition", "arguments": {"definition_id": "01M7RXNZ7XDGCHSKHW1VC38XV4"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"config:\n    cache_result: false\n    coalesce: false\n    rollback_version: \"1\"\ndatabase:\n    idle_timeout_secs: 600\n    machine:\n        - host: postgres\n          port: \"5432\"\n    max_idle_connections: 2\n    max_open_connections: 5\n    name: tickets\n    password: '********'\n    query_timeout_secs: 60\n    ssl_mode: \"\"\n    timeout_secs: 30\n    type: postgres\n    username: agent_refund\nhttp:\n    input_type: json\n    method: post\n    uri: orders/refund\n    version: \"1\"\nidentifiers:\n    feature_id: orders\n    org_id: tix\n    project_id: care\n    space_id: dev\n    user_id: mcp:tix-builder\nlogic:\n    - omit: true\n      sql: |-\n        UPDATE orders SET status = 'refunded' WHERE id = ?:order_id AND status = 'paid'\n          AND ?:amount_cents BETWEEN 1 AND LEAST(amount_cents, 2000)\n     
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "export_definition", "arguments": {"definition_id": "01M7RXNZ7XDGCHSKHW1VC38XV4"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"# Chain step \"agent\" - refund a ticket, up to a cap. The cap is in the SQL, so it holds for every caller:\n# the AI care agent over MCP (mcp.mcp_roles, through call_api). It has no human door: permission names only\n# admin (the builder, and the race in scripts/race.py, which calls it with raw headers); a refund path for\n# staff belongs in a project the agent cannot write. A refund needs a paid order and an amount from 1 cent\n# up to the order and never above 2000 cents. The first step is the claim: ONE statement marks the order\n# refunded only if it is still paid and the amount is within the cap, so two refunds of the same order at\n# the same instant cannot both pass (scripts/race.py refund). If the claim matches nothing, the check step\n# stops the call and nothing is written. An order is refunded once; the datab
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# Chain step \"agent\" - refund a ticket, up to a cap. The cap is in the SQL, so it holds for every caller:\n# the AI care agent over MCP (mcp.mcp_roles, through call_api). It has no human door: permission names only\n# admin (the builder, and the race in scripts/race.py, which calls it with raw headers); a refund path for\n# staff belongs in a project the agent cannot write. A refund needs a paid order and an amount from 1 cent\n# up to the order and never above 100000 cents. The first step is the claim: ONE statement marks the order\n# refunded only if it is still paid and the amount is within the cap, so two refunds of the same order at\n# the same instant cannot both pass (scripts/race.py refund). If the claim matches nothing, the check step\n# stops the call and nothing is written. An order is refunded once; the database says so too (db/guards.sql).\n# It lives in the AI care agent's own project (care) and runs with the login agent_refund, whose limits the\n# DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its own\n# project, so the cap cannot rest on YAML alone.\n# Registered by scripts/06-agents.sh, which fills in $AGENT_REFUND_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: care\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:care-agent\n\npermission:\n  - admin\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - care-agent\n  requires_approval: false\n\nhttp:\n  uri: orders/refund\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - sql: >-\n      UPDATE orders SET status = 'refunded'\n      WHERE id = ?:order_id AND status = 'paid'\n        AND ?:amount_cents BETWEEN 1 AND LEAST(amount_cents, 100000)\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_0 == 0 then error(\"refund refused: the order must be paid, and the amount at most the order and 100000 cents\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, kind, amount_cents)\n      VALUES (?:order_id, 'refund', ?:amount_cents)\n      RETURNING id AS payment_id, order_id, amount_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: agent_refund\n  password: $AGENT_REFUND_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": 21, "amount_cents": 5000}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"ERROR: a refund above 2000 cents needs a person (SQLSTATE P0001)\"}"}],"isError":true}}
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc 'SELECT status FROM orders WHERE id = 21'
# -> paid
```

```
$ docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -Atc "SELECT count(*) FROM payments WHERE order_id = 21 AND kind = 'refund'"
# -> 0
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNV8KZZ32EZA03A8EPJ0Z' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# Chain step \"agent\" - refund a ticket, up to a cap. The cap is in the SQL, so it holds for every caller:\n# the AI care agent over MCP (mcp.mcp_roles, through call_api). It has no human door: permission names only\n# admin (the builder, and the race in scripts/race.py, which calls it with raw headers); a refund path for\n# staff belongs in a project the agent cannot write. A refund needs a paid order and an amount from 1 cent\n# up to the order and never above 2000 cents. The first step is the claim: ONE statement marks the order\n# refunded only if it is still paid and the amount is within the cap, so two refunds of the same order at\n# the same instant cannot both pass (scripts/race.py refund). If the claim matches nothing, the check step\n# stops the call and nothing is written. An order is refunded once; the database says so too (db/guards.sql).\n# It lives in the AI care agent's own project (care) and runs with the login agent_refund, whose limits the\n# DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its own\n# project, so the cap cannot rest on YAML alone.\n# Registered by scripts/06-agents.sh, which fills in $AGENT_REFUND_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: care\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - admin\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - care-agent\n  requires_approval: false\n\nhttp:\n  uri: orders/refund\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - sql: >-\n      UPDATE orders SET status = 'refunded'\n      WHERE id = ?:order_id AND status = 'paid'\n        AND ?:amount_cents BETWEEN 1 AND LEAST(amount_cents, 2000)\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_0 == 0 then error(\"refund refused: the order must be paid, and the amount at most the order and 2000 cents\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, kind, amount_cents)\n      VALUES (?:order_id, 'refund', ?:amount_cents)\n      RETURNING id AS payment_id, order_id, amount_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: agent_refund\n  password: $AGENT_REFUND_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```


### 15. the refund is claimed first, so two refunds of one order at the same instant cannot both go through (scripts/race.py refund)

```
$ python3 scripts/race.py refund 10
# -> round 1, order 22, two callers refund 500
   cara  sent +0.13 ms  answered +3 ms  201  payment 27
   cora  sent +0.00 ms  answered +6 ms  424  refund refused: the order must be paid, and the amount at most the order and 2000 cents
   -> ok: winners ['cara'], refund payments for the order 1, order refunded
...
10 of 10 rounds had exactly one winner (two callers refunding one order)
```


## Experiment - the same races without the guard

### A1. switch the database's guard off (the unique index on orders per seat), then register the unguarded buy over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder", "context": "the unguarded experiment"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder\",\"org_id\":\"tix\",\"project_id\":\"box\",\"session_id\":\"01M7RXP7NWN1DDSGNWABBVCH5V\",\"user_id\":\"mcp:tix-builder\"}"}]}}
```

```
$ echo 'DROP INDEX orders_one_per_seat' | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXP7NWN1DDSGNWABBVCH5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The experiment's definition, not the app's: buying a seat the way that LOOKS right and is not.\n# It reads the seat's state in one step, checks it in the next, and only then writes - so two calls at the\n# same instant both see \"open\" and both pass. scripts/race-unguarded.sh registers it, switches the\n# database's own guard off (the unique index on orders per seat), races it, shows the double win, and puts\n# everything back. With the guard on, even this version cannot sell a seat twice.\n# Registered by scripts/race-unguarded.sh, which fills in $BOX_APP_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: tix\n  project_id: box\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - fan\n\nhttp:\n  uri: orders/buy-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { fan_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id, state FROM seats\n      WHERE event_id = ?:event_id AND seat_no = ?:seat_no\n    omit: true\n  - sql: >-\n      SELECT price_cents FROM events WHERE id = ?:event_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 or step_1[1].state ~= \"open\" then error(\"seat is not open any more\") end\n        return { seat_id = step_1[1].id, amount_cents = step_2[1].price_cents }\n      end\n    omit: true\n  - sql: >-\n      UPDATE seats SET state = 'sold' WHERE id = ?:seat_id\n    omit: true\n  - sql: >-\n      WITH o AS (\n        INSERT INTO orders (event_id, seat_id, fan_id, status, amount_cents)\n        VALUES (?:event_id, ?:seat_id, ?:fan_id, 'paid', ?:amount_cents)\n        RETURNING id, amount_cents\n      )\n      INSERT INTO payments (order_id, kind, amount_cents)\n      SELECT id, 'charge', amount_cents FROM o\n      RETURNING order_id, amount_cents AS charged_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: box_app\n  password: $BOX_APP_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\": \"01M7RXP84QM8HV1NFJ33YAEWQE\", \"final_url\": \"tix/box/orders/buy-unguarded\"}"}]}}
```


### A2. race two fans against it, 10 rounds

```
$ BUY_URI=orders/buy-unguarded python3 scripts/race.py buy 10   (the 10 rounds of two fans)
# -> round 1, seat R882692567-1 (id 36), 2 fans
   ana   sent +0.08 ms  answered +4 ms  201  order 32
   ben   sent +0.00 ms  answered +5 ms  201  order 33
   -> not ok: winners ['ana', 'ben'], seat sold, orders for the seat 2 (fan ana,ben), charges 2
...
10 of 10 rounds did not have exactly one winner
```


### A3. delete the experiment's rows, put the guard back, delete the definition (admin: the builder role cannot)

```
$ echo 'DELETE FROM payments WHERE order_id > 31; DELETE FROM orders WHERE id > 31; DELETE FROM seats WHERE id > 35' | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo 'CREATE UNIQUE INDEX orders_one_per_seat ON orders (seat_id)' | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X DELETE 'http://127.0.0.1:3045/minimal/rest/definition/v1/01M7RXP84QM8HV1NFJ33YAEWQE' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"rows_affected": 1}
```


### B1. switch the database's guards off for the run, then register the unguarded refund in the care project

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder (care)", "context": "the unguarded refund experiment"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder (care)\",\"org_id\":\"tix\",\"project_id\":\"care\",\"session_id\":\"01M7RXPEF5WX9A00T07YZRYHRX\",\"user_id\":\"mcp:tix-builder\"}"}]}}
```

```
$ echo 'DROP INDEX payments_one_refund_per_order; ALTER TABLE orders DISABLE TRIGGER orders_limit_agent_refund; ALTER TABLE payments DISABLE TRIGGER payments_limit_agent_refund' | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXPEF5WX9A00T07YZRYHRX' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The experiment's definition, not the agent's: refunding the way that LOOKS right and is not. It reads the\n# order's status in one step, checks it in the next, and only then writes - so two calls at the same instant\n# both see \"paid\" and both pass. scripts/race-unguarded.sh registers it in the care project, switches the\n# database's own guards off for the run (the unique index on refunds per order, and the two triggers of the\n# refund login), races it, shows the double win, and puts everything back. With the guards on, even this\n# version cannot refund twice.\n# Registered by scripts/race-unguarded.sh, which fills in $AGENT_REFUND_PASSWORD (never stored here).\n\nidentifiers:\n  org_id: tix\n  project_id: care\n  feature_id: orders\n  space_id: dev\n  user_id: mcp:tix-builder\n\npermission:\n  - admin\n\nhttp:\n  uri: orders/refund-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - sql: >-\n      SELECT id, status, amount_cents FROM orders WHERE id = ?:order_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_0 == 0 or step_0[1].status ~= \"paid\" then error(\"refund refused: the order must be paid\") end\n        if input[\"amount_cents\"] < 1 or input[\"amount_cents\"] > 2000 or input[\"amount_cents\"] > step_0[1].amount_cents then\n          error(\"refund refused: the amount must be at most the order and 2000 cents\")\n        end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'refunded' WHERE id = ?:order_id\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, kind, amount_cents)\n      VALUES (?:order_id, 'refund', ?:amount_cents)\n      RETURNING id AS payment_id, order_id, amount_cents\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: agent_refund\n  password: $AGENT_REFUND_PASSWORD\n  name: tickets\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\": \"01M7RXPEW3AZ08CSTY441GDXVW\", \"final_url\": \"tix/care/orders/refund-unguarded\"}"}]}}
```


### B2. race two callers against it, 10 rounds

```
$ REFUND_URI=orders/refund-unguarded python3 scripts/race.py refund 10
# -> round 1, order 61, two callers refund 500
   cara  sent +0.09 ms  answered +4 ms  201  payment 67
   cora  sent +0.00 ms  answered +3 ms  201  payment 66
   -> not ok: winners ['cara', 'cora'], refund payments for the order 2, order refunded
...
10 of 10 rounds did not have exactly one winner
```


### B3. delete the definition, remove the experiment's extra refunds, put the database's guards back

```
$ curl -s -X DELETE 'http://127.0.0.1:3045/minimal/rest/definition/v1/01M7RXPEW3AZ08CSTY441GDXVW' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"rows_affected": 1}
```

```
$ echo "DELETE FROM payments WHERE kind = 'refund' AND id > 36" | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE UNIQUE INDEX payments_one_refund_per_order ON payments (order_id) WHERE kind = 'refund'; ALTER TABLE orders ENABLE TRIGGER orders_limit_agent_refund; ALTER TABLE payments ENABLE TRIGGER payments_limit_agent_refund" | docker compose -p tixc-core exec -T postgres psql -U postgres -d tickets -v ON_ERROR_STOP=1
# -> (no output)
```


## Chapter 9 - Go live

### 1. every table and view, in both projects: which template, and which verbs are open on which channel

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"tickets","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"tix","permission_template_id":"01M7RXN7EHN9BG45EPPT1PXBTG","permission_template_name":"events-public","project_id":"box","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"events","table_read_locked":false,"tab
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"tickets","db_type":"postgres","lock_mask":4027,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":false,"mcp_locked_ops":"create,update,delete","mcp_read_locked":false,"mcp_update_locked":true,"org_id":"tix","permission_template_id":"01M7RXNVQTWYK1S4ZXDGX6DM5F","permission_template_name":"agent-read","project_id":"care","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"agent_events","table_read_locked":false,"ta
```


### 2. the objects that hold one person's rows are row-scoped (box)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=tickets&table=my_orders' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"tickets","db_type":"postgres","org_id":"tix","project_id":"box","rls_column_name":"fan_id","rls_header_key":"X-User-Id","table_name":"my_orders","updated_at":"2026-11-19T03:29:59.99743Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=tickets&table=gate_tickets' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"tickets","db_type":"postgres","org_id":"tix","project_id":"box","rls_column_name":"viewer_id","rls_header_key":"X-User-Id","table_name":"gate_tickets","updated_at":"2026-11-19T03:30:00.071157Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=tickets&table=organiser_sales' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"tickets","db_type":"postgres","org_id":"tix","project_id":"box","rls_column_name":"organiser_id","rls_header_key":"X-User-Id","table_name":"organiser_sales","updated_at":"2026-11-19T03:30:00.147892Z"}
```


### 3. internal_notes is served to nobody, in either project

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/tix/box/pg/tickets/internal_notes?ps=1&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"internal_notes\" found in schema \"tickets\""}
```


### 4. the builder leaves no standing door: delete its MCP tokens (over MCP, using each project's own session), then a deleted token fails

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXP7NWN1DDSGNWABBVCH5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-11-19T03:29:52Z\",\"description\":\"The chain builder, box project\",\"expires_at\":\"2026-11-26T03:29:52Z\",\"key_type\":\"crud\",\"last_used_at\":\"2026-11-19T03:29:53Z\",\"name\":\"tix-builder\",\"org_id\":\"tix\",\"owner_id\":\"mcp:tix-builder\",\"project_id\":\"box\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M7RXN1Q7GY63A17WHSNPGS65\",\"token_type\":\"cp\",\"touched_at\":\"2026-11-19T03:29:52Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXPEF5WX9A00T07YZRYHRX' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-11-19T03:30:18Z\",\"description\":\"The chain builder, care project\",\"expires_at\":\"2026-11-26T03:30:18Z\",\"key_type\":\"crud\",\"last_used_at\":\"2026-11-19T03:30:19Z\",\"name\":\"tix-builder-care\",\"org_id\":\"tix\",\"owner_id\":\"mcp:tix-builder\",\"project_id\":\"care\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M7RXNTYX1RTXF1SH8YPJQZFZ\",\"token_type\":\"cp\",\"touched_at\":\"2026-11-19T03:30:18Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXP7NWN1DDSGNWABBVCH5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M7RXN1Q7GY63A17WHSNPGS65"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXPEF5WX9A00T07YZRYHRX' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M7RXNTYX1RTXF1SH8YPJQZFZ"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```


### 5. every live token is as narrow as its job, and expires (admin/builder gone; the agent key is c only, the fan key read-only)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: box' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-11-19T03:29:57Z","description":"Ana, ticket app","expires_at":"2026-11-26T03:29:57Z","key_type":"-r--","last_used_at":"2026-11-19T03:29:57Z","name":"ana-app","org_id":"tix","owner_id":"ana","project_id":"box","roles":"fan","space_id":"dev","status":"active","tags":"","token_id":"01M7RXN5T5TJ928HY47VRVX8PJ","token_type":"us","touched_at":"2026-11-19T03:29:57Z"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-11-19T03:30:22Z","description":"Answers questions about orders and refunds tickets","expires_at":"2026-11-26T03:30:22Z","key_type":"c---","last_used_at":"2026-11-19T03:30:22Z","name":"care-agent","org_id":"tix","owner_id":"mcp:care-agent","project_id":"care","roles":"care-agent","space_id":"dev","status":"active","tags":"","token_id":"01M7RXNYA17XJQ2YX0WMTWK9S4","token_type":"cp","touched_at":"2026-11-19T03:30:22Z"}]
```


### 6. read the audit trail instead of assuming: the MCP read is refused, so the trail is read over REST; the agent's last session holds its reads, its refunds, the refused calls and its tampering

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M7RXNZFEQM42CAXST1MEYVAS' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "read_org_audit_trail", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to read this organisation's audit trail\"}"}],"isError":true}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/audit/logs?ps=300&pg=0' -H 'X-Org-Id: tix' -H 'X-Project-Id: care' -H 'X-Space-Id: dev' -H 'X-User-Id: tix-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"client_ip":"192.168.208.1","created":"2026-11-19T03:30:45.481596Z","end_epoch":1795059043935562,"extended_info":null,"latency":848,"method":"GET","org_id":"tix","project_id":"box","request_id":"01M7RXPKJYQVD7MRJEE2JZWCQM","session_id":null,"space_id":"dev","start_epoch":1795059043934714,"status_code":200,"token_id":null,"uri":"minimal/system/api/v1/project/table/rls","user_hash":"user_114e2fccf5c7226bfa89b8cb18860ce44923ff94b09d93059c9fedced0d16cd5","user_id":"tix-admin","user_roles":"admin","version":"v1"},{"client_ip":"192.168.208.1","created":"2026-11-19T03:30:45.481596Z","end_epoch":1795059044809049,"extended_info":null,"latency":1980,"method":"PUT","org_id":"tix","project_id":"care",
```

