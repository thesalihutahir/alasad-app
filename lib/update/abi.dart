// Which Android processor the app runs on (for split APKs). The web build has none.
export 'abi_web.dart' if (dart.library.ffi) 'abi_io.dart';
