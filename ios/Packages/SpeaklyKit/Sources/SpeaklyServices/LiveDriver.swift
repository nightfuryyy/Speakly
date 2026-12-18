import Foundation
import SpeaklyCore

/// Per-action driver: one outstanding read and one ordered write at most.
/// Only the microphone worker produces PCM, and it starts after setupComplete.
struct LiveDriver: Sendable {
    let input: LiveInput
    let socket: any LiveSocket
    let clock: any AITime
    let issue: @Sendable () async throws -> AISecret
    let policy: @Sendable () async throws -> Void
    let rejectEcho: @Sendable (String) async throws -> Void
    let progress: @Sendable (LiveProgress) async -> Void

    private enum Event: Sendable {
        case connected(AISecret), inbound(Data?), endSent
        case setupLimit, durationLimit, finalLimit, settle
    }

    private func check() async throws {
        try Task.checkCancellation()
        try await input.validate()
        try await policy()
        try Task.checkCancellation()
    }

    private func connect() async throws -> Event {
        try await check()
        let ticket = try await issue()
        try await check()
        try await socket.open(ticket)
        try await check()
        try await socket.send(LiveWire.hello())
        guard let bytes = try await socket.receive() else { throw AIFailure(.network) }
        try LiveWire.checkReady(bytes)
        try await check()
        return .connected(ticket)
    }

    private func send() async throws -> Event {
        while let frame = try await input.next() {
            let packet = try LiveWire.packet(frame)
            try await check()
            try await socket.send(packet)
            try await input.acknowledge()
        }
        try await check()
        try await socket.send(LiveWire.end())
        return .endSent
    }

    private func wait(_ milliseconds: Int, _ event: Event) async throws -> Event {
        try await clock.sleep(milliseconds: milliseconds)
        try Task.checkCancellation()
        return event
    }

    func run() async throws -> String {
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup(of: Event.self, returning: String.self) { group in
                group.addTask { try await connect() }
                group.addTask { try await wait(13_000, .setupLimit) }
                var ticket: AISecret?
                var transcript = LiveTranscript()
                var sent = false
                var remoteClosed = false
                var quietUntil: Date?
                var timerPending = false
                var finished = false
                var messages = 0
                do {
                    while !finished {
                        guard let event = try await group.next() else { throw AIFailure(.network) }
                        try await check()
                        switch event {
                        case .setupLimit:
                            guard ticket != nil else { throw AIFailure(.timeout) }
                        case .connected(let key):
                            ticket = key
                            try await input.activate()
                            group.addTask { try await wait((input.seconds + 8) * 1_000, .durationLimit) }
                            group.addTask { try await send() }
                            group.addTask { .inbound(try await socket.receive()) }
                            await progress(.listening)
                        case .durationLimit:
                            throw AIFailure(.timeout)
                        case .inbound(let data):
                            guard let ticket else { throw AIFailure(.schema) }
                            guard let data else {
                                guard transcript.stable, await input.hasFinishedInput else { throw AIFailure(.network) }
                                remoteClosed = true
                                finished = sent
                                continue
                            }
                            messages += 1
                            guard messages <= 4_096 else { throw AIFailure(.schema) }
                            if try transcript.accept(data, rejecting: ticket) {
                                try await rejectEcho(transcript.committed + " " + transcript.interim)
                                try await check()
                                await progress(.transcript(final: transcript.committed, draft: transcript.interim))
                                if sent { quietUntil = transcript.stable ? clock.now().addingTimeInterval(1) : nil }
                            }
                            group.addTask { .inbound(try await socket.receive()) }
                        case .endSent:
                            sent = true
                            finished = remoteClosed && transcript.stable
                            group.addTask { try await wait(5_500, .finalLimit) }
                            if transcript.stable { quietUntil = clock.now().addingTimeInterval(1.8) }
                            await progress(.finishing)
                        case .finalLimit:
                            guard sent && transcript.stable else { throw AIFailure(.timeout) }
                            finished = true
                        case .settle:
                            timerPending = false
                            if let deadline = quietUntil, clock.now() >= deadline, sent && transcript.stable {
                                finished = true
                            }
                        }
                        if let deadline = quietUntil, !timerPending, !finished {
                            timerPending = true
                            let left = max(1, Int(ceil(min(5.5, deadline.timeIntervalSince(clock.now())) * 1_000)))
                            group.addTask { try await wait(left, .settle) }
                        }
                    }
                    try await check()
                    guard sent, transcript.stable else { throw AIFailure(.schema) }
                    group.cancelAll()
                    await socket.close()
                    await input.shutdown()
                    try Task.checkCancellation()
                    return transcript.committed
                } catch {
                    group.cancelAll()
                    await socket.close()
                    let failure = await input.failure
                    await input.shutdown()
                    if let failure { throw failure }
                    if error is CancellationError || Task.isCancelled { throw AIFailure(.cancelled) }
                    // URL errors may contain private information. Never propagate them.
                    throw (error as? AIFailure) ?? AIFailure(.network)
                }
            }
        } onCancel: {
            Task { await socket.close() }
        }
    }
}
