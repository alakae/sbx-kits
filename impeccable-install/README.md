# impeccable-install

A v3 mixin that installs the [Impeccable](https://impeccable.style) design
skill when the sandbox is created, instead of vendoring it into each project.
Declaration-only: there is no recipe, the work is one install hook.

## Usage

Impeccable needs a browser for screenshots, so compose it with
[`chrome-headless-shell-nix`](../chrome-headless-shell-nix):

```console
$ sbx run docker.io/sbx/claude:2.1.335 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=chrome-headless-shell-nix" \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=impeccable-install" \
    ~/my-project
```

`requires: ["chrome-headless-shell"]` makes `sbx` refuse the composition if the
browser kit is missing. Pass `--kit-arg hooks=off` to skip the design hooks.

## What it adds

A hook that runs once per sandbox, at create, as uid 1000:

```text
npx --yes impeccable@<version> install -y --providers=<providers> --scope=global
```

It then removes npm's cache. `version` pins only the CLI: `install` always
fetches the latest skill bundle from impeccable.style and has no flag to pin
it, so the installed skill can be newer than `version`. The result:

- the skill, five agents and the design hooks under `~/.claude`, the engine
  under `~/.impeccable`;
- nothing written into the project;
- `IMPECCABLE_BROWSER` set to the headless shell.

Install-phase network access (closed before the agent starts):
`registry.npmjs.org`, `github.com`, `release-assets.githubusercontent.com`,
`impeccable.style`. Runtime: `impeccable.style` only (the design-roll
endpoint). The install list is what a fresh install contacted through a
logging proxy.

| Arg | Default | Meaning |
|---|---|---|
| `version` | `4.11.1` | Impeccable npm CLI release (build phase) |
| `hooks` | `on` | `off` passes `--no-hooks`: skill and agents only |
| `providers` | `claude` | Comma-separated harnesses to install for |
| `browser` | `/usr/local/bin/chrome-headless-shell` | Exported as `IMPECCABLE_BROWSER` |

Create-phase args are passed with `--kit-arg name=value`. `version` is a
build-phase arg: with git kits there is no separate build step, so change its
default instead (see Bumping).

It requires only the browser. `requires` is checked against the whole
composition on every base, so naming Node or the workload would refuse bases
that satisfy them anyway; the hook probes for `npx` and stops with a clear
message instead.

## Bumping

Change the `version` default in `impeccable-install.yaml`. Re-check the install host list if the installer changes where it
downloads from (`sbx policy log` on a first create).

## Build and verify

```console
$ cd impeccable-install
$ docker buildx build . -f impeccable-install.yaml --output type=cacheonly   # validate
```

## Verified

- `kit-tck`: 19 of 19 checks on both platforms.
- The hook script was run as the agent user with a deny-by-default environment:
  defaults (skill, five agents, three hook entries, working directory
  untouched), `hooks=off` (no `settings.json` written), no `npx` on PATH
  (exits 1, installs nothing).
- The installer merges into an existing `~/.claude/settings.json` and a second
  run changes nothing.

Not verified: a real sandbox create (needs `sbx login` and `/dev/kvm`). It
assumes the hook runs with the agent's home as `HOME` when `user: "1000"` is
set, and that the install-phase allow list is what the runtime enforces.
