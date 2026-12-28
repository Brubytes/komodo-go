import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:material_ui/material_ui.dart';

part 'tag.freezed.dart';
part 'tag.g.dart';

enum TagColor {
  lightSlate,
  slate,
  darkSlate,
  lightRed,
  red,
  darkRed,
  lightOrange,
  orange,
  darkOrange,
  lightAmber,
  amber,
  darkAmber,
  lightYellow,
  yellow,
  darkYellow,
  lightLime,
  lime,
  darkLime,
  lightGreen,
  green,
  darkGreen,
  lightEmerald,
  emerald,
  darkEmerald,
  lightTeal,
  teal,
  darkTeal,
  lightCyan,
  cyan,
  darkCyan,
  lightSky,
  sky,
  darkSky,
  lightBlue,
  blue,
  darkBlue,
  lightIndigo,
  indigo,
  darkIndigo,
  lightViolet,
  violet,
  darkViolet,
  lightPurple,
  purple,
  darkPurple,
  lightFuchsia,
  fuchsia,
  darkFuchsia,
  lightPink,
  pink,
  darkPink,
  lightRose,
  rose,
  darkRose,
}

TagColor _tagColorFromJson(Object? value) {
  if (value is! String) return TagColor.slate;
  final normalized = value.trim().toLowerCase().replaceAll('_', '');
  return _tagColorByToken[normalized] ?? TagColor.slate;
}

String _tagColorToJson(TagColor value) => value.token;

final Map<String, TagColor> _tagColorByToken = {
  for (final c in TagColor.values) c.token.toLowerCase(): c,
};

extension TagColorX on TagColor {
  String get token {
    // Matches the Komodo backend's enum variants, e.g. "LightSlate".
    return switch (this) {
      TagColor.lightSlate => 'LightSlate',
      TagColor.slate => 'Slate',
      TagColor.darkSlate => 'DarkSlate',
      TagColor.lightRed => 'LightRed',
      TagColor.red => 'Red',
      TagColor.darkRed => 'DarkRed',
      TagColor.lightOrange => 'LightOrange',
      TagColor.orange => 'Orange',
      TagColor.darkOrange => 'DarkOrange',
      TagColor.lightAmber => 'LightAmber',
      TagColor.amber => 'Amber',
      TagColor.darkAmber => 'DarkAmber',
      TagColor.lightYellow => 'LightYellow',
      TagColor.yellow => 'Yellow',
      TagColor.darkYellow => 'DarkYellow',
      TagColor.lightLime => 'LightLime',
      TagColor.lime => 'Lime',
      TagColor.darkLime => 'DarkLime',
      TagColor.lightGreen => 'LightGreen',
      TagColor.green => 'Green',
      TagColor.darkGreen => 'DarkGreen',
      TagColor.lightEmerald => 'LightEmerald',
      TagColor.emerald => 'Emerald',
      TagColor.darkEmerald => 'DarkEmerald',
      TagColor.lightTeal => 'LightTeal',
      TagColor.teal => 'Teal',
      TagColor.darkTeal => 'DarkTeal',
      TagColor.lightCyan => 'LightCyan',
      TagColor.cyan => 'Cyan',
      TagColor.darkCyan => 'DarkCyan',
      TagColor.lightSky => 'LightSky',
      TagColor.sky => 'Sky',
      TagColor.darkSky => 'DarkSky',
      TagColor.lightBlue => 'LightBlue',
      TagColor.blue => 'Blue',
      TagColor.darkBlue => 'DarkBlue',
      TagColor.lightIndigo => 'LightIndigo',
      TagColor.indigo => 'Indigo',
      TagColor.darkIndigo => 'DarkIndigo',
      TagColor.lightViolet => 'LightViolet',
      TagColor.violet => 'Violet',
      TagColor.darkViolet => 'DarkViolet',
      TagColor.lightPurple => 'LightPurple',
      TagColor.purple => 'Purple',
      TagColor.darkPurple => 'DarkPurple',
      TagColor.lightFuchsia => 'LightFuchsia',
      TagColor.fuchsia => 'Fuchsia',
      TagColor.darkFuchsia => 'DarkFuchsia',
      TagColor.lightPink => 'LightPink',
      TagColor.pink => 'Pink',
      TagColor.darkPink => 'DarkPink',
      TagColor.lightRose => 'LightRose',
      TagColor.rose => 'Rose',
      TagColor.darkRose => 'DarkRose',
    };
  }

