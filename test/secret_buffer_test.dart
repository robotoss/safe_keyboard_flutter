import 'dart:typed_data';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/src/secret/secret_buffer.dart';

void main() {
  /// Checks the text and that the rest of the memory contains only zeros.
  void expectContent(SecretBuffer buffer, String text) {
    expect(buffer.decode(), text);
    expect(buffer.length, text.runes.length);
    final [encrypted, keys] = buffer.debugStorage;
    expect(encrypted.skip(buffer.length), everyElement(0));
    for (final (index, codePoint) in text.runes.indexed) {
      // Both parts are random, so a match is practically impossible.
      expect(encrypted[index], isNot(codePoint));
      expect(encrypted[index] ^ keys[index], codePoint);
    }
  }

  test('starts empty', () => expectContent(SecretBuffer(), ''));

  test('inserts, replaces and removes', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'aп😀d'.runes);
    expectContent(buffer, 'aп😀d');
    buffer.replaceRange(1, 1, 'xy'.runes);
    expectContent(buffer, 'axyп😀d');
    buffer.replaceRange(2, 5, 'z'.runes);
    expectContent(buffer, 'axzd');
    buffer.replaceRange(1, 3, ''.runes);
    expectContent(buffer, 'ad');
    buffer.replaceRange(2, 2, 'e'.runes);
    expectContent(buffer, 'ade');
  });

  test('rejects a range outside of the text', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'ab'.runes);
    expect(() => buffer.replaceRange(0, 3, ''.runes), throwsRangeError);
    expectContent(buffer, 'ab');
  });

  test('wipes the memory it has outgrown', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, ('a' * 32).runes);
    final [encrypted, keys] = buffer.debugStorage;
    expect(encrypted, hasLength(32));

    buffer.replaceRange(32, 32, 'b'.runes);
    expect(encrypted, everyElement(0));
    expect(keys, everyElement(0));
    expect(buffer.debugStorage.first, hasLength(64));
    expectContent(buffer, '${'a' * 32}b');

    buffer.replaceRange(0, 0, ('c' * 200).runes);
    expectContent(buffer, '${'c' * 200}${'a' * 32}b');
  });

  test('uses a different key for every code point', () {
    final keys = SecretBuffer().debugStorage.last;
    expect(keys.toSet().length, greaterThan(28));
    // All bits are random.
    expect(keys.reduce((a, b) => a | b), 0xFFFFFFFF);
  });

  test('wipe removes the text and changes the keys', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'secret'.runes);
    final oldKeys = buffer.debugStorage.last.toList();
    buffer.wipe();
    expectContent(buffer, '');
    expect(buffer.debugStorage.last, isNot(oldKeys));
    buffer.replaceRange(0, 0, 'new'.runes);
    expectContent(buffer, 'new');
  });

  test('encodes the same UTF-8 as dart:convert', () {
    // The first and the last code point of every encoded length.
    final text = String.fromCharCodes([
      0x01, 0x7F, 0x80, 0x7FF, 0x800, 0xFFFF, 0x10000, 0x10FFFF, //
    ]);
    for (final sample in ['', 'abc', 'пароль😀', text]) {
      final buffer = SecretBuffer()..replaceRange(0, 0, sample.runes);
      expect(buffer.encode(), utf8.encode(sample));
    }
  });

  test('rejects a range outside of the text', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'ab'.runes);
    expect(() => buffer.replaceRange(1, 3, 'x'.runes), throwsRangeError);
    expect(() => buffer.replaceRange(2, 1, 'x'.runes), throwsRangeError);
    expect(buffer.decode(), 'ab');
  });

  test('moves the rest of the text by one character', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'abcd'.runes);
    buffer.replaceRange(1, 1, 'x'.runes);
    expect(buffer.decode(), 'axbcd');
    buffer.replaceRange(1, 2, ''.runes);
    expect(buffer.decode(), 'abcd');
  });

  test('deletes from a completely filled buffer', () {
    final buffer = SecretBuffer();
    final capacity = buffer.debugStorage.first.length;
    buffer.replaceRange(0, 0, ('a' * capacity).runes);
    expect(buffer.debugStorage.first, hasLength(capacity));
    buffer.replaceRange(0, 1, ''.runes);
    expect(buffer.decode(), 'a' * (capacity - 1));
  });

  test('encodes a single character', () {
    final buffer = SecretBuffer()..replaceRange(0, 0, 'a'.runes);
    expect(buffer.encode(), [0x61]);
  });

  test('wipes the memory when it is garbage collected', () async {
    List<Uint32List> abandon() =>
        (SecretBuffer()..replaceRange(0, 0, 'secret'.runes)).debugStorage;

    final storage = abandon();
    expect(storage.expand((list) => list), contains(isNot(0)));
    final garbage = <Uint8List>[];
    for (var i = 0; i < 500 && storage.first.any((e) => e != 0); i++) {
      garbage
        ..clear()
        ..addAll([for (var j = 0; j < 1000; j++) Uint8List(1000)]);
      await Future<void>.delayed(Duration.zero);
    }
    expect(storage.expand((list) => list), everyElement(0));
  });
}
