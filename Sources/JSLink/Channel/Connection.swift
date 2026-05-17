//
//  Connection.swift
//  JSLink
//
//  Created by JSilver on 6/19/26.
//

import Foundation

public struct Connection: Sendable {
    // MARK: - Property
    ///
    public let transport: any Transport
    ///
    public let codec: any Codec
    
    // MARK: - Initializer
    public init(
        transport: any Transport,
        codec: any Codec
    ) {
        self.id = id
        self.transport = transport
        self.codec = codec
    }
    
    // MARK: - Public
    
    // MARK: - Private
}
