import 'package:checked_json/checked_json.dart';

import 'path_template.dart';
import 'web_address.dart';

// A decoder takes the value it reads and no field name: a refusal names the
// path the read took to reach it (`json.path`), which only code can build.
// A parse goes through `asParsed`, which turns anything the parser throws
// into a refusal carrying only that path and the phrase.

// Origin

Object? encodeOrigin(Origin origin) => origin.value.toString();

Origin decodeOrigin(JsonValue json) =>
    json.asParsed(Origin.parse, const WantedPhrase('an origin'));

// WebPath

Object? encodeWebPath(WebPath path) => path.value;

WebPath decodeWebPath(JsonValue json) =>
    json.asParsed(WebPath.parse, const WantedPhrase('a web path'));

// PathPrefix

Object? encodePathPrefix(PathPrefix prefix) => prefix.value;

PathPrefix decodePathPrefix(JsonValue json) =>
    json.asParsed(PathPrefix.parse, const WantedPhrase('a path prefix'));

// PathSegment: the name as written, never as escaped.

Object? encodePathSegment(PathSegment segment) => segment.text;

PathSegment decodePathSegment(JsonValue json) =>
    json.asParsed(PathSegment.parse, const WantedPhrase('a path segment'));

// PathTemplate

Object? encodePathTemplate(PathTemplate template) => template.value;

PathTemplate decodePathTemplate(JsonValue json) =>
    json.asParsed(PathTemplate.parse, const WantedPhrase('a path template'));

// AddressPrefix

Object? encodeAddressPrefix(AddressPrefix prefix) => {
  'origin': encodeOrigin(prefix.origin),
  'pathPrefix': encodePathPrefix(prefix.pathPrefix),
};

/// Refuses a key other than `origin` and `pathPrefix` by count, never by
/// name, since the keys are the sender's.
AddressPrefix decodeAddressPrefix(JsonValue json) => json.asObject().strictly(
  (r) => AddressPrefix.of(
    decodeOrigin(r.value('origin')),
    decodePathPrefix(r.value('pathPrefix')),
  ),
);
