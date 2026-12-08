// Pastas conhecidas do Windows (Imagens, Downloads, Área de Trabalho) pelo
// SHGetKnownFolderPath do shell32: o caminho de verdade, inclusive quando a
// pasta foi levada para o OneDrive ou para outro disco. Só lê o caminho: nada
// é criado, lido ou gravado dentro dessas pastas.
import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';

/// As pastas do usuário que o assistente de backup oferece como atalho.
enum KnownFolder {
  pictures('{33E28130-4E1E-4676-835A-98395C3BC3BB}'),
  downloads('{374DE290-123F-4565-9164-39C4925E467B}'),
  desktop('{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}');

  const KnownFolder(this.guid);

  /// FOLDERID_* da pasta.
  final String guid;
}

final class _Guid extends Struct {
  @Uint32()
  external int data1;
  @Uint16()
  external int data2;
  @Uint16()
  external int data3;
  @Array(8)
  external Array<Uint8> data4;
}

typedef _SHGetKnownFolderPathC = Int32 Function(
  Pointer<_Guid> rfid,
  Uint32 flags,
  IntPtr token,
  Pointer<Pointer<Utf16>> path,
);
typedef _SHGetKnownFolderPathDart = int Function(
  Pointer<_Guid> rfid,
  int flags,
  int token,
  Pointer<Pointer<Utf16>> path,
);
typedef _CoTaskMemFreeC = Void Function(Pointer<Void> pv);
typedef _CoTaskMemFreeDart = void Function(Pointer<Void> pv);

/// `KF_FLAG_DONT_VERIFY`: não cria a pasta nem tenta acessá-la.
const int _kfFlagDontVerify = 0x00004000;

/// Caminho de [folder] (`null` fora do Windows ou se o Windows não souber).
String? knownFolderPath(KnownFolder folder) {
  if (!Platform.isWindows) return null;
  final shell32 = DynamicLibrary.open('shell32.dll');
  final ole32 = DynamicLibrary.open('ole32.dll');
  final get = shell32.lookupFunction<_SHGetKnownFolderPathC, _SHGetKnownFolderPathDart>('SHGetKnownFolderPath');
  final free = ole32.lookupFunction<_CoTaskMemFreeC, _CoTaskMemFreeDart>('CoTaskMemFree');
  final guid = calloc<_Guid>();
  final out = calloc<Pointer<Utf16>>();
  try {
    final hex = folder.guid.replaceAll(RegExp('[{}-]'), '');
    guid.ref
      ..data1 = int.parse(hex.substring(0, 8), radix: 16)
      ..data2 = int.parse(hex.substring(8, 12), radix: 16)
      ..data3 = int.parse(hex.substring(12, 16), radix: 16);
    for (var i = 0; i < 8; i++) {
      guid.ref.data4[i] = int.parse(hex.substring(16 + i * 2, 18 + i * 2), radix: 16);
    }
    final hr = get(guid, _kfFlagDontVerify, 0, out);
    final path = out.value;
    if (path == nullptr) return null;
    try {
      return hr == 0 ? path.toDartString() : null;
    } finally {
      free(path.cast());
    }
  } finally {
    calloc
      ..free(out)
      ..free(guid);
  }
}
