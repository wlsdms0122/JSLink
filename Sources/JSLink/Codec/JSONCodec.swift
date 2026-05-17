//
//  JSONCodec.swift
//  JSLink
//
//  Created by JSilver on 5/3/26.
//

import Foundation

public struct JSONCodec: Codec {
    // MARK: - Property
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    
    // MARK: - Initializer
    public init(
        encoder: JSONEncoder? = nil,
        decoder: JSONDecoder? = nil
    ) {
        self.encoder = encoder ?? JSONEncoder()
        self.decoder = decoder ?? JSONDecoder()
    }
    
    // MARK: - Public
    public func encode<T: Encodable>(_ value: T) throws -> Data {
        try encoder.encode(value)
    }
    
    public func decode<T: Decodable>(_ type: T.Type = T.self, from data: Data) throws -> T {
        try decoder.decode(T.self, from: data)
    }
    
    // MARK: - Private
}

public extension Codec where Self == JSONCodec {
    static func json(encoder: JSONEncoder? = nil, decoder: JSONDecoder? = nil) -> Self { JSONCodec(encoder: encoder, decoder: decoder) }
}
