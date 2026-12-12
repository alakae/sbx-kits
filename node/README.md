# node

A mixin that adds Node.js with `npm` and `npx` from nixpkgs. The nixpkgs
commit pins it, the same one as
[`chrome-headless-shell`](../chrome-headless-shell).
[`impeccable-install`](../impeccable-install) requires it.

## Usage

```console
$ sbx run docker.io/sbx/claude:2.1.332 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=node" \
    ~/my-project
```

The first run builds the kit (about 300 MB unpacked), which takes a few
minutes.

## What it adds

- `node`, `npm`, `npx` and `corepack` as links in `/usr/local/bin`, pointing
  into the read-only Nix store.
- Conflicts with `nix` and `devbox`, which own `/nix`.
- No network access. Packages a project installs need `registry.npmjs.org`
  allowed.
- `npm install -g` fails unless `NPM_CONFIG_PREFIX` points into the home
  directory.

## Bumping

The pin in `node.dockerfile` decides the version; `args.version` in
`node.yaml` and the `ARG NODE_VERSION` default in the recipe must match what it
resolves to, or the build fails and names the new version. Change all three
together.

## Verify

```console
$ docker buildx build ./node -f ./node/node.yaml --output type=cacheonly
$ docker buildx build ./node -f ./node/node.yaml -t node-kit:dev --load
$ docker run --rm --entrypoint /usr/local/bin/node node-kit:dev --version
```
