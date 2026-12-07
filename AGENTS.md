# AGENTS.md

Guidance for coding agents working in this repository.

Kits for Docker Sandboxes (`sbx`), all in the v3 kit format. What a kit is,
the kit index, usage, validation and CI are in `README.md`; read it before
changing a kit.

## Commands

```bash
./scripts/test-kit.sh <kit> -v               # build + kit-tck conformance (what CI runs)
./scripts/test-kit.sh --validate-only <kit>  # build only; checks the descriptor, needs no kit-tck
./scripts/lint-kit.sh <kit>                  # shellcheck + yamllint (.yamllint.yml)
./scripts/discover-kits.sh                   # list kits (dirs with <dir>/<dir>.yaml)
```

There is no separate descriptor validator: the kit frontend validates during
`docker buildx build -f <kit>/<kit>.yaml <kit>`, so a successful build is the
check. Running a kit in a real sandbox (`sbx run`, `--inspect`) needs
`/dev/kvm` and is done by hand, not in CI.

## How a pinned version flows through a kit

A version lives in several places that must agree, and the build proves it:

- descriptor: `args.version.default` with `buildArg: <NAME>_VERSION`, and
  usually `provides: ["<tool>@${{ kit.args.version }}"]`
- recipe: `ARG <NAME>_VERSION`, usually with the same default (so a bare
  `docker build` still gets a real version), then a check that the installed
  tool's `--version` matches it, which fails the build on a mismatch
- the kit's README, which often repeats the default

`nix` and `devbox` pin a nixpkgs commit instead, from the stable release
branch named in the `# nixpkgs: nixos-YY.MM` comment directly above it (keep
the two lines together: the Renovate regex needs both), and check the
resolved tool versions against `EXPECTED_*_VERSION` in the recipe and
`provides` in the descriptor.

## Keep `.github/renovate.json5` in step with every edit

Renovate opens the version bumps; Dependabot keeps only the GitHub Actions.
Renovate finds pins through `# renovate:` markers and regex managers, so an
edit that adds, moves, renames or rewords a pin can silently drop it from
tracking. With every change to a kit, recipe or README, check whether
`.github/renovate.json5` or a marker needs to change in the same commit:

- New or changed pin: a `# renovate: datasource=<ds> depName=<name>` marker
  on the line directly above `default: "x.y.z"` or `ARG NAME=x.y.z`, with the
  same `depName` on the descriptor's and the recipe's copy.
- A README that repeats a pinned default: a regex manager for it, with the
  kit's `depName` and datasource. Rewording a sentence a manager matches means
  updating its `matchStrings`.
- New upstream source or version format: a `customDatasources` entry or a
  `packageRules` entry (e.g. `extractVersion` for `v`-prefixed tags).
- New, renamed or removed kits and files: check `managerFilePatterns`, and
  remove markers, managers and rules that only served a removed pin.
- `FROM` lines are tracked by the stock Dockerfile manager; do not pin a
  suffix like `-alpine3.NN` that Renovate cannot move.

Keep the config's comments and the README's "Keeping pins current" section
accurate. Validate after editing the config:

```bash
npx --yes --package renovate -- renovate-config-validator .github/renovate.json5
```

## Third-party material

Directories with a `NOTICE.md` (`scripts/`, `claude-ollama/`, vendored skills
under `base-skills/skills/`) carry upstream code, mostly from
docker/sbx-kits-contrib. When modifying such a file, list the change under
"Modified for alakae/sbx-kits" in that directory's `NOTICE.md`.
Vendor new external skills as `.claude/skills/vendor-skill/SKILL.md`
describes.
