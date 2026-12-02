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
        let task = Task.detached(priority: priority) { try operation() }
        return try await withTaskCancellationHandler {
            try await task.value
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
            await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
