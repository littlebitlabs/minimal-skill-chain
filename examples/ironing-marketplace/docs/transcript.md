# Transcript: every command, in the order the steps run it

Written by `scripts/run-all.sh` on 2026-12-07. Each block is a command, then the answer (`# ->` the HTTP
status and the start of the body). The server key, passwords and tokens are masked (`$SERVER_KEY`,
`$..._PASSWORD`, `$..._TOKEN`, `$TOKEN`); the host ports are shown as 3045 and 3046 (this run used
15145 and 15146). Minimal 0.69.2, Relay 0.2.4. How the instance was created: `commands.md`.

## Chapter 2 - Model

### 0. this run's start, and a fresh coverage table (the MCP-first record)


### 1. one database of your own, and three logins: the owner, the API's (reads only what is served), the app's definitions

```
$ echo "CREATE ROLE iron_owner LOGIN PASSWORD '$IRON_OWNER_PASSWORD'; CREATE ROLE iron_api LOGIN PASSWORD '$IRON_API_PASSWORD'; CREATE ROLE iron_app LOGIN PASSWORD '$IRON_APP_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo 'CREATE DATABASE ironing OWNER iron_owner;' | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```


### 2. the organization (needs the server key: there is no MCP tool for it)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/org' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "ironing", "name": "Ironing Marketplace", "abbreviation": "iron",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
# -> 201  {"org_id": "ironing", "note":"please keep this ID saved"}
```


### 3. the project registers the database with iron_api, while the database is still empty; then the space

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "ironing", "project_id": "marketplace", "name": "Marketplace", "abbreviation": "mkt",
  "description": "Ironing marketplace",
  "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "iron_api", "password": "$IRON_API_PASSWORD",
                 "db_name": "ironing", "db_type": "postgres", "ssl_mode": "disable"}],
  "project_read_roles": "admin,builder", "project_write_roles": "admin,builder", "project_delete_roles": "admin"}'
# -> 201  {"org_id":"ironing", "project_id":"marketplace"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "ironing", "project_id": "marketplace", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"ironing-admin","project_id":"marketplace","space_id":"dev"}]
```


### 4. MCP on for the space (server key), the builder's token, a session, and the tool list

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:ironing-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "ironing", "project_id": "marketplace", "enabled": true}'
# -> 200  {"org_id": "ironing", "project_id": "marketplace", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: iron-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "iron-builder", "description": "The chain builder, marketplace project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:39:14Z","description":"The chain builder, marketplace project","expires_at":"2026-12-14T13:39:14Z","issued_by":null,"key_type":"crud","name":"iron-builder","org_id":"ironing","owner_id":"iron-builder","project_id":"marketplace","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M98BNRQSEYE0QBQEPW9M9QMD","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder", "context": "Building the ironing marketplace (model step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"session_id\":\"01M98BNRX4NHDDA8QY0GAAGVQR\",\"user_id\":\"iron-builder\"}"}]}}
```

```
$ curl -s -X POST $MCP_URL -H 'LB-Access-Token: $TOKEN' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
# -> the tool list (names and schemas in .state/mcp_tools.json)
```


### 5. the schema, the sample rows and the grants, in plain SQL, as the owner

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/schema.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/seed.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/roles.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT (SELECT count(*) FROM customers) || ' customers, ' || (SELECT count(*) FROM providers) || ' providers, ' || (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM payments) || ' payments'"
# -> 4 customers, 3 providers, 7 orders, 1 payments
```


### 6. tell Minimal about exactly what is served: three tables, indexed one by one over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"settings\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"customers\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"providers\",\"table_type\":\"TABLE\"}"}]}}
```


### 7. the first table serves

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"currency":"","default_price_per_piece":10.00,"default_radius_km":3.0,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30.00,"max_radius_km":20.0,"min_pieces":1,"min_price_per_piece":5.00,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```


### 8. what is not opened is not served: orders, payments and reminders answer 403, fully locked

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/orders?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/payments?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/reminders?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/no_such_table?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"no_such_table\" found in schema \"ironing\""}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"ironing","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"ironing","permission_template_id":"","permission_template_name":"","project_id":"marketplace","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"customers","table_read_locked":false,"table_type":"TABLE","table_
```


### 9. change the schema later: a new column answers 417 until that one table is re-indexed

```
$ echo 'ALTER TABLE settings ADD COLUMN IF NOT EXISTS note text' | docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?ps=1&pg=0&fc=id,note' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 417  {"code":417,"status":"Expectation Failed","message":"unable to perform select","details":"a valid SQL statement could not be formed reason: unknown column \"note\""}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"refreshed\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"settings\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?ps=1&pg=0&fc=id,note' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"note":null}]
```

```
$ echo 'ALTER TABLE settings DROP COLUMN note' | docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"refreshed\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"settings\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"currency":"","default_price_per_piece":10.00,"default_radius_km":3.0,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30.00,"max_radius_km":20.0,"min_pieces":1,"min_price_per_piece":5.00,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```


## Chapter 3 - Serve

### 1. read the providers as the administrator: the five headers say who is calling

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=3&pg=0&oy=id.as' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39:15.600157Z","id":"paul","kind":"shop","lat":12.95,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Paul \u0026 Sons","opens_at":null,"phone":"+00 80000 00002","price_per_piece":12.00,"radius_km":5.0,"turnaround_hours":null,"weekly_off":null},{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39:15.600157Z","id":"pia","kind":"ironman","lat":12.98,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Pia Press","opens_at":null,"phone":"+00 80000 00001","price_per_piece":null,"radius_km":2.0,"turnaround_hours":null,"weekly_off":null},{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39
```


### 2. paging is mandatory

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=3&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":"cara"},{"id":"carl"},{"id":"cleo"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=3&pg=1&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":"cody"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=3&pg=2&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 406  {"code":406,"status":"Not Acceptable","message":"GET request must use PAGINATION ","details":"pagination is done with 'ps' (page size) and 'pg' (page number) keywords e.g. ps=10\u0026pg=1 (will get 10 rows for second page); page number starts with zero"}
```


### 3. choose columns, order and filter

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=5&pg=0&fc=id,name&oy=id.ds&kind=eq.shop' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":"priya","name":"Priya Pressing"},{"id":"paul","name":"Paul \u0026 Sons"}]
```


### 4. the same rows in four formats

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=2&pg=0&oy=id.as&fc=id,name&format=csv' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  id,name
paul,Paul & Sons
pia,Pia Press
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=2&pg=0&oy=id.as&fc=id,name&format=json' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":"paul","name":"Paul \u0026 Sons"},{"id":"pia","name":"Pia Press"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=2&pg=0&oy=id.as&fc=id,name&format=xml' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  <?xml version="1.0" encoding="UTF-8"?><rows><row><id>paul</id><name>Paul &amp; Sons</name></row><row><id>pia</id><name>Pia Press</name></row></rows>
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=2&pg=0&oy=id.as&fc=id,name&format=yaml' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  - id: paul
  name: Paul & Sons
- id: pia
  name: Pia Press
```


### 5. a write is refused on a fresh table: only the direct read is open

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '[{"id": "x", "name": "x", "phone": "x", "kind": "shop", "lat": 0, "lng": 0, "radius_km": 1}]'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for create for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 6. a single token instead of the five headers (read-only, minted by its owner)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"name": "cara-app", "description": "Cara, the app", "roles": "customer", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:39:19Z","description":"Cara, the app","expires_at":"2026-12-14T13:39:19Z","issued_by":null,"key_type":"-r--","name":"cara-app","org_id":"ironing","owner_id":"cara","project_id":"marketplace","roles":"customer","space_id":"dev","status":"active","tags":"","token_id":"01M98BNXHX273SF3VZD1Q0N1VA","token_type":"us"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=3&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN'
# -> 200  [{"id":"paul"},{"id":"pia"},{"id":"priya"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers' -H 'LB-Access-Token: $TOKEN' -H 'Content-Type: application/json' -d '[{"id": "x"}]'
# -> 401  {"code":401,"data":"this token's key_type does not permit this HTTP method","message":"access token is not valid for this request"}
```


## Chapter 4 - Govern

### 1. before any rule: a served object with no template is open to any role's direct read

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cody' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":"cara"},{"id":"carl"},{"id":"cleo"},{"id":"cody"}]
```


### 2. the four audience views, indexed one by one over MCP

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/views.sql
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers_near_me"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"providers_near_me\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "open_requests"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"open_requests\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"my_orders\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "provider_jobs"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"table_name\":\"provider_jobs\",\"table_type\":\"VIEW\"}"}]}}
```


