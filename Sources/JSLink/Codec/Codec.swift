//
//  Codec.swift
//  JSLink
//
//  Created by JSilver on 5/3/26.
//

import Foundation

public protocol Codec: Sendable {
    func encode<T: Encodable>(_ value: T) throws -> Data
    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T
}
