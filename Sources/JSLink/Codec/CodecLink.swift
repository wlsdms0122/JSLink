//
//  CodecLink.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// Speaks values over a link that speaks bytes.
///
/// It says nothing of its own on the wire: what it hands down is exactly what the
/// codec encoded. A value that cannot be encoded fails that `send` alone, and the
/// link lives on.
public struct CodecLink<Lower: Link, Message: Codable & Sendable>: Link where Lower.Message == Data {
    // MARK: - Property
    private let lower: Lower
    private let codec: any Codec
    private let unreadable: @Sendable (Data, any Error) throws -> Message
    
    // MARK: - Initializer
    /// `unreadable` says what a message that could not be decoded means to the
    /// layer above. What it throws ends the link; it throws the decoding error by default.
    public init(
        _ message: Message.Type = Message.self,
        over lower: Lower,
        codec: any Codec,
        unreadable: @escaping @Sendable (Data, any Error) throws -> Message = { _, error in throw error }
    ) {
        self.lower = lower
        self.codec = codec
        self.unreadable = unreadable
    }
    
    // MARK: - Public
    public func send(_ message: Message) async throws {
        try await lower.send(codec.encode(message))
    }
    
    public func receive() async throws -> AsyncThrowingStream<Message, any Error> {
        let codec = codec
        let unreadable = unreadable
        
        let messages = try await lower.receive().map { data in
            do {
                return try codec.decode(Message.self, from: data)
            } catch {
                return try unreadable(data, error)
            }
        }
        
        return AsyncThrowingStream(pulling: messages)
    }
    
    // MARK: - Private
}