### 3. the role gate: one template per audience (an empty list means nobody)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "settings-all", "description": "Everyone signed in reads the platform settings.", "auto_api_create_roles": "", "auto_api_read_roles": "operator,customer,provider", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"settings-all\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"template_id\":\"01M98BNYYHGZAEKKXCHP28HVBV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "customer-doors", "description": "A customer's own profile, neighbourhood and orders.", "auto_api_create_roles": "", "auto_api_read_roles": "customer", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"customer-doors\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "provider-doors", "description": "A provider's own profile, open requests and jobs.", "auto_api_create_roles": "", "auto_api_read_roles": "provider", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"provider-doors\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"none\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"template_id\":\"01M98BNZ77ESXKWKEBYHZSDE1Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "template_id": "01M98BNYYHGZAEKKXCHP28HVBV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"settings\",\"template_id\":\"01M98BNYYHGZAEKKXCHP28HVBV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers", "template_id": "01M98BNZ1EY76Q1ZW1BES99J0R"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"customers\",\"template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers_near_me", "template_id": "01M98BNZ1EY76Q1ZW1BES99J0R"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"providers_near_me\",\"template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders", "template_id": "01M98BNZ1EY76Q1ZW1BES99J0R"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"my_orders\",\"template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers", "template_id": "01M98BNZ4AEJ8VVZSE1X88S0S1"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"providers\",\"template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "open_requests", "template_id": "01M98BNZ4AEJ8VVZSE1X88S0S1"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"open_requests\",\"template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "provider_jobs", "template_id": "01M98BNZ4AEJ8VVZSE1X88S0S1"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"provider_jobs\",\"template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "orders", "template_id": "01M98BNZ77ESXKWKEBYHZSDE1Z"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"orders\",\"template_id\":\"01M98BNZ77ESXKWKEBYHZSDE1Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "payments", "template_id": "01M98BNZ77ESXKWKEBYHZSDE1Z"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"payments\",\"template_id\":\"01M98BNZ77ESXKWKEBYHZSDE1Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "reminders", "template_id": "01M98BNZ77ESXKWKEBYHZSDE1Z"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"reminders\",\"template_id\":\"01M98BNZ77ESXKWKEBYHZSDE1Z\"}"}]}}
```


### 4. table governance: only the direct read is open on every served object

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNYYHGZAEKKXCHP28HVBV\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"settings\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.384988Z\"
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"customers\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.459801Z\
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"providers\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.535814Z\
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers_near_me", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"providers_near_me\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.6
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "open_requests", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"open_requests\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.68855
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ1EY76Q1ZW1BES99J0R\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"my_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.765282Z\"
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "provider_jobs", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNZ4AEJ8VVZSE1X88S0S1\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"provider_jobs\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:22.84196
```


### 5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders", "rls_column_name": "orders.customer_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"\\\"orders.customer_id\\\" cannot be used as a scope column: a scope column must be letters, digits and underscores and must not begin with a digit\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders", "rls_column_name": "customer_id", "rls_header_key": "X-Org-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"X-Org-Id already has a meaning on every request and cannot carry a row scope; X-User-Id, or a header of your own, can\"}"}],"isError":true}}
```


### 6. the six rules: one column of one object, bound to X-User-Id

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers", "rls_column_name": "id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"customers\",\"updated_at\":\"2026-12-07T13:39:23.243664Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers", "rls_column_name": "id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"providers\",\"updated_at\":\"2026-12-07T13:39:23.318051Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers_near_me", "rls_column_name": "customer_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"customer_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"providers_near_me\",\"updated_at\":\"2026-12-07T13:39:23.392166Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "my_orders", "rls_column_name": "customer_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"customer_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"my_orders\",\"updated_at\":\"2026-12-07T13:39:23.468628Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "open_requests", "rls_column_name": "provider_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"provider_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"open_requests\",\"updated_at\":\"2026-12-07T13:39:23.546123Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "provider_jobs", "rls_column_name": "provider_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"org_id\":\"ironing\",\"project_id\":\"marketplace\",\"rls_column_name\":\"provider_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"provider_jobs\",\"updated_at\":\"2026-12-07T13:39:23.621211Z\"}"}]}}
```


### 7. the same request, different rows: every audience's ids, exactly

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":"cara"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":5}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: carl' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":4},{"id":6}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cleo' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cody' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":3},{"id":7}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers_near_me?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":"paul"},{"id":"pia"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers_near_me?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cleo' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":"priya"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers_near_me?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cody' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":"paul"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":"pia"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":1}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: paul' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: priya' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/provider_jobs?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":5},{"id":6}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/provider_jobs?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: paul' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":4},{"id":7}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/provider_jobs?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: priya' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```


### 8. the broadcast gives nothing away: distance, pieces and price, no name, phone or address

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=5&pg=0&oy=id.as' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: paul' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"distance_km":2.3,"estimate":60.00,"id":1,"pickup_fee":0,"piece_count":5,"price_per_piece":12.00,"provider_id":"paul","requested_at":"2026-12-07T13:19:15.600614Z"},{"distance_km":2.3,"estimate":144.00,"id":3,"pickup_fee":0,"piece_count":12,"price_per_piece":12.00,"provider_id":"paul","requested_at":"2026-12-07T13:29:15.600614Z"}]
```


### 9. every door checks the role first; raw tables are closed to all

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [customer]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [provider]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/customers?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [operator]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json'
# -> 200  [{"currency":"","default_price_per_piece":10.00,"default_radius_km":3.0,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30.00,"max_radius_km":20.0,"min_pieces":1,"min_price_per_piece":5.00,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/orders?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 10. a raw header is whatever the caller says; a token decides

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: carl' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"id":4},{"id":6}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/my_orders?ps=50&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN' -H 'X-User-Id: carl'
# -> 200  [{"id":1},{"id":5}]
```


### 11. a verb open with no role listed is still refused

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "table_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4089,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNYYHGZAEKKXCHP28HVBV\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,delete\",\"table_name\":\"settings\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":false,\"updated_at\":\"2026-12-07T13:39:27.58568Z\"}"}]}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/settings?set=pickup_fee.0&id=eq.1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: cara' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [customer]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "table_update_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BNYYHGZAEKKXCHP28HVBV\",\"project_id\":\"marketplace\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"settings\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:27.780096Z\"
```


## Chapter 5 - Logic

### 1. guards in the database: one payment per order, one reminder per order, the winner cannot be replaced

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/guards.sql
# -> (no output)
```


