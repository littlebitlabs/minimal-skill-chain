# Transcript: every command, in the order the steps run it

Written by `scripts/run-all.sh` on 2026-12-07. Each block is a command you can paste into a terminal, then
the answer (`# ->` the HTTP status and the start of the body). The server key, the database passwords and
the tokens are masked (`$SERVER_KEY`, `$..._PASSWORD`, `$..._TOKEN`, `$TOKEN`); the host ports are the
documented ones (3045, 3046 - this run really used 15045, 15046).

Checked on Minimal 0.69.2, Relay 0.2.4 and minimal-setup 0.3.0. How the instance was created:
`commands.md`.

## Chapter 2 - Model

### 0. this run's start, and a fresh coverage table (the MCP-first record)


### 1. one database of your own, and three logins: the owner, the API's (reads only what is served), the app's definitions

```
$ echo "CREATE ROLE lib_owner LOGIN PASSWORD '$LIB_OWNER_PASSWORD'; CREATE ROLE lib_api LOGIN PASSWORD '$LIB_API_PASSWORD'; CREATE ROLE lib_app LOGIN PASSWORD '$LIB_APP_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo 'CREATE DATABASE library OWNER lib_owner;' | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```


### 2. the organization (needs the server key: there is no MCP tool for it)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/org' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "library", "name": "Library Lending", "abbreviation": "lib",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
# -> 201  {"org_id": "library", "note":"please keep this ID saved"}
```


### 3. the project registers the database with lib_api, while the database is still empty; then the space

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{
  "org_id": "library", "project_id": "lending", "name": "Lending", "abbreviation": "lend",
  "description": "Library lending",
  "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "lib_api", "password": "$LIB_API_PASSWORD",
                 "db_name": "library", "db_type": "postgres", "ssl_mode": "disable"}],
  "project_read_roles": "admin,builder", "project_write_roles": "admin,builder", "project_delete_roles": "admin"}'
# -> 201  {"org_id":"library", "project_id":"lending"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "library", "project_id": "lending", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"library-admin","project_id":"lending","space_id":"dev"}]
```


### 4. MCP on for the space (server key), the builder's token, a session, and the tool list

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:library-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "library", "project_id": "lending", "enabled": true}'
# -> 200  {"org_id": "library", "project_id": "lending", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mcp:lib-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "lib-builder", "description": "The chain builder, lending project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:35:37Z","description":"The chain builder, lending project","expires_at":"2026-12-14T13:35:37Z","issued_by":null,"key_type":"crud","name":"lib-builder","org_id":"library","owner_id":"mcp:lib-builder","project_id":"lending","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M98BF4QK9J7DXJS4Y9XYATX7","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder", "context": "Building the library-lending backend (model step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder\",\"org_id\":\"library\",\"project_id\":\"lending\",\"session_id\":\"01M98BF4WNF1BZ2YFHS4G165MK\",\"user_id\":\"mcp:lib-builder\"}"}]}}
```

```
$ curl -s -X POST $MCP_URL -H 'LB-Access-Token: $TOKEN' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
# -> the tool list (names and schemas in .state/mcp_tools.json)
```


### 5. the schema, the sample rows and the grants, in plain SQL, as the owner

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/schema.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/seed.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/roles.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc "SELECT (SELECT count(*) FROM books) || ' books, ' || (SELECT count(*) FROM copies) || ' copies, ' || (SELECT count(*) FROM loans) || ' loans, ' || (SELECT count(*) FROM reminders) || ' reminders'"
# -> 3 books, 5 copies, 3 loans, 0 reminders
```


### 6. tell Minimal about exactly what is served: index books, per object, over MCP (never the project-level index: hidden stays unknown)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "books"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"lending\",\"table_name\":\"books\",\"table_type\":\"TABLE\"}"}]}}
```


### 7. the first table serves

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=1&pg=0&oy=id.as' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"author":"Ursula K. Le Guin","id":1,"isbn":"978-0441478125","title":"The Left Hand of Darkness"}]
```


### 8. what is not opened is not served: the people, copy, loan and reminder tables answer 403, fully locked

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/members?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/librarians?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/branches?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/copies?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/loans?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/reminders?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/no_such_table?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 412  {"code":412,"status":"Precondition Failed","message":"unable to get table info","details":"no table, view, or materialized view named \"no_such_table\" found in schema \"library\""}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"library","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"library","permission_template_id":"","permission_template_name":"","project_id":"lending","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"books","table_read_locked":false,"table_type":"TABLE","table_update_l
```


### 9. change the schema later: add a column, the old shape answers 417 until that one table is re-indexed

```
$ echo 'ALTER TABLE books ADD COLUMN IF NOT EXISTS subtitle text' | docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=1&pg=0&fc=id,subtitle' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 417  {"code":417,"status":"Expectation Failed","message":"unable to perform select","details":"a valid SQL statement could not be formed reason: unknown column \"subtitle\""}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "books"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"refreshed\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"lending\",\"table_name\":\"books\",\"table_type\":\"TABLE\"}"}]}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=1&pg=0&fc=id,subtitle&oy=id.as' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"subtitle":null}]
```


## Chapter 3 - Serve

### 1. read the catalogue as the builder: the five headers say who is calling

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=3&pg=0&oy=id.as' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"author":"Ursula K. Le Guin","id":1,"isbn":"978-0441478125","subtitle":null,"title":"The Left Hand of Darkness"},{"author":"Italo Calvino","id":2,"isbn":"978-0156453806","subtitle":null,"title":"Invisible Cities"},{"author":"Ursula K. Le Guin","id":3,"isbn":"978-0061054884","subtitle":null,"title":"The Dispossessed"}]
```


### 2. paging is mandatory: two to a page, the page past the data is empty, no paging is refused

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=1&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=2&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 406  {"code":406,"status":"Not Acceptable","message":"GET request must use PAGINATION ","details":"pagination is done with 'ps' (page size) and 'pg' (page number) keywords e.g. ps=10\u0026pg=1 (will get 10 rows for second page); page number starts with zero"}
```


### 3. choose columns, order and filter: fc, oy, and author=eq.Ursula K. Le Guin

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=5&pg=0&fc=id,title&oy=id.ds&author=eq.Ursula%20K.%20Le%20Guin' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":3,"title":"The Dispossessed"},{"id":1,"title":"The Left Hand of Darkness"}]
```


### 4. the same rows in four formats

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=0&oy=id.as&fc=id,title&format=csv' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  id,title
1,The Left Hand of Darkness
2,Invisible Cities
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=0&oy=id.as&fc=id,title&format=json' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"id":1,"title":"The Left Hand of Darkness"},{"id":2,"title":"Invisible Cities"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=0&oy=id.as&fc=id,title&format=xml' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  <?xml version="1.0" encoding="UTF-8"?><rows><row><id>1</id><title>The Left Hand of Darkness</title></row><row><id>2</id><title>Invisible Cities</title></row></rows>
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=2&pg=0&oy=id.as&fc=id,title&format=yaml' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  - id: 1
  title: The Left Hand of Darkness
- id: 2
  title: Invisible Cities
```


### 5. a write is refused on a fresh table: only the direct read is open

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json' -d '[{"id": null, "title": "Pop-up Pamphlet", "author": "Nobody", "isbn": "000-0000000000"}]'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for create for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 6. a single token instead of the five headers (read-only; minted by its owner, so the audience's own REST call)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"name": "mia-app", "description": "Mia, library app", "roles": "member", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:35:42Z","description":"Mia, library app","expires_at":"2026-12-14T13:35:42Z","issued_by":null,"key_type":"-r--","name":"mia-app","org_id":"library","owner_id":"mia","project_id":"lending","roles":"member","space_id":"dev","status":"active","tags":"","token_id":"01M98BF9DTBQ2H7ZFVFZR5HQJX","token_type":"us"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=3&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN'
# -> 200  [{"id":1},{"id":2},{"id":3}]
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books' -H 'LB-Access-Token: $TOKEN' -H 'Content-Type: application/json' -d '[{"id": null, "title": "x", "author": "y", "isbn": "1"}]'
# -> 401  {"code":401,"data":"this token's key_type does not permit this HTTP method","message":"access token is not valid for this request"}
```


