//
//  CancellableBackgroundTask.swift
//  PreviewCore
//
//  Runs blocking CPU/I/O work off the main actor while propagating parent Task cancellation.
//

import Foundation
import os

public enum BackgroundWork {
    private static let threadTokenKey = "app.previewplus.BackgroundWork.CancellationToken"

    private static let userInitiatedQueue = DispatchQueue(
        label: "app.previewplus.background.userInitiated",
        qos: .userInitiated,
        attributes: .concurrent
    )
    private static let utilityQueue = DispatchQueue(
        label: "app.previewplus.background.utility",
        qos: .utility,
        attributes: .concurrent
    )
    private static let backgroundQueue = DispatchQueue(
        label: "app.previewplus.background.background",
        qos: .background,
        attributes: .concurrent
    )
    private static let defaultQueue = DispatchQueue(
        label: "app.previewplus.background.default",
        qos: .default,
        attributes: .concurrent
    )

    private final class CancellationToken: @unchecked Sendable {
        private struct State {
            var isCancelled = false
            var handlers: [UUID: @Sendable () -> Void] = [:]
        }

        private let state = OSAllocatedUnfairLock(initialState: State())

        var isCancelled: Bool {
            state.withLock { $0.isCancelled }
        }

        func cancel() {
            let callbacks: [@Sendable () -> Void] = state.withLock { current in
                guard !current.isCancelled else { return [] }
                current.isCancelled = true
                let list = Array(current.handlers.values)
                current.handlers.removeAll()
                return list
            }
            for callback in callbacks {
                callback()
            }
        }

        func register(_ handler: @escaping @Sendable () -> Void) -> UUID? {
            let (id, runImmediately) = state.withLock { current -> (UUID?, Bool) in
                if current.isCancelled {
                    return (nil, true)
                }
                let tokenID = UUID()
                current.handlers[tokenID] = handler
                return (tokenID, false)
            }
            if runImmediately {
                handler()
            }
            return id
        }

        func unregister(_ id: UUID) {
            _ = state.withLock { current in
                current.handlers.removeValue(forKey: id)
            }
        }
    }

    private static var currentToken: CancellationToken? {
        Thread.current.threadDictionary[threadTokenKey] as? CancellationToken
    }

    private static func queue(for priority: TaskPriority) -> DispatchQueue {
        switch priority {
        case .high, .userInitiated:
            return userInitiatedQueue
        case .utility, .low:
            return utilityQueue
        case .background:
            return backgroundQueue
        default:
            return defaultQueue
        }
    }

    public static var isCancelled: Bool {
        Task.isCancelled || (currentToken?.isCancelled ?? false)
    }

    public static func checkCancellation() throws {
        if isCancelled {
            throw CancellationError()
        }
    }

    public static func withCancellationHandler<T>(
        operation: () throws -> T,
        onCancel handler: @escaping @Sendable () -> Void
    ) rethrows -> T {
        guard let token = currentToken else {
            if Task.isCancelled {
                handler()
            }
            return try operation()
        }
        let handlerID = token.register(handler)
        defer {
            if let handlerID {
                token.unregister(handlerID)
            }
        }
        return try operation()
    }

    private static func withThreadToken<T>(_ token: CancellationToken, body: () throws -> T) rethrows -> T {
        let previous = Thread.current.threadDictionary[threadTokenKey]
        Thread.current.threadDictionary[threadTokenKey] = token
        defer {
            if let previous {
                Thread.current.threadDictionary[threadTokenKey] = previous
            } else {
                Thread.current.threadDictionary.removeObject(forKey: threadTokenKey)
            }
        }
        return try body()
    }

    public static func run<T: Sendable>(
        priority: TaskPriority = .userInitiated,
        operation: @Sendable @escaping () throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let token = CancellationToken()
        let workQueue = queue(for: priority)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    token.cancel()
                }
                if token.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                workQueue.async {
                    if token.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    do {
                        let result = try withThreadToken(token, body: operation)
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            token.cancel()
        }
    }

    public static func run<T: Sendable>(
        priority: TaskPriority = .userInitiated,
        operation: @Sendable @escaping () -> T
    ) async -> T {
        let token = CancellationToken()
        let workQueue = queue(for: priority)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    token.cancel()
                }
                workQueue.async {
                    let result = withThreadToken(token, body: operation)
                    continuation.resume(returning: result)
                }
            }
        } onCancel: {
            token.cancel()
        }
    }
}
