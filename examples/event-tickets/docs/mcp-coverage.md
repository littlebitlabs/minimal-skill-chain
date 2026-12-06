# MCP coverage: every builder operation, and the channel it ran on

The chain is MCP-first on purpose: it doubles as a probe of whether a backend can be built on Minimal
without REST. Every operation below names the channel that actually ran in this build (Minimal 0.62.13,
115 tools on the MCP listener; the full tool list with schemas: `.state/mcp_tools.json`, saved by the model
step). "REST (bootstrap)" means no credential channel existed yet; "REST (semantic)" means a tool exists but
cannot carry the operation's meaning; "REST (refused)" means the tool exists and refused the call, with the
real answer quoted; "REST (server key)" is an operation Minimal reserves for the server key.

| Operation | Channel | Tool / endpoint | Why not MCP (when REST) |
|---|---|---|---|
| create the organization | REST (server key) | POST /system/api/v1/org | no org tool; the server key cannot ride MCP |
| create the first project | REST (bootstrap) | POST /system/api/v1/project | an MCP token is project-bound: no project, no token, no MCP |
| create the first space | REST (bootstrap) | POST /system/api/v1/space | same bootstrap: the token names a space |
| enable MCP on a space | REST (server key) | PATCH /system/api/v1/space/mcp | server-key operation |
| the builder's first token | REST (bootstrap) | POST /system/api/v1/access/token | the door MCP rides through cannot mint itself |
| enumerate the tools | MCP | tools/list |  |
| schema, seed, grants | psql (by design) | db/schema.sql, db/seed.sql, db/roles.sql | the database stays yours; a ddl_* tool family exists but the chain keeps SQL in SQL |
| index a served object | MCP | index_project_table |  |
| re-index after ALTER | MCP | index_project_table |  |
| read as an audience (direct channel) | REST (semantic) | GET /api/rest/auto/v1/... | the direct channel IS the Auto API; MCP reads are the agent channel (chapter 6) |
| an audience's token | REST (semantic) | POST /system/api/v1/access/token | create_access_token mints for the CALLER; the builder cannot mint ana's token |
| index the audience views | MCP | index_project_table |  |
| permission templates and assignments | MCP | create_permission_template, assign_table_permission |  |
| table governance (locks) | MCP | set_table_lock_mask |  |
| row-rule refusals (relation, X-Org-Id) | MCP | set_table_rls (isError) |  |
| row rules | MCP | set_table_rls |  |
| register the app's definitions | MCP | create_definition | works, but identifiers.user_id must be the caller's own id (mcp:tix-builder): a definition whose user_id was tix-admin was refused 403 'can't create definition for another org' |
| the race (simultaneous fans) | REST (semantic) | POST /api/rest/v1/.../orders/buy | the racers are app callers on the direct channel, not the builder |
| create the agent's project | REST (bootstrap) | POST /system/api/v1/project | no care-project token yet |
| the builder's care-project token | REST (bootstrap) | POST /system/api/v1/access/token | a token is project-bound: one per project |
| the agent project's governance | MCP | create_permission_template, assign_table_permission, set_table_lock_mask |  |
| register the agent's definition | MCP | create_definition |  |
| the agent reads its views | MCP | start_ai_session, meta_list_tables, auto_read_rows |  |
| the agent refunds within the cap | MCP | call_api |  |
| the attack: loosen rules, rewrite the cap | MCP | create_permission_template, set_table_lock_mask, export_definition, update_definition | every write the agent tried was refused by Postgres; update/create_definition require identifiers.user_id to equal the caller (the agent must claim a definition before rewriting it); export_definition DID reveal the login password (why the login is narrow) |
| the negative control (buy) | MCP + REST | create_definition (MCP), DELETE /rest/definition/v1 (admin) | proves the race harness can fail: with the per-seat unique index off, the unguarded buy sells a seat twice. delete_definition over MCP is refused for the builder role (needs the project delete role); deleted over REST as admin |
| the negative control (refund) | MCP + REST | create_definition (MCP), DELETE /rest/definition/v1 (admin) | proves the harness can fail: with the DB guards off, the unguarded refund pays twice |
| revoke the builder's tokens | MCP | list_access_tokens, delete_access_token |  |
| read the audit trail | REST (refused) | read_org_audit_trail (MCP) -> GET /system/api/v1/audit/logs | the MCP audit tool is refused for the agent role; the trail is read over REST with admin headers |
