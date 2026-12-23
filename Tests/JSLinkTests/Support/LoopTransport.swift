//
//  LoopTransport.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink

/// One end of an in-memory medium. What one end sends, the other receives.
///
/// The buffer has no limit, and messages that arrive before the receive side is
/// opened are kept.
final class LoopTransport: Transport {
    // MARK: - Property
    private let incoming: AsyncThrowingStream<Data, any Error>
    private let outgoing: AsyncThrowingStream<Data, any Error>.Continuation
    
    // MARK: - Initializer
    private init(
        incoming: AsyncThrowingStream<Data, any Error>,
        outgoing: AsyncThrowingStream<Data, any Error>.Continuation
    ) {
        self.incoming = incoming
        self.outgoing = outgoing
    }
    
    // MARK: - Public
    static func pair() -> (LoopTransport, LoopTransport) {
        let (left, toLeft) = AsyncThrowingStream<Data, any Error>.makeStream()
        let (right, toRight) = AsyncThrowingStream<Data, any Error>.makeStream()
        
        return (
            LoopTransport(incoming: left, outgoing: toRight),
            LoopTransport(incoming: right, outgoing: toLeft)
        )
    }
    
    func send(_ message: Data) async throws {
        guard case .enqueued = outgoing.yield(message) else { throw ProbeError.died }
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        incoming
    }
    
    /// Closes this end. The peer sees a graceful closure.
    func close() {
        outgoing.finish()
    }
    
    // MARK: - Private
}
