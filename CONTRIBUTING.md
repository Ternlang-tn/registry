# Adding a package

Open a pull request that adds one file, `packages/NAME.txt`:

```text
url: https://github.com/someone/tern-csv
description: CSV reading and writing, RFC 4180
keywords: csv tsv parsing
```

`NAME` is what programs will `import`. CI runs `tools/check.tn` on the pull request; a
maintainer reviews it, and merging it makes `tern add NAME` work.

## The rules

**The name**

- matches `^[a-z][a-z0-9_]{1,39}$` (2 to 40 characters: lowercase letters, digits, `_`);
- isn't a standard-library module or first-party package (`tern search` lists them: `fs`,
  `json`, `roost`, `sqlite`, ...), nor an old name of one (`web`, `db`);
- isn't within one edit (an inserted, deleted, or changed character, or two neighbours
  swapped) of an existing package or a standard / first-party module, and isn't equal to one
  after removing every `_`. So `jsn`, `json_`, `csv_kit` next to `csvkit`, and `requets` next
  to `requests` are refused. If your name is refused and you believe it's legitimate, say so
  in the pull request; a maintainer decides.
- First come, first served, but a name describes what the package does; squatting names
  without a working package gets the entry removed.

**The entry**

- `url:` is `https://` + a host the mirror serves (github.com, gitlab.com, codeberg.org,
  bitbucket.org, git.sr.ht) + the repository path: no port, user, query, fragment, `..`, or
  trailing `/`. One entry per repository.
- `description:` is one line of at most 120 bytes. `keywords:` (optional) are words of
  lowercase letters, digits, and `_`, at most 100 bytes in all. No other keys.

**The repository**

- Its top level holds `NAME.tn`, which starts with a header comment documenting the API: one
  line per public function with its signature. That comment is what `tern add` shows, the
  package page renders, and people and LLMs read.
- Versions are `vMAJOR.MINOR.PATCH` tags (pre-releases like `v1.0.0-rc.1` are allowed and
  never picked as latest). Never move or delete a published tag: the mirror keeps serving the
  first thing it saw, records the move as a conflict, and users' lock files will refuse the new
  code. Fix a bad release by tagging a new version.
- Only regular files: no symlinks, submodules, paths with `..`, `.git`, non-ASCII or
  control characters, or `\ : * ? " < > |`, no two paths that differ only in case, at most
  5000 files and 20 MB in all. Keep binaries and test data small or elsewhere.
- `*_test.tn` files are its tests; `tern test` in the repository should pass. They aren't
  part of the package's capabilities, and the registry never runs them.
- Imports decide the package's **capabilities**, shown on its page and by `tern audit`:
  `net`, `fs`, `os`, `db`, `c` (an `extern` block), and `dep:NAME` for other packages. Don't
  import what you don't use; a string library that asks for `net` will be questioned.

**Changing or removing an entry**

- A pull request that changes an entry's `url:` (the repository moved) or removes an entry
  needs a maintainer's explicit review (check.tn exits with status 2). Show that the owner of
  the old repository agrees: a note in its README or a comment from its owner on the PR.
- A removed name isn't automatically free: a maintainer decides whether it may be reused, and
  check.tn refuses names that look like one removed in the same pull request.

## Reporting a vulnerability

Open a pull request adding `advisories/ID.txt` (see [advisories/README.md](advisories/README.md)),
or, for something not yet public, contact the maintainers privately first.

## Checking locally

```sh
tern run tools/check.tn -- --base origin/main --fetch
```

`--fetch` downloads your repository's newest tag through the mirror's own code and prints
its h1 hash and capabilities. It never runs your code.

## Maintainer checklist

- CI is green (or exit 2 is explained: a moved repository's owner confirmed it).
- The name is honest and not confusable with an existing one in ways check.tn can't see
  (homophones, a well-known project in another language).
- The capabilities make sense for what the package says it does.
- Skim the code of a first version: the index can't vouch for more than that.
