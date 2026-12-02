//
//  CancellableBackgroundTask.swift
//  PreviewCore
//
//  Runs blocking CPU/I/O work off the main actor while propagating parent Task cancellation.
//

import Foundation

public enum BackgroundWork {
    public static func run<T: Sendable>(
        priority: TaskPriority = .userInitiated,
        operation: @Sendable @escaping () throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let task = Task.detached(priority: priority) {
            try Task.checkCancellation()
            return try operation()
        }
        return try await withTaskCancellationHandler {
            if Task.isCancelled {
                task.cancel()
            }
            return try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    public static func run<T: Sendable>(
        priority: TaskPriority = .userInitiated,
        operation: @Sendable @escaping () -> T
    ) async -> T {
        let task = Task.detached(priority: priority) { operation() }
        return await withTaskCancellationHandler {
            if Task.isCancelled {
                task.cancel()
            }
            return await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
