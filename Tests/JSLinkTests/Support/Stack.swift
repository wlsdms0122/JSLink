//
//  Stack.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import JSLink

/// Stacks of zero, one and three layers that speak bytes at the top.
enum Stack: Int, CaseIterable, Sendable {
    case bare = 0
    case single = 1
    case triple = 3
    
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func link(over transport: some Link<Data>) -> any Link<Data> {
        switch self {
        case .bare:
            transport
        
        case .single:
            MaskLink(over: transport, mask: 0x5A)
        
        case .triple:
            MaskLink(
                over: CodecLink(Data.self, over: MaskLink(over: transport, mask: 0x5A), codec: .json()),
                mask: 0x33
            )
        }
    }
    
    /// The bytes that this stack hands to the medium for a message.
    func wire(_ message: Data) async throws -> Data {
        let transport = ProbeTransport()
        try await link(over: transport).send(message)
        
        return transport.sent[0]
    }
    
    // MARK: - Private
}
