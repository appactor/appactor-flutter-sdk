# Customer Attributes And Profile Context

The Flutter SDK exposes the same attributes surface as the native iOS and
Android SDKs, with developer custom attributes separated from reserved system
profile context.

## Developer Custom Attributes

Use `setAttribute()`, `setAttributes()`, and `unsetAttribute()` for attributes
defined by the app developer:

```dart
await AppActor.instance.setAttributes({
  'plan': 'pro',
  'trial': true,
  'last_seen': AppActorAttributeValue.dateTime(DateTime.now()),
  'flags': const AppActorAttributeValue.boolList([true, false]),
});

await AppActor.instance.unsetAttribute('legacy_plan');
```

Custom attributes must use plain custom keys. Do not use `$`, `appactor.`, or
`integration.` reserved prefixes here. `null` is rejected on custom writes so
deletes stay explicit through `unsetAttribute()`.

Supported custom values are strings, finite numbers, booleans, dates, and flat
string/number/boolean arrays. Date values are encoded as:

```json
{ "value": "2026-05-16T12:00:00.000Z", "valueType": "date" }
```

## Reserved Profile Helpers

Use the profile helper methods for AppActor-owned profile fields:

```dart
await AppActor.instance.setEmail('user@example.com');
await AppActor.instance.setDisplayName('Ada Lovelace');
await AppActor.instance.setPhoneNumber('+15551234567');
```

Passing `null` to the nullable profile helpers clears that reserved profile
field. Native iOS/Android automatically send privacy-safe SDK/device context
during `configure()`, including platform, app version, SDK version, OS version,
device model, bundle/package ID, locale, and timezone. The backend partitions
hot system fields into `profile_current`; they are not developer custom
attributes.
