import 'web_address.dart';

/// A refusal saying [field] [what], such as `origin: not an origin`. It is
/// handed no value, so it cannot repeat one: a refused value or an
/// unexpected key is the sender's text and may be a signed address.
FormatException _refused(String field, String what) =>
    FormatException('$field: $what');

/// [json] as a `Map<String, Object?>` holding no key but [keys], or a
/// refusal naming [field].
Map<String, Object?> _object(Object? json, String field, Set<String> keys) {
  final map = switch (json) {
    final Map<String, Object?> map => map,
    _ => throw _refused(field, 'not an object'),
  };
  if (!map.keys.every(keys.contains)) {
    throw _refused(field, 'carries a key not expected here');
  }
  return map;
}

/// [json] as a [String], or a refusal naming [field].
String _string(Object? json, String field) => switch (json) {
  final String s => s,
  _ => throw _refused(field, 'not a string'),
};

/// [json] read by [parse], or a refusal saying [field] is not [what].
T _parsed<T>(
  Object? json,
  String field,
  String what,
  T? Function(String) parse,
) => parse(_string(json, field)) ?? (throw _refused(field, 'not $what'));

// Origin

Object? encodeOrigin(Origin origin) => origin.value.toString();

Origin decodeOrigin(Object? json, [String field = 'origin']) =>
    _parsed(json, field, 'an origin', Origin.parse);

// WebPath

Object? encodeWebPath(WebPath path) => path.value;

WebPath decodeWebPath(Object? json, [String field = 'path']) =>
    _parsed(json, field, 'a web path', WebPath.parse);

// PathPrefix

Object? encodePathPrefix(PathPrefix prefix) => prefix.value;

PathPrefix decodePathPrefix(Object? json, [String field = 'pathPrefix']) =>
    _parsed(json, field, 'a path prefix', PathPrefix.parse);

// AddressPrefix

Object? encodeAddressPrefix(AddressPrefix prefix) => {
  'origin': encodeOrigin(prefix.origin),
  'pathPrefix': encodePathPrefix(prefix.pathPrefix),
};

AddressPrefix decodeAddressPrefix(
  Object? json, [
  String field = 'addressPrefix',
]) {
  final map = _object(json, field, const {'origin', 'pathPrefix'});
  return AddressPrefix.of(
    decodeOrigin(map['origin'], '$field.origin'),
    decodePathPrefix(map['pathPrefix'], '$field.pathPrefix'),
  );
}
