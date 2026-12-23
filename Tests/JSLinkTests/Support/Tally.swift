//
//  Tally.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import os

/// A count that can be waited for, so that tests follow events instead of time.
final class Tally: Sendable {
    private struct Waiter {
        let id: UUID
        let target: Int
        let continuation: CheckedContinuation<Void, any Error>
    }
    
    private struct State {
        var count = 0
        var waiters: [Waiter] = []
    }
    
    // MARK: - Property
    private let state = OSAllocatedUnfairLock(initialState: State())
    
    var count: Int { state.withLock { $0.count } }
    
    // MARK: - Initializer
    // MARK: - Public
    func increment() {
        let reached = state.withLock { state in
            state.count += 1
            
            let count = state.count
            let reached = state.waiters.filter { $0.target <= count }
            state.waiters.removeAll { $0.target <= count }
            
            return reached
        }
        
        reached.forEach { $0.continuation.resume() }
    }
    
    /// Throws `CancellationError` when cancelled, so that the time limit of a suite
    /// ends a test that waits for something that never happens.
    func reached(_ target: Int) async throws {
        let id = UUID()
        
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                wait(Waiter(id: id, target: target, continuation: continuation))
            }
        } onCancel: {
            cancel(id)
        }
    }
    
    // MARK: - Private
    private func wait(_ waiter: Waiter) {
        let result: Result<Void, any Error>? = state.withLock { state in
            guard state.count < waiter.target else { return .success(()) }
            guard !Task.isCancelled else { return .failure(CancellationError()) }
            
            state.waiters.append(waiter)
            return nil
        }
        
        if let result {
            waiter.continuation.resume(with: result)
        }
    }
    
    private func cancel(_ id: UUID) {
        let waiter = state.withLock { state in
            state.waiters.firstIndex { $0.id == id }.map { state.waiters.remove(at: $0) }
        }
        
        waiter?.continuation.resume(throwing: CancellationError())
    }
}
