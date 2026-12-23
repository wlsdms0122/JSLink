//
//  ReliableLink.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink

/// A layer that reads by itself: `send` returns once the peer's layer took the message.
///
/// The receive side has to be open for an acknowledgement to be read. Messages wait
/// for the reader up to `limit`; one more ends the link with an error. Once the
/// receive side has ended, nobody reads acknowledgements, and `send` throws.
actor ReliableLink<Body: Codable & Sendable>: Link {
    enum Failure: Error {
        case overflow
        case closed
    }
    
    // MARK: - Property
    private let lower: any Link<Reliable<Body>>
    private let limit: Int
    
    private var number = 0
    private var acknowledgements: [Int: AsyncThrowingStream<Void, any Error>.Continuation] = [:]
    private var ending: (any Error)?
    
    // MARK: - Initializer
    init(over lower: some Link<Reliable<Body>>, limit: Int) {
        self.lower = lower
        self.limit = limit
    }
    
    // MARK: - Public
    func send(_ message: Body) async throws {
        if let ending { throw ending }
        
        number += 1
        let number = number
        
        let (acknowledged, continuation) = AsyncThrowingStream<Void, any Error>.makeStream()
        acknowledgements[number] = continuation
        defer { acknowledgements[number] = nil }
        
        try await lower.send(.data(number, message))
        
        for try await _ in acknowledged {
            return
        }
        throw CancellationError()
    }
    
    func receive() async throws -> AsyncThrowingStream<Body, any Error> {
        let messages = try await lower.receive()
        let (stream, continuation) = AsyncThrowingStream<Body, any Error>.makeStream(
            bufferingPolicy: .bufferingOldest(limit)
        )
        
        let reading = Task {
            do {
                for try await message in messages {
                    try await take(message, into: continuation)
                }
                
                close(throwing: Failure.closed)
                continuation.finish()
            } catch {
                close(throwing: error)
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in reading.cancel() }
        
        return stream
    }
    
    // MARK: - Private
    private func take(
        _ message: Reliable<Body>,
        into continuation: AsyncThrowingStream<Body, any Error>.Continuation
    ) async throws {
        switch message {
        case let .data(number, body):
            if case .dropped = continuation.yield(body) {
                throw Failure.overflow
            }
            
            try await lower.send(.acknowledge(number))
        
        case let .acknowledge(number):
            acknowledgements[number]?.yield()
        }
    }
    
    private func close(throwing error: any Error) {
        ending = error
        acknowledgements.values.forEach { $0.finish(throwing: error) }
    }
}