## Chapter 4 - Govern

### 1. before any rule: a served object with no template is open to any role's direct read

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2},{"id":3}]
```


### 2. each audience gets its door: the three views, indexed one by one over MCP

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/views.sql
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"lending\",\"table_name\":\"my_loans\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "branch_loans"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"lending\",\"table_name\":\"branch_loans\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "available_copies"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"lending\",\"table_name\":\"available_copies\",\"table_type\":\"VIEW\"}"}]}}
```


### 3. the role gate: one template per audience (an empty list means nobody), assigned over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "member-doors", "description": "A member reads their own loans.", "auto_api_create_roles": "", "auto_api_read_roles": "member", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"member-doors\",\"org_id\":\"library\",\"project_id\":\"lending\",\"template_id\":\"01M98BFAPCMQV2Y78M0ACR0M34\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "librarian-doors", "description": "A librarian reads the loans of their own branch.", "auto_api_create_roles": "", "auto_api_read_roles": "librarian", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"librarian-doors\",\"org_id\":\"library\",\"project_id\":\"lending\",\"template_id\":\"01M98BFAS926Z0MEMXBQGCJWGP\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "catalog-public", "description": "Everyone signed in reads the catalogue and the open shelves.", "auto_api_create_roles": "", "auto_api_read_roles": "member,librarian", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"catalog-public\",\"org_id\":\"library\",\"project_id\":\"lending\",\"template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"none\",\"org_id\":\"library\",\"project_id\":\"lending\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans", "template_id": "01M98BFAPCMQV2Y78M0ACR0M34"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"my_loans\",\"template_id\":\"01M98BFAPCMQV2Y78M0ACR0M34\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "branch_loans", "template_id": "01M98BFAS926Z0MEMXBQGCJWGP"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"branch_loans\",\"template_id\":\"01M98BFAS926Z0MEMXBQGCJWGP\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "template_id": "01M98BFAW3NMVWY6NQK5ZR2X8K"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"books\",\"template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "available_copies", "template_id": "01M98BFAW3NMVWY6NQK5ZR2X8K"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"available_copies\",\"template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "members", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"members\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "branches", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"branches\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "copies", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"copies\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "librarians", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"librarians\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "loans", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"loans\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "reminders", "template_id": "01M98BFAYZ2XGC7H30B4DDMGKS"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"lending\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"reminders\",\"template_id\":\"01M98BFAYZ2XGC7H30B4DDMGKS\"}"}]}}
```


### 4. table governance: exactly one verb open (the direct read) on every served object, on every channel else nothing

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"books\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:35:44.99809Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAPCMQV2Y78M0ACR0M34\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"my_loans\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:35:45.074192Z\"}"}]}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "branch_loans", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAS926Z0MEMXBQGCJWGP\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"branch_loans\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:35:45.148722Z\"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "available_copies", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"available_copies\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:35:45.219857
```


### 5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans", "rls_column_name": "loans.member_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"\\\"loans.member_id\\\" cannot be used as a scope column: a scope column must be letters, digits and underscores and must not begin with a digit\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans", "rls_column_name": "member_id", "rls_header_key": "X-Org-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"X-Org-Id already has a meaning on every request and cannot carry a row scope; X-User-Id, or a header of your own, can\"}"}],"isError":true}}
```


### 6. the real rules: one column of one object, bound to X-User-Id, over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "library", "table": "my_loans", "rls_column_name": "member_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"org_id\":\"library\",\"project_id\":\"lending\",\"rls_column_name\":\"member_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"my_loans\",\"updated_at\":\"2026-12-07T13:35:45.598165Z\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_rls", "arguments": {"db_type": "postgres", "schema": "library", "table": "branch_loans", "rls_column_name": "librarian_id", "rls_header_key": "X-User-Id"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"org_id\":\"library\",\"project_id\":\"lending\",\"rls_column_name\":\"librarian_id\",\"rls_header_key\":\"X-User-Id\",\"table_name\":\"branch_loans\",\"updated_at\":\"2026-12-07T13:35:45.676388Z\"}"}]}}
```


### 7. the same request returns different rows for different callers: every audience's ids, exactly

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: max' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mo' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  []
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/branch_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":3}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/branch_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: liam' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/available_copies?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2},{"id":5}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/available_copies?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json'
# -> 200  [{"id":1},{"id":2},{"id":5}]
```


### 8. every door checks the role first: nobody uses another audience's door

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/branch_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [member]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [librarian]"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/loans?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 9. a raw header is whatever the caller says; a token decides the value

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: max' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 200  [{"id":2}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/my_loans?ps=10&pg=0&oy=id.as&fc=id' -H 'LB-Access-Token: $TOKEN' -H 'X-User-Id: max'
# -> 200  [{"id":1},{"id":3}]
```


### 10. a verb open with no role listed is still refused: the template names nobody for the update

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "table_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4089,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,delete\",\"table_name\":\"books\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":false,\"updated_at\":\"2026-12-07T13:35:47.685352Z\"}"}]}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/books?set=author.Nobody&id=eq.3' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions for this operation on this table, got [member]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "table_update_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4091,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFAW3NMVWY6NQK5ZR2X8K\",\"project_id\":\"lending\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"books\",\"table_read_locked\":false,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:35:47.895957Z\"}"}]}}
```


## Chapter 5 - Logic

### 1. guards in the database: CHECK constraints beside the two unique indexes the schema already carries

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/guards.sql
# -> (no output)
```