### 2. register the twelve actions of the app over MCP (the body is the YAML document itself)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Sign up as a customer. The new id is the caller's X-User-Id, never a body field.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: accounts\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - customer\n\nhttp:\n  uri: accounts/register-customer\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO customers (id, name, phone, address, lat, lng)\n      VALUES (?:caller, ?:name, ?:phone, ?:address, ?:lat, ?:lng)\n      ON CONFLICT (id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"already registered\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id, name, phone, address, lat, lng FROM customers WHERE id = ?:caller\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP5XJMVYJEMEHT0ED1TTA\",\"final_url\":\"iron/mkt/accounts/register-customer\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Sign up as a provider (an ironman or a shop). price_per_piece 0 means \"use the platform default\".\n# Hours and limits are set later with accounts/update-provider.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: accounts\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: accounts/register-provider\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO providers (id, name, phone, kind, lat, lng, radius_km, price_per_piece)\n      SELECT ?:caller, ?:name, ?:phone, ?:kind, ?:lat, ?:lng, CAST(?:radius_km AS numeric),\n             NULLIF(CAST(?:price_per_piece AS numeric), 0)\n      FROM settings s\n      WHERE CAST(?:radius_km AS numeric) <= s.max_radius_km\n      ON CONFLICT (id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"already registered, or radius too large\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id, name, kind, radius_km, price_per_piece FROM providers WHERE id = ?:caller\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP60DPJ5BB6K5WJWGGXAH\",\"final_url\":\"iron/mkt/accounts/register-provider\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# A customer replaces their own profile. The app sends the whole form.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: accounts\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - customer\n\nhttp:\n  uri: accounts/update-customer\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE customers SET name = ?:name, phone = ?:phone, address = ?:address, lat = ?:lat, lng = ?:lng\n      WHERE id = ?:caller\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"register first\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id, name, phone, address, lat, lng FROM customers WHERE id = ?:caller\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP63DF9TK8RAHZX5990ZY\",\"final_url\":\"iron/mkt/accounts/update-customer\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# A provider replaces their own settings. The app sends the whole form; 0 (numbers), \"\" (times) and\n# -1 (weekly_off) mean \"not set\". A looser value than the platform's is ignored by the matching rule.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: accounts\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: accounts/update-provider\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE providers p SET\n        name = ?:name, phone = ?:phone, accepting = ?:accepting,\n        radius_km = CAST(?:radius_km AS numeric),\n        price_per_piece = NULLIF(CAST(?:price_per_piece AS numeric), 0),\n        opens_at = NULLIF(?:opens_at, ''),\n        closes_at = NULLIF(?:closes_at, ''),\n        weekly_off = NULLIF(CAST(?:weekly_off AS int), -1),\n        max_active_jobs = NULLIF(CAST(?:max_active_jobs AS int), 0),\n        min_pieces = NULLIF(CAST(?:min_pieces AS int), 0),\n        turnaround_hours = NULLIF(CAST(?:turnaround_hours AS int), 0)\n      FROM settings s\n      WHERE p.id = ?:caller AND CAST(?:radius_km AS numeric) <= s.max_radius_km\n      RETURNING p.id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"register first, or radius too large\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT * FROM providers WHERE id = ?:caller\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP669KNS2K5ACP4KYZ77J\",\"final_url\":\"iron/mkt/accounts/update-provider\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The operator replaces the platform settings. One row; the database's CHECKs refuse nonsense.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: settings\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - operator\n\nhttp:\n  uri: settings/update\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE settings SET\n        default_price_per_piece = CAST(?:default_price_per_piece AS numeric),\n        min_price_per_piece = CAST(?:min_price_per_piece AS numeric),\n        max_price_per_piece = CAST(?:max_price_per_piece AS numeric),\n        pickup_fee = CAST(?:pickup_fee AS numeric),\n        currency = ?:currency,\n        min_pieces = ?:min_pieces,\n        max_pieces = ?:max_pieces,\n        max_open_orders_per_customer = ?:max_open_orders_per_customer,\n        max_active_jobs_per_provider = ?:max_active_jobs_per_provider,\n        max_radius_km = CAST(?:max_radius_km AS numeric),\n        default_radius_km = CAST(?:default_radius_km AS numeric),\n        turnaround_hours = ?:turnaround_hours,\n        request_expiry_hours = ?:request_expiry_hours,\n        reminder_grace_minutes = ?:reminder_grace_minutes,\n        timezone = ?:timezone,\n        support_phone = ?:support_phone,\n        refresh_seconds = ?:refresh_seconds\n      WHERE id = 1 AND EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = ?:timezone)\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"unknown time zone\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT * FROM settings WHERE id = 1\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6984RYWWXBMJQCV5NH0\",\"final_url\":\"iron/mkt/settings/update\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# A customer asks for a pickup: how many pieces, and the most they will pay per piece.\n# The customer row is locked first, so two taps cannot both slip under the open-order limit.\n# Address, location and pickup fee are copied from the database, never taken from the body.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - customer\n\nhttp:\n  uri: orders/request\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id FROM customers WHERE id = ?:caller FOR UPDATE\n    omit: true\n  - sql: >-\n      INSERT INTO orders (customer_id, piece_count, price_cap, pickup_fee, address, lat, lng)\n      SELECT c.id, ?:piece_count, CAST(?:price_cap AS numeric), s.pickup_fee, c.address, c.lat, c.lng\n      FROM customers c CROSS JOIN settings s\n      WHERE c.id = ?:caller\n        AND CAST(?:piece_count AS int) BETWEEN s.min_pieces AND s.max_pieces\n        AND CAST(?:price_cap AS numeric) BETWEEN s.min_price_per_piece AND s.max_price_per_piece\n        AND (SELECT count(*) FROM orders o\n             WHERE o.customer_id = c.id AND o.status <> 'completed'\n               AND NOT (o.status = 'requested'\n                        AND o.requested_at <= now() - make_interval(hours => s.request_expiry_hours)))\n            < s.max_open_orders_per_customer\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_2 == 0 then error(\"register first, pieces or price out of range, or too many open orders\") end\n        return { order_id = step_2[1].id }\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS order_id, status, piece_count, price_cap, pickup_fee FROM orders WHERE id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6C7SD18WA3BVVDRNMYN\",\"final_url\":\"iron/mkt/orders/request\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# A provider takes a request. Exactly one wins.\n# 1. lock the provider's own row, so one provider cannot slip past their job limit with two taps;\n# 2. claim: the order, only if still requested AND this provider is in open_requests for it (radius, hours,\n#    switch, job limit, minimum pieces, price within the customer's cap - the same rule that showed it);\n# 3. the price and the due time come from the database. The customer's address is visible from here on.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/accept\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id FROM providers WHERE id = ?:caller FOR UPDATE\n    omit: true\n  - sql: >-\n      UPDATE orders o SET\n        status = 'accepted', provider_id = p.id, price_per_piece = v.price_per_piece, accepted_at = now(),\n        due_at = now() + make_interval(hours => least(p.turnaround_hours, s.turnaround_hours))\n      FROM open_requests v, providers p, settings s\n      WHERE o.id = ?:order_id AND o.status = 'requested'\n        AND v.id = o.id AND v.provider_id = ?:caller AND p.id = ?:caller\n      RETURNING o.id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_2 == 0 then error(\"already taken, or you cannot take it now\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT o.id AS order_id, o.status, c.name AS customer_name, c.phone AS customer_phone, o.address,\n             o.piece_count, o.price_per_piece, o.due_at\n      FROM orders o JOIN customers c ON c.id = o.customer_id\n      WHERE o.id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6F2PN6PP3WP0MEZ7KJW\",\"final_url\":\"iron/mkt/orders/accept\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The winning provider counts the clothes at the door. This count is the one delivery and receipt must match.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/pickup\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders o SET status = 'picked_up', picked_up_count = ?:piece_count, picked_up_at = now()\n      FROM settings s\n      WHERE o.id = ?:order_id AND o.provider_id = ?:caller AND o.status = 'accepted'\n        AND CAST(?:piece_count AS int) BETWEEN 1 AND s.max_pieces\n      RETURNING o.id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"not your order, not in the accepted step, or the count is out of range\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS order_id, status, picked_up_count, delivered_count, received_count FROM orders WHERE id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6HX16CZ5VTRT66M8PX2\",\"final_url\":\"iron/mkt/orders/pickup\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The winning provider marks the clothes pressed.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/pressed\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'pressed', pressed_at = now()\n      WHERE id = ?:order_id AND provider_id = ?:caller AND status = 'picked_up'\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"not your order, or not picked up\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS order_id, status, picked_up_count, delivered_count, received_count FROM orders WHERE id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6MTSNQCTWJWJ6W5TBC3\",\"final_url\":\"iron/mkt/orders/pressed\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Delivery: the provider counts again. It must equal the pickup count.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/deliver\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'delivered', delivered_count = ?:piece_count, delivered_at = now()\n      WHERE id = ?:order_id AND provider_id = ?:caller AND status = 'pressed' AND picked_up_count = ?:piece_count\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"the count does not match the pickup, or not your pressed order\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS order_id, status, picked_up_count, delivered_count, received_count FROM orders WHERE id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6QVBG02QPQ1Y5K9NPD7\",\"final_url\":\"iron/mkt/orders/deliver\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Receipt: the CUSTOMER counts and confirms. It must equal the pickup count.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - customer\n\nhttp:\n  uri: orders/confirm\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'completed', received_count = ?:piece_count, completed_at = now()\n      WHERE id = ?:order_id AND customer_id = ?:caller AND status = 'delivered' AND picked_up_count = ?:piece_count\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"the count does not match, or not your delivered order\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS order_id, status, picked_up_count, delivered_count, received_count FROM orders WHERE id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6TN9C6SY4J4GF2MNM24\",\"final_url\":\"iron/mkt/orders/confirm\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The cash ledger: the provider records that cash was received. One payment per order, and the amount is\n# computed here from the order (fee + pickup count x agreed price), never taken from the body.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: payments\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: payments/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, amount, method, recorded_by)\n      SELECT id, pickup_fee + picked_up_count * price_per_piece, 'cash', ?:caller\n      FROM orders\n      WHERE id = ?:order_id AND provider_id = ?:caller AND status = 'completed'\n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"not completed, not yours, or already paid\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS payment_id, order_id, amount, method FROM payments WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BP6XJK0DVY62FDFFHB4ZV\",\"final_url\":\"iron/mkt/payments/record\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 3. sign up: a new customer and a new provider, 2.2 km apart

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/register-customer?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"name": "Chad", "phone": "+00 90000 00009", "address": "9 North Road", "lat": 13.10, "lng": 77.59, "id": "cara", "caller": "cara"}'
# -> 201  [{"address":"9 North Road","id":"chad","lat":13.1,"lng":77.59,"name":"Chad","phone":"+00 90000 00009"}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT id || ' ' || name FROM customers WHERE name = 'Chad'"
# -> chad Chad
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/register-customer?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"name": "Chad", "phone": "+00 90000 00009", "address": "9 North Road", "lat": 13.10, "lng": 77.59, "id": "cara", "caller": "cara"}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already registered\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/register-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "kind": "ironman", "lat": 13.12, "lng": 77.59, "radius_km": 50, "price_per_piece": 0}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already registered, or radius too large\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/register-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "kind": "ironman", "lat": 13.12, "lng": 77.59, "radius_km": 3, "price_per_piece": 0}'
# -> 201  [{"id":"pete","kind":"ironman","name":"Pete Presses","price_per_piece":null,"radius_km":3}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/register-customer?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: xena' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"name": "x", "phone": "x", "address": "x", "lat": 89, "lng": 0}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"ERROR: new row for relation \"customers\" violates check constraint \"customers_lat_check\" (SQLSTATE 23514)"}
```


### 4. ask for a pickup: pieces and the most you will pay; fee and address come from the database

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 5, "price_cap": 15, "pickup_fee": 99, "customer_id": "cara", "lat": 0}'
# -> 201  [{"order_id":8,"pickup_fee":0,"piece_count":5,"price_cap":15,"status":"requested"}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT customer_id || ' ' || pickup_fee || ' ' || address FROM orders WHERE id = 8"
# -> chad 0.00 9 North Road
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 0, "price_cap": 15}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: register first, pieces or price out of range, or too many open orders\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 500, "price_cap": 15}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: register first, pieces or price out of range, or too many open orders\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 5, "price_cap": 1}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: register first, pieces or price out of range, or too many open orders\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: nobody' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 5, "price_cap": 15}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: register first, pieces or price out of range, or too many open orders\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT count(*) FROM orders'
# -> 8
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 3, "price_cap": 15}'
# -> 201  [{"order_id":9,"pickup_fee":0,"piece_count":3,"price_cap":15,"status":"requested"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 2, "price_cap": 15}'
# -> 201  [{"order_id":10,"pickup_fee":0,"piece_count":2,"price_cap":15,"status":"requested"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/request?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"piece_count": 2, "price_cap": 15}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: register first, pieces or price out of range, or too many open orders\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```


