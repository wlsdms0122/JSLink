//
//  FrameSequence.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// Cuts chunks of bytes into messages, each led by its length in four bytes.
struct FrameSequence<Base: AsyncSequence & Sendable>: AsyncSequence, Sendable where Base.Element == Data {
    struct AsyncIterator: AsyncIteratorProtocol {
        var chunks: Base.AsyncIterator
        var buffer = Data()
        
        mutating func next() async throws -> Data? {
            while true {
                let length = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
                
                if buffer.count >= 4 + length {
                    let message = Data(buffer.dropFirst(4).prefix(length))
                    buffer = Data(buffer.dropFirst(4 + length))
                    
                    return message
                }
                
                guard let chunk = try await chunks.next() else {
                    guard buffer.isEmpty || Task.isCancelled else { throw PipeError.truncated }
                    return nil
                }
                
                buffer.append(chunk)
            }
        }
    }
    
    let chunks: Base
    
    func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(chunks: chunks.makeAsyncIterator())
    }
}
