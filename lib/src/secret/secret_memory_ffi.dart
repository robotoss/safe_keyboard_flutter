import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Allocates zeroed memory for [length] code points outside of the Dart heap.
///
/// The garbage collector moves objects of the Dart heap and leaves their old
/// copies behind. It never moves this memory, only frees it with the list.
Uint32List allocateCodePoints(int length) =>
    calloc<Uint32>(length).asTypedList(length, finalizer: calloc.nativeFree);

/// Allocates zeroed memory for [length] bytes outside of the Dart heap.
Uint8List allocateBytes(int length) =>
    calloc<Uint8>(length).asTypedList(length, finalizer: calloc.nativeFree);
