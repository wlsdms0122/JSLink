//
//  PullIterator.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import os

/// An iterator shared by reference that is gone once its sequence has ended.
///
/// `@unchecked` holds because the iterator only leaves the lock through `take()`,
/// which hands it to one caller at a time.
final class PullIterator<Base: AsyncSequence>: @unchecked Sendable {
    private enum State {
        case idle(Base.AsyncIterator)
        case pulling
        case ended
    }
    
    // MARK: - Property
    private let state: OSAllocatedUnfairLock<State>
    
    // MARK: - Initializer
    init(_ base: Base) {
        self.state = OSAllocatedUnfairLock(uncheckedState: .idle(base.makeAsyncIterator()))
    }
    
    // MARK: - Public
    func next() async throws -> Base.Element? {
        guard var iterator = take() else { return nil }
        
        do {
            let element = try await iterator.next()
            put(element == nil ? .ended : .idle(iterator))
            
            return element
        } catch {
            put(.ended)
            throw error
        }
    }
    
    // MARK: - Private
    private func take() -> Base.AsyncIterator? {
        state.withLockUnchecked { state in
            switch state {
            case let .idle(iterator):
                state = .pulling
                return iterator
            
            case .pulling:
                // Returning `nil` here would read as a graceful closure.
                fatalError("A link is read from one place; next() was called while another call was waiting.")
            
            case .ended:
                return nil
            }
        }
    }
    
    private func put(_ next: State) {
        state.withLockUnchecked { $0 = next }
    }
}
