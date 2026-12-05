# chrome-headless-shell-nix

A v3 mixin that adds a UI-less Chrome (Playwright's build of the headless
shell) from nixpkgs, so an agent can take screenshots, drive the DevTools
protocol and scan URLs without installing a browser or its system libraries
at create time. The nixpkgs commit pins the browser.

## Usage

```console
$ sbx run docker.io/sbx/claude:2.1.335 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=chrome-headless-shell-nix" \
    ~/my-project
```

Standalone: it needs no other kit. [`impeccable-install`](../impeccable-install)
requires it.

The first run builds the kit on your machine (Nix closure, about 155 MB per
architecture), so it takes a few minutes; later runs reuse the build cache.

## What it adds

- `/usr/local/bin/chrome-headless-shell`, a small `sh` launcher that points
  fontconfig at DejaVu and Liberation (a bare base has no fonts, and without
  them every page renders in a fallback face), then runs the browser from
  the Nix store.
- The pinned closure on `FROM scratch`, copied to `/nix/store` — the shape of
  Docker's
  [`gh` example](https://github.com/docker/sandbox-kit-spec/tree/main/examples/gh).
  About 695 MB unpacked.
- No network access: everything is in the image.

Full `pkgs.chromium` at the same pin is 1.7 GiB unpacked, so this kit takes
the headless shell. It cannot open a window; anything that needs a visible
browser tab has to run on the host.

## Bumping

The nixpkgs commit in `chrome-headless-shell-nix.dockerfile` is the version
authority. The `version` arg does not choose what is installed: it states what
the pin must resolve to, and the build fails while they disagree. To bump,
change the commit hash and the `version` default in `chrome-headless-shell-nix.yaml`
together; the new version is what `nix eval` reports for the pin.

## Build and verify

```console
$ cd chrome-headless-shell-nix
$ docker buildx build . -f chrome-headless-shell-nix.yaml --output type=cacheonly   # validate
$ docker buildx build . -f chrome-headless-shell-nix.yaml -t chs-kit:dev --load      # build
$ docker run --rm --entrypoint /usr/local/bin/chrome-headless-shell chs-kit:dev --version
```

The recipe builds nothing locally (every package comes from the binary cache,
and the launcher and fonts config are plain text), so one builder produces both
architectures without emulation. A builder behind a TLS proxy can pass its CA
as the optional `nix-ca` secret.

Smoke test inside a sandbox:

```console
$ chrome-headless-shell --screenshot=/tmp/out.png --window-size=1280,800 about:blank
```

## Verified

- `kit-tck`: conforms on linux/amd64 and linux/arm64. One warning,
  `overlay-links-resolve`: a symlink inside nixpkgs' systemd files points at
  the base's `/etc/environment`. That is the Nix store's content, not a
  dangling link.
- Runs with no base (`docker run --entrypoint`), and layered onto
  `debian:bookworm-slim` and `alpine:3.20`, where it takes a screenshot with
  real sans, serif and monospace fonts, byte-identical on both.
- As uid 1000 under plain Docker it needs `--no-sandbox` (the default seccomp
  profile blocks user namespaces); inside a sandbox VM that is not needed.
- Nothing is written into `/nix/store` at run time.

Not verified: the linux/amd64 browser was built and judged by `kit-tck` but not
executed, and no real sandbox composition was run.
