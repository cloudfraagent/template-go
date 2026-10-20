# template-go

<!-- markdownlint-disable-next-line MD033 -->
<img src="logo.png" alt="Logo" width="64" height="64" />

[![CI](https://github.com/cloudfra/template-go/actions/workflows/deploy.yaml/badge.svg)](https://github.com/cloudfra/template-go/actions/workflows/deploy.yaml) [![Go Reference](https://pkg.go.dev/badge/github.com/cloudfra/template-go.svg)](https://pkg.go.dev/github.com/cloudfra/template-go) [![codecov](https://codecov.io/gh/cloudfra/template-go/graph/badge.svg?token=UVApxhg6z7)](https://codecov.io/gh/cloudfra/template-go) [![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/cloudfra/template-go/badge)](https://scorecard.dev/viewer/?uri=github.com/cloudfra/template-go)

A starter template for Go projects at Cloudfra, wiring together a
`make`-based build system, cross-platform binaries, Docker images,
Terraform-based deployment, and CI so new services can skip the
boilerplate and start with working infrastructure on day one.

## Features

- **Cross-compilation** — build binaries for every supported OS/arch
  (Linux, Windows, macOS, BSDs, and more) with a single `make` invocation.
- **Signed release binaries** — `make release-binaries` code-signs the
  artifacts it can (all Windows architectures via Authenticode; only
  `linux/386` and `linux/amd64` via an embedded detached signature) with
  a self-signed cert generated on demand, or your own via
  `CODESIGN_CERT`/`CODESIGN_KEY`. Every other platform is copied unsigned.
- **Docker images** — package any binary defined under `cmd/` into a
  container image, either a quick single-arch build or a full
  multi-arch manifest merging every supported Linux/Windows platform.
- **Protobuf/gRPC support** — `proto.mk` and vendored `google_protobuf`
  and `grpc_gateway` definitions under `third_party/` for services that
  need RPC APIs.
- **Terraform deployment** — infrastructure-as-code under `install/terraform`
  for provisioning test and production environments.
- **CI included** — GitHub Actions workflow (`.github/workflows/deploy.yaml`)
  that builds, lints, and tests on every push and pull request, a release
  workflow (`.github/workflows/create-release.yaml`) that publishes the
  binaries and container images when a `v*` tag is pushed, and an on-demand
  one (`.github/workflows/create-temp-release.yaml`) that builds a short-lived
  release package from a `/create-temp-release` comment on a pull request
  (see [Temporary release builds](#temporary-release-builds)).
- **Enforced linting** — `make lint` runs gofmt, gofumpt, golangci-lint,
  revive, hadolint, actionlint, govulncheck, tflint/terraform fmt, and
  trivy config (Terraform misconfiguration scanning), downloading its own
  toolchain so it's reproducible locally and in CI.

## Getting started

```bash
# Clone the repository
git clone git@github.com:cloudfra/template-go.git
# Build binaries for every supported platform
make -j$(nproc)
# Build and run the exampleapp binary for your current platform
make run
```

### Starting a new project

In a repo created from this template, `scripts/template-go/init-project.sh`
replaces the template's placeholders: it sets the Go module path from the
`origin` remote, renames `cmd/exampleapp` (and `internal/exampleapp`,
`proto/exampleapp.proto`) to your binary name, and updates the Makefile,
Dockerfiles and docs to match. It finishes by running `make lint`, which
also fixes the formatting. It prompts for anything it can't infer, such as
the project description, and shows the settings for a final check before
changing anything:

```bash
scripts/template-go/init-project.sh
# or non-interactively
scripts/template-go/init-project.sh --no-confirm --app mytool --description "Does things."
```

Pass `--dry-run` to list the files it would change without touching anything.

## Project layout

```bash
cmd/<app>/          Entry point(s) for each binary (one directory per app)
internal/           Private application and library code
install/terraform/  Infrastructure-as-code for deploying the app
third_party/        Vendored protobuf/gRPC-gateway definitions
build/              Build outputs (binaries, toolchain) - not checked in
```

To add a new binary, create a new directory under `cmd/` with a `main`
package; the build system picks it up automatically.

## Common make targets

| Target                             | Description                                                                                                    |
| ---------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `make` / `make all`                | Build binaries for every supported platform                                                                    |
| `make run`                         | Build and run the exampleapp binary                                                                            |
| `make test`                        | Run the test suite, including JavaScript when `JAVASCRIPT_DIR` is set                                          |
| `make bench`                       | Run benchmarks                                                                                                 |
| `make test-js`                     | Run the project's JavaScript tests (see [JavaScript and browser tests](#javascript-and-browser-tests))         |
| `make tools-js`                    | Install the Playwright release and browsers pinned in `Makefile_javascript.mk`                                 |
| `make test-browser`                | Run the JavaScript browser tests in each headless browser Playwright installs                                  |
| `make browse TARGET=...`           | Open a page in a headless browser: its console output, failures, timings and a screenshot                      |
| `make test-deflake`                | Re-run tests to catch flakes                                                                                   |
| `make lint`                        | Run the full lint suite (see Features)                                                                         |
| `make protos`                      | Generate code from `.proto` definitions                                                                        |
| `make docker-images`               | Build a quick single-arch (`linux/amd64`) Docker image per app, tagged locally                                 |
| `make scan-images`                 | Build a local single-arch image per app and scan it with trivy, failing on HIGH/CRITICAL vulnerabilities       |
| `make images`                      | Build every supported Linux/Windows platform and merge them into one multi-arch manifest per app               |
| `make linux-images windows-images` | Build just the Linux or Windows platform images that `make images` merges                                      |
| `make release-binaries`            | Build release artifacts for every platform, code-signing where supported (Windows, `linux/386`, `linux/amd64`) |
| `make windows-binaries`            | Build Windows binaries only                                                                                    |
| `make presubmit`                   | Run the full suite of checks used in CI (tools, lint, build, test-deflake)                                     |
| `make clean`                       | Remove build outputs                                                                                           |
| `make deps`                        | Download the Go module dependencies pinned in `go.mod`                                                         |
| `make upgrade-deps`                | Upgrade Go module dependencies to their latest releases                                                        |

## Testing

```bash
make test
make bench
```

## JavaScript and browser tests

`Makefile_javascript.mk` adds JavaScript tests, benchmarks and headless-browser
tests. It is inert in the template: `JAVASCRIPT_DIR` is empty, so `make test`
runs only the Go and Terraform suites and the JavaScript targets just say so.
`Makefile_build.mk` includes it, so a project does not include it itself.

To turn it on, set in the project's own `Makefile` (which `sync-template.sh`
preserves; `Makefile_javascript.mk` itself is replaced on a template sync):

```make
JAVASCRIPT_DIR = pkg/myapp/web
JAVASCRIPT_SERVER = build/bin/$(HOST_OS)/$(HOST_ARCH)/myapp$(EXE)
JAVASCRIPT_EXTRA_ENV = APP_PORT=8080
```

The layout it expects under `JAVASCRIPT_DIR` is `*/test/*.test.js` (run on Node
alone), `*/browser/*.browser.js` (driven in a real browser against
`JAVASCRIPT_SERVER`), and `bench.js`, `browserbench.js` and `browse.js` at its
top; each name is a variable in the makefile. `JAVASCRIPT_EXTRA_ENV` is for
whatever else the scripts read from the environment. Setting `JAVASCRIPT_DIR`
also makes `test-js` a prerequisite of `test`, so it runs as part of
`make test` - which CI runs, so a project that turns it on needs Node.js and
npm on its runners.

```bash
make test-js          # Node tests; part of `make test`
make tools-js         # install the pinned Playwright release and its browsers
make browsers         # just the headless browsers
make benchmark-js     # the Node benchmark (bench.js)
make test-browser     # the browser tests, one run per HEADLESS_BROWSERS
make benchmark-browser [BROWSER=firefox]
make browse TARGET=./site [SCREENSHOT=build/page.png]
```

Node.js and npm must already be installed, as the Go toolchain must be.
Playwright and the browsers are downloaded into the toolchain cache
(`TOOLCHAIN_CACHE`, `build/toolchain/` by default) under a directory keyed by
host and version, `linux-x86_64/playwright-1.64.1/`, like every other pinned
tool, so `make clean-cache` empties them along with the rest. The
`PLAYWRIGHT_VERSION` pin is bumped by `scripts/template-go/update-project.sh`
with the toolchain pins, and `make tools-js` installs what the pin names.
Chromium and Firefox work on a plain Linux install; WebKit needs system
libraries only root can add (`playwright install-deps webkit`), so it is opt-in
with `make test-browser HEADLESS_BROWSERS=webkit`. `test-browser` is
deliberately not part of `make test`: it downloads browsers, which the Go test
suite shouldn't need.

A project that had a `Makefile_javascript.mk` of its own before the template
shipped one picks this file up on the next `sync-template.sh`, and drops its
`include Makefile_javascript.mk` line: `Makefile_build.mk` brings the file in,
and the settings above belong in its `Makefile` either way.

## Simulating CI locally

[`gh act`](https://github.com/nektos/gh-act) (a `gh` CLI extension wrapping
[nektos/act](https://github.com/nektos/act)) runs this repo's actual
`.github/workflows/*.yaml` files locally in Docker, rather than
reimplementing CI's logic elsewhere:

```bash
gh extension install nektos/gh-act
gh act pull_request -W .github/workflows/reviewdog.yaml --secret GITHUB_TOKEN=$(gh auth token)
```

**Known limitations, both confirmed by hand:**

- `deploy.yaml` (the main build/lint/test pipeline) targets
  `runs-on: [self-hosted, ...]` runners, which `act` can't resolve without
  an explicit `-P <label>=<image>` mapping.
- `reviewdog.yaml` parses and its jobs really execute (pulls the real
  action code, runs it in Docker) - but steps that call back to the GitHub
  API, like reviewdog posting check results, need a real `GITHUB_TOKEN`
  *and* correct repo/event context to fully succeed, not just the token
  shown above.

## Code signing

`make release-binaries` code-signs the release artifacts under
`build/release/` where signing is supported, and copies everything else
unsigned:

- **Windows** (all architectures) — Authenticode-signed with `osslsigncode`.
- **`linux/386` and `linux/amd64`** — get a detached CMS/PKCS7 signature
  embedded in a `.cloudfra_signature` ELF section via `objcopy`.
- **Everything else** (the remaining Linux architectures — arm, arm64,
  mips\*, ppc\*, riscv64, loong64, s390x — plus darwin and the BSDs) is a
  plain unsigned copy. Debian/Ubuntu's `binutils` package ships `objcopy`
  built with only the x86 BFD backends, so it can't embed a signature
  section into non-x86 ELF binaries (see `LINUX_OBJCOPY_SIGNABLE_PLATFORMS`
  in the `Makefile`).

Both signing paths require `osslsigncode`, `openssl`, and `binutils`
(`objcopy`) to be installed — see the "Install Signing Dependencies" step
in `deploy.yaml` for the packages CI installs.

By default the cert/key pair is generated on demand at
`build/certs/codesign.{crt,key}` using
[`certtool`](https://github.com/cloudfra/certtool) (self-signed, fetched
automatically as part of the toolchain). To sign with your own
certificate instead, point `CODESIGN_CERT`/`CODESIGN_KEY` at existing
files:

```bash
make CODESIGN_CERT=/path/to/cert.pem CODESIGN_KEY=/path/to/key.pem release-binaries
```

## Temporary release builds

`.github/workflows/create-temp-release.yaml` ("Create Temporary Release")
builds the release package without publishing anything, so a change can be
handed to a tester or a customer before it is merged and tagged. Comment
`/create-temp-release` on a pull request, or start it manually from the
Actions tab with "Run workflow":

```bash
gh pr comment <pr> --body '/create-temp-release'
```

The job builds `build/packages/release.tar.gz` — the same target
`make release-binaries` fills, so the binaries inside are code-signed where
the platform supports it — and uploads it as the `release.tar.gz` artifact,
kept for 1 day and stored as the tarball itself rather than re-packed:

```bash
tar -xzf release.tar.gz
```

Only `linux/amd64` and `windows/amd64` are built: the workflow's `MAKEFLAGS`
clears `NICHE_PLATFORMS` and narrows `LINUX_PLATFORMS`,
`WINDOWS_PLATFORMS` and `RELEASE_PLATFORMS` to those two, which is what fits
the job's 30-minute timeout on a plain `self-hosted` Linux runner (the
`large` labels are reserved for `deploy.yaml` and `create-release.yaml`).

What it does *not* do is publish: nothing is attached to a GitHub release and
no container images are pushed, unlike the tag-triggered
`create-release.yaml`. Two things about the comment trigger are worth knowing
before relying on the artifact:

- The code it builds is the pull request that asked for it - the checkout
  step resolves `refs/pull/<n>/head` for the commented pull request, not the
  branch it was commented on. The *workflow run* is still resolved against
  the default branch, so an edit to `create-temp-release.yaml` itself only
  takes effect for comment triggers once it is merged to `main`.
- The trigger is a substring match on a newly created comment, so a comment
  quoting `/create-temp-release` in review discussion starts a run too. Since
  that run compiles the pull request's code on a self-hosted runner, the job
  only proceeds for a commenter whose `author_association` is `OWNER` or
  `MEMBER` - a member of the organization that owns the repo. An outside
  collaborator's command comment is ignored.

## Deployment

Infrastructure is managed with Terraform under `install/terraform`:

```bash
cd install/terraform
terraform init
terraform plan -var=gcp_project_id=<your-project-id> -var=testing=true
terraform apply -var=gcp_project_id=<your-project-id> -var=testing=true
```

## GitHub repository setup

`scripts/template-go/configure-github-repo.sh` applies the GitHub repository
settings this template expects (branch cleanup on merge, auto-merge, Dependabot
alerts/security updates, secret scanning, branch protection on `main`,
etc.), so a repo created from this template can be brought in line with
one command instead of clicking through Settings by hand. It infers
`OWNER/REPO` from the `origin` remote, so it's enough to just run:

```bash
scripts/template-go/configure-github-repo.sh
```

Pass `--repo OWNER/REPO` to target a different repository instead, or
`--dry-run` to print what it would change without touching anything.

It's idempotent, and settings unavailable on a given plan (e.g. branch
protection or secret scanning on a private repo without GitHub Advanced
Security) are skipped with a warning rather than failing the run.

## License

Licensed under the [Apache License, Version 2.0](LICENSE).
