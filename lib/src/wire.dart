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

// Origin

Object? encodeOrigin(Origin origin) => origin.value.toString();

/// Its error names [field], never the value, which may be a signed address.
Origin decodeOrigin(Object? json, [String field = 'origin']) {
  final raw = _string(json, field);
  return Origin.parse(raw) ?? (throw FormatException('$field: not an origin'));
}

// WebPath

Object? encodeWebPath(WebPath path) => path.value;

/// Its error names [field], never the value, which may carry a token.
WebPath decodeWebPath(Object? json, [String field = 'path']) {
  final raw = _string(json, field);
  return WebPath.parse(raw) ??
      (throw FormatException('$field: not a web path'));
}

// PathPrefix

Object? encodePathPrefix(PathPrefix prefix) => prefix.value;

/// Its error names [field], never the value, which may carry a token.
PathPrefix decodePathPrefix(Object? json, [String field = 'pathPrefix']) {
  final raw = _string(json, field);
  return PathPrefix.parse(raw) ??
      (throw FormatException('$field: not a path prefix'));
}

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
