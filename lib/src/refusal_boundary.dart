import 'package:checked_json/checked_json.dart';

/// The kinds of value a decoder here reads, each with the phrase a refusal
/// uses for it. A refusal's phrase can come only from here, so no caller
/// can hand one text of its own.
enum DecodedValueKind {
  origin(WantedPhrase('an origin')),
  webPath(WantedPhrase('a web path')),
  pathPrefix(WantedPhrase('a path prefix')),
  addressPrefix(WantedPhrase('an address prefix'));

  const DecodedValueKind(this.phrase);

  /// What a refusal says the value should have been: `an origin`.
  final WantedPhrase phrase;
}

/// What [read] returns, reading [json]. A [JsonFieldException] from
/// checked_json is passed on: its message is a path and a phrase, both
/// chosen by code. Anything else thrown below (the SDK's [Uri], a parser
/// here) can repeat the input it read, as a [FormatException]'s source or
/// an [ArgumentError]'s value, so it leaves as a refusal of [json] saying
/// it should have been [wanted], carrying nothing of what was thrown, not
/// even its stack trace. Every public decoder reads through here.
///
/// checked_json's `asParsed` already drops what a parse throws; this
/// catch-all keeps that guarantee for this package whatever checked_json
/// does, and covers reads that are not a parse.
T readOrRefuse<T>(JsonValue json, DecodedValueKind wanted, T Function() read) {
  try {
    return read();
  } on JsonFieldException {
    rethrow;
  } on Object {
    throw JsonFieldException.at(json.path, wanted.phrase);
  }
}

/// [json] as a string read by [parse], or a refusal saying it should have
/// been [wanted], through [readOrRefuse].
T parsedOrRefuse<T extends Object>(
  JsonValue json,
  T? Function(String) parse,
  DecodedValueKind wanted,
) => readOrRefuse(json, wanted, () => json.asParsed(parse, wanted.phrase));
