import 'package:checked_json/checked_json.dart';

import 'refusal_boundary.dart';
import 'web_address.dart';

// A decoder takes the value it reads and no field name: a refusal names the
// path the read took to reach it (`json.path`), which only code can build.

// Origin

Object? encodeOrigin(Origin origin) => origin.value.toString();

Origin decodeOrigin(JsonValue json) =>
    parsedOrRefuse(json, Origin.parse, DecodedValueKind.origin);

// WebPath

Object? encodeWebPath(WebPath path) => path.value;

WebPath decodeWebPath(JsonValue json) =>
    parsedOrRefuse(json, WebPath.parse, DecodedValueKind.webPath);

// PathPrefix

Object? encodePathPrefix(PathPrefix prefix) => prefix.value;

PathPrefix decodePathPrefix(JsonValue json) =>
    parsedOrRefuse(json, PathPrefix.parse, DecodedValueKind.pathPrefix);

// AddressPrefix

Object? encodeAddressPrefix(AddressPrefix prefix) => {
  'origin': encodeOrigin(prefix.origin),
  'pathPrefix': encodePathPrefix(prefix.pathPrefix),
};

/// Refuses a key other than `origin` and `pathPrefix` by count, never by
/// name, since the keys are the sender's.
AddressPrefix decodeAddressPrefix(JsonValue json) => readOrRefuse(
  json,
  DecodedValueKind.addressPrefix,
  () => json.asObject().strictly(
    (r) => AddressPrefix.of(
      decodeOrigin(r.value('origin')),
      decodePathPrefix(r.value('pathPrefix')),
    ),
  ),
);