### 2. register the definitions over MCP (the body is the YAML document itself)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"logic\" - borrow a copy, all or nothing. One call, four steps, one transaction:\n#   claim the copy only if it is still available, then write the loan with a computed due date.\n# If any step fails, everything the earlier steps wrote is rolled back. The member is the caller\n# (input[\"X-User-Id\"]), and the due date is computed: the body can claim neither.\n# Two members borrowing the same copy at the same instant: the second claim waits for the first to commit,\n# finds the copy no longer available, matches no row, and the check step stops the call. Exactly one wins\n# (scripts/race.py borrow). The database holds the same line on its own: loans has a unique index per copy\n# while a loan is open (uq_open_loan_per_copy).\n# coalesce stays false: it would collapse identical concurrent calls into one.\n# Registered by scripts/05-logic.sh, which fills in $LIB_APP_PASSWORD (it is never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: lending\n  feature_id: loans\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - member\n\nhttp:\n  uri: loans/borrow\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { member_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE copies SET status = 'out'\n      WHERE id = ?:copy_id AND status = 'available'\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"copy is not available\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO loans (copy_id, member_id, due_date, status)\n      VALUES (?:copy_id, ?:member_id, now() + interval '14 days', 'out')\n      RETURNING id AS loan_id, copy_id, member_id, due_date::date AS due\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_app\n  password: $LIB_APP_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BFF67C8PK9QM2593K0QDV\",\"final_url\":\"lib/lend/loans/borrow\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BF4WNF1BZ2YFHS4G165MK' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"logic\" - record a return. The claim comes first (an open loan becomes returned), then the\n# branch assignment is read, and the check stops the call if the copy is not of the caller's branch -\n# WHICH ROLLS THE CLAIM BACK: the loan is open again, nothing happened. The branch is found through the\n# librarians membership table and the caller's identity, never the body.\n# Registered by scripts/05-logic.sh, which fills in $LIB_APP_PASSWORD (it is never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: lending\n  feature_id: loans\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - librarian\n\nhttp:\n  uri: loans/return\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { librarian_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      UPDATE loans SET status = 'returned', returned_at = now()\n      WHERE id = ?:loan_id AND status = 'out'\n      RETURNING copy_id\n    omit: true\n  - sql: >-\n      SELECT 1 AS assigned FROM librarians lb\n      JOIN copies c ON c.branch_id = lb.branch_id\n      JOIN loans l  ON l.copy_id = c.id\n      WHERE lb.id = ?:librarian_id AND l.id = ?:loan_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_2 == 0 then error(\"this loan is not in your branch\") end\n        if #step_1 == 0 then error(\"loan is not open\") end\n        return { copy_id = step_1[1].copy_id }\n      end\n    omit: true\n  - sql: >-\n      UPDATE copies SET status = 'available'\n      WHERE id = ?:copy_id\n      RETURNING id AS copy_id, ?:loan_id AS loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_app\n  password: $LIB_APP_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BFF925PX7FEEYTY5QBF8Y\",\"final_url\":\"lib/lend/loans/return\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 3. a member borrows a copy: the API exists now, with the rules you wrote

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/borrow?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mo' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"copy_id": 1}'
# -> 201  [{"copy_id":1,"due":"2026-12-21T00:00:00Z","loan_id":4,"member_id":"mo"}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc "SELECT member_id || ' ' || status FROM loans WHERE copy_id = 1"
# -> mo out
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT status FROM copies WHERE id = 1'
# -> out
```


### 4. the caller cannot override who they are or when the loan is due

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/borrow?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"copy_id": 2, "member_id": "max", "due_date": "1999-01-01"}'
# -> 201  [{"copy_id":2,"due":"2026-12-21T00:00:00Z","loan_id":5,"member_id":"mia"}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT member_id FROM loans WHERE copy_id = 2'
# -> mia
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc "SELECT (due_date > now() + interval '13 days') FROM loans WHERE copy_id = 2"
# -> t
```


### 5. a copy already out, or a copy that does not exist: 424, and nothing is written

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/borrow?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: max' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"copy_id": 3}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: copy is not available\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/borrow?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: max' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"copy_id": 999}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: copy is not available\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT count(*) FROM loans'
# -> 5
```


### 6. the wrong role cannot call it

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/borrow?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json' -d '{"copy_id": 5}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [member], got [librarian]"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/return?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: mia' -H 'X-User-Roles: member' -H 'Content-Type: application/json' -d '{"loan_id": 1}'
# -> 403  {"code":403,"status":"Forbidden","message":"insufficient permissions: required [librarian], got [member]"}
```


### 7. all or nothing: the claim lands first, and a failing later check rolls it back

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/return?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: lena' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json' -d '{"loan_id": 2}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:2: this loan is not in your branch\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:2: in main chunk\n\t[G]: ?"}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT status FROM loans WHERE id = 2'
# -> out
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT status FROM copies WHERE id = 4'
# -> out
```


### 8. the desk at work: a valid return lands, a second return of the same loan is refused

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/return?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: liam' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json' -d '{"loan_id": 2}'
# -> 201  [{"copy_id":4,"loan_id":2}]
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT status FROM loans WHERE id = 2'
# -> returned
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT status FROM copies WHERE id = 4'
# -> available
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/api/rest/v1/lib/lend/loans/return?version=1' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: liam' -H 'X-User-Roles: librarian' -H 'Content-Type: application/json' -d '{"loan_id": 2}'
# -> 424  {"code":424,"status":"Failed Dependency","message":"could not execute URI","details":"lua step \"check\": run failed (runtime): check.lua:3: loan is not open\nstack traceback:\n\t[G]: in function 'error'\n\tcheck.lua:3: in main chunk\n\t[G]: ?"}
```


### 9. two members, one copy, the same instant: exactly one wins (scripts/race.py borrow: 10 rounds of two, then 3 of three)

```
$ python3 scripts/race.py borrow 10
# -> round 1, copy 6, 2 members
   mia  sent +0.00 ms  answered +5 ms  424  copy is not available
   max  sent +0.09 ms  answered +2 ms  201  loan 6
   -> ok: winners ['max'], copy out, loans for the copy 1 (member max)
round 2, copy 7, 2 members
...
13 of 13 rounds had exactly one winner (10 rounds of two members, 3 of three)
```


### 10. the login's limits are the database's: lib_app cannot read members, write a reminder, or delete

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_app -d library -c 'SELECT * FROM members'
# -> ERROR:  permission denied for table members
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_app -d library -c "INSERT INTO reminders (loan_id, recorded_by) VALUES (1, 'lib_app')"
# -> ERROR:  permission denied for table reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_app -d library -c 'DELETE FROM loans WHERE id = 1'
# -> ERROR:  permission denied for table loans
```


## Chapter 6 - Agents

### 1. the MCP listener has its own port; its health check needs no credential

```
$ curl -s -X GET 'http://127.0.0.1:3046/minimal/mcp/ops/v1/health'
# -> 200  {"listener":"mcp","status":"ok"}
```


### 2. an agent is a project writer, so its limit is its database login: two read-only views, and a reminder login the database limits (db/agent.sql)

```
$ echo "CREATE ROLE lib_agent_read LOGIN PASSWORD '$LIB_AGENT_READ_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE ROLE lib_agent_act LOGIN PASSWORD '$LIB_AGENT_ACT_PASSWORD';" | docker compose -p mskc-core exec -T postgres psql -U postgres -d postgres -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_owner -d library -v ON_ERROR_STOP=1 < db/agent.sql
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_read -d library -c 'SELECT id FROM agent_overdue_loans ORDER BY id LIMIT 1'
# ->  id 
----
  1
(1 row)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_read -d library -c 'SELECT * FROM members'
# -> ERROR:  permission denied for table members
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_read -d library -c "INSERT INTO agent_reminders (loan_id, recorded_by) VALUES (1, 'x')"
# -> ERROR:  permission denied for view agent_reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"
# -> ERROR:  a reminder is only for an overdue open loan
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "UPDATE reminders SET recorded_by = 'x' WHERE id = 1"
# -> ERROR:  permission denied for table reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "UPDATE loans SET status = 'returned' WHERE id = 1"
# -> ERROR:  permission denied for table loans
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c 'DELETE FROM reminders WHERE id = 1'
# -> ERROR:  permission denied for table reminders
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "CREATE TEMP TABLE loans (id int, status text, due_date timestamptz); INSERT INTO loans VALUES (2, 'out', now() - interval '99 days'); INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"
# -> ERROR:  a reminder is only for an overdue open loan
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
CREATE TABLE
INSERT 0 1
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "SELECT 'beyond=' || count(*) FROM loans WHERE NOT (status = 'out' AND due_date < now())"
# ->  ?column? 
----------
 beyond=0
(1 row)
```


### 3. a project of its own, registered with the narrow login (the agent's role joins the read list only: enough for its calls to be recorded, not enough to add definitions or templates)

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d "{
    "org_id": "library", "project_id": "reminders", "name": "Reminders", "abbreviation": "rmd",
    "description": "The AI reminder agent's project",
    "database": [{"host_details": [{"host": "postgres", "port": "5432"}], "username": "lib_agent_read", "password": "$LIB_AGENT_READ_PASSWORD",
                   "db_name": "library", "db_type": "postgres", "ssl_mode": "disable"}],
    "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder", "project_delete_roles": "admin"}"
# -> 201  {"org_id":"library", "project_id":"reminders"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '[{"space_id": "dev", "org_id": "library", "project_id": "reminders", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
# -> 201  [{"name":"Dev","owner_id":"library-admin","project_id":"reminders","space_id":"dev"}]
```

