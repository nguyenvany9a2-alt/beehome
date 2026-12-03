import 'dart:js_interop';
import 'package:flutter/foundation.dart';

@JS('self.FIREBASE_APPCHECK_DEBUG_TOKEN')
external set _debugToken(JSBoolean enabled);

bool get isLocalAdvisorDebug =>
    kDebugMode &&
    const {'localhost', '127.0.0.1', '::1'}.contains(Uri.base.host);

void enableAdvisorDebugToken() {
  if (isLocalAdvisorDebug) _debugToken = true.toJS;
}
