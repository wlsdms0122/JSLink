//
//  HandoffReader.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// The one consumer of a handoff. The place is free again the moment this is released.
final class HandoffReader<Element: Sendable>: Sendable {
    // MARK: - Property
    private let handoff: Handoff<Element>
    
    // MARK: - Initializer
    init?(_ handoff: Handoff<Element>) {
        guard handoff.claim() else { return nil }
        
        self.handoff = handoff
    }
    
    // MARK: - Public
    func next() async -> Element? {
        await handoff.take()
    }
    
    // MARK: - Private
    deinit {
        handoff.unclaim()
    }
}
