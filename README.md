# The Tern package registry

This repository is two things:

1. **The package index**: `packages/NAME.txt` maps a short name to a git repository, and
   `advisories/` holds security advisories. `tern add NAME` and `tern search` read it.
2. **The mirror** (`server/`): an HTTP server that fetches a package version from its git
   repository once, checks it, records its content hash and capabilities, and serves that
   same content forever. `tern get` fetches through it, and `tern audit` checks against it.

A package is a git repository whose top level holds `.tn` files, documented by the header
comment at the top of `NAME.tn`; its versions are its `vX.Y.Z` tags. Nothing is uploaded here:
the index only names repositories, and the mirror only copies what their tags point to.

## Trust model

What you trust, and what you don't:

- **You trust** the index's maintainers (they review each pull request) and the mirror's
  operator (it serves the bytes). You don't have to trust a package author beyond the code
  you chose to import, and you never have to trust the author's later behaviour: a version,
  once recorded, can't change.
- **The mirror is a transparency log of first sight.** The first fetch of (url, version) is
  written to the append-only `sums.log` as `url version commit h1-hash time`. From then on the
  mirror serves that and only that, and `tern.lock` records the same hash, so a build later,
  on another machine, from the mirror or straight from git, gets the same bytes or fails.
- **Package code never runs here.** Fetching, checking, hashing, and serving read files; they
  never build, test, or execute anything from a package, and Tern has no install scripts,
  build scripts, or post-install hooks for a package to hide code in. Compiling your program
  runs no package code either: Tern has no macros, build scripts, or compile-time execution.
  C reached through an `extern` block is compiled into your program (it runs when your
  program runs, like any imported code), and it shows as the `c` capability.

## Threats and what stops them

| Threat | Defence |
|---|---|
| **Moved tags**: an author (or an attacker with their account) re-points `v1.2.0` at other code | The first fetch is cached forever; `sums.log` wins over upstream. A tag seen pointing elsewhere is logged as a warning and listed at `GET /conflicts`; the recorded version keeps being served, and a lost cache refuses to re-fetch a version whose commit or hash no longer matches. `tern.lock` pins the h1 hash too. |
| **Compromised repository**: new malicious versions | Existing versions can't change (above). New versions show their **capabilities**: a string package gaining `net` or `os` is visible in `tern audit` and on its page. Advisories (`advisories/`) mark bad versions. |
| **Typosquatting**: `requets`, `json_`, `r00st` | `tools/check.tn` refuses a new name within one edit (insert, delete, substitute, or swap) of any existing package or standard / first-party module, or equal to one after removing `_`, and any std / first-party name. Every addition is a reviewed pull request. |
| **Name hijacking**: an entry re-pointed at a new owner, or a removed name re-registered | Changing an entry's `url:` or removing an entry exits with status 2: a maintainer must confirm it. A new name that looks like a *removed* one is refused too. Two names can't point at the same url. The mirror doesn't follow HTTP redirects (a renamed and re-registered repository can't silently take over the old URL). |
| **Archive path tricks**: `../../.bashrc`, absolute paths, symlinks to `/etc/passwd`, `.git/hooks`, files differing only in case, device files | A package is rejected if its tree has a symlink, a submodule, anything but regular files, a `..` or `.` segment, an absolute path, a `.git` segment at any depth, a control or non-ASCII byte or `\ : * ? " < > \|` in a path, two paths equal up to case, a path a tar header can't hold, more than 5000 files, or more than 20 MB of files. git's object checks (`transfer.fsckObjects`) are on as well. The tar the mirror serves is built by the mirror: sorted regular files only, mode 0644, owner 0, time 0, so its contents are exactly the hashed files. |
| **Install-script attacks** | Tern has none; see the trust model. Tests (`*_test.tn`) are never run by the mirror or by `check.tn`. |
| **Injection through the mirror's inputs** | URLs must be `https://` + a lowercase DNS name on the allowed-hosts list (no IP address, port, user info, or `localhost`) + `/`-separated segments of `[A-Za-z0-9._-]` (no segment starts with `-` or `.`, no `..`, query, or fragment). Versions must be `vMAJOR.MINOR.PATCH[-pre]` or a 40-hex commit. git runs with an argument list (no shell), a `--` before every URL, protocols other than https refused (`protocol.allow=never`, `GIT_ALLOW_PROTOCOL`), no system or user git config, no credential prompts or helpers, no hooks, a timeout, and a size limit, in a fresh scratch directory per fetch. |
| **Server-side request forgery** | Only the allowed hosts (default `github.com gitlab.com codeberg.org bitbucket.org git.sr.ht`) are ever contacted; IP literals and single-label names can't be expressed. |
| **Denial of service** | At most `MAX_FETCHES` git processes at once; concurrent requests for one version share one fetch; failures are remembered for `FAIL_TTL_S`; tag lists are cached for 10 minutes; a clone over `MAX_REPO_MB` is killed while it downloads; per-IP rate limit; bounded connections. The home page never contacts upstream. |
| **Script in package text** | Every package-provided string (description, header comment, advisory text) is HTML-escaped, and pages are served with `Content-Security-Policy: default-src 'none'` (no scripts at all). |