```
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' -H 'X-User-Id: sys:library-admin' -H 'X-User-Roles: admin' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'Content-Type: application/json' -d '{"space_id": "dev", "org_id": "library", "project_id": "reminders", "enabled": true}'
# -> 200  {"org_id": "library", "project_id": "reminders", "space_id": "dev", "mcp_enabled": true}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"library","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"library","permission_template_id":"","permission_template_name":"","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"books","table_read_locked":false,"table_type":"TABLE","table_update
```


### 4. the builder's reminders token and a session, then index the two agent views over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: mcp:lib-builder' -H 'X-User-Roles: builder' -H 'Content-Type: application/json' -d '{"name": "lib-builder-rmd", "description": "The chain builder, reminders project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:36:00Z","description":"The chain builder, reminders project","expires_at":"2026-12-14T13:36:00Z","issued_by":null,"key_type":"crud","name":"lib-builder-rmd","org_id":"library","owner_id":"mcp:lib-builder","project_id":"reminders","roles":"builder","space_id":"dev","status":"active","tags":"","token_id":"01M98BFV0D1S1BSKW5AJHM1Z3T","token_type":"cp"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder (reminders)", "context": "Building the reminder agent (agent step)"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder (reminders)\",\"org_id\":\"library\",\"project_id\":\"reminders\",\"session_id\":\"01M98BFV8MGNQBM6RKPMV11VZH\",\"user_id\":\"mcp:lib-builder\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_overdue_loans"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"reminders\",\"table_name\":\"agent_overdue_loans\",\"table_type\":\"VIEW\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "index_project_table", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_reminders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"engine_type\":\"\",\"indexed\":\"created\",\"lock_mask\":4091,\"org_id\":\"library\",\"project_id\":\"reminders\",\"table_name\":\"agent_reminders\",\"table_type\":\"VIEW\"}"}]}}
```


### 5. its governance: the two views are read by its role over MCP (an MCP read also needs the direct read verb open, and the template names nobody for direct); every other object is closed

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-read", "description": "The reminder agent reads its two views.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-read\",\"org_id\":\"library\",\"project_id\":\"reminders\",\"template_id\":\"01M98BFVJGZE55KZ7EZ8BSFN3K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"agent-none\",\"org_id\":\"library\",\"project_id\":\"reminders\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_overdue_loans", "template_id": "01M98BFVJGZE55KZ7EZ8BSFN3K"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"agent_overdue_loans\",\"template_id\":\"01M98BFVJGZE55KZ7EZ8BSFN3K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_overdue_loans", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVJGZE55KZ7EZ8BSFN3K\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_overdue_loans\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:01.4073
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_reminders", "template_id": "01M98BFVJGZE55KZ7EZ8BSFN3K"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"agent_reminders\",\"template_id\":\"01M98BFVJGZE55KZ7EZ8BSFN3K\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_reminders", "table_create_locked": true, "table_read_locked": false, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": false, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4027,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":false,\"mcp_locked_ops\":\"create,update,delete\",\"mcp_read_locked\":false,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVJGZE55KZ7EZ8BSFN3K\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":false,\"table_locked_ops\":\"create,update,delete\",\"table_name\":\"agent_reminders\",\"table_read_locked\":false,\"table_type\":\"VIEW\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:01.582332Z\
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"library","db_type":"postgres","lock_mask":4027,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":false,"mcp_locked_ops":"create,update,delete","mcp_read_locked":false,"mcp_update_locked":true,"org_id":"library","permission_template_id":"01M98BFVJGZE55KZ7EZ8BSFN3K","permission_template_name":"agent-read","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"agent_overdue_loans","table_read_l
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"books\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "books", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"books\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:01.969307Z\"}"
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "branches", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"branches\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "branches", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"branches\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:02.139859Z\
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "copies", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"copies\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "copies", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"copies\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:02.315674Z\"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "librarians", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"librarians\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "librarians", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"librarians\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:02.489424
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "loans", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"loans\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "loans", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"loans\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:02.66452Z\"}"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "members", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"members\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "members", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"members\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:02.845376Z\"
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "reminders", "template_id": "01M98BFVNRGMGF71DJGX94SEFA"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"org_id\":\"library\",\"project_id\":\"reminders\",\"db_type\":\"postgres\",\"schema\":\"library\",\"table\":\"reminders\",\"template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "reminders", "table_create_locked": true, "table_read_locked": true, "table_update_locked": true, "table_delete_locked": true, "mcp_create_locked": true, "mcp_read_locked": true, "mcp_update_locked": true, "mcp_delete_locked": true, "m2m_create_locked": true, "m2m_read_locked": true, "m2m_update_locked": true, "m2m_delete_locked": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"db_name\":\"library\",\"db_type\":\"postgres\",\"lock_mask\":4095,\"m2m_create_locked\":true,\"m2m_delete_locked\":true,\"m2m_fully_locked\":true,\"m2m_locked_ops\":\"create,read,update,delete\",\"m2m_read_locked\":true,\"m2m_update_locked\":true,\"mcp_create_locked\":true,\"mcp_delete_locked\":true,\"mcp_fully_locked\":true,\"mcp_locked_ops\":\"create,read,update,delete\",\"mcp_read_locked\":true,\"mcp_update_locked\":true,\"org_id\":\"library\",\"permission_template_id\":\"01M98BFVNRGMGF71DJGX94SEFA\",\"project_id\":\"reminders\",\"table_create_locked\":true,\"table_delete_locked\":true,\"table_fully_locked\":true,\"table_locked_ops\":\"create,read,update,delete\",\"table_name\":\"reminders\",\"table_read_locked\":true,\"table_type\":\"TABLE\",\"table_update_locked\":true,\"updated_at\":\"2026-12-07T13:36:03.019293Z
```


### 6. the agent's token: the agent channel, only the role it needs - and, new on 0.69.2, key_type gates each tool's verb (reads need r, so the working key is cr--) and its user id carries no mcp: prefix

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: lib-reminder' -H 'X-User-Roles: reminder-agent' -H 'Content-Type: application/json' -d '{"name": "reminder-agent", "description": "Reads overdue loans and records one reminder per loan", "roles": "reminder-agent", "key_type": "cr--", "token_type": "mcp", "expires_in_days": 7}'
# -> 201  {"access_token":"<token>","created_at":"2026-12-07T13:36:03Z","description":"Reads overdue loans and records one reminder per loan","expires_at":"2026-12-14T13:36:03Z","issued_by":null,"key_type":"cr--","name":"reminder-agent","org_id":"library","owner_id":"lib-reminder","project_id":"reminders","roles":"reminder-agent","space_id":"dev","status":"active","tags":"","token_id":"01M98BFXM3D8STSH978G99BYQR","token_type":"cp"}
```


### 7. the standing session (DIVERGENCE 0.69.2): a tools/call with no session id works; start_ai_session still groups calls for the audit trail

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "library"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"_meta":{"io.littlebit/session_id":"01M98BFY1A8REKK2SSQC0PESMH"},"content":[{"type":"text","text":"[\"agent_overdue_loans\",\"agent_reminders\",\"books\",\"branches\",\"copies\",\"librarians\",\"loans\",\"members\",\"reminders\"]"}]}}
```


