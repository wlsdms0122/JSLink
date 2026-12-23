//
//  MaskLink.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink

/// A pulling layer over bytes: flips every byte with a mask.
struct MaskLink<Lower: Link>: Link where Lower.Message == Data {
    // MARK: - Property
    private let lower: Lower
    private let mask: UInt8
    
    // MARK: - Initializer
    init(over lower: Lower, mask: UInt8) {
        self.lower = lower
        self.mask = mask
    }
    
    // MARK: - Public
    func send(_ message: Data) async throws {
        try await lower.send(Data(message.map { $0 ^ mask }))
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let mask = mask
        let messages = try await lower.receive().map { message in Data(message.map { $0 ^ mask }) }
        
        return AsyncThrowingStream(pulling: messages)
    }
    
    // MARK: - Private
}