### 5. who is offered it: inside the radius, within the price cap, switched on and open

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":8},{"id":9},{"id":10}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already taken, or you cannot take it now\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "accepting": true, "radius_km": 3.0, "price_per_piece": 25, "opens_at": "", "closes_at": "", "weekly_off": -1, "max_active_jobs": 0, "min_pieces": 0, "turnaround_hours": 0}'
# -> 201  [{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39:30.08513Z","id":"pete","kind":"ironman","lat":13.12,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Pete Presses","opens_at":null,"phone":"+00 80000 00009","price_per_piece":25,"radius_km":3,"turnaround_hours":null,"weekly_off":null}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already taken, or you cannot take it now\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "accepting": false, "radius_km": 3.0, "price_per_piece": 0, "opens_at": "", "closes_at": "", "weekly_off": -1, "max_active_jobs": 0, "min_pieces": 0, "turnaround_hours": 0}'
# -> 201  [{"accepting":false,"closes_at":null,"created_at":"2026-12-07T13:39:30.08513Z","id":"pete","kind":"ironman","lat":13.12,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Pete Presses","opens_at":null,"phone":"+00 80000 00009","price_per_piece":null,"radius_km":3,"turnaround_hours":null,"weekly_off":null}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "accepting": true, "radius_km": 3.0, "price_per_piece": 0, "opens_at": "15:39", "closes_at": "16:39", "weekly_off": -1, "max_active_jobs": 0, "min_pieces": 0, "turnaround_hours": 0}'
# -> 201  [{"accepting":true,"closes_at":"16:39","created_at":"2026-12-07T13:39:30.08513Z","id":"pete","kind":"ironman","lat":13.12,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Pete Presses","opens_at":"15:39","phone":"+00 80000 00009","price_per_piece":null,"radius_km":3,"turnaround_hours":null,"weekly_off":null}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "accepting": true, "radius_km": 3.0, "price_per_piece": 0, "opens_at": "", "closes_at": "", "weekly_off": -1, "max_active_jobs": 0, "min_pieces": 0, "turnaround_hours": 0}'
# -> 201  [{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39:30.08513Z","id":"pete","kind":"ironman","lat":13.12,"lng":77.59,"max_active_jobs":null,"min_pieces":null,"name":"Pete Presses","opens_at":null,"phone":"+00 80000 00009","price_per_piece":null,"radius_km":3,"turnaround_hours":null,"weekly_off":null}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":8},{"id":9},{"id":10}]
```


### 6. the platform's limits win over anything a provider stored, from the next call on

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 2, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 201  [{"currency":"","default_price_per_piece":10,"default_radius_km":3,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30,"max_radius_km":2,"min_pieces":1,"min_price_per_piece":5,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already taken, or you cannot take it now\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 201  [{"currency":"","default_price_per_piece":10,"default_radius_km":3,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30,"max_radius_km":20,"min_pieces":1,"min_price_per_piece":5,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "Mars/Base", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: unknown time zone\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 9, "max_pieces": 2, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"ERROR: new row for relation \"settings\" violates check constraint \"settings_check1\" (SQLSTATE 23514)"}
```


### 7. distances are coarse on purpose: moving inside a 1 km cell changes nothing

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers_near_me?ps=5&pg=0&oy=id.as&fc=id,distance_km,price_per_piece' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"distance_km":2.3,"id":"pete","price_per_piece":10.00}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-customer?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"name": "Chad", "phone": "+00 90000 00009", "address": "9 North Road", "lat": 13.1004, "lng": 77.59, "id": "cara", "caller": "cara"}'
# -> 201  [{"address":"9 North Road","id":"chad","lat":13.1004,"lng":77.59,"name":"Chad","phone":"+00 90000 00009"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/providers_near_me?ps=5&pg=0&oy=id.as&fc=id,distance_km,price_per_piece' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json'
# -> 200  [{"distance_km":2.3,"id":"pete","price_per_piece":10.00}]
```


### 8. one provider takes it; the price is theirs, the address appears now

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "price_per_piece": 1}'
# -> 201  [{"address":"9 North Road","customer_name":"Chad","customer_phone":"+00 90000 00009","due_at":"2026-12-08T13:39:35.621841Z","order_id":8,"piece_count":5,"price_per_piece":10,"status":"accepted"}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT status || ' ' || provider_id || ' ' || price_per_piece FROM orders WHERE id = 8"
# -> accepted pete 10.00
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: already taken, or you cannot take it now\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 1, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 201  [{"currency":"","default_price_per_piece":10,"default_radius_km":3,"id":1,"max_active_jobs_per_provider":1,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30,"max_radius_km":20,"min_pieces":1,"min_price_per_piece":5,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/accounts/update-provider?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"name": "Pete Presses", "phone": "+00 80000 00009", "accepting": true, "radius_km": 3.0, "price_per_piece": 0, "opens_at": "", "closes_at": "", "weekly_off": -1, "max_active_jobs": 99, "min_pieces": 0, "turnaround_hours": 0}'
# -> 201  [{"accepting":true,"closes_at":null,"created_at":"2026-12-07T13:39:30.08513Z","id":"pete","kind":"ironman","lat":13.12,"lng":77.59,"max_active_jobs":99,"min_pieces":null,"name":"Pete Presses","opens_at":null,"phone":"+00 80000 00009","price_per_piece":null,"radius_km":3,"turnaround_hours":null,"weekly_off":null}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 11, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 201  [{"currency":"","default_price_per_piece":11,"default_radius_km":3,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30,"max_radius_km":20,"min_pieces":1,"min_price_per_piece":5,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/open_requests?ps=50&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json'
# -> 200  [{"id":9},{"id":10}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT price_per_piece FROM orders WHERE id = 8'
# -> 10.00
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: omar' -H 'X-User-Roles: operator' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 201  [{"currency":"","default_price_per_piece":10,"default_radius_km":3,"id":1,"max_active_jobs_per_provider":5,"max_open_orders_per_customer":3,"max_pieces":200,"max_price_per_piece":30,"max_radius_km":20,"min_pieces":1,"min_price_per_piece":5,"pickup_fee":0,"refresh_seconds":5,"reminder_grace_minutes":0,"request_expiry_hours":12,"support_phone":"+00 00000 00000","timezone":"UTC","turnaround_hours":24}]
```