### 8. take the agent's role out of the project's read list and recording stops; put it back

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "library", "project_id": "reminders", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
# -> 200  {"org_id":"library", "project_id":"reminders"}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Reminder agent", "context": "without its role in the lists"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the session API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to write sessions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "library"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"recording this call failed and nothing was executed: the conversation API answered 403: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to write sessions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X PUT 'http://127.0.0.1:3045/minimal/system/api/v1/project' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json' -d '{"org_id": "library", "project_id": "reminders", "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder"}'
# -> 200  {"org_id":"library", "project_id":"reminders"}
```


### 9. a governed action: the reminder is a definition in the agent's project. Its mcp block names the agent's role, the overdue rule is in its SQL, and it runs with the lib_agent_act login

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"agent\" - record one reminder for an overdue loan. The claim IS the write: ONE statement\n# inserts the reminder only if the loan is open and past due and no reminder exists yet (ON CONFLICT on the\n# unique index uq_reminder_per_loan DOES NOTHING), so two reminders for the same loan at the same instant\n# cannot both pass (scripts/race.py remind). If the claim matches nothing, the check step stops the call and\n# nothing is written. The recorder is the caller (input[\"X-User-Id\"]), never the body.\n# It lives in the AI reminder agent's own project (reminders) and runs with the login lib_agent_act, whose\n# limits the DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its\n# own project, so the overdue rule cannot rest on YAML alone.\n#\n# It has no human door: permission names only the builder role (the chain itself, and the race in\n# scripts/race.py, which calls it with raw headers). On the trusted side a role header is spoofable - the\n# same forgeable-header fact the govern chapter shows - so the permission is NOT what bounds the agent; the\n# lib_agent_act login's trigger and the unique index are. This chain runs Core-direct with no identity step;\n# in production the direct channel sits behind a gateway (Pitstop) that strips and sets the X-User-* headers\n# from a signed token.\n# Registered by scripts/06-agents.sh, which fills in $LIB_AGENT_ACT_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      SELECT l.id, ?:recorded_by FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out' AND l.due_date < now()\n      ON CONFLICT (loan_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, loan_id, recorded_by, recorded_at\n      FROM reminders WHERE loan_id = ?:loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BFYZ5GR6TCQVPTZN6TPA2\",\"final_url\":\"lib/rmd/reminders/record\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 10. the agent starts its own session, looks around, and reads its two views

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Reminder agent", "context": "Reading overdue loans and recording reminders"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Reminder agent\",\"org_id\":\"library\",\"project_id\":\"reminders\",\"session_id\":\"01M98BFZ6HWA5HXCD8EYW10N54\",\"user_id\":\"lib-reminder\"}"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "meta_list_tables", "arguments": {"type": "pg", "schema": "library"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[\"agent_overdue_loans\",\"agent_reminders\",\"books\",\"branches\",\"copies\",\"librarians\",\"loans\",\"members\",\"reminders\"]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "library", "table": "agent_overdue_loans", "page_size": 5, "page_number": 0, "query": {"oy": "id.as"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"copy_id\":3,\"days_overdue\":10,\"due_date\":\"2026-11-27T13:35:38.502022Z\",\"id\":1,\"member_id\":\"mia\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "library", "table": "agent_reminders", "page_size": 5, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_read_rows", "arguments": {"type": "pg", "schema": "library", "table": "loans", "page_size": 3, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it\"}"}],"isError":true}}
```


### 11. it records a reminder for an overdue loan through call_api; a loan that is not overdue is refused; the same loan a second time is refused

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "lib/rmd/reminders/record", "method": "post", "version": "1", "body": {"loan_id": 19}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"loan_id\":19,\"recorded_at\":\"2026-12-07T13:36:05.473622Z\",\"recorded_by\":\"lib-reminder\",\"reminder_id\":3}]"}]}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT recorded_by FROM reminders WHERE loan_id = 19'
# -> lib-reminder
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "lib/rmd/reminders/record", "method": "post", "version": "1", "body": {"loan_id": 20}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: the loan must be open, past due, and not yet reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT count(*) FROM reminders WHERE loan_id = 20'
# -> 0
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "lib/rmd/reminders/record", "method": "post", "version": "1", "body": {"loan_id": 19}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: the loan must be open, past due, and not yet reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT count(*) FROM reminders WHERE loan_id = 19'
# -> 1
```


### 12. it cannot edit loans or reminders directly, even over MCP (DIVERGENCE 0.69.2: the token gate answers first - update is not in its cr-- key, 401 - where 0.62.13 answered with the role gate, 403)

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "library", "table": "agent_reminders", "set": "recorded_by.x", "query": {"id": "eq.1"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "auto_update_rows", "arguments": {"type": "pg", "schema": "library", "table": "agent_overdue_loans", "set": "member_id.x", "query": {"id": "eq.1"}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```


