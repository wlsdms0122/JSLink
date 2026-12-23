//
//  Link.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation

/// An already-established conversation between two ends, one message at a time.
///
/// What lies beneath, a medium or another link, is not observable from above.
/// A layer takes a link and is a link again, so layers stack by composition.
///
/// Ordering, loss and duplication are not promised here. A layer that needs or
/// adds such a promise states it.
public protocol Link<Message>: Sendable {
    associatedtype Message: Sendable
    
    /// Sends one complete message over the link.
    ///
    /// A successful return means the message was at least handed to the medium,
    /// **not** that the peer received it. A layer that means more by success
    /// states it, and each layer states what its failure means.
    func send(_ message: Message) async throws
    
    /// Opens the receive side of the link and returns its message stream.
    ///
    /// The receive side is opened once and read from one place. The method itself
    /// throws when it could not be opened. Once opened, the stream expresses the
    /// link's lifecycle:
    /// - A yielded `Message` is one complete message that arrived intact.
    /// - The end of the stream (`nil`) is a graceful closure of the link.
    /// - A stream error is the link's abnormal death, never a per-message
    ///   failure: from the receiver's perspective, a message that failed to
    ///   arrive is indistinguishable from one that was never sent, so
    ///   "receiving one message failed but the link is alive" does not exist.
    ///
    /// Cancelling `next()` gives up receiving. The cancelled read ends with `nil`
    /// unless something beneath throws on cancellation, so a reader that must tell
    /// it from a graceful closure calls `Task.checkCancellation()`.
    func receive() async throws -> AsyncThrowingStream<Message, any Error>
}