### 9. all or nothing: a failing later step undoes the claim (a what-if copy of accept with one bad step)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BNRX4NHDDA8QY0GAAGVQR' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# A provider takes a request. Exactly one wins.\n# 1. lock the provider's own row, so one provider cannot slip past their job limit with two taps;\n# 2. claim: the order, only if still requested AND this provider is in open_requests for it (radius, hours,\n#    switch, job limit, minimum pieces, price within the customer's cap - the same rule that showed it);\n# 3. the price and the due time come from the database. The customer's address is visible from here on.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/accept-whatif\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id FROM providers WHERE id = ?:caller FOR UPDATE\n    omit: true\n  - sql: >-\n      UPDATE orders o SET\n        status = 'accepted', provider_id = p.id, price_per_piece = v.price_per_piece, accepted_at = now(),\n        due_at = now() + make_interval(hours => least(p.turnaround_hours, s.turnaround_hours))\n      FROM open_requests v, providers p, settings s\n      WHERE o.id = ?:order_id AND o.status = 'requested'\n        AND v.id = o.id AND v.provider_id = ?:caller AND p.id = ?:caller\n      RETURNING o.id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_2 == 0 then error(\"already taken, or you cannot take it now\") end\n        return {}\n      end\n    omit: true\n  - lua: boom\n    code: |\n      function min_main() error(\"a later step failed\") end\n    omit: true\n  - sql: >-\n      SELECT o.id AS order_id, o.status, c.name AS customer_name, c.phone AS customer_phone, o.address,\n             o.piece_count, o.price_per_piece, o.due_at\n      FROM orders o JOIN customers c ON c.id = o.customer_id\n      WHERE o.id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BPEZHA1CFC1BX1QMHG9RC\",\"final_url\":\"iron/mkt/orders/accept-whatif\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept-whatif?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 9}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"boom\": run failed (runtime): boom.lua:1: a later step failed\nstack traceback:\n\t[G]: in function 'error'\n\tboom.lua:1: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT status || ' ' || coalesce(provider_id, '-') FROM orders WHERE id = 9"
# -> requested -
```

```
$ curl -s -X DELETE 'http://127.0.0.1:3045/minimal/rest/definition/v1/01M98BPEZHA1CFC1BX1QMHG9RC' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"rows_affected": 1}
```


### 10. the steps in order, each by the right person, with counts that must match

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/pressed?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: not your order, or not picked up\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/pickup?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: paul' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: not your order, not in the accepted step, or the count is out of range\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/pickup?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 201  [{"delivered_count":null,"order_id":8,"picked_up_count":6,"received_count":null,"status":"picked_up"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/pressed?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 201  [{"delivered_count":null,"order_id":8,"picked_up_count":6,"received_count":null,"status":"pressed"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/payments/record?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: not completed, not yours, or already paid\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/deliver?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 5}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: the count does not match the pickup, or not your pressed order\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/deliver?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 201  [{"delivered_count":6,"order_id":8,"picked_up_count":6,"received_count":null,"status":"delivered"}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/confirm?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: carl' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: the count does not match, or not your delivered order\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/confirm?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 5}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: the count does not match, or not your delivered order\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/confirm?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 201  [{"delivered_count":6,"order_id":8,"picked_up_count":6,"received_count":6,"status":"completed"}]
```


### 11. the ledger: one payment, the amount computed here

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/payments/record?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "amount": 1}'
# -> 201  [{"amount":60,"method":"cash","order_id":8,"payment_id":2}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/payments/record?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: not completed, not yours, or already paid\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT count(*) || ' ' || sum(amount) FROM payments WHERE order_id = 8"
# -> 1 60.00
```


### 12. the wrong role cannot call it

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: chad' -H 'X-User-Roles: customer' -H 'Content-Type: application/json' -d '{"order_id": 9}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [provider], got [customer]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/settings/update?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"id": 1, "default_price_per_piece": 10.0, "min_price_per_piece": 5.0, "max_price_per_piece": 30.0, "pickup_fee": 0.0, "currency": "", "min_pieces": 1, "max_pieces": 200, "max_open_orders_per_customer": 3, "max_active_jobs_per_provider": 5, "max_radius_km": 20.0, "default_radius_km": 3.0, "turnaround_hours": 24, "request_expiry_hours": 12, "reminder_grace_minutes": 0, "timezone": "UTC", "support_phone": "+00 00000 00000", "refresh_seconds": 5}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [operator], got [provider]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/confirm?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pete' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 8, "piece_count": 6}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [customer], got [provider]"}
```


### 13. the database holds the line on its own, and the app's login can do little else

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_app -d ironing -c "UPDATE orders SET provider_id = 'paul' WHERE id = 8"
# -> ERROR:  an order keeps the provider who won it
CONTEXT:  PL/pgSQL function keep_the_winner() line 4 at RAISE
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_app -d ironing -c 'UPDATE orders SET received_count = 2 WHERE id = 8'
# -> ERROR:  new row for relation "orders" violates check constraint "received_matches_pickup"
DETAIL:  Failing row contains (8, chad, pete, completed, 5, 15.00, 10.00, 0.00, 9 North Road, 13.1, 77.59, 6, 6, 2, 2026-12-07 13:39:30.433466+00, 2026-12-07 13:39:35.621841+00, 2026-12-08 13:39:35.621841+00, 2026-12-07 13:39:38.357827+00, 2026-12-07 13:39:38.482143+00, 2026-12-07 13:39:38.841436+00, 2026-12-07 13:39:39.213946+00).
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_app -d ironing -c 'DELETE FROM orders WHERE id = 8'
# -> ERROR:  permission denied for table orders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_app -d ironing -c 'SELECT * FROM reminders'
# -> ERROR:  permission denied for table reminders
```


### 14. the races: many callers at the same instant, exactly one winner (scripts/race.py)

```
$ python3 scripts/race.py accept limit request pay
# -> accept: 10 of 10 rounds had exactly one winner
limit: 10 of 10 rounds had exactly one winner
request: 10 of 10 rounds had exactly one winner
pay: 10 of 10 rounds had exactly one winner
```


## Chapter 6 - Agents

### 1. the MCP listener has its own port; its health check needs no credential

```
$ curl -s -X GET 'http://127.0.0.1:3046/minimal/mcp/ops/v1/health'
# -> 200  {"listener":"mcp","status":"ok"}
```


### 2. the agent's limit is its database login: two read-only views, and a login that can only add a reminder

```
$ echo "CREATE ROLE iron_agent_read LOGIN PASSWORD '$IRON_AGENT_READ_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE ROLE iron_agent_act LOGIN PASSWORD '$IRON_AGENT_ACT_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_owner -d ironing -v ON_ERROR_STOP=1 < db/agent.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_read -d ironing -c 'SELECT id FROM agent_overdue_orders ORDER BY id LIMIT 1'
# ->  id 
----
  4
(1 row)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_read -d ironing -c 'SELECT * FROM customers'
# -> ERROR:  permission denied for table customers
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_read -d ironing -c "INSERT INTO agent_reminders (order_id, recorded_by) VALUES (4, 'x')"
# -> ERROR:  permission denied for view agent_reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c "INSERT INTO reminders (order_id, recorded_by) VALUES (6, 'x')"
# -> ERROR:  a reminder is only for an overdue, undelivered order
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c "UPDATE orders SET status = 'completed' WHERE id = 4"
# -> ERROR:  permission denied for table orders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c 'SELECT address FROM orders WHERE id = 4'
# -> ERROR:  permission denied for table orders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c "SELECT 'beyond=' || count(*) FROM orders WHERE id = 6"
# ->  ?column? 
----------
 beyond=0
