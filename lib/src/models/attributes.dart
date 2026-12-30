import 'package:flutter/foundation.dart';

@immutable
class AppActorAttributeValue {
  final Object? value;
  final String? valueType;

  const AppActorAttributeValue.string(String this.value) : valueType = null;

  const AppActorAttributeValue.number(num this.value) : valueType = null;

  const AppActorAttributeValue.boolean(bool this.value) : valueType = null;

  const AppActorAttributeValue.stringList(List<String> this.value)
    : valueType = null;

  const AppActorAttributeValue.numberList(List<num> this.value)
    : valueType = null;

  const AppActorAttributeValue.boolList(List<bool> this.value)
    : valueType = null;

  AppActorAttributeValue.dateTime(DateTime value)
    : value = value.toUtc().toIso8601String(),
      valueType = 'date';

  Object toJson() {
    if (valueType != null) {
      return {'value': value, 'valueType': valueType};
    }
    return normalizeAttributeValue(value);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorAttributeValue &&
          runtimeType == other.runtimeType &&
          value == other.value &&
          valueType == other.valueType;

  @override
  int get hashCode => Object.hash(value, valueType);

  @override
  String toString() => 'AppActorAttributeValue($value)';
}

/// Validates and converts an attribute value into its wire representation.
/// Internal — hidden from the public package export.
Object normalizeAttributeValue(Object? value, {String name = 'value'}) {
  if (value is AppActorAttributeValue) return value.toJson();
  if (value == null) {
    throw ArgumentError.value(value, name, 'Attribute values cannot be null.');
  }
  if (value is String || value is bool) return value;
  if (value is num) {
    if (!value.isFinite) {
      throw ArgumentError.value(
        value,
        name,
        'Attribute numbers must be finite.',
      );
    }
    return value;
  }
  if (value is DateTime) {
    return {'value': value.toUtc().toIso8601String(), 'valueType': 'date'};
  }
  if (value is Iterable) {
    final list = value.toList(growable: false);
    if (list.length > 20) {
      throw ArgumentError.value(
        value,
        name,
        'Attribute arrays can contain at most 20 items.',
      );
    }
    if (list.every((item) => item is String)) return list.cast<String>();
    if (list.every((item) => item is num && item.isFinite)) {
      return list.cast<num>();
    }
    if (list.every((item) => item is bool)) return list.cast<bool>();
    throw ArgumentError.value(
      value,
      name,
      'Attribute arrays must contain only strings, finite numbers, or booleans.',
    );
  }

  throw ArgumentError.value(
    value,
    name,
    'Expected a String, num, bool, DateTime, or AppActorAttributeValue.',
  );
}
