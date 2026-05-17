//
//  Transport.swift
//  JSLink
//
//  Created by JSilver on 5/3/26.
//

import Foundation

public protocol Transport: Sendable {
    func send(_ data: Data) async throws
    func receive() async throws -> AsyncThrowingStream<Data, any Error>
}
