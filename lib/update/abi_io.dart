import 'dart:ffi' show Abi;

bool get isArm64 => Abi.current() == Abi.androidArm64;
bool get isArm32 => Abi.current() == Abi.androidArm;
