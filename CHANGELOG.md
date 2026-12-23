# Changelog

## 0.4.5

- `PathSegment.parse` refuses `?` and `#`. 0.4.4 refused what NFKC folds to
  them but allowed the characters themselves, escaped as `%3F` and `%23`.
  A server that decodes `%3F` before reading the path, as Graph does
  `%2F`, would start the query inside the name: a write to
  `a%3Fb.docx:/content?@microsoft.graph.conflictBehavior=fail` would leave
  `conflictBehavior` unread and replace a file it was only allowed to
  create.
- Cost: a document whose name holds `#`, which SharePoint allows, can't be
  read or written through a `{name}` hole. SharePoint already refuses `?`
  in a name. Whether Graph decodes `%3F` and `%23` hasn't been tested.

## 0.4.4

- `PathSegment.parse` allows a set of characters rather than refusing a
  list: printable ASCII but `/`, `\` and `:`, and outside ASCII only
  letters, marks, decimal digits, spaces, dashes, brackets, connectors,
  quotes, currency signs and the zero-width non-joiner and joiner. 0.4.3's
  list missed characters that NFKC folds to structure, such as U+FE30 (to
  `..`), U+FE13 (to `:`) and U+2100 (to `a/c`); none in the allowed
  categories does, and a character newer than the SDK's Unicode tables is
  refused.
- A `%` before a letter, digit or mark in any script is refused: `a%3Ab`
  decodes twice to Graph's `:` separator, and `%` with fullwidth digits
  folds to an escape. `50%.docx` and `100% done` still pass.
- A name of only spaces, dots and marks is refused, since a server that
  trims trailing spaces and dots reads it as an empty segment.
- Emoji and other symbols (`©`, `½`), and punctuation outside ASCII that
  isn't a dash, bracket, connector or quote (`•`, `§`, `…`, `・`, `。`), are
  now refused, so an existing document whose name holds one can't be read
  or written through a `{name}` hole.

## 0.4.3

- `PathSegment`: a name, such as a file name the model chose, sent as
  exactly one path segment. `parse` takes the name as written and refuses
  an empty name, one of only dots, one over `PathSegment.mostCodeUnits`
  (255 UTF-16 code units), one holding `/`, `\`, `:`, a fullwidth or other compatibility
  form of a dot, slash, backslash or colon, a C0 control, DEL, a
  C1 control, U+FEFF or a lone surrogate, and one whose escaped form isn't
  a `WebPath`.
- `PathTemplate`: a `WebPath` with `{name}` holes in its path, text fixed
  beside a hole (`{name}.docx`) and an optional fixed query. `fill` puts
  each `PathSegment` in as one escaped segment, or gives null when the
  result isn't a `WebPath`; `matchPath` is its inverse and accepts one spelling
  per name, ignoring the query, so `fill(matchPath(p))` is `p` when `p`'s query is the template's.
- `encodePathSegment` / `decodePathSegment` and `encodePathTemplate` /
  `decodePathTemplate`.

## 0.4.2

- A host whose escapes decode to anything outside ASCII is refused, as a
  host written outside ASCII already was. It used to be lowercased first,
  and Dart's lowercasing turns some of it into ASCII:
  `https://%E2%84%AA.example` (U+212A KELVIN SIGN) was accepted as
  `https://k.example`, and on the VM `https://%C4%B0.example` (U+0130) as
  `https://i.example`. The request went to the host it was compared as,
  but U+0130 names a different host under the URL Standard (an `xn--`
  name), so a rule granting `https://i.example` matched an address whose
  writer meant another site.

## 0.4.1

- A decoder no longer wraps checked_json's `asParsed` in a catch of its
  own: `asParsed` already turns whatever a parser throws into a refusal
  carrying only the path and the phrase, and a test here fails if a
  checked_json release stops doing that. A bug in `decodeAddressPrefix`'s
  own code now surfaces as itself instead of as a refusal.
- `%` escapes are decoded here without `Uri.decodeComponent`, which throws
  on a malformed escape and drops a byte order mark that starts the text.
  So a path prefix segment starting `%EF%BB%BF` keeps it, as the URL
  Standard does (`/a/` no longer covers `/%EF%BB%BFa/x`), and a host
  holding one is refused, as any non-ASCII domain is.

## 0.4.0

Breaking: move to `^0.4.0` and `checked_json: ^0.7.0`. Every decoder takes
a checked_json `JsonValue`, so a dependent moves with it.

- Nothing here changes in shape: the decoders and encoders are the same.
- A decoder now also refuses what checked_json 0.7.0 refuses where the
  value came from: whole numbers from 2^53 to 1e21, strings with a lone
  surrogate or a noncharacter, and more than 1,000,000 values in all. A
  `JsonObject` sorts its keys, so `decodedFields` positions count in
  sorted order.

## 0.3.0

Breaking: every decoder takes a checked_json `JsonValue` and no field name.
Move to `^0.3.0` and `checked_json: ^0.6.0`.