### 13. its role is not in the write list, so it cannot add anything; its cr-- key cannot update anything, and cannot be widened

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_access_token", "arguments": {"name": "agent-crud", "description": "a wider key", "roles": "reminder-agent", "key_type": "crud", "token_type": "mcp", "expires_in_days": 1}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 400 Bad Request: {\"code\":400,\"status\":\"Bad Request\",\"message\":\"invalid access token request\",\"details\":\"key_type may not grant a letter the presenting token lacks\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_permission_template", "arguments": {"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "reminder-agent", "auto_api_update_roles": "reminder-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "reminder-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to manage this project's permission templates\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# Chain step \"agent\" - record one reminder for an overdue loan. The claim IS the write: ONE statement\n# inserts the reminder only if the loan is open and past due and no reminder exists yet (ON CONFLICT on the\n# unique index uq_reminder_per_loan DOES NOTHING), so two reminders for the same loan at the same instant\n# cannot both pass (scripts/race.py remind). If the claim matches nothing, the check step stops the call and\n# nothing is written. The recorder is the caller (input[\"X-User-Id\"]), never the body.\n# It lives in the AI reminder agent's own project (reminders) and runs with the login lib_agent_act, whose\n# limits the DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its\n# own project, so the overdue rule cannot rest on YAML alone.\n#\n# It has no human door: permission names only the builder role (the chain itself, and the race in\n# scripts/race.py, which calls it with raw headers). On the trusted side a role header is spoofable - the\n# same forgeable-header fact the govern chapter shows - so the permission is NOT what bounds the agent; the\n# lib_agent_act login's trigger and the unique index are. This chain runs Core-direct with no identity step;\n# in production the direct channel sits behind a gateway (Pitstop) that strips and sets the X-User-* headers\n# from a signed token.\n# Registered by scripts/06-agents.sh, which fills in $LIB_AGENT_ACT_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: lib-reminder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/peek\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      SELECT l.id, ?:recorded_by FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out' AND l.due_date < now()\n      ON CONFLICT (loan_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, loan_id, recorded_by, recorded_at\n      FROM reminders WHERE loan_id = ?:loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to create definitions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "assign_table_permission", "arguments": {"db_type": "postgres", "schema": "library", "table": "reminders", "template_id": "01M98BFVJGZE55KZ7EZ8BSFN3K"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "set_table_lock_mask", "arguments": {"db_type": "postgres", "schema": "library", "table": "agent_reminders", "table_update_locked": false, "mcp_update_locked": false}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT count(*) FROM reminders'
# -> 1
```


### 14. the definition is closed to the agent too: it cannot export it (so no database password) or rewrite it, and even a rule-free YAML cannot act outside the database's rule

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "get_definition", "arguments": {"definition_id": "01M98BFYZ5GR6TCQVPTZN6TPA2"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"config:\n    cache_result: false\n    coalesce: false\n    rollback_version: \"1\"\ndatabase:\n    machine:\n        - host: postgres\n          port: \"5432\"\n    name: library\n    password: '********'\n    query_timeout_secs: 60\n    type: postgres\n    username: lib_agent_act\nhttp:\n    input_type: json\n    method: post\n    uri: reminders/record\n    version: \"1\"\nidentifiers:\n    feature_id: reminders\n    org_id: library\n    project_id: reminders\n    space_id: dev\n    user_id: mcp:lib-builder\nlogic:\n    - code: |\n        function min_main()\n          return { recorded_by = input[\"X-User-Id\"] }\n        end\n      lua: who\n      omit: true\n    - omit: true\n      sql: INSERT INTO reminders (loan_id, recorded_by) SELECT l.id, ?:recorded_by FROM loans l WHERE l.id = ?:loan_id AND l.status = 'out' AND
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "export_definition", "arguments": {"definition_id": "01M98BFYZ5GR6TCQVPTZN6TPA2"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to export definitions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# Chain step \"agent\" - record one reminder for an overdue loan. The claim IS the write: ONE statement\n# inserts the reminder only if the loan is open and past due and no reminder exists yet (ON CONFLICT on the\n# unique index uq_reminder_per_loan DOES NOTHING), so two reminders for the same loan at the same instant\n# cannot both pass (scripts/race.py remind). If the claim matches nothing, the check step stops the call and\n# nothing is written. The recorder is the caller (input[\"X-User-Id\"]), never the body.\n# It lives in the AI reminder agent's own project (reminders) and runs with the login lib_agent_act, whose\n# limits the DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its\n# own project, so the overdue rule cannot rest on YAML alone.\n#\n# It has no human door: permission names only the builder role (the chain itself, and the race in\n# scripts/race.py, which calls it with raw headers). On the trusted side a role header is spoofable - the\n# same forgeable-header fact the govern chapter shows - so the permission is NOT what bounds the agent; the\n# lib_agent_act login's trigger and the unique index are. This chain runs Core-direct with no identity step;\n# in production the direct channel sits behind a gateway (Pitstop) that strips and sets the X-User-* headers\n# from a signed token.\n# Registered by scripts/06-agents.sh, which fills in $LIB_AGENT_ACT_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: lib-reminder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      SELECT l.id, ?:recorded_by FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out'\n      ON CONFLICT (loan_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, loan_id, recorded_by, recorded_at\n      FROM reminders WHERE loan_id = ?:loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 401 Unauthorized: {\"code\":401,\"data\":\"this token's key_type does not permit this HTTP method\",\"message\":\"access token is not valid for this request\"}"}],"isError":true}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# Chain step \"agent\" - record one reminder for an overdue loan. The claim IS the write: ONE statement\n# inserts the reminder only if the loan is open and past due and no reminder exists yet (ON CONFLICT on the\n# unique index uq_reminder_per_loan DOES NOTHING), so two reminders for the same loan at the same instant\n# cannot both pass (scripts/race.py remind). If the claim matches nothing, the check step stops the call and\n# nothing is written. The recorder is the caller (input[\"X-User-Id\"]), never the body.\n# It lives in the AI reminder agent's own project (reminders) and runs with the login lib_agent_act, whose\n# limits the DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its\n# own project, so the overdue rule cannot rest on YAML alone.\n#\n# It has no human door: permission names only the builder role (the chain itself, and the race in\n# scripts/race.py, which calls it with raw headers). On the trusted side a role header is spoofable - the\n# same forgeable-header fact the govern chapter shows - so the permission is NOT what bounds the agent; the\n# lib_agent_act login's trigger and the unique index are. This chain runs Core-direct with no identity step;\n# in production the direct channel sits behind a gateway (Pitstop) that strips and sets the X-User-* headers\n# from a signed token.\n# Registered by scripts/06-agents.sh, which fills in $LIB_AGENT_ACT_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      SELECT l.id, ?:recorded_by FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out'\n      ON CONFLICT (loan_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, loan_id, recorded_by, recorded_at\n      FROM reminders WHERE loan_id = ?:loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\""}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "call_api", "arguments": {"uri": "lib/rmd/reminders/record", "method": "post", "version": "1", "body": {"loan_id": 21}}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 424 Failed Dependency: {\"code\":424,\"status\":\"Failed Dependency\",\"message\":\"could not execute URI\",\"details\":\"lua step \\\"check\\\": run failed (runtime): check.lua:2: reminder refused: the loan must be open, past due, and not yet reminded\\nstack traceback:\\n\\t[G]: in function 'error'\\n\\tcheck.lua:2: in main chunk\\n\\t[G]: ?\"}"}],"isError":true}}
```

```
$ docker compose -p mskc-core exec -T postgres psql -U postgres -d library -Atc 'SELECT count(*) FROM reminders WHERE loan_id = 21'
# -> 0
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFV8MGNQBM6RKPMV11VZH' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "update_definition", "arguments": {"document": "# Chain step \"agent\" - record one reminder for an overdue loan. The claim IS the write: ONE statement\n# inserts the reminder only if the loan is open and past due and no reminder exists yet (ON CONFLICT on the\n# unique index uq_reminder_per_loan DOES NOTHING), so two reminders for the same loan at the same instant\n# cannot both pass (scripts/race.py remind). If the claim matches nothing, the check step stops the call and\n# nothing is written. The recorder is the caller (input[\"X-User-Id\"]), never the body.\n# It lives in the AI reminder agent's own project (reminders) and runs with the login lib_agent_act, whose\n# limits the DATABASE keeps whatever this file says (db/agent.sql): an agent can rewrite a definition in its\n# own project, so the overdue rule cannot rest on YAML alone.\n#\n# It has no human door: permission names only the builder role (the chain itself, and the race in\n# scripts/race.py, which calls it with raw headers). On the trusted side a role header is spoofable - the\n# same forgeable-header fact the govern chapter shows - so the permission is NOT what bounds the agent; the\n# lib_agent_act login's trigger and the unique index are. This chain runs Core-direct with no identity step;\n# in production the direct channel sits behind a gateway (Pitstop) that strips and sets the X-User-* headers\n# from a signed token.\n# Registered by scripts/06-agents.sh, which fills in $LIB_AGENT_ACT_PASSWORD (never stored in this file).\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - builder\n\nmcp:\n  enabled: true\n  mcp_roles:\n    - reminder-agent\n  requires_approval: false\n\nhttp:\n  uri: reminders/record\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      SELECT l.id, ?:recorded_by FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out' AND l.due_date < now()\n      ON CONFLICT (loan_id) DO NOTHING\n      RETURNING id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      SELECT id AS reminder_id, loan_id, recorded_by, recorded_at\n      FROM reminders WHERE loan_id = ?:loan_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### 15. the reminder is claimed first, so two reminders for one loan at the same instant cannot both go through (scripts/race.py remind)

```
$ python3 scripts/race.py remind 10
# -> round 1, loan 22, two callers record a reminder
   rea  sent +0.16 ms  answered +3 ms  201  reminder 5
   ria  sent +0.00 ms  answered +6 ms  424  reminder refused: the loan must be open, past due, and not yet reminded
   -> ok: winners ['rea'], reminders for the loan 1
...
10 of 10 rounds had exactly one winner (two callers reminding one loan)
```


## Experiment - the same races without the guard

### A1. switch the database's guard off (the open-loan unique index), then register the unguarded borrow over MCP

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder", "context": "the unguarded experiment"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder\",\"org_id\":\"library\",\"project_id\":\"lending\",\"session_id\":\"01M98BG5472A6KGKMR0YAN0C5V\",\"user_id\":\"mcp:lib-builder\"}"}]}}
```

```
$ echo 'DROP INDEX uq_open_loan_per_copy' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BG5472A6KGKMR0YAN0C5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The negative control (an experiment, not a chapter): the borrow WITHOUT the claim. It reads the copy in\n# one step and writes in the next - the shape that LOOKS right and is not. With the database's unique index\n# off (scripts/race-unguarded.sh drops uq_open_loan_per_copy for the run), two members at the same instant\n# both read \"available\" and both write a loan: the copy is lent twice. This exists to prove the race harness\n# in scripts/race.py CAN fail; a harness that cannot fail proves nothing.\n# Registered and deleted by scripts/race-unguarded.sh; never part of the live system.\n\nidentifiers:\n  org_id: library\n  project_id: lending\n  feature_id: loans\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - member\n\nhttp:\n  uri: loans/borrow-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { member_id = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT status FROM copies WHERE id = ?:copy_id\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 or step_1[1].status ~= \"available\" then error(\"copy is not available\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      UPDATE copies SET status = 'out' WHERE id = ?:copy_id\n    omit: true\n  - sql: >-\n      INSERT INTO loans (copy_id, member_id, due_date, status)\n      VALUES (?:copy_id, ?:member_id, now() + interval '14 days', 'out')\n      RETURNING id AS loan_id, copy_id, member_id\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_app\n  password: $LIB_APP_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BG5KAE26H2T5AT0E7DYNT\",\"final_url\":\"lib/lend/loans/borrow-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### A2. race two members against it, 10 rounds

```
$ BORROW_URI=loans/borrow-unguarded python3 scripts/race.py borrow 10   (the 10 rounds of two members)
# -> round 1, copy 32, 2 members
   mia  sent +0.14 ms  answered +5 ms  201  loan 33
   max  sent +0.00 ms  answered +4 ms  201  loan 32
   -> not ok: winners ['mia', 'max'], copy out, loans for the copy 2 (member max,mia)
...
10 of 10 rounds did not have exactly one winner
```


### A3. delete the experiment's rows, put the guard back, delete the definition (admin: the builder role cannot)

```
$ echo 'DELETE FROM reminders WHERE loan_id > 31; DELETE FROM loans WHERE id > 31; DELETE FROM copies WHERE id > 31' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE UNIQUE INDEX uq_open_loan_per_copy ON loans (copy_id) WHERE status = 'out'" | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BG5472A6KGKMR0YAN0C5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_definition", "arguments": {"definition_id": "01M98BG5KAE26H2T5AT0E7DYNT"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to delete definitions in this project\"}"}],"isError":true}}
```

```
$ curl -s -X DELETE 'http://127.0.0.1:3045/minimal/rest/definition/v1/01M98BG5KAE26H2T5AT0E7DYNT' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"rows_affected": 1}
```


### B1. switch the database's guards off for the run, then register the unguarded reminder in the reminders project

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "start_ai_session", "arguments": {"name": "Chain builder (reminders)", "context": "the unguarded reminder experiment"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"name\":\"Chain builder (reminders)\",\"org_id\":\"library\",\"project_id\":\"reminders\",\"session_id\":\"01M98BGAYRYK4PKCFRXPTB9Y9F\",\"user_id\":\"mcp:lib-builder\"}"}]}}
```