  String get label {
    final t = token;
    return t.replaceAllMapped(
      RegExp('([a-z])([A-Z])'),
      (m) => '${m[1]} ${m[2]}',
    );
  }

  /// The color the Komodo web UI uses for this tag.
  Color get swatch => switch (this) {
    TagColor.lightSlate => const Color(0xFF94A3B8),
    TagColor.slate => const Color(0xFF475569),
    TagColor.darkSlate => const Color(0xFF0F172A),
    TagColor.lightRed => const Color(0xFFF87171),
    TagColor.red => const Color(0xFFDC2626),
    TagColor.darkRed => const Color(0xFF7F1D1D),
    TagColor.lightOrange => const Color(0xFFFB923C),
    TagColor.orange => const Color(0xFFEA580C),
    TagColor.darkOrange => const Color(0xFF7C2D12),
    TagColor.lightAmber => const Color(0xFFFBBF24),
    TagColor.amber => const Color(0xFFD97706),
    TagColor.darkAmber => const Color(0xFF78350F),
    TagColor.lightYellow => const Color(0xFFFACC15),
    TagColor.yellow => const Color(0xFFCA8A04),
    TagColor.darkYellow => const Color(0xFF713F12),
    TagColor.lightLime => const Color(0xFFA3E635),
    TagColor.lime => const Color(0xFF65A30D),
    TagColor.darkLime => const Color(0xFF365314),
    TagColor.lightGreen => const Color(0xFF4ADE80),
    TagColor.green => const Color(0xFF16A34A),
    TagColor.darkGreen => const Color(0xFF14532D),
    TagColor.lightEmerald => const Color(0xFF34D399),
    TagColor.emerald => const Color(0xFF059669),
    TagColor.darkEmerald => const Color(0xFF064E3B),
    TagColor.lightTeal => const Color(0xFF2DD4BF),
    TagColor.teal => const Color(0xFF0D9488),
    TagColor.darkTeal => const Color(0xFF134E4A),
    TagColor.lightCyan => const Color(0xFF22D3EE),
    TagColor.cyan => const Color(0xFF0891B2),
    TagColor.darkCyan => const Color(0xFF164E63),
    TagColor.lightSky => const Color(0xFF38BDF8),
    TagColor.sky => const Color(0xFF0284C7),
    TagColor.darkSky => const Color(0xFF0C4A6E),
    TagColor.lightBlue => const Color(0xFF60A5FA),
    TagColor.blue => const Color(0xFF2563EB),
    TagColor.darkBlue => const Color(0xFF1E3A8A),
    TagColor.lightIndigo => const Color(0xFF818CF8),
    TagColor.indigo => const Color(0xFF4F46E5),
    TagColor.darkIndigo => const Color(0xFF312E81),
    TagColor.lightViolet => const Color(0xFFA78BFA),
    TagColor.violet => const Color(0xFF7C3AED),
    TagColor.darkViolet => const Color(0xFF4C1D95),
    TagColor.lightPurple => const Color(0xFFC084FC),
    TagColor.purple => const Color(0xFF9333EA),
    TagColor.darkPurple => const Color(0xFF581C87),
    TagColor.lightFuchsia => const Color(0xFFE879F9),
    TagColor.fuchsia => const Color(0xFFC026D3),
    TagColor.darkFuchsia => const Color(0xFF701A75),
    TagColor.lightPink => const Color(0xFFF472B6),
    TagColor.pink => const Color(0xFFDB2777),
    TagColor.darkPink => const Color(0xFF831843),
    TagColor.lightRose => const Color(0xFFFB7185),
    TagColor.rose => const Color(0xFFE11D48),
    TagColor.darkRose => const Color(0xFF881337),
  };
}

@freezed
sealed class KomodoTag with _$KomodoTag {
  const factory KomodoTag({
    @JsonKey(readValue: _readId) required String id,
    required String name,
    required String owner,
    @JsonKey(fromJson: _tagColorFromJson, toJson: _tagColorToJson)
    required TagColor color,
  }) = _KomodoTag;

  factory KomodoTag.fromJson(Map<String, dynamic> json) =>
      _$KomodoTagFromJson(json);
}

/// Reads the id from either 'id' or '_id.$oid' format.
Object? _readId(Map<dynamic, dynamic> json, String key) {
  if (json.containsKey('id')) {
    return json['id'];
  }
  if (json.containsKey('_id')) {
    final id = json['_id'];
    if (id is Map && id.containsKey(r'$oid')) {
      return id[r'$oid'];
    }
    return id;
  }
  return null;
}
