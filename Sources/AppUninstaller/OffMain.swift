import Dispatch

/// Runs blocking work on a dispatch thread, so neither the main thread nor Swift's shared task threads wait for it.
func offMain<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            continuation.resume(returning: work())
        }
    }
}