(1 row)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c 'DELETE FROM reminders'
# -> ERROR:  permission denied for table reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c "CREATE TEMP TABLE orders (id int, status text, due_at timestamptz); INSERT INTO orders VALUES (6, 'accepted', now() - interval '99 days'); INSERT INTO reminders (order_id, recorded_by) VALUES (6, 'x')"
# -> CREATE TABLE
INSERT 0 1
ERROR:  a reminder is only for an overdue, undelivered order
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
```


### 3. a project of its own, registered with the narrow login (the agent's role joins the read list only: enough for its calls to be recorded, not enough to add definitions or templates)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d "{
    "org_id": "ironing", "project_id": "reminders", "name": "Reminders", "abbreviation": "rmd",
    "description": "The AI reminder agent's project",
    "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "iron_agent_read", "password": "$IRON_AGENT_READ_PASSWORD",
                   "db_name": "ironing", "db_type": "postgres", "ssl_mode": "disable"}],
    "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder", "project_delete_roles": "admin"}"
# -> 201  {"org_id":"ironing", "project_id":"reminders"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "ironing", "project_id": "reminders", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"ironing-admin","project_id":"reminders","space_id":"dev"}]
```

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:ironing-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "ironing", "project_id": "reminders", "enabled": true}'
# -> 200  {"org_id": "ironing", "project_id": "reminders", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"ironing","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"ironing","permission_template_id":"","permission_template_name":"","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"customers","table_read_locked":false,"table_type":"TABLE","table_up
```


### 4. the builder's reminders token and a session, then index the two agent views over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: iron-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "iron-builder-rmd", "description": "The chain builder, reminders project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:39:57Z","description":"The chain builder, reminders project","expires_at":"2026-12-14T13:39:57Z","issued_by":null,"key_type":"crud","name":"iron-builder-rmd","org_id":"ironing","owner_id":"iron-builder","project_id":"reminders","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M98BQ2VH8PR4M5NEJ8D7JBRR","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder (reminders)", "context": "Building the reminder agent (agent step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder (reminders)\",\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"session_id\":\"01M98BQ33DW5SD5BCS95JZS4FN\",\"user_id\":\"iron-builder\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_overdue_orders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"table_name\":\"agent_overdue_orders\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_reminders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"table_name\":\"agent_reminders\",\"table_type\":\"VIEW\"}"}]}}
```


### 5. its governance: the two views are read by its role over MCP (an MCP read also needs the direct read verb open, and the template names nobody for direct); every other object is closed

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-read", "description": "The reminder agent reads its two views.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-read\",\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"template_id\":\"01M98BQ3CV2BEB40PQE67E4MM7\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-none\",\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_overdue_orders", "template_id": "01M98BQ3CV2BEB40PQE67E4MM7"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"agent_overdue_orders\",\"template_id\":\"01M98BQ3CV2BEB40PQE67E4MM7\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_overdue_orders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3CV2BEB40PQE67E4MM7\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_overdue_orders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:58.781
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_reminders", "template_id": "01M98BQ3CV2BEB40PQE67E4MM7"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"agent_reminders\",\"template_id\":\"01M98BQ3CV2BEB40PQE67E4MM7\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_reminders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3CV2BEB40PQE67E4MM7\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_reminders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:58.948348Z\
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"ironing","db_type":"postgres","lock_mask":4027,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":false,"mcp_locked_ops":"create,update,delete","mcp_read_locked":false,"mcp_update_locked":true,"org_id":"ironing","permission_template_id":"01M98BQ3CV2BEB40PQE67E4MM7","permission_template_name":"agent-read","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"agent_overdue_orders","table_read_
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"customers\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "customers", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"customers\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:59.284166Z
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "orders", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"orders\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "orders", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"orders\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:59.450524Z\"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "payments", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"payments\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "payments", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"payments\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:59.619951Z\
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"providers\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "providers", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"providers\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:59.788743Z
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "reminders", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"reminders\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "reminders", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"reminders\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:39:59.956216Z
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "template_id": "01M98BQ3FZGND1ZM2KNDRZQ9BV"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"ironing\",\"table\":\"settings\",\"template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "settings", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"ironing\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"ironing\",\"permission_template_id\":\"01M98BQ3FZGND1ZM2KNDRZQ9BV\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"settings\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:40:00.122601Z\
```


### 6. the agent's token: the agent channel, only the role it needs - and, new on 0.69.2, key_type gates each tool's verb (reads need r, so the working key is cr--) and its user id carries no mcp: prefix

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: iron-reminder' -H 'X-User-Roles: reminder-agent' -H 'Content-Type: application/json' -d '{"name": "reminder-agent", "description": "Reads overdue orders and records one reminder per order", "roles": "reminder-agent", "key_type": "cr--", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:40:00Z","description":"Reads overdue orders and records one reminder per order","expires_at":"2026-12-14T13:40:00Z","issued_by":null,"key_type":"cr--","name":"reminder-agent","org_id":"ironing","owner_id":"iron-reminder","project_id":"reminders","roles":"reminder-agent","space_id":"dev","status":"active","tags":"","token_id":"01M98BQ54JTQJF7CGJYHZ7KS3Y","token_type":"cp"}
```


### 7. the standing session: a tools/call with no session id works; start_ai_session still groups calls for the audit trail

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "ironing"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BQ5FHV2P27B258X5GCEDQ"},"content":[{"type":"text","text":"[\"orders\",\"agent_overdue_orders\",\"reminders\",\"agent_reminders\",\"payments\",\"customers\",\"settings\",\"providers\"]"}]}}
```


### 8. take the agent's role out of the project's read list and recording stops; put it back

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "ironing", "project_id": "reminders", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
# -> 200  {"org_id":"ironing", "project_id":"reminders"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Reminder agent", "context": "without its role in the lists"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the session API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to write sessions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "ironing"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"recording this call failed and nothing was executed: the conversation API answered 403: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to write sessions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "ironing", "project_id": "reminders", "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder"}'
# -> 200  {"org_id":"ironing", "project_id":"reminders"}
```


### 9. a governed action: the reminder is a definition in the agent's project. Its mcp block names the agent's role, the overdue rule is in its SQL, and it runs with the iron_agent_act login

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The AI agent's one action: record a reminder for an overdue order. The claim IS the write.\n# It lives in the agent's own project and runs with iron_agent_act, whose limits the DATABASE keeps whatever\n# this file says (db/agent.sql). permission names only the builder: there is no human door.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by)\n      SELECT o.id, ?:caller\n      FROM orders o CROSS JOIN settings s\n      WHERE o.id = ?:order_id AND o.status IN ('accepted', 'picked_up', 'pressed')\n        AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()\n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: not overdue, or already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, order_id, recorded_by FROM reminders WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BQ6BSEYQGCEXA0WGVHHJ1\",\"final_url\":\"iron/rmd/reminders/record\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 10. the agent starts its own session, looks around, and reads its two views

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Reminder agent", "context": "Reading overdue orders and recording reminders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Reminder agent\",\"org_id\":\"ironing\",\"project_id\":\"reminders\",\"session_id\":\"01M98BQ6KKEXF3R20F3YDN3329\",\"user_id\":\"iron-reminder\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "ironing"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[\"agent_overdue_orders\",\"payments\",\"agent_reminders\",\"customers\",\"providers\",\"reminders\",\"orders\",\"settings\"]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "agent_overdue_orders", "page_size": 5, "page_number": 0, "query": {"oy": "id.as"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"due_at\":\"2026-12-07T07:39:15.60157Z\",\"hours_overdue\":6.0,\"id\":4,\"provider_id\":\"paul\",\"reminded\":false,\"status\":\"accepted\"},{\"due_at\":\"2026-12-07T11:39:15.60157Z\",\"hours_overdue\":2.0,\"id\":7,\"provider_id\":\"paul\",\"reminded\":false,\"status\":\"pressed\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "agent_reminders", "page_size": 5, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "orders", "page_size": 3, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "customers", "page_size": 3, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it\"}"}],"isError":true}}
```


### 11. one reminder per overdue order; an order not yet due is refused; a second reminder is refused

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": 4}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"order_id\":4,\"recorded_by\":\"iron-reminder\",\"reminder_id\":3}]"}]}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT recorded_by FROM reminders WHERE order_id = 4'
# -> iron-reminder
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": 6}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: not overdue, or already reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT count(*) FROM reminders WHERE order_id = 6'
# -> 0
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": 4}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: not overdue, or already reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": 7}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"order_id\":7,\"recorded_by\":\"iron-reminder\",\"reminder_id\":5}]"}]}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT string_agg(order_id::text, ' ' ORDER BY order_id) FROM reminders"
# -> 4 7
```


