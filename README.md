# is_web_address_vocabulary

Web addresses as values that can't name somewhere other than where they
were decided to go, with their JSON. It holds types and does nothing, and
depends on nothing but `checked_json`, for reading that JSON.

- `Origin`: an http(s) site, scheme, host and port only. `Origin.parse`
  returns null for anything carrying a path, query, fragment or
  credentials.
- `WebPath`: a path on an origin, made only by `parse`, which returns null
  unless the path is exactly what will be sent: a leading `/`, no
  authority, no `..`, `@` or `#`, and nothing a URI parser or a second
  decode would rewrite.
- `PathPrefix`: the start of the paths something may reach, compared by
  canonical segments, so `19:` and `19%3A` are the same segment. `/` is the
  whole site.
- `AddressPrefix`: an `Origin` and a `PathPrefix` on it, such as where a
  trajectory's replies go or how far a fetch grant reaches.
- `PathSegment`: a name, such as a file name the model chose, sent as
  exactly one path segment. `parse` takes the name as written, not as
  escaped. It allows printable ASCII but `/`, `\`, `:`, `?` and `#`, and outside
  ASCII only letters, marks, decimal digits, spaces, dashes, brackets,
  connectors, quotes and currency signs, none of which Unicode
  compatibility folding turns into structure. It also refuses a name over
  `PathSegment.mostCodeUnits` (255), one of only spaces, dots and marks,
  one with a `%` before a letter or digit, and one whose escaped form isn't
  a `WebPath`.
- `PathTemplate`: a `WebPath` with named holes in its path, such as
  `/me/drive/root:/Reports/{name}.docx:/content`. `fill` puts a
  `PathSegment` in each hole as exactly one segment; `matchPath` is its
  inverse on the path, ignoring the query, and accepts one spelling per
  name, so `fill(matchPath(p))` is `p` when `p`'s query is the template's.

Each has an `encodeX` / `decodeX` pair. A decode takes the checked_json
`JsonValue` it reads and throws a `JsonFieldException` naming the path the
read took to it (`grant.to[2]`), never the value. An `AddressPrefix` is
`{"origin": "https://…", "pathPrefix": "/…/"}`.

`is_effects` re-exports all of this, so its `AddressPrefix` and this one
are the same type.