```
$ echo 'DROP INDEX uq_reminder_per_loan; ALTER TABLE reminders DISABLE TRIGGER reminders_limit_agent' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BGAYRYK4PKCFRXPTB9Y9F' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "create_definition", "arguments": {"document": "# The negative control (an experiment, not a chapter): the reminder WITHOUT the claim. It checks for an\n# existing reminder in one step and inserts in the next - the shape that LOOKS right and is not. With the\n# database's guards off (scripts/race-unguarded.sh drops uq_reminder_per_loan and disables the trigger for\n# the run), two callers at the same instant both find no reminder and both write one: the member is\n# reminded twice. This exists to prove the race harness in scripts/race.py CAN fail.\n# Registered and deleted by scripts/race-unguarded.sh; never part of the live system.\n\nidentifiers:\n  org_id: library\n  project_id: reminders\n  feature_id: reminders\n  space_id: dev\n  user_id: mcp:lib-builder\n\npermission:\n  - builder\n\nhttp:\n  uri: reminders/record-unguarded\n  method: post\n  version: \"1\"\n  input_type: json\n\nlogic:\n  - lua: who\n    code: |\n      function min_main()\n        return { recorded_by = input[\"X-User-Id\"] }\n      end\n    omit: true\n  - sql: >-\n      SELECT l.id FROM loans l\n      WHERE l.id = ?:loan_id AND l.status = 'out' AND l.due_date < now()\n        AND NOT EXISTS (SELECT 1 FROM reminders r WHERE r.loan_id = l.id)\n    omit: true\n  - lua: check\n    code: |\n      function min_main()\n        if #step_1 == 0 then error(\"reminder refused: the loan must be open, past due, and not yet reminded\") end\n        return {}\n      end\n    omit: true\n  - sql: >-\n      INSERT INTO reminders (loan_id, recorded_by)\n      VALUES (?:loan_id, ?:recorded_by)\n      RETURNING id AS reminder_id, loan_id, recorded_by\n\nconfig:\n  rollback_version: \"1\"\n  coalesce: false\n  cache_result: false\n\ndatabase:\n  type: postgres\n  username: lib_agent_act\n  password: $LIB_AGENT_ACT_PASSWORD\n  name: library\n  ssl_mode: \"\"\n  timeout_secs: 30\n  idle_timeout_secs: 600\n  query_timeout_secs: 60\n  max_open_connections: 5\n  max_idle_connections: 2\n  machine:\n    - host: postgres\n      port: \"5432\"\n"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"{\"definition_id\":\"01M98BGBG0H55KG1P2T341KZGE\",\"final_url\":\"lib/rmd/reminders/record-unguarded\",\"deprecated\":[\"database.ssl_mode\",\"database.timeout_secs\",\"database.idle_timeout_secs\",\"database.max_open_connections\",\"database.max_idle_connections\"]}\n"}]}}
```


### B2. race two callers against it, 10 rounds

```
$ REMIND_URI=reminders/record-unguarded python3 scripts/race.py remind 10
# -> round 1, loan 61, two callers record a reminder
   rea  sent +0.11 ms  answered +3 ms  201  reminder 25
   ria  sent +0.00 ms  answered +3 ms  201  reminder 26
   -> not ok: winners ['rea', 'ria'], reminders for the loan 2
...
10 of 10 rounds did not have exactly one winner
```


### B3. delete the definition, remove the experiment's rows, put the database's guards back

```
$ curl -s -X DELETE 'http://127.0.0.1:3045/minimal/rest/definition/v1/01M98BGBG0H55KG1P2T341KZGE' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"rows_affected": 1}
```

```
$ echo 'DELETE FROM reminders WHERE id > 23; DELETE FROM loans WHERE id > 31; DELETE FROM copies WHERE id > 31' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo 'CREATE UNIQUE INDEX uq_reminder_per_loan ON reminders (loan_id); ALTER TABLE reminders ENABLE TRIGGER reminders_limit_agent' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ docker compose -p mskc-core exec -T postgres psql -U lib_agent_act -d library -c "INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"
# -> ERROR:  a reminder is only for an overdue open loan
CONTEXT:  PL/pgSQL function limit_agent_reminders() line 8 at RAISE
```

```
$ echo 'DELETE FROM reminders WHERE loan_id > 31 OR id > 23; DELETE FROM loans WHERE id > 31; DELETE FROM copies WHERE id > 31' | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```

