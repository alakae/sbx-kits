# chrome-headless-shell

A mixin that adds a UI-less Chrome (Playwright's headless shell) from nixpkgs,
for screenshots, DevTools-protocol automation and URL scans. The nixpkgs
commit pins it, the same one as [`node`](../node).
[`impeccable-install`](../impeccable-install) requires it.

## Usage

```console
$ sbx run docker.io/sbx/claude:2.1.332 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=chrome-headless-shell" \
    ~/my-project
```

The first run builds the kit (about 700 MB unpacked), which takes a few
minutes.

## What it adds

- `/usr/local/bin/chrome-headless-shell`, a launcher that points fontconfig at
  DejaVu and Liberation, then runs the browser from the read-only Nix store.
- Conflicts with `nix` and `devbox`, which own `/nix`.
- No network access. It cannot open a window; anything that needs a visible
  tab has to run on the host.
- Under plain Docker a non-root run needs `--no-sandbox`; inside a sandbox it
  does not.

## Bumping

The pin in `chrome-headless-shell.dockerfile` decides the version;
`args.version` in `chrome-headless-shell.yaml` and the `ARG CHROME_VERSION`
default in the recipe must match what it resolves to, or the build fails and
names the new version. Change all three together.

## Verify

```console
$ docker buildx build ./chrome-headless-shell -f ./chrome-headless-shell/chrome-headless-shell.yaml --output type=cacheonly
```

Inside a sandbox:

```console
$ chrome-headless-shell --screenshot=/tmp/out.png --window-size=1280,800 about:blank
```
