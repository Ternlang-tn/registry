# Security advisories

One file per advisory, `ID.txt`, where `ID` is `TERN-YEAR-NNNN` (uppercase letters, digits,
and `-`; 3 to 40 characters):

```text
package: csvkit
versions: < v1.2.3
fixed: v1.2.3
summary: quoted fields could run past the end of a row and read the next one
```

- `package:` the index name of the affected package.
- `versions:` the affected versions: `< vX.Y.Z` (every version before that one), or a comma
  list of exact versions or 40-hex commits (`v1.0.0, v1.0.1`).
- `fixed:` the first fixed version, or `none`.
- `summary:` one line, at most 300 bytes: what goes wrong and for whom.

The mirror serves every advisory at `GET /advisories` (these four lines prefixed with `id:`, a
blank line after each), marks affected versions on the package's page, and `tern audit`
reports them for the versions in `tern.lock`. `tools/check.tn` validates new advisories.

Advisories are never deleted; a wrong one is corrected in place.
