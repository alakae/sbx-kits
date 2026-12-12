# impeccable-install

A mixin that installs the [Impeccable](https://impeccable.style) design skill
into the agent's home when the sandbox is created, so nothing is vendored into
the project. It needs a browser and Node, so compose it with
[`chrome-headless-shell`](../chrome-headless-shell) and
[`node`](../node); `requires` makes `sbx` refuse the composition without them.

## Usage

```console
$ sbx run docker.io/sbx/claude:2.1.332 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=chrome-headless-shell" \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=node" \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=impeccable-install" \
    ~/my-project
```

Create-phase args are passed with `--kit-arg impeccable-install.<arg>=value`:

| Arg | Default | Meaning |
|---|---|---|
| `version` | `4.13.11` | Impeccable npm CLI release (build phase) |
| `hooks` | `on` | `off` passes `--no-hooks`: skill and agents only |
| `providers` | `claude` | Comma-separated harnesses to install for |
| `browser` | `/usr/local/bin/chrome-headless-shell` | Exported as `IMPECCABLE_BROWSER` |

`version` is a build-phase arg: with git kits there is no separate build
step, so change its default to bump it.

## What it adds

An install hook, run once at create as uid 1000:

```text
npx --yes impeccable@<version> install -y --providers=<providers> --scope=global
```

- The skill, agents and design hooks under `~/.claude`, the engine under
  `~/.impeccable`. `version` pins the CLI only; the skill is always the latest.
- Install-phase network: `registry.npmjs.org`, `github.com`,
  `release-assets.githubusercontent.com`, `impeccable.style`. Runtime:
  `impeccable.style` only. Re-check the list with `sbx policy log` if the
  installer changes where it downloads from.

## Verify

```console
$ docker buildx build ./impeccable-install -f ./impeccable-install/impeccable-install.yaml --output type=cacheonly
```