What this does **not** defend against: a malicious *first* version (review the code you
import, and read its capabilities), a malicious maintainer of this index, or a compromised
mirror operator (the lock's hashes catch the operator changing a version you already locked,
not a version you've never fetched).

## How `tern` uses it

- `tern search WORD` and `tern add NAME` read `packages/` (point `TERN_INDEX` at a checkout of
  this repository or its git URL).
- `tern add NAME` picks the newest `vX.Y.Z` tag, then `tern get` fetches it through the mirror
  (`/mod/<url>/@v/<v>.info` and `.tar`), checks that the h1 hash of the files it unpacked
  equals the info's, and records `name url version commit h1 caps` in `tern.lock`.
- `tern audit` compares the lock's hashes with the mirror's `/sum/...` lines, lists each
  dependency's capabilities, and reports advisories from `GET /advisories`.

### The shared definitions

These must be computed identically by the mirror and by `tern`:

- **Package files**: every regular file in the package's tree, recursively, excluding the
  `.git` directory; paths relative to the root, `/`-separated, no leading `./`.
- **h1**: sort the files by path (byte order); summary = for each file
  `hex(sha256(bytes)) + "  " + path + "\n"`; hash = `"h1:" + hex(sha256(summary))`, lowercase.
  The bytes are the git blobs (no end-of-line or other `.gitattributes` conversion).
- **Capabilities**: from every non-test `.tn` file (at any depth; `*_test.tn` excluded), the
  sorted, comma-joined set of `net` (imports roost, web, http, net, tls, grpc, pg, redis, queue, ternq,
  or sentry), `fs`, `os`, `db` (sqlite or db), `c` (an `extern` block), and `dep:NAME` for any
  other import that isn't a standard or first-party module. Only lines that start with
  `import X`, `from X import`, or `extern` count.

## The mirror protocol

`<u>` is the repository URL percent-encoded as one path segment (`https%3A%2F%2Fgithub.com%2Fa%2Fb`);
`<v>` is `vMAJOR.MINOR.PATCH[-prerelease]` or a 40-hex commit.

| Request | Response |
|---|---|
| `GET /mod/<u>/@v/list` | the repository's version tags (plus any version already cached), one per line, in semver order |
| `GET /mod/<u>/@latest` | the `.info` of the newest non-prerelease version |
| `GET /mod/<u>/@v/<v>.info` | `{"version", "commit", "hash": "h1:...", "caps", "time"}` (time: RFC 3339, first fetch) |
| `GET /mod/<u>/@v/<v>.tar` | a tar of exactly the package files, sorted, regular files only |
| `GET /sum/<u>/<v>` | `<v> <commit> h1:...`, as first recorded |
| `GET /` | the index's packages: name, description, capabilities of the newest *cached* version |
| `GET /p/NAME` | the package: its API (the header comment of `NAME.tn` at the latest version), versions, capabilities, advisories |
| `GET /advisories` | every advisory as text: `id:`, `package:`, `versions:`, `fixed:`, `summary:` lines, a blank line after each |
| `GET /conflicts` | `time url version recorded-commit upstream-commit` per moved tag seen |

Errors are `{"error": "..."}` with status 404 (unknown or invalid input, a rejected package,
an upstream that doesn't have it) or 503 (busy, upstream timed out); never a stack trace.
A commit fetched as a version is its own version string (`"version": "<40 hex>"`).

## Running the server

```sh
tern build server/main.tn -o registry-server
PORT=8080 DATA_DIR=/var/lib/tern-registry INDEX_DIR=. ./registry-server
```

| Variable | Default | |
|---|---|---|
| `PORT` | 8080 | |
| `DATA_DIR` | `data` | the cache: `mod/`, `sums.log`, `conflicts.log`. Back it up; never edit `sums.log`. |
| `INDEX_DIR` | `.` | a checkout of this repository (`packages/`, `advisories/`); `git pull` it to update |
| `UPSTREAM_TIMEOUT_S` | 60 | per git command |
| `ALLOWED_HOSTS` | `github.com,gitlab.com,codeberg.org,bitbucket.org,git.sr.ht` | `*`: any public DNS name |
| `MAX_FETCHES` | 4 | git processes at once |
| `MAX_REPO_MB` | 100 | a fetch (depth 1) bigger than this is stopped |
| `LIST_TTL_S` | 600 | how long a tag list is reused |
| `FAIL_TTL_S` | 60 | how long a failed fetch is remembered |
| `RATE_LIMIT` | 20 | requests per second per client IP (burst 5x; 0: off) |
| `ALLOW_FILE_URLS` | off | `1` serves `file:///` upstreams: **tests only** |

It needs `git` on `PATH` and nothing else. `registry-server inspect URL VERSION|latest [NAME]`
fetches one version into a scratch directory and prints its commit, h1, and capabilities
(`check.tn --fetch` uses it).

The `Dockerfile` is a deployment sketch: build the binary with
`tern build server/main.tn -o registry-server --target linux-static`, then `docker build .`.
Run it behind a TLS-terminating proxy, with `DATA_DIR` on a persistent volume.

## Checking the index

```sh
tern run tools/check.tn                                   # every entry
tern run tools/check.tn -- --base origin/main             # a pull request: new names, url changes, removals
tern run tools/check.tn -- --base origin/main --fetch     # ... and fetch new or changed packages
```

Exit status 0: fine; 1: errors; 2: a maintainer must review (a url changed or an entry was
removed). `check.tn` never runs package code, including tests: CI may run a package's
`tern test` separately in a sandbox without secrets or network, but that's not part of the
check. The workflow runs the base branch's copy of `check.tn`, so a pull request can't weaken
the check it is judged by.

## Tests

```sh
tern test          # 24 tests: the protocol, hashes, immutability, hostile repositories and input, check.tn
```

They use local bare git repositories as upstreams (`ALLOW_FILE_URLS`) and a server on a free
port; nothing touches the network.

## Layout

```text
packages/            the index: NAME.txt per package
advisories/          ID.txt per advisory (see advisories/README.md)
tools/check.tn       the index validator CI runs on pull requests
server/main.tn       the mirror's entry point (serve, inspect)
server/registry/     the mirror: validate.tn (inputs), git.tn (fetching), package.tn (rules,
                     h1, capabilities, tar), store.tn (the immutable cache), index.tn, web.tn
server/*_test.tn     tests; server/testkit/ their helpers
.github/workflows/   CI for pull requests
Dockerfile           a deployment sketch
```

## License

MIT or Apache-2.0
