//
//  SpyTransport.swift
//  JSLink
//
//  Created by JSilver on 6/21/26.
//

import Foundation
@testable import JSLink

final actor SpyTransport: Transport {
    // MARK: - Property
    private let codec: any Codec
    
    private var sendContinuation: AsyncStream<Data>.Continuation?
    private var receiveContinuation: AsyncThrowingStream<Data, any Error>.Continuation?
    
    init(codec: any Codec) {
        self.codec = codec
    }
    
    // MARK: - Lifecycle
    func send(_ data: Data) async throws {
        
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let (stream, continuation) = AsyncThrowingStream<Data, any Error>.makeStream()
        self.receiveContinuation = continuation
        
        return stream
    }
    
    // MARK: - Public
    func emit<T: Encodable>(_ data: T) throws {
        let data = try codec.encode(data)
        receiveContinuation?.yield(data)
    }
    
    func capture<T: Decodable>() -> [T] {
        let (stream, continuation) = AsyncStream<Data>.makeStream()
        
        return []
    }
    
    // MARK: - Private
}
