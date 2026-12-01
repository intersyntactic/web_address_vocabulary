import 'web_address.dart';

/// [json] as a `Map<String, Object?>` holding no key but [keys], or a
/// [FormatException] naming [field] and the first key it doesn't expect.
Map<String, Object?> _object(Object? json, String field, Set<String> keys) {
  final map = switch (json) {
    final Map<String, Object?> map => map,
    _ => throw FormatException('$field: not an object'),
  };
  for (final key in map.keys) {
    if (!keys.contains(key)) {
      throw FormatException('$field.$key: not expected here');
    }
  }
  return map;
}

/// [json] as a [String], or a [FormatException] naming [field].
String _string(Object? json, String field) => switch (json) {
  final String s => s,
  _ => throw FormatException('$field: not a string'),
};

/// [json] read by [parse], or a [FormatException] saying [field] is not
/// [what]. The message is built without the value, which may be a signed
/// address carrying a token.
T _parsed<T>(
  Object? json,
  String field,
  String what,
  T? Function(String) parse,
) =>
    parse(_string(json, field)) ?? (throw FormatException('$field: not $what'));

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
