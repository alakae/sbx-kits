# junie-local

[Junie](https://junie.jetbrains.com/) in an `sbx` microVM, wired to the
[Junie Local](https://junie.jetbrains.com/local) engine on the host
(Qwen4 35B A3B). Junie is baked into the image, so nothing is fetched at
sandbox creation, and the only host the kit allows is the engine
(`localhost:19239`).

## Requirements

- macOS 26+, Apple M4 or newer, 40 GB unified memory or more
- sbx v0.56.0 or newer
- The Junie Local engine on the host. Install the runner only; the Junie CLI
  runs inside the sandbox. The installer's default model on macOS is the one
  this kit uses.

  ```console
  curl -fsSL https://raw.githubusercontent.com/jetbrains-junie/junie/main/local/install.sh | bash
  ~/.local/share/junie-local/current/serverctl.sh status
  ```

## Setup (once)

Store the engine's bearer token under the service name `junie-local`:

```console
plutil -extract api_key raw -o - ~/.local/share/junie-local/server-config.json | sbx secret set junie-local
```

The engine speaks plain HTTP, and by default `sbx` injects credentials into
HTTPS requests only. Allow it for the host's loopback:

```console
sbx settings set secret.allowPlaintextHTTP localhost
```

`localhost` covers only `localhost` and `host.docker.internal`; don't use
`all`. Without this setting, requests reach the engine without a token and
fail with 401.

`sbx` asks you to approve the binding on the first interactive run. For
`--detach`, scripts or CI, add it to `~/.config/sbx/credentials.yaml`:

```yaml
bindings:
  junie-local:
    apiKey:
      domains: ["localhost:19239"]
```

## Run

```console
sbx run ./junie-local ~/my-project
```

The first run builds the image on your machine; it rebuilds when the recipe
changes. The image contains JetBrains' proprietary binary: **never push it to
a registry**. Use is subject to the JetBrains AI Service Terms of Service.

## How it reaches the host

The engine listens on `127.0.0.1:19239`. Inside the sandbox `localhost` is
the sandbox itself, so Junie's profile points at
`http://host.docker.internal:19239`. The proxy rewrites that to the host's
`localhost:19239` and applies the network policy and credential injection to
the rewritten address, so the allow entry and the inject domain both name
`localhost:19239` (verified with sbx v0.49.1 and v0.57.0). The port stays in
the rule so only the engine is reachable, not every port on the host. The
token never enters the sandbox: Junie's profile carries the placeholder
`proxy-managed`.

## Updating

- **Junie** is pinned by the kit's `version` arg (Junie's
  build number, default `4327.12`). Bump it in `junie-local.yaml` and
  `junie-local.dockerfile`, or build with `--kit-arg version=<build>`.
  Builds are listed in
  [update-info.jsonl](https://raw.githubusercontent.com/jetbrains-junie/junie/main/update-info.jsonl).
- **Model:** the profile in `junie-local.yaml` (its `id` must be listed by
  `serverctl.sh models`) and `--model custom:<profile>` in the
  `ENTRYPOINT` of `junie-local.dockerfile`. Keep `maxContextLength` at or
  below the engine's `max_context_length`.
- 
## Troubleshooting

Inside the sandbox:

```console
curl -s -o /dev/null -w '%{http_code}\n' http://host.docker.internal:19239/v1/models
```

On the host, with the key from the file:

```console
curl -s -o /dev/null -w '%{http_code}\n' -H "Authorization: Bearer $(plutil -extract api_key raw -o - ~/.local/share/junie-local/server-config.json)" http://127.0.0.1:19239/v1/models
```

- **200 in the sandbox:** everything is wired.
- **401 in the sandbox, 200 on the host:** no token was injected. Check
  `secret.allowPlaintextHTTP` and the binding, or re-run `sbx secret set`.
- **401 on the host:** the running engine has a different key than the file.
  Restart it.
- **Anything else:** is the engine running? It doesn't start by itself after
  a reboot: `serverctl.sh start`. Blocked requests show in `sbx policy log`.
