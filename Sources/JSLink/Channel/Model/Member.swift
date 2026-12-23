//
//  Member.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// A link attached to a channel.
struct Member<Message: Sendable>: Sendable {
    // MARK: - Property
    /// Tells this attachment from another one under the same id.
    let attachment: UUID
    let link: any Link<Message>
    /// `nil` while the receive side is being opened.
    var task: Task<Void, any Error>?
    
    // MARK: - Initializer
    init(link: any Link<Message>) {
        self.attachment = UUID()
        self.link = link
        self.task = nil
    }
    
    // MARK: - Public
    // MARK: - Private
}
