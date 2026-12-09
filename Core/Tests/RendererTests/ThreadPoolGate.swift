import Testing

/// Keeps the real-time tests apart from the heavy tests. A heavy test renders or conducts minutes of audio in one
/// synchronous call, which holds a thread of the shared pool. With enough of them in parallel, the renderer's actor
/// and its 10 ms ramp task wait for a thread for up to a second, so a real-time onset comes late. Heavy tests run in
/// parallel with each other. A real-time test waits until no heavy test runs, and no heavy test starts while it waits
/// or runs. The gate covers only RendererTests: a heavy test in another target runs in another process and is not
/// gated.
actor ThreadPoolGate {
    static let shared = ThreadPoolGate()

    private var heavyRunning = 0
    private var realTimeRunning = false
    private var realTimeWaiting = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func enter(heavy: Bool) async {
        if heavy {
            while realTimeRunning || realTimeWaiting > 0 { await wait() }
            heavyRunning += 1
        } else {
            realTimeWaiting += 1
            while realTimeRunning || heavyRunning > 0 { await wait() }
            realTimeWaiting -= 1
            realTimeRunning = true
        }
    }

    func leave(heavy: Bool) {
        if heavy { heavyRunning -= 1 } else { realTimeRunning = false }
        let woken = waiters
        waiters = []
        for waiter in woken { waiter.resume() }
    }

    private func wait() async {
        await withCheckedContinuation { waiters.append($0) }
    }
}

/// Runs each test of a suite through `ThreadPoolGate`.
struct ThreadPoolTrait: SuiteTrait, TestTrait, TestScoping {
    let heavy: Bool
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await ThreadPoolGate.shared.enter(heavy: heavy)
        do {
            try await function()
        } catch {
            await ThreadPoolGate.shared.leave(heavy: heavy)
            throw error
        }
        await ThreadPoolGate.shared.leave(heavy: heavy)
    }
}

extension Trait where Self == ThreadPoolTrait {
    /// The tests hold threads of the shared pool for seconds at a time.
    static var heavy: Self { ThreadPoolTrait(heavy: true) }
    /// The tests measure timing in real time, so they run while no heavy test runs.
    static var realTime: Self { ThreadPoolTrait(heavy: false) }
}
