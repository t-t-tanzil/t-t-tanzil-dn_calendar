// The C functions Dart looks up by name (lib/src/dn_calendar_bindings.dart).
// Dart calls them on the main thread.

import Foundation

@_cdecl("DNCalIsAvailable")
public func DNCalIsAvailable() -> Int32 {
    return 1  // EventKitUI is part of iOS
}

/// Copies [json] before returning: Dart frees it right after this call.
@_cdecl("DNCalAddEvent")
public func DNCalAddEvent(_ token: Int64, _ json: UnsafePointer<CChar>?) -> Int32 {
    guard let json = json else { return DNCalCode.invalid }
    return DNCalEditor.shared.addEvent(token: token, json: String(cString: json))
}
