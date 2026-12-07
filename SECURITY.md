# Security

Please report a security problem privately, not in a public issue: use **Security > Report a vulnerability**
on this repository.

Never put a server key, an access token, a password, a license secret or a database credential in an issue, a
pull request or a log you paste. Redact them first. If you posted one by mistake, treat it as leaked: rotate it.

The chain itself is designed around this: secrets live only in the git-ignored `.state/` folder and
`.env.local`, the scripts read the server key from the stack's config file without printing it, and the
command record masks secret-shaped values. If you find a path where a secret can reach a transcript, a commit
or a log, that is a vulnerability — report it.

The chain runs against a **local** Minimal with no identity gateway. Do not point it at, or expose its output
on, an internet-reachable Minimal without an identity layer in front (see "Going to production" in the README).
