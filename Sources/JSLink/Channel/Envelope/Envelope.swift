//
//  Envelope.swift
//  JSLink
//
//  Created by JSilver on 8/2/26.
//

import Foundation

public protocol Envelope: Sendable, Codable {
    static func error(_ error: JSLinkError) -> Self
}
