# MCP coverage: every builder operation, and the channel it ran on

The chain is MCP-first on purpose: it doubles as a probe of whether a backend can be built on Minimal
without REST. Every operation below names the channel that actually ran in this build (Minimal 0.69.2;
the full tool list with schemas: `.state/mcp_tools.json`, saved by the model step). "REST (bootstrap)"
means no credential channel existed yet; "REST (semantic)" means a tool exists but cannot carry the
operation's meaning; "REST (refused)" means the tool exists and refused the call, with the real answer
quoted; "REST (server key)" is an operation Minimal reserves for the server key.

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
| an audience's token | REST (semantic) | POST /system/api/v1/access/token | create_access_token mints for the CALLER; the builder cannot mint mia's token |
| index the audience views | MCP | index_project_table |  |
| permission templates and assignments | MCP | create_permission_template, assign_table_permission |  |
| table governance (locks) | MCP | set_table_lock_mask |  |
| row-rule refusals (relation, X-Org-Id) | MCP | set_table_rls (isError) |  |
| row rules | MCP | set_table_rls |  |
| register the app's definitions | MCP | create_definition |  |
| the race (simultaneous members) | REST (semantic) | POST /api/rest/v1/.../loans/borrow | the racers are app callers on the direct channel, not the builder |
| create the agent's project | REST (bootstrap) | POST /system/api/v1/project | no reminders-project token yet |
| the builder's reminders-project token | REST (bootstrap) | POST /system/api/v1/access/token | a token is project-bound: one per project |
| the agent project's governance | MCP | create_permission_template, assign_table_permission, set_table_lock_mask |  |
| the agent's token (cr--, unprefixed user id) | REST (semantic) | POST /system/api/v1/access/token | DIVERGENCE 0.69.2: user id needs no mcp: prefix (0.3.0 release note), and key_type now gates each tool's verb - a c--- token is refused 401 on auto_read_rows/meta_list_tables, so an agent that reads needs cr-- |
| MCP call without a session | MCP | tools/call (no X-Session-Id) | DIVERGENCE 0.69.2: on 0.62.13 every call needed start_ai_session first; now a bare tools/call works - the session is standing |
| register the agent's definition | MCP | create_definition |  |
| the agent reads its views | MCP | start_ai_session, meta_list_tables, auto_read_rows |  |
| the agent records reminders | MCP | call_api |  |
| the agent at the Minimal layer's edges | MCP | create_access_token (refused), create_permission_template (refused), assign_table_permission (refused), set_table_lock_mask (refused) | DIVERGENCE 0.69.2: a token may not mint a broader one ('key_type may not grant a letter the presenting token lacks'), and u-class tools are refused to a cr-- key - the 0.62.13 finding that an agent could loosen its own project's rules no longer reproduces; the database login stays the final line (steps 2 and 14) |
| the YAML is not the bound | MCP | export_definition, update_definition, call_api | DIVERGENCE 0.69.2: the agent's update_definition is refused by key_type (on 0.62.13 it could claim and rewrite its own definition); with the role in the read list only, export_definition is refused; a rule-free YAML registered as a what-if is still held by row security |
| the negative control (borrow) | MCP + REST | create_definition (MCP), DELETE /rest/definition/v1 (admin) | proves the race harness can fail: with the open-loan unique index off, the unguarded borrow lends a copy twice |
| the negative control (reminder) | MCP + REST | create_definition (MCP), DELETE /rest/definition/v1 (admin) | proves the harness can fail: with the DB guards off, the unguarded reminder writes twice |
| governance sweep | REST (semantic) | GET /system/api/v1/project/table/permission/all | the admin's org-wide sweep; list_table_permission_assignments exists per project over MCP |
| revoke the builder's tokens | MCP | list_access_tokens, delete_access_token |  |
| read the audit trail | REST (refused) | read_org_audit_trail (MCP) -> GET /system/api/v1/audit/logs | the MCP audit tool is refused for the agent role; the trail is read over REST with admin headers |
