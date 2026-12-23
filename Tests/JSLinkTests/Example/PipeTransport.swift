//
//  PipeTransport.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink

/// Bytes that arrive before `receive()` stay in the pipe. After that at most 256
/// unread chunks are kept, and one more ends the link with `PipeError.overflow`.
actor PipeTransport: Transport {
    private let input: FileHandle
    private let output: FileHandle
    
    init(input: FileHandle, output: FileHandle) {
        self.input = input
        self.output = output
        
        // A write to a closed pipe throws instead of ending the process.
        _ = fcntl(output.fileDescriptor, F_SETNOSIGPIPE, 1)
    }
    
    func send(_ message: Data) async throws {
        let length = withUnsafeBytes(of: UInt32(message.count).bigEndian) { Data($0) }
        try output.write(contentsOf: length + message)
    }
    
    nonisolated func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let input = input
        let chunks = AsyncThrowingStream<Data, any Error>(bufferingPolicy: .bufferingOldest(256)) { continuation in
            input.readabilityHandler = { handle in
                let chunk = handle.availableData
                
                if chunk.isEmpty {
                    continuation.finish()
                } else if case .dropped = continuation.yield(chunk) {
                    continuation.finish(throwing: PipeError.overflow)
                }
            }
            continuation.onTermination = { _ in input.readabilityHandler = nil }
        }
        
        return AsyncThrowingStream(pulling: FrameSequence(chunks: chunks))
    }
}
