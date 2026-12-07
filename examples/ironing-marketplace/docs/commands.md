# Command record, part 1: the look-around and the stack

Every command that created the Minimal instance for this example, with trimmed real output. Part 2 is
[transcript.md](transcript.md), written by `scripts/run-all.sh`. Secrets are never shown. Other Docker
projects on the build machine are masked as `other-N`.

## Look before binding

```
$ docker compose ls -a
other-1 ... other-7   (some running, some stopped; none touched)
$ lsof -nP -iTCP:15145 -iTCP:15146 -iTCP:15147 -sTCP:LISTEN
(nothing: the three ports are free)
$ docker --version; docker compose version
Docker version 29.7.2
Docker Compose version v5.5.0
```

## A fresh minimal-setup, with its own compose project name

```
$ git clone https://github.com/littlebitlabs/minimal-setup.git        # git-ignored
$ cd minimal-setup/compose
$ MINIMAL_PORT=15145 MCP_PORT=15146 ./setup.sh ironing /path/to/license.json /path/to/license-secret.json
setup done.
$ echo "COMPOSE_PROJECT_NAME=msk-ironing" >> .env
$ ./fetch-binaries.sh
minimal 0.69.2: installed in minimal/bin/linux-arm64
relay 0.2.4: installed in relay/bin/linux-arm64
minimal-schema 0.69.2: installed in schema/
$ docker compose -p msk-ironing up -d --build
 Container msk-ironing-minimal-1 Started
```

The compose file says `name: minimal-setup`, so every later command passes `-p msk-ironing`.

## Health

```
$ curl -s http://127.0.0.1:15145/minimal/proof/v1/ping
{"code":200,"status":"OK","message":"pong"}
$ curl -s http://127.0.0.1:15146/minimal/mcp/ops/v1/health
{"listener":"mcp","status":"ok"}
$ docker compose -p msk-ironing logs minimal | grep -c 'license file opened'
1
```
