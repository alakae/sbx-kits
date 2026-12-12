# syntax=docker/dockerfile:1
# Nix is the version authority for this kit (see the pinned input below),
# and the hardened catalog carries no nix toolchain, so this build stage
# stays on the upstream image. Nothing from it reaches the overlay: the
# final stage is scratch and copies only the closure nix produced.
# Nix crashes under amd64 emulation on arm64 builders. Evaluate natively
# and select the target package explicitly; its cached closure carries
# the target architecture without running target binaries here.
# Nothing is built locally: `pkgs.nodejs` is a join we would have to build,
# so the recipe takes the outputs of `nodejs-slim` (node, npm, corepack) from
# the binary cache and links them itself.
FROM --platform=$BUILDPLATFORM nixos/nix:2.36.0 AS build
ARG TARGETARCH
# The version the descriptor claims. The build fails if the pin resolves to
# another.
ARG NODE_VERSION=24.22.3
WORKDIR /src
# The pinned commit in the input URL is the version authority, and the
# descriptor's `provides` reports what it resolves to. Pin a full commit
# hash — a branch name would float. The comment above the URL names the
# release branch Renovate follows (.github/renovate.json5).
# `nodejs-slim` is nixpkgs' default Node major, so a bump can move the major;
# the version check below catches it.
COPY <<'EOF' flake.nix
{
  # nixpkgs: nixos-26.05
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/7a98f30aef22de7028ea4e3d97e517b3f1c38302";
  outputs = { self, nixpkgs }:
    let
      forAll = f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ]
        (system: f nixpkgs.legacyPackages.${system});
    in {
      nodeVersion = forAll (pkgs: pkgs.nodejs-slim.version);
      packages = forAll (pkgs: { node = pkgs.nodejs-slim; });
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
 && resolved="$($nixcmd eval --raw ".#nodeVersion.${system}")" \
 && if [ "$resolved" != "${NODE_VERSION:?set the version arg}" ]; then \
      echo "pin resolves to node $resolved, descriptor claims $NODE_VERSION" >&2; \
      exit 1; \
    fi \
 && $nixcmd build --no-link --print-out-paths \
      ".#packages.${system}.node^out,npm,corepack" > /tmp/outs
RUN set -eu; \
    set -- $(cat /tmp/outs); \
    mkdir -p /out/nix/store /out/usr/local/bin; \
    cp -a $(nix-store --query --requisites "$@") /out/nix/store/; \
    for part in "$@"; do \
      for b in "$part"/bin/*; do ln -s "$b" /out/usr/local/bin/; done; \
    done; \
    for c in node npm npx; do \
      [ -x "/out/usr/local/bin/$c" ] || { echo "no $c linked from $*" >&2; exit 1; }; \
    done

# The overlay: Node.js plus its pinned closure, landing on any base. No
# ENTRYPOINT: a mixin must not change the workload's launch command.
FROM scratch
COPY --from=build /out /
