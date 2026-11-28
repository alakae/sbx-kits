# syntax=docker/dockerfile:1
# Chrome headless shell from nixpkgs (Playwright's build of it) as a
# self-contained overlay. Nix is the version authority for this kit (see the
# pinned input below), and the hardened catalog carries no nix toolchain, so
# this build stage stays on the upstream image. Nothing from it reaches the
# overlay: the final stage is scratch and copies only the closure nix produced
# plus two small text files.
#
# The headless shell is the browser without a UI: about a third the size of
# full Chromium, and enough for screenshots, DevTools-protocol automation and
# URL scans, which is what an agent in a sandbox uses a browser for.
#
# Nix crashes under amd64 emulation on arm64 builders. Evaluate natively and
# select the target package explicitly; its cached closure carries the target
# architecture without running target binaries here. For the same reason the
# recipe builds NOTHING locally: every package is fetched from the binary
# cache, and the launcher and fonts config below are plain text written from
# their store paths. A derivation of our own (writeShellScriptBin,
# makeFontsConf, or playwright's own `browsers` link farm) would have to be
# built on the target architecture and breaks a multi-platform build on a
# single-architecture builder. (This recipe follows the upstream `gh`
# example's current shape.)
FROM --platform=$BUILDPLATFORM nixos/nix:2.35.2 AS build
ARG TARGETARCH
# The version the descriptor claims. The build fails if the pin below does not
# resolve to it, so `provides: chrome-headless-shell@<version>` is a claim
# about content the build has checked.
ARG CHROME_VERSION
WORKDIR /src
# The pinned commit in the input URL is the version authority. Pin a full
# commit hash: a branch name would float. This is the same nixos-unstable
# commit as the upstream `gh` example, so kits that share it share one nixpkgs.
#
# `browsers` is a link farm of the components that were switched on; its
# `entries` attribute names them, so the headless-shell component itself (a
# plain cached package) is picked out of it without building the farm.
COPY <<'EOF' flake.nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { self, nixpkgs }:
    let
      forAll = f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ]
        (system: f nixpkgs.legacyPackages.${system});
    in {
      # What the pin resolves to, so the build can check the descriptor's claim.
      chromeVersion = forAll (pkgs:
        pkgs.playwright-driver.browsersJSON.chromium-headless-shell.browserVersion);
      packages = forAll (pkgs: {
        browser = builtins.head (builtins.attrValues
          (pkgs.playwright-driver.browsers.override {
            withChromium = false;
            withChromiumHeadlessShell = true;
            withFirefox = false;
            withWebkit = false;
            withFfmpeg = false;
          }).entries);
        dejavu = pkgs.dejavu_fonts;
        liberation = pkgs.liberation_ttf;
        fontconfig = pkgs.fontconfig;
      });
    };
}
EOF
# A builder behind a TLS proxy can supply its CA as the optional nix-ca
# secret. It stays in this step and out of the published closure.
RUN --mount=type=secret,id=nix-ca \
    if [ -f /run/secrets/nix-ca ]; then \
      export NIX_SSL_CERT_FILE=/run/secrets/nix-ca; \
    fi \
 && case "$TARGETARCH" in \
      amd64) system=x86_64-linux ;; \
      arm64) system=aarch64-linux ;; \
      *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && nixcmd="nix --extra-experimental-features nix-command --extra-experimental-features flakes" \
 && resolved="$($nixcmd eval --raw ".#chromeVersion.${system}")" \
 && if [ "$resolved" != "${CHROME_VERSION:?set the version arg}" ]; then \
      echo "pin resolves to chrome $resolved, descriptor claims $CHROME_VERSION" >&2; \
      exit 1; \
    fi \
 && $nixcmd build --no-link --print-out-paths \
      ".#packages.${system}.browser^out" \
      ".#packages.${system}.dejavu^out" \
      ".#packages.${system}.liberation^out" \
      ".#packages.${system}.fontconfig^out" > /tmp/outs
# Closure plus two text files. The browser is started through a small
# launcher that points fontconfig at real fonts: a bare base has none, and
# without them every page renders in whatever fallback face the browser finds,
# which makes screenshots useless for judging type. The launcher names the
# store path by absolute path, so it needs nothing from the base but `sh`.
RUN set -eu; \
    set -- $(cat /tmp/outs); \
    browser="$1"; dejavu="$2"; liberation="$3"; fontconfig="$4"; \
    bin="$(find "$browser" -maxdepth 2 -type f -name chrome-headless-shell | head -n 1)"; \
    [ -n "$bin" ] || { echo "no chrome-headless-shell under $browser" >&2; exit 1; }; \
    mkdir -p /out/nix/store /out/usr/local/bin /out/usr/local/share/chrome-headless-shell-nix; \
    cp -a $(nix-store --query --requisites "$@") /out/nix/store/; \
    printf '%s\n' \
      '<?xml version="1.0"?>' \
      '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">' \
      '<fontconfig>' \
      "  <dir>${dejavu}/share/fonts</dir>" \
      "  <dir>${liberation}/share/fonts</dir>" \
      '  <cachedir prefix="xdg">fontconfig</cachedir>' \
      "  <include ignore_missing=\"yes\">${fontconfig}/etc/fonts/conf.d</include>" \
      '</fontconfig>' > /out/usr/local/share/chrome-headless-shell-nix/fonts.conf; \
    printf '%s\n' \
      '#!/bin/sh' \
      'export FONTCONFIG_FILE=/usr/local/share/chrome-headless-shell-nix/fonts.conf' \
      "exec ${bin} \"\$@\"" > /out/usr/local/bin/chrome-headless-shell; \
    chmod 0755 /out/usr/local/bin/chrome-headless-shell

# The overlay: the browser, its fonts and its pinned closure, landing on any base.
# No ENTRYPOINT: the launcher needs `sh`, which the platform floor guarantees on
# a real base but a bare scratch image does not have, so `docker run` on this
# image alone would fail. To exercise the closure without a base, run the
# binary directly with `--entrypoint`.
FROM scratch
COPY --from=build /out /
