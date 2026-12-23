//
//  AsyncThrowingStream+Pulling.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation

public extension AsyncThrowingStream where Element: Sendable, Failure == any Error {
    /// Adopts a sequence on demand: no task, no buffer, and nothing after the end.
    ///
    /// The stream is the only owner of the sequence's iterator. It is released when
    /// the sequence ends or throws, and when the stream is dropped or cancelled.
    init<Base: AsyncSequence & Sendable>(pulling base: Base) where Base.Element == Element {
        let iterator = PullIterator(base)
        
        self.init(unfolding: { try await iterator.next() })
    }
}
