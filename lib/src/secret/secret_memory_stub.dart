import 'dart:typed_data';

/// Used where `dart:ffi` is missing, that is on the web.
Uint32List allocateCodePoints(int length) => Uint32List(length);

/// Used where `dart:ffi` is missing, that is on the web.
Uint8List allocateBytes(int length) => Uint8List(length);
