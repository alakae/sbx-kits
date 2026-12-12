# syntax=docker/dockerfile:1
# Nix is the version authority for this kit (see the pinned input below),
# and the hardened catalog carries no nix toolchain, so this build stage
# stays on the upstream image. Nothing from it reaches the overlay: the
# final stage is scratch and copies only the closure nix produced.
# Nix crashes under amd64 emulation on arm64 builders. Evaluate natively
# and select the target package explicitly; its cached closure carries
# the target architecture without running target binaries here.
# Nothing is built locally: a derivation of our own (makeFontsConf, Playwright's
# `browsers` link farm) would have to be built on the target architecture, so
# the launcher and fonts config are plain text written from store paths.
FROM --platform=$BUILDPLATFORM nixos/nix:2.36.0 AS build
ARG TARGETARCH
# The version the descriptor claims. The build fails if the pin resolves to
# another.
ARG CHROME_VERSION=147.0.7727.15
WORKDIR /src
# The pinned commit in the input URL is the version authority, and the
# descriptor's `provides` reports what it resolves to. Pin a full commit
# hash — a branch name would float. The comment above the URL names the
# release branch Renovate follows (.github/renovate.json5).
# `browsers.entries` names the components that were switched on, which picks
# the headless shell out of the link farm without building the farm.
COPY <<'EOF' flake.nix
{
  # nixpkgs: nixos-26.05
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/7a98f30aef22de7028ea4e3d97e517b3f1c38302";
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
# The launcher points fontconfig at real fonts (a bare base has none, which
# makes screenshots useless for judging type) and needs only `sh` from the
# base. Playwright names the binary `headless_shell` in older builds and
# `chrome-headless-shell` in newer ones; the launcher is always the latter.
RUN set -eu; \
    set -- $(cat /tmp/outs); \
    browser="$1"; dejavu="$2"; liberation="$3"; fontconfig="$4"; \
    bin="$(find "$browser" -maxdepth 2 -type f \( -name chrome-headless-shell -o -name headless_shell \) | head -n 1)"; \
    [ -n "$bin" ] || { echo "no chrome-headless-shell or headless_shell under $browser" >&2; exit 1; }; \
    mkdir -p /out/nix/store /out/usr/local/bin /out/usr/local/share/chrome-headless-shell; \
    cp -a $(nix-store --query --requisites "$@") /out/nix/store/; \
    printf '%s\n' \
      '<?xml version="1.0"?>' \
      '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">' \
      '<fontconfig>' \
      "  <dir>${dejavu}/share/fonts</dir>" \
      "  <dir>${liberation}/share/fonts</dir>" \
      '  <cachedir prefix="xdg">fontconfig</cachedir>' \
      "  <include ignore_missing=\"yes\">${fontconfig}/etc/fonts/conf.d</include>" \
      '</fontconfig>' > /out/usr/local/share/chrome-headless-shell/fonts.conf; \
    printf '%s\n' \
      '#!/bin/sh' \
      'export FONTCONFIG_FILE=/usr/local/share/chrome-headless-shell/fonts.conf' \
      "exec ${bin} \"\$@\"" > /out/usr/local/bin/chrome-headless-shell; \
    chmod 0755 /out/usr/local/bin/chrome-headless-shell

# The overlay: the browser, its fonts and its pinned closure, landing on any
# base. No ENTRYPOINT: a mixin must not change the workload's launch command.
FROM scratch
COPY --from=build /out /
