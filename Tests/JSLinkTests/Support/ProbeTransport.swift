//
//  ProbeTransport.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink
import os

/// A bottom driven by the test. It counts how often it is pulled and tells when
/// its reader has let go.
final class ProbeTransport: Transport {
    // MARK: - Property
    /// Pulls that reached the bottom, waiting ones included.
    let pulls = Tally()
    /// Times the receive side was given up before the link ended.
    let releases = Tally()
    
    private let onSend: @Sendable (Data) async throws -> Void
    private let onReceive: @Sendable () async throws -> Void
    
    private let inbox: OSAllocatedUnfairLock<AsyncThrowingStream<Data, any Error>?>
    private let continuation: AsyncThrowingStream<Data, any Error>.Continuation
    private let outbox = OSAllocatedUnfairLock<[Data]>(initialState: [])
    
    /// Messages handed to the medium.
    var sent: [Data] { outbox.withLock { $0 } }
    
    // MARK: - Initializer
    init(
        onSend: @escaping @Sendable (Data) async throws -> Void = { _ in },
        onReceive: @escaping @Sendable () async throws -> Void = { }
    ) {
        let (stream, continuation) = AsyncThrowingStream<Data, any Error>.makeStream()
        let releases = releases
        
        continuation.onTermination = { termination in
            guard case .cancelled = termination else { return }
            releases.increment()
        }
        
        self.onSend = onSend
        self.onReceive = onReceive
        self.inbox = OSAllocatedUnfairLock(initialState: stream)
        self.continuation = continuation
    }
    
    // MARK: - Public
    func send(_ message: Data) async throws {
        try await onSend(message)
        outbox.withLock { $0.append(message) }
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        try await onReceive()
        
        // The stream leaves the transport, so its reader is its only owner.
        let stream = inbox.withLock { inbox in
            defer { inbox = nil }
            return inbox
        }
        guard let stream else { throw ProbeError.alreadyOpened }
        
        let pulls = pulls
        
        return AsyncThrowingStream(unfolding: {
            pulls.increment()
            var iterator = stream.makeAsyncIterator()
            
            return try await iterator.next()
        })
    }
    
    func deliver(_ message: Data) {
        continuation.yield(message)
    }
    
    func finish(throwing error: (any Error)? = nil) {
        continuation.finish(throwing: error)
    }
    
    // MARK: - Private
}
