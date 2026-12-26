import 'package:just_game_engine/just_game_engine.dart' as jge;
import 'package:meta/meta.dart';

/// What [into] becomes when the edit that took a field from [before] to
/// [after] is made on it too, all as saved: what the edit changed, and
/// nothing else. A new X leaves it its own Y; a tag added is added to its
/// own tags. Where the two are not alike in shape, [after] whole.
@internal
Object? carryEdit(
  Object? before,
  Object? after,
  Object? into, {
  bool asTags = false,
}) {
  if (asTags && before is List && after is List && into is List) {
    return [
      for (final tag in into)
        if (after.contains(tag) || !before.contains(tag)) tag,
      for (final tag in after)
        if (!before.contains(tag) && !into.contains(tag)) tag,
    ];
  }
  if (before is! Map || after is! Map || into is! Map) return after;
  bool sameKeys(Map<Object?, Object?> a, Map<Object?, Object?> b) =>
      a.length == b.length && a.keys.every(b.containsKey);
  if (!sameKeys(before, after) || !sameKeys(before, into)) return after;
  return {
    for (final key in into.keys)
      key: sameSaved(before[key], after[key])
          ? into[key]
          : carryEdit(before[key], after[key], into[key]),
  };
}

/// Whether two saved values are the same, all the way down.
@internal
bool sameSaved(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && sameSaved(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameSaved(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Whether [field] is a list of tags, which has no order.
@internal
bool isTagList(jge.FieldDefinition field) =>
    field.kind.id == jge.FieldTypes.tagList.id;
