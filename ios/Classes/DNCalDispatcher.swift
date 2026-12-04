// The way back into Dart: ONE slot holding the address of the plugin's one
// Dart dispatcher, registered once with the framework, which writes 0 into it
// when a hot restart begins, while the old pointer is still valid.
// Copied from docs/plugin_async_callbacks.md, "the standard pattern".
// Rules: never copy the address anywhere else, read the slot fresh before
// every call, call only on the main thread.

import Foundation

/// RTLD_DEFAULT on Darwin, which Swift does not import as a constant.
let dnCalRTLDDefault = UnsafeMutableRawPointer(bitPattern: -2)

private typealias _AppendLogFn = @convention(c) (UnsafePointer<CChar>) -> Void
private let _dnAppendLog: _AppendLogFn? = {
    guard let sym = dlsym(dnCalRTLDDefault, "DNAppendLog") else { return nil }
    return unsafeBitCast(sym, to: _AppendLogFn.self)
}()

/// Logs to the Xcode console and, when the framework offers it, to `dn run`.
func dnCalLog(_ msg: String) {
    let tagged = "[DnCalendar] \(msg)"
    print(tagged)
    tagged.withCString { _dnAppendLog?($0) }
}

// THE SLOT. Heap-allocated so its address never moves.
private let _dispatcherSlot: UnsafeMutablePointer<Int64> = {
    let p = UnsafeMutablePointer<Int64>.allocate(capacity: 1)
    p.pointee = 0
    return p
}()
private var _slotRegistered = false

/// Dart hands over its dispatcher once per session, from loadSymbols().
@_cdecl("DNCalSetDispatcher")
public func DNCalSetDispatcher(_ callbackPtr: Int64) {
    _dispatcherSlot.pointee = callbackPtr
    if !_slotRegistered {
        _slotRegistered = true
        typealias RegFn = @convention(c) (UnsafeMutablePointer<Int64>) -> Void
        if let sym = dlsym(dnCalRTLDDefault, "DNRegisterAsyncDispatcherSlot") {
            unsafeBitCast(sym, to: RegFn.self)(_dispatcherSlot)
        } else {
            dnCalLog("DNRegisterAsyncDispatcherSlot not found: is dartnative_ios linked?")
        }
    }
    // A new Dart session: whatever the old one left open can't be answered.
    DNCalEditor.shared.resetForNewSession()
}

private typealias _Dispatch = @convention(c) (Int64, Int32, UnsafePointer<CChar>) -> Void

/// The only place this plugin calls Dart.
func dnCalFireToDart(token: Int64, type: Int32, payload: String) {
    guard Thread.isMainThread else {
        DispatchQueue.main.async { dnCalFireToDart(token: token, type: type, payload: payload) }
        return
    }
    let addr = _dispatcherSlot.pointee  // fresh, every time
    guard addr != 0 else {
        dnCalLog("dropped a result: Dart restarted")
        return
    }
    payload.withCString { cStr in
        unsafeBitCast(addr, to: _Dispatch.self)(token, type, cStr)
    }
}