- `decodeOrigin`, `decodeWebPath`, `decodePathPrefix` and
  `decodeAddressPrefix` take the `JsonValue` they read. Their `field`
  parameter is gone: a refusal names the path the read took to the value
  (`json.path`), built from the keys and positions the reading code
  used. Read a field by a literal key, `r.value('origin')` inside
  `strictly`, never by a key the sender sent: an object keyed by the
  sender is read with `decodedFields`, which names a field by position.
  A plain value goes through `JsonValue.parse(x)`, whose path starts
  empty, so a refusal names only the steps read from there.
- A refusal is a `JsonFieldException` in checked_json's wording:
  `` `grant.origin` is not an origin `` where it said
  `grant.origin: not an origin`.
- `decodeAddressPrefix` refuses an unexpected key by count, never by name.
- Anything thrown below a decoder still leaves as a refusal of the value
  being read, carrying nothing of what was thrown.

## 0.2.1

- `HttpsOrigin`: an `Origin` whose scheme is https, for a site a secret or
  a token may travel to. `HttpsOrigin.of(origin)` and
  `HttpsOrigin.parse(raw)` return null for anything else; `.origin` gives
  the plain `Origin` back. It is equal only to another `HttpsOrigin`, so a
  `Set<HttpsOrigin>` asked about a plain `Origin` answers false: narrow
  with `of` first. Nothing existing changes.

## 0.2.0

Breaking: `Origin`'s `==` now compares canonical hosts, and `Origin.parse`
refuses hosts and ports it used to accept. Move to `^0.2.0`.

- `Origin` keeps its host in the URL Standard's serialisation, so every
  spelling of one site is one `Origin`: `https://0x7f.1`, `https://127.1`
  and `https://2130706433` are all `https://127.0.0.1`, and
  `https://[0:0::1]` is `https://[::1]`. A rule that denies by `==` can no
  longer be passed by respelling the address.
- `Origin.parse` returns null for a host the standard's host parser fails
  (`https://1.2.3.999`, an IPv6 zone, IPvFuture), and for a domain other
  than dot-separated labels of ASCII letters, digits, `-` and `_` (a
  space, a stray `%`, `a!b`, an empty label, a trailing dot). A trailing
  dot reaches the same machine under a second origin, so a rule denying
  `http://localhost` would miss `http://localhost.`; an IPv4 address may
  still end in one, which the standard drops. A non-ASCII domain
  (`café.example`) is refused; write it in its `xn--` form.
- `Origin.parse` returns null for a port that isn't decimal digits, which
  the standard fails and `Uri` read anyway: `:+80`, `:0x1BB` (as 443),
  `: 80`, `:80 `.
- Tested against web-platform-tests' `urltestdata.json`: `Origin.parse`
  accepts none of the standard's http(s) failures, and every host it
  accepts is the standard's.

## 0.1.5

- Every decoder reads through one boundary: anything thrown below this
  package while decoding (by the SDK's `Uri`, or by a parser here) leaves
  as a refusal of the field being read, `<field>: not readable`, carrying
  nothing of what was thrown: no source, no stack trace. What was thrown
  can repeat the input it read (a `FormatException`'s source, an
  `ArgumentError`'s value), and 0.1.3 and 0.1.4 each closed one way it got
  out; this closes the rest. What is accepted is unchanged.

## 0.1.4

- `Origin.parse` returns null for a port too big for an int, instead of
  throwing the `FormatException` that reading `Uri.port` raises. That
  exception escaped `decodeOrigin` and `decodeAddressPrefix` without
  their `origin: not an origin` message, and carried the port's digits
  as its source.
- `Origin.parse` returns null for a port outside 1 to 65535. It accepted
  `:0` and `:65536` and up, which name no site.

## 0.1.3

- No decoder repeats the sender's text in its `FormatException`; the
  message names the field and what was wrong
  (`addressPrefix.origin: not an origin`). A refused value can be a
  signed address whose query holds a token, and an exception's message
  ends up in logs. This covers an unexpected key too:
  `decodeAddressPrefix` now refuses one with
  `addressPrefix: carries a key not expected here` rather than naming it
  (0.1.1 named it, as `addressPrefix.x`). What is accepted and what is
  sent are unchanged.

## 0.1.2

- `WebPath.parse('')` returns `WebPath.root`, the bare site, instead of
  null. `root` is the empty path, so the type's own reader now accepts
  every value it builds. `decodeWebPath` already treated `""` as `root`
  and still does; a caller that wrote
  `raw.isEmpty ? WebPath.root : WebPath.parse(raw)` can call
  `WebPath.parse(raw)`. Nothing sent changes.

## 0.1.1

- `decodeAddressPrefix` refuses any key but `origin` and `pathPrefix`,
  with a `FormatException` naming it (`addressPrefix.x`). An address
  prefix bounds where requests may be granted, so a field the decoder
  would silently drop is refused instead. `encodeAddressPrefix` has
  only ever written those two keys.

## 0.1.0

- `Origin`, `WebPath`, `PathPrefix` and `AddressPrefix`, with their
  `encodeX` / `decodeX` pairs, moved unchanged from `is_effects` 0.14.1,
  which re-exports them. A package that needs only web addresses, such as
  a reply endpoint, no longer depends on `is_effects`.
