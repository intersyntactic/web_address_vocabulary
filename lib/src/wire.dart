import 'web_address.dart';

/// A refusal saying [field] [what], such as `origin: not an origin`. It is
/// handed no value, so it cannot repeat one: a refused value or an
/// unexpected key is the sender's text and may be a signed address.
FormatException _refused(String field, String what) =>
    _Refusal('$field: $what');

/// A refusal built by [_refused], so [_readAt] can tell it from an
/// exception thrown below this package.
final class _Refusal extends FormatException {
  const _Refusal(super.message);
}

/// What [read] returns. Code below this package (the SDK's [Uri], a
/// parser here) can throw something that repeats the input it read: a
/// [FormatException]'s source, or an [ArgumentError]'s value, which is
/// thrown for a bug as readily as for bad input. So anything thrown but
/// this file's own refusals leaves as a refusal of [field], keeping only
/// the stack trace, which holds no input. Every public decoder reads
/// through here, which is what guarantees it.
T _readAt<T>(String field, T Function() read) {
  try {
    return read();
  } on _Refusal {
    rethrow;
  } on Object catch (_, stackTrace) {
    Error.throwWithStackTrace(_refused(field, 'not readable'), stackTrace);
  }
}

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

// Origin

Object? encodeOrigin(Origin origin) => origin.value.toString();

Origin decodeOrigin(Object? json, [String field = 'origin']) => _readAt(
  field,
  () =>
      Origin.parse(_string(json, field)) ??
      (throw _refused(field, 'not an origin')),
);

// WebPath

Object? encodeWebPath(WebPath path) => path.value;

WebPath decodeWebPath(Object? json, [String field = 'path']) => _readAt(
  field,
  () =>
      WebPath.parse(_string(json, field)) ??
      (throw _refused(field, 'not a web path')),
);

// PathPrefix

Object? encodePathPrefix(PathPrefix prefix) => prefix.value;

PathPrefix decodePathPrefix(Object? json, [String field = 'pathPrefix']) =>
    _readAt(
      field,
      () =>
          PathPrefix.parse(_string(json, field)) ??
          (throw _refused(field, 'not a path prefix')),
    );

// AddressPrefix

Object? encodeAddressPrefix(AddressPrefix prefix) => {
  'origin': encodeOrigin(prefix.origin),
  'pathPrefix': encodePathPrefix(prefix.pathPrefix),
};

AddressPrefix decodeAddressPrefix(
  Object? json, [
  String field = 'addressPrefix',
]) => _readAt(field, () {
  final map = _object(json, field, const {'origin', 'pathPrefix'});
  return AddressPrefix.of(
    decodeOrigin(map['origin'], '$field.origin'),
    decodePathPrefix(map['pathPrefix'], '$field.pathPrefix'),
  );
});
