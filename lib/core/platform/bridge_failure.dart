import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Köprü hatasının logcat'e yazılabilecek özeti. Yalnızca hatanın türü ve
/// PlatformException'da kodu yazılır; mesaj ve ayrıntılar yazılmaz.
String bridgeFailureSummary(Object error) => error is PlatformException
    ? '${error.runtimeType}: ${error.code}'
    : '${error.runtimeType}';

/// Köprü hatasını özetiyle bildirir.
void reportBridgeFailure(
  Object error,
  StackTrace stack, {
  required String library,
}) {
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: bridgeFailureSummary(error),
      stack: stack,
      library: library,
    ),
  );
}

/// Köprü hatasını bildirir, sonra [cancel]'i çağırır; o da hata verirse onu
/// da özetiyle bildirir.
Future<void> reportBridgeFailureAndCancel(
  Object error,
  StackTrace stack, {
  required String library,
  required Future<void> Function() cancel,
}) async {
  reportBridgeFailure(error, stack, library: library);
  try {
    await cancel();
  } on Object catch (cancelError, cancelStack) {
    reportBridgeFailure(cancelError, cancelStack, library: library);
  }
}
