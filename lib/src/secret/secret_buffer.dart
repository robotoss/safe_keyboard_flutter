import 'dart:math';
import 'dart:typed_data';

import 'secret_memory_stub.dart' if (dart.library.ffi) 'secret_memory_ffi.dart';

/// Editable text that is unreadable in memory and leaves nothing behind.
///
/// Dart strings cannot be wiped, so the text is stored as code points. Each one
/// is combined with its own random key, so a search through a memory dump does
/// not find the text. The keys are in the same memory, though: this does not
/// stop someone who analyzes this very class.
///
/// Everything that is no longer needed is overwritten with zeros, also when the
/// buffer is garbage collected without [wipe].
class SecretBuffer {
  /// Creates an empty buffer.
  SecretBuffer() {
    _allocate(32);
  }

  static final _random = Random.secure();
  static final _finalizer = Finalizer<List<Uint32List>>(_overwrite);

  late Uint32List _encrypted;
  late Uint32List _keys;
  int _length = 0;

  /// The number of code points.
  int get length => _length;

  /// The whole storage, to check what is left in it.
  List<Uint32List> get debugStorage => [_encrypted, _keys];

  /// Replaces the code points from [start] to [end].
  void replaceRange(int start, int end, Runes replacement) {
    RangeError.checkValidRange(start, end, _length);
    final shift = start + replacement.length - end;
    final newLength = _length + shift;
    if (newLength > _encrypted.length) _grow(newLength);

    if (shift > 0) {
      for (var i = _length - 1; i >= end; i--) {
        _write(i + shift, _read(i));
      }
    } else {
      for (var i = end; i < _length; i++) {
        _write(i + shift, _read(i));
      }
    }
    var index = start;
    for (final codePoint in replacement) {
      _write(index++, codePoint);
    }
    if (newLength < _length) _encrypted.fillRange(newLength, _length, 0);
    _length = newLength;
  }

  /// Removes the text and the keys.
  void wipe() {
    _overwrite(debugStorage);
    _length = 0;
    _generateKeys();
  }

  /// Creates a string, which stays in memory for an unknown time.
  String decode() =>
      String.fromCharCodes([for (var i = 0; i < _length; i++) _read(i)]);

  /// Copies the text as UTF-8. The caller must wipe the result.
  Uint8List encode() {
    var size = 0;
    for (var i = 0; i < _length; i++) {
      size += _utf8Length(_read(i));
    }
    // An allocation of zero bytes may fail.
    if (size == 0) return Uint8List(0);

    final bytes = allocateBytes(size);
    var offset = 0;
    for (var i = 0; i < _length; i++) {
      final codePoint = _read(i);
      final count = _utf8Length(codePoint);
      var rest = codePoint;
      for (var j = count - 1; j > 0; j--) {
        bytes[offset + j] = 0x80 | (rest & 0x3F);
        rest >>= 6;
      }
      bytes[offset] = _utf8Markers[count] | rest;
      offset += count;
    }
    return bytes;
  }

  int _read(int index) => _encrypted[index] ^ _keys[index];

  void _write(int index, int codePoint) =>
      _encrypted[index] = codePoint ^ _keys[index];

  void _allocate(int capacity) {
    _encrypted = allocateCodePoints(capacity);
    _keys = allocateCodePoints(capacity);
    _generateKeys();
    _finalizer.attach(this, debugStorage, detach: this);
  }

  void _generateKeys() {
    for (var i = 0; i < _keys.length; i++) {
      _keys[i] = _random.nextInt(1 << 32);
    }
  }

  void _grow(int minimum) {
    final [oldEncrypted, oldKeys] = debugStorage;
    _finalizer.detach(this);
    _allocate(max(minimum, oldKeys.length * 2));
    for (var i = 0; i < _length; i++) {
      _write(i, oldEncrypted[i] ^ oldKeys[i]);
    }
    _overwrite([oldEncrypted, oldKeys]);
  }

  static void _overwrite(List<Uint32List> storage) {
    for (final list in storage) {
      list.fillRange(0, list.length, 0);
    }
  }

  /// The high bits of the first byte by the number of bytes.
  static const _utf8Markers = [0, 0x00, 0xC0, 0xE0, 0xF0];

  static int _utf8Length(int codePoint) => switch (codePoint) {
    < 0x80 => 1,
    < 0x800 => 2,
    < 0x10000 => 3,
    _ => 4,
  };
}
