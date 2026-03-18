# SERS Releases

Public distribution repo for packaged SERS artifacts.

This repo is for release assets and machine-readable indexes. It is not the
main source repository.

## What Is Here

- GitHub Releases with packaged binaries and toolchains
- a `gh-pages` branch serving channel indexes under `toolchains/<channel>/index.toml`
- bootstrap installers for the `sers` CLI

## Which Asset Is Which

Product releases such as `dev-0.1.0`, `rc-0.1.0`, or `v0.1.0` can contain:

- `install.sh`
  Linux/macOS bootstrap installer. Installs the `sers` CLI, then installs and
  activates a matching toolchain.
- `install.ps1`
  Windows bootstrap installer. Same purpose as `install.sh`, but for PowerShell.
- `sers-cli-<version>-<platform>.tar.gz`
  Standalone `sers` command-line tool.
- `sers-toolchain-<version>-<platform>.tar.gz`
  Matching compiler/toolchain payload for Project/source builds.
- `sers-runtime-<version>-<platform>.tar.gz`
  Native runtime package.
- `sers-sdk-<version>-<platform>.tar.gz`
  Managed/.NET SDK package.
- `sers-toolchains-<version>-index.toml`
  Exact-version toolchain index consumed by the CLI.
- `sers-release-manifest-<version>.toml`
  Machine-readable map of packaged product assets.
- `sers-runtime-...-manifest.toml`
  Machine-readable runtime package metadata.
- `sers-sdk-...-manifest.toml`
  Machine-readable SDK package metadata.

Compiler-dist releases such as `compiler-dist-dev-0.1.0` are internal packaging
inputs for the SERS release pipeline. They are not the normal end-user entry
point.

## Versioning

Release tags follow channel-aware versioning:

- stable product release: `vX.Y.Z`
- rc product release: `rc-X.Y.Z`
- dev product release: `dev-X.Y.Z`
- stable compiler-dist release: `compiler-dist-vX.Y.Z`
- rc compiler-dist release: `compiler-dist-rc-X.Y.Z`
- dev compiler-dist release: `compiler-dist-dev-X.Y.Z`

Channel indexes live at:

- `https://<owner>.github.io/<repo>/toolchains/dev/index.toml`
- `https://<owner>.github.io/<repo>/toolchains/rc/index.toml`
- `https://<owner>.github.io/<repo>/toolchains/stable/index.toml`

The CLI can either:

- install an exact version from a versioned index
- install the current channel selection from the channel index

## Typical Usage

Inspect published toolchains:

```bash
sers toolchain available --index-url https://herki18.github.io/sers-releases/toolchains/dev/index.toml
```

Install a pinned version:

```bash
sers toolchain install 0.1.0 --index-url https://github.com/herki18/sers-releases/releases/download/dev-0.1.0/sers-toolchains-0.1.0-index.toml
sers toolchain alias set stable 0.1.0
sers toolchain use stable
```

Bootstrap from the published installer:

```bash
curl -fsSL https://github.com/herki18/sers-releases/releases/download/dev-0.1.0/install.sh | bash
```

## Why There Are PowerShell Scripts

The release repo is cross-platform. `install.ps1` exists so Windows machines can
install the same CLI + toolchain flow that `install.sh` provides on Unix-like
systems.

## Where The CLI Is

The CLI is the `sers-cli-<version>-<platform>.tar.gz` asset in product releases.
The installer scripts download that archive first, then use the CLI to install
the matching toolchain.

## Why There Are Manifests

The manifest files are machine-readable release metadata. They exist so tools do
not need to scrape human release notes.

Examples:

- the CLI reads toolchain indexes to discover which archive matches a version,
  channel, and platform
- packaging/build systems can read release manifests to locate runtime/SDK
  assets precisely
- hosts can validate that a downloaded runtime/SDK package matches the expected
  version/platform

## About GitHub “Source Code” Archives

GitHub automatically adds `Source code (zip)` and `Source code (tar.gz)` to any
tagged release. Those archives are GitHub-generated snapshots of this
distribution repo, not curated SERS product assets.

If you need packaged artifacts, use the explicit release assets listed above,
not GitHub’s automatic source snapshots.
