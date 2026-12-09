---
name: minimal-serve
description: Chain step 3 - every indexed object is already an endpoint. Read as each audience through the Auto API - paging, columns, order, filters, formats - and one token in place of the five headers. Checks the 406 paging refusal and that writes are refused (fresh table 403, read-only token 401).
---

# minimal-serve — the serve step

Read `shared/reference.md` §2, §4–5 and the plan's `audiences`. Write **`scripts/03-serve.sh`**, run it,
`all checks passed`. This step creates nothing but one token: it shows that serving needed no code.

## Procedure
All reads are the **direct channel** (Auto API) with raw five headers — that is the channel's meaning; MCP
reads belong to the agent step (one coverage row saying exactly that).

1. **Read as a seeded user of the first audience** (not as admin: govern's templates grant only the
   audiences' roles, and this step must stay re-runnable): the first served table, `ps=3&pg=0&oy=id.as` → 200,
   the seeded rows in order.
2. **Paging is mandatory**: page 0, page 1, then the page past the data → 200 `[]`; the same URL with no
   `ps`/`pg` → **406**.
3. **Columns, order, filter**: `fc=` two or three columns, `oy=<col>.as`, one `<col>=eq.<val>` filter → 200,
   exactly the matching seeded rows.
4. **Formats**: the same two rows as `format=csv`, `json`, `xml`, `yaml` → 200 each; `has` one marker per
   format (a header line, a tag, a `- id:`).
5. **A write is refused on a fresh table**: `POST` a row as a non-admin audience role → **403**
   (`locked for create for every caller` — the mask gate answers before the role gate, §5). Nothing was
   opened yet: an indexed object has only the direct read open.
6. **One token instead of five headers**: create a read-only token for one seeded user of the first audience
   (probe `create_access_token` over MCP first — the builder session; else REST; coverage row):
   `{"roles": "<audience role>", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}` →
   `.state/<user>_token`. Read with `LB-Access-Token` only → 200, same rows as with headers. Then `POST` with
   that token → **401** (`key_type does not permit`).

## Checks recap (each one line)
200 seeded read · pages 0/1/past-end · 406 without paging · fc/oy/filter exact rows · four formats ·
403 fresh-table write · token read 200 · token write 401.

## Output
`scripts/03-serve.sh` (ran clean), `.state/<user>_token`, coverage rows for the token call and the
channel note.
