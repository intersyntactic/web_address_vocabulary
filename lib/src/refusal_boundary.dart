import 'package:checked_json/checked_json.dart';

/// What [read] returns, reading [json]. A [JsonFieldException] from
/// checked_json is passed on: its message is a path and a phrase, both
/// chosen by code. Anything else thrown below (the SDK's [Uri], a parser
/// here) can repeat the input it read, as a [FormatException]'s source or
/// an [ArgumentError]'s value, so it leaves as a refusal of [json] saying
/// it should have been [wanted], carrying nothing of what was thrown, not
/// even its stack trace. Every public decoder reads through here.
T readOrRefuse<T>(JsonValue json, String wanted, T Function() read) {
  try {
    return read();
  } on JsonFieldException {
    rethrow;
  } on Object {
    throw JsonFieldException.at(json.path, wanted);
  }
}

/// [json] as a string read by [parse], or a refusal saying it should have
/// been [wanted], through [readOrRefuse].
T parsedOrRefuse<T extends Object>(
  JsonValue json,
  T? Function(String) parse,
  String wanted,
) => readOrRefuse(json, wanted, () => json.asParsed(parse, wanted));