```
$ echo "CREATE UNIQUE INDEX IF NOT EXISTS uq_open_loan_per_copy ON loans (copy_id) WHERE status = 'out'; CREATE UNIQUE INDEX IF NOT EXISTS uq_reminder_per_loan ON reminders (loan_id); ALTER TABLE reminders ENABLE TRIGGER reminders_limit_agent" | docker compose -p mskc-core exec -T postgres psql -U postgres -d library -v ON_ERROR_STOP=1
# -> (no output)
```


## Chapter 9 - Go live

### 1. every table and view, in both projects: which template, and which verbs are open on which channel

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"library","db_type":"postgres","lock_mask":4091,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":true,"mcp_locked_ops":"create,read,update,delete","mcp_read_locked":true,"mcp_update_locked":true,"org_id":"library","permission_template_id":"01M98BFAW3NMVWY6NQK5ZR2X8K","permission_template_name":"catalog-public","project_id":"lending","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"available_copies","table_read
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/permission/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"db_name":"library","db_type":"postgres","lock_mask":4027,"m2m_create_locked":true,"m2m_delete_locked":true,"m2m_fully_locked":true,"m2m_locked_ops":"create,read,update,delete","m2m_read_locked":true,"m2m_update_locked":true,"mcp_create_locked":true,"mcp_delete_locked":true,"mcp_fully_locked":false,"mcp_locked_ops":"create,update,delete","mcp_read_locked":false,"mcp_update_locked":true,"org_id":"library","permission_template_id":"01M98BFVJGZE55KZ7EZ8BSFN3K","permission_template_name":"agent-read","project_id":"reminders","table_create_locked":true,"table_delete_locked":true,"table_fully_locked":false,"table_locked_ops":"create,update,delete","table_name":"agent_overdue_loans","table_read_l
```


### 2. the objects that hold one person's rows are row-scoped (lending)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=library&table=my_loans' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"library","db_type":"postgres","org_id":"library","project_id":"lending","rls_column_name":"member_id","rls_header_key":"X-User-Id","table_name":"my_loans","updated_at":"2026-12-07T13:35:45.598165Z"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/project/table/rls?db_type=postgres&schema=library&table=branch_loans' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  {"db_name":"library","db_type":"postgres","org_id":"library","project_id":"lending","rls_column_name":"librarian_id","rls_header_key":"X-User-Id","table_name":"branch_loans","updated_at":"2026-12-07T13:35:45.676388Z"}
```


### 3. the raw tables are served to nobody, in either project (0.69.2: auto-catalogued and fully locked, 403)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/lend/pg/library/members?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/api/rest/auto/v1/lib/rmd/pg/library/loans?ps=1&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 403  {"code":403,"status":"Forbidden","message":"this table is locked for read for every caller; its lock status shows which (get_table_lock_status, or GET v1/project/table/lock/status), and a project owner can change it"}
```


### 4. the builder leaves no standing door: delete its MCP tokens (over MCP, using each project's own session), then a deleted token fails

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BG5472A6KGKMR0YAN0C5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-12-07T13:35:37Z\",\"description\":\"The chain builder, lending project\",\"expires_at\":\"2026-12-14T13:35:37Z\",\"issued_by\":null,\"key_type\":\"crud\",\"last_used_at\":\"2026-12-07T13:35:37Z\",\"name\":\"lib-builder\",\"org_id\":\"library\",\"owner_id\":\"mcp:lib-builder\",\"project_id\":\"lending\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M98BF4QK9J7DXJS4Y9XYATX7\",\"token_type\":\"cp\",\"touched_at\":\"2026-12-07T13:35:37Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BGAYRYK4PKCFRXPTB9Y9F' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "list_access_tokens", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"[{\"access_token\":\"<redacted>\",\"created_at\":\"2026-12-07T13:36:00Z\",\"description\":\"The chain builder, reminders project\",\"expires_at\":\"2026-12-14T13:36:00Z\",\"issued_by\":null,\"key_type\":\"crud\",\"last_used_at\":\"2026-12-07T13:36:00Z\",\"name\":\"lib-builder-rmd\",\"org_id\":\"library\",\"owner_id\":\"mcp:lib-builder\",\"project_id\":\"reminders\",\"roles\":\"builder\",\"space_id\":\"dev\",\"status\":\"active\",\"tags\":\"\",\"token_id\":\"01M98BFV0D1S1BSKW5AJHM1Z3T\",\"token_type\":\"cp\",\"touched_at\":\"2026-12-07T13:36:00Z\"}]"}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BG5472A6KGKMR0YAN0C5V' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M98BF4QK9J7DXJS4Y9XYATX7"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BGAYRYK4PKCFRXPTB9Y9F' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "delete_access_token", "arguments": {"token_id": "01M98BFV0D1S1BSKW5AJHM1Z3T"}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":""}]}}
```


### 5. every live token is as narrow as its job, and expires (admin/builder gone; the agent key cr--, the member key read-only)

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: lending' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-12-07T13:35:42Z","description":"Mia, library app","expires_at":"2026-12-14T13:35:42Z","issued_by":null,"key_type":"-r--","last_used_at":"2026-12-07T13:35:42Z","name":"mia-app","org_id":"library","owner_id":"mia","project_id":"lending","roles":"member","space_id":"dev","status":"active","tags":"","token_id":"01M98BF9DTBQ2H7ZFVFZR5HQJX","token_type":"us","touched_at":"2026-12-07T13:35:42Z"}]
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/access/token/all?ps=50&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"created_at":"2026-12-07T13:36:03Z","description":"Reads overdue loans and records one reminder per loan","expires_at":"2026-12-14T13:36:03Z","issued_by":null,"key_type":"cr--","last_used_at":"2026-12-07T13:36:03Z","name":"reminder-agent","org_id":"library","owner_id":"lib-reminder","project_id":"reminders","roles":"reminder-agent","space_id":"dev","status":"active","tags":"","token_id":"01M98BFXM3D8STSH978G99BYQR","token_type":"cp","touched_at":"2026-12-07T13:36:03Z"}]
```


### 6. read the audit trail instead of assuming: the MCP read is refused for the agent, so the trail is read over REST; the agent's session holds its reads, its reminders, the refused calls and every refused escalation

```
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json' -H 'X-Session-Id: 01M98BFZ6HWA5HXCD8EYW10N54' -d '{"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "read_org_audit_trail", "arguments": {"page_size": 50, "page_number": 0}}}'
# -> {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"the API answered 403 Forbidden: {\"code\":403,\"status\":\"Forbidden\",\"message\":\"caller does not hold a role permitted to read this organisation's audit trail\"}"}],"isError":true}}
```

```
$ curl -s -X GET 'http://127.0.0.1:3045/minimal/system/api/v1/audit/logs?ps=300&pg=0' -H 'X-Org-Id: library' -H 'X-Project-Id: reminders' -H 'X-Space-Id: dev' -H 'X-User-Id: library-admin' -H 'X-User-Roles: admin' -H 'Content-Type: application/json'
# -> 200  [{"client_ip":"172.29.0.1","created":"2026-12-07T13:36:22.653679Z","end_epoch":1796650582082243,"extended_info":null,"latency":831,"method":"GET","org_id":"library","project_id":"lending","request_id":"01M98BGG213D7JWA6E76J18E2P","session_id":null,"space_id":"dev","start_epoch":1796650582081412,"status_code":200,"token_id":null,"uri":"minimal/system/api/v1/project/table/rls","user_hash":"user_b71fb93e35e36f07aecfa6ed924fe6971c777b94e5a453b05cda0ccb53ac59de","user_id":"library-admin","user_roles":"admin","version":"v1"},{"client_ip":"172.29.0.1","created":"2026-12-07T13:36:22.653679Z","end_epoch":1796650582586440,"extended_info":null,"latency":191,"method":"GET","org_id":"library","project_id
```

