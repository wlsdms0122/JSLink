//
//  SealLink.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import CryptoKit
import Foundation
import JSLink

/// Encrypts each message on its own. It does not notice replayed or dropped messages.
struct SealLink<Lower: Link>: Link where Lower.Message == Data {
    let lower: Lower
    let key: SymmetricKey
    
    func send(_ message: Data) async throws {
        try await lower.send(ChaChaPoly.seal(message, using: key).combined)
    }
    
    func receive() async throws -> AsyncThrowingStream<Data, any Error> {
        let key = key
        let messages = try await lower.receive().map { message in
            try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: message), using: key)
        }
        
        return AsyncThrowingStream(pulling: messages)
    }
}
