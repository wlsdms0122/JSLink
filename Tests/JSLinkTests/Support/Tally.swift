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
    private struct State {
        var count = 0
        var waiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []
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
            
            return reached.map(\.continuation)
        }
        
        reached.forEach { $0.resume() }
    }
    
    func reached(_ target: Int) async {
        await withCheckedContinuation { continuation in
            let isReached = state.withLock { state in
                guard state.count < target else { return true }
                
                state.waiters.append((target, continuation))
                return false
            }
            
            if isReached {
                continuation.resume()
            }
        }
    }
    
    // MARK: - Private
}
