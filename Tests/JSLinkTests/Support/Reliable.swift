//
//  Reliable.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// What `ReliableLink` says to its peer.
enum Reliable<Body: Codable & Sendable>: Codable, Sendable {
    case data(Int, Body)
    case acknowledge(Int)
}