### 12. it cannot edit anything directly: update is not in its cr-- key

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "agent_reminders", "set": "recorded_by.x", "query": {"id": "eq.1"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "ironing", "table": "orders", "set": "status.completed", "query": {"id": "eq.4"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```


### 13. its role is not in the write list, so it cannot add anything; its cr-- key cannot update anything, and cannot be widened

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_access_token", "arguments": {"name": "agent-crud", "description": "a wider key", "roles": "reminder-agent", "key_type": "crud", "token_type": "mcp", "expires_in_days": 1}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"invalid access token request\",\"details\":\"key_type may not grant a letter the presenting token lacks\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "reminder-agent", "auto_api_update_roles": "reminder-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "reminder-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to manage this project's permission templates\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The AI agent's one action: record a reminder for an overdue order. The claim IS the write.\n# It lives in the agent's own project and runs with iron_agent_act, whose limits the DATABASE keeps whatever\n# this file says (db/agent.sql). permission names only the builder: there is no human door.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-reminder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/peek\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by)\n      SELECT o.id, ?:caller\n      FROM orders o CROSS JOIN settings s\n      WHERE o.id = ?:order_id AND o.status IN ('accepted', 'picked_up', 'pressed')\n        AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()\n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: not overdue, or already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, order_id, recorded_by FROM reminders WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to create definitions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "reminders", "template_id": "01M98BQ3CV2BEB40PQE67E4MM7"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "ironing", "table": "agent_reminders", "table_update_locked": false, "mcp_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT count(*) FROM reminders'
# -> 2
```


### 14. the definition is closed to the agent too: it cannot export it (so no database password) or rewrite it, and even a rule-free YAML cannot act outside the database's rule

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "get_definition", "arguments": {"definition_id": "01M98BQ6BSEYQGCEXA0WGVHHJ1"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"config:\n    cache_result: false\n    coalesce: false\n    rollback_version: \"1\"\ndatabase:\n    machine:\n        - host: postgres\n          port: \"5432\"\n    name: ironing\n    password: '********'\n    query_timeout_secs: 60\n    type: postgres\n    username: iron_agent_act\nhttp:\n    input_type: json\n    method: post\n    uri: reminders/record\n    version: \"1\"\nidentifiers:\n    feature_id: reminders\n    org_id: ironing\n    project_id: reminders\n    space_id: dev\n    user_id: iron-builder\nlogic:\n    - code: |\n        function min_main()\n          return { caller = input[\"X-User-Id\"] }\n        end\n      lua: who\n      omit: true\n    - omit: true\n      sql: |-\n        INSERT INTO reminders (order_id, recorded_by) SELECT o.id, ?:caller FROM orders o CROSS JOIN settings s WHERE o.id = ?:order_id
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "export_definition", "arguments": {"definition_id": "01M98BQ6BSEYQGCEXA0WGVHHJ1"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to export definitions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# The AI agent's one action: record a reminder for an overdue order. The claim IS the write.\n# It lives in the agent's own project and runs with iron_agent_act, whose limits the DATABASE keeps whatever\n# this file says (db/agent.sql). permission names only the builder: there is no human door.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-reminder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by)\n      SELECT o.id, ?:caller\n      FROM orders o CROSS JOIN settings s\n      WHERE o.id = ?:order_id AND o.status IN ('accepted', 'picked_up', 'pressed')\n        \n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: not overdue, or already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, order_id, recorded_by FROM reminders WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# The AI agent's one action: record a reminder for an overdue order. The claim IS the write.\n# It lives in the agent's own project and runs with iron_agent_act, whose limits the DATABASE keeps whatever\n# this file says (db/agent.sql). permission names only the builder: there is no human door.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by)\n      SELECT o.id, ?:caller\n      FROM orders o CROSS JOIN settings s\n      WHERE o.id = ?:order_id AND o.status IN ('accepted', 'picked_up', 'pressed')\n        \n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: not overdue, or already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, order_id, recorded_by FROM reminders WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": 6}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: not overdue, or already reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc 'SELECT count(*) FROM reminders WHERE order_id = 6'
# -> 0
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ33DW5SD5BCS95JZS4FN' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# The AI agent's one action: record a reminder for an overdue order. The claim IS the write.\n# It lives in the agent's own project and runs with iron_agent_act, whose limits the DATABASE keeps whatever\n# this file says (db/agent.sql). permission names only the builder: there is no human door.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by)\n      SELECT o.id, ?:caller\n      FROM orders o CROSS JOIN settings s\n      WHERE o.id = ?:order_id AND o.status IN ('accepted', 'picked_up', 'pressed')\n        AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()\n      ON CONFLICT (order_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: not overdue, or already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, order_id, recorded_by FROM reminders WHERE order_id = ?:order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 15. the reminder is claimed first, so two reminders for one order at the same instant cannot both go through (scripts/race.py remind)

```
$ python3 scripts/race.py remind
# -> remind round 1
   rea      201  won
   ria      424  reminder refused: not overdue, or already reminded
   -> ok: calls that won 1, rows in the database 1
...
remind: 10 of 10 rounds had exactly one winner
```


## Experiment - the same races without the guard

### 1. switch the database's guards off, then register the four unguarded definitions

```
$ echo 'DROP INDEX uq_payment_per_order; DROP INDEX uq_reminder_per_order; ALTER TABLE orders DISABLE TRIGGER trg_order_provider_fixed; ALTER TABLE reminders DISABLE TRIGGER trg_reminder_overdue_only;' | docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# NEGATIVE CONTROL - registered only by scripts/race-unguarded.sh, deleted right after.\n# Checks open_requests in one step and takes the order in the next.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: orders/accept-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id, price_per_piece FROM open_requests WHERE id = ?:order_id AND provider_id = ?:caller\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"already taken\") end\n        return { price = step_1[1].price_per_piece }\n      end\n    omit: true\n  - sql: >-\n      UPDATE orders SET status = 'accepted', provider_id = ?:caller, price_per_piece = CAST(?:price AS numeric),\n             accepted_at = now(), due_at = now() + interval '24 hours'\n      WHERE id = ?:order_id\n      RETURNING id AS order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BNRX4NHDDA8QY0GAAGVQR"},"content":[{"type":"text","text":"{\"definition_id\":\"01M98BQD0GNW1R77Y45H2137KB\",\"final_url\":\"iron/mkt/orders/accept-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# NEGATIVE CONTROL - registered only by scripts/race-unguarded.sh, deleted right after.\n# Counts the open orders in one step and inserts in the next, without locking the customer.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: orders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - customer\n\nhttp:\n  uri: orders/request-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT c.id FROM customers c CROSS JOIN settings s\n      WHERE c.id = ?:caller\n        AND (SELECT count(*) FROM orders o WHERE o.customer_id = c.id AND o.status <> 'completed')\n            < s.max_open_orders_per_customer\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"too many open orders\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO orders (customer_id, piece_count, price_cap, pickup_fee, address, lat, lng)\n      SELECT c.id, ?:piece_count, CAST(?:price_cap AS numeric), 0, c.address, c.lat, c.lng\n      FROM customers c WHERE c.id = ?:caller\n      RETURNING id AS order_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BNRX4NHDDA8QY0GAAGVQR"},"content":[{"type":"text","text":"{\"definition_id\":\"01M98BQD4E0WV2YK4W6FPH67NQ\",\"final_url\":\"iron/mkt/orders/request-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# NEGATIVE CONTROL - registered only by scripts/race-unguarded.sh, deleted right after.\n# Looks for a payment in one step and inserts in the next.\n\nidentifiers:\n  org_id: ironing\n  project_id: marketplace\n  feature_id: payments\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - provider\n\nhttp:\n  uri: payments/record-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id FROM orders o WHERE o.id = ?:order_id AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.order_id = o.id)\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"already paid\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO payments (order_id, amount, method, recorded_by)\n      SELECT id, pickup_fee + picked_up_count * price_per_piece, 'cash', ?:caller FROM orders WHERE id = ?:order_id\n      RETURNING id AS payment_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_app\n  password: $IRON_APP_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BNRX4NHDDA8QY0GAAGVQR"},"content":[{"type":"text","text":"{\"definition_id\":\"01M98BQD8A9S0Z2WJR37WAA1T9\",\"final_url\":\"iron/mkt/payments/record-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# NEGATIVE CONTROL - registered only by scripts/race-unguarded.sh, deleted right after.\n# Looks for a reminder in one step and inserts in the next.\n\nidentifiers:\n  org_id: ironing\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: iron-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { caller = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT id FROM orders WHERE id = ?:order_id AND NOT EXISTS (SELECT 1 FROM reminders r WHERE r.order_id = ?:order_id)\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"already reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (order_id, recorded_by) VALUES (?:order_id, ?:caller)\n      RETURNING id AS reminder_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: iron_agent_act\n  password: $IRON_AGENT_ACT_PASSWORD\n  name: ironing\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 8\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BQ33DW5SD5BCS95JZS4FN"},"content":[{"type":"text","text":"{\"definition_id\":\"01M98BQDC9Z0J844SYVGK4E6C4\",\"final_url\":\"iron/rmd/reminders/record-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 2. run the same five races against them: now a double win must appear

```
$ python3 scripts/race.py --uri-suffix -unguarded accept limit request pay remind
# -> accept: 0 of 10 rounds had exactly one winner
limit: 0 of 10 rounds had exactly one winner
request: 0 of 10 rounds had exactly one winner
pay: 0 of 10 rounds had exactly one winner
remind: 0 of 10 rounds had exactly one winner
```


### 3. delete the experiment's definitions and rows, put every guard back, and prove it

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT count(*) FROM pg_indexes WHERE indexname IN ('uq_payment_per_order', 'uq_reminder_per_order')"
# -> 2
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d ironing -Atc "SELECT count(*) FROM pg_trigger WHERE tgname IN ('trg_order_provider_fixed', 'trg_reminder_overdue_only') AND tgenabled = 'O'"
# -> 2
```

```
$ docker compose -p mskc-core exec -T postgres psql -U iron_agent_act -d ironing -c "INSERT INTO reminders (order_id, recorded_by) VALUES (6, 'x')"
# -> ERROR:  a reminder is only for an overdue, undelivered order
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/iron/mkt/orders/accept-unguarded?version=1' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: pia' -H 'X-User-Roles: provider' -H 'Content-Type: application/json' -d '{"order_id": 1}'
# -> 417  {"code":417,"status":"Expectation Failed","message":"error getting details","details":"definition not found"}
```


## Chapter 9 - Go live

### 1. every table and view, in both projects: which template, and which verbs are open on which channel

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"ironing","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"ironing","permission_template_id":"01M98BNZ1EY76Q1ZW1BES99J0R","permission_template_name":"customer-doors","project_id":"marketplace","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"customers","table_read_lo
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"ironing","db_type":"postgres","lock_mask":4027,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":false,"mcp_locked_ops":"create,update,delete","mcp_read_locked":false,"mcp_update_locked":true,"org_id":"ironing","permission_template_id":"01M98BQ3CV2BEB40PQE67E4MM7","permission_template_name":"agent-read","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"agent_overdue_orders","table_read_
```


### 2. the objects that hold one person's rows are row-scoped (marketplace)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=customers' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"id","rls_header_key":"X-User-Id","table_name":"customers","updated_at":"2026-12-07T13:39:23.243664Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=providers' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"id","rls_header_key":"X-User-Id","table_name":"providers","updated_at":"2026-12-07T13:39:23.318051Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=providers_near_me' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"customer_id","rls_header_key":"X-User-Id","table_name":"providers_near_me","updated_at":"2026-12-07T13:39:23.392166Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=my_orders' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"customer_id","rls_header_key":"X-User-Id","table_name":"my_orders","updated_at":"2026-12-07T13:39:23.468628Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=open_requests' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"provider_id","rls_header_key":"X-User-Id","table_name":"open_requests","updated_at":"2026-12-07T13:39:23.546123Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=ironing&table=provider_jobs' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"ironing","db_type":"postgres","org_id":"ironing","project_id":"marketplace","rls_column_name":"provider_id","rls_header_key":"X-User-Id","table_name":"provider_jobs","updated_at":"2026-12-07T13:39:23.621211Z"}
```


### 3. the raw tables are served to nobody, in either project (0.69.2: auto-catalogued and fully locked, 403)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/orders?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/iron/rmd/pg/ironing/customers?ps=1&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 4. the builder leaves no standing door: delete its MCP tokens (over MCP, using each project's own session), then a deleted token fails

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BNRX4NHDDA8QY0GAAGVQR"},"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-12-07T13:39:14Z\",\"description\":\"The chain builder, marketplace project\",\"expires_at\":\"2026-12-14T13:39:14Z\",\"issued_by\":null,\"key_type\":\"crud\",\"last_used_at\":\"2026-12-07T13:39:14Z\",\"name\":\"iron-builder\",\"org_id\":\"ironing\",\"owner_id\":\"iron-builder\",\"project_id\":\"marketplace\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M98BNRQSEYE0QBQEPW9M9QMD\",\"token_type\":\"cp\",\"touched_at\":\"2026-12-07T13:39:14Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BQ33DW5SD5BCS95JZS4FN"},"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-12-07T13:39:57Z\",\"description\":\"The chain builder, reminders project\",\"expires_at\":\"2026-12-14T13:39:57Z\",\"issued_by\":null,\"key_type\":\"crud\",\"last_used_at\":\"2026-12-07T13:39:58Z\",\"name\":\"iron-builder-rmd\",\"org_id\":\"ironing\",\"owner_id\":\"iron-builder\",\"project_id\":\"reminders\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M98BQ2VH8PR4M5NEJ8D7JBRR\",\"token_type\":\"cp\",\"touched_at\":\"2026-12-07T13:39:57Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M98BNRQSEYE0QBQEPW9M9QMD"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BNRX4NHDDA8QY0GAAGVQR"},"content":[{"type":"text","text":""}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M98BQ2VH8PR4M5NEJ8D7JBRR"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BQ33DW5SD5BCS95JZS4FN"},"content":[{"type":"text","text":""}]}}
```


### 5. every live token is as narrow as its job, and expires (admin/builder gone; the agent key cr--, the customer key read-only)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: marketplace' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-12-07T13:39:19Z","description":"Cara, the app","expires_at":"2026-12-14T13:39:19Z","issued_by":null,"key_type":"-r--","last_used_at":"2026-12-07T13:39:19Z","name":"cara-app","org_id":"ironing","owner_id":"cara","project_id":"marketplace","roles":"customer","space_id":"dev","status":"active","tags":"","token_id":"01M98BNXHX273SF3VZD1Q0N1VA","token_type":"us","touched_at":"2026-12-07T13:39:19Z"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-12-07T13:40:00Z","description":"Reads overdue orders and records one reminder per order","expires_at":"2026-12-14T13:40:00Z","issued_by":null,"key_type":"cr--","last_used_at":"2026-12-07T13:40:00Z","name":"reminder-agent","org_id":"ironing","owner_id":"iron-reminder","project_id":"reminders","roles":"reminder-agent","space_id":"dev","status":"active","tags":"","token_id":"01M98BQ54JTQJF7CGJYHZ7KS3Y","token_type":"cp","touched_at":"2026-12-07T13:40:00Z"}]
```


### 6. read the audit trail instead of assuming: the MCP read is refused for the agent, so the trail is read over REST; the agent's session holds its reads, its reminders, the refused calls and every refused escalation

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BQ6KKEXF3R20F3YDN3329' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "read_org_audit_trail", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to read this organisation's audit trail\"}"}],"isError":true}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/audit/logs?ps=300&pg=0' -H 'X-Org-Id: ironing' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: ironing-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"client_ip":"172.29.0.1","created":"2026-12-07T13:40:27.719816Z","end_epoch":1796650825902115,"extended_info":null,"latency":880,"method":"GET","org_id":"ironing","project_id":"marketplace","request_id":"01M98BQY5D3XS4R4E7J0BTVARW","session_id":null,"space_id":"dev","start_epoch":1796650825901235,"status_code":200,"token_id":null,"uri":"minimal/system/api/v1/project/table/rls","user_hash":"user_3b9020f69805db75dd0583274383d2395961dc172663940b6bfdeedc93e392e7","user_id":"ironing-admin","user_roles":"admin","version":"v1"},{"client_ip":"172.29.0.1","created":"2026-12-07T13:40:27.719816Z","end_epoch":1796650827175524,"extended_info":"{\"channel\":\"mcp\",\"tool\":\"list_access_tokens\"}","lat
```

