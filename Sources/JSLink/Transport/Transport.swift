//
//  Transport.swift
//  JSLink
//
//  Created by JSilver on 5/3/26.
//

import Foundation

/// An adapter that binds the JSLink system to an external communication medium.
///
/// A `Transport` carries opaque, message-oriented data over a specific medium
/// (e.g. a web view bridge, stdio, a socket). It represents an already-established
/// link; establishing the link is the responsibility of whoever creates the transport.
///
/// Each `Data` is one complete message (datagram semantics). If the underlying
/// medium is byte-stream oriented, framing must be handled inside the transport
/// implementation and never leak to the caller.
public protocol Transport: Sendable {
    /// Transmits one complete message over the link.
    ///
    /// Throws when the message could not be handed to the medium — the link is
    /// dead or the medium refused it. A successful return means the message was
    /// handed to the medium, **not** that the peer received it. Delivery
    /// guarantees are beyond the transport layer; if required, they belong to
    /// the protocol layer (e.g. acknowledgement).
    func send(_ data: Data) async throws

    /// Opens the receive side of the link and returns its message stream.
    ///
    /// The method itself throws when the receive channel could not be opened.
    /// Once opened, the stream expresses the link's lifecycle:
    /// - A yielded `Data` is one complete message that arrived intact.
    /// - `finish()` is a graceful closure of the link (peer closed, EOF).
    /// - A stream error is the link's abnormal death, never a per-message
    ///   failure — from the receiver's perspective, a message that failed to
    ///   arrive is indistinguishable from one that was never sent, so
    ///   "receiving one message failed but the link is alive" does not exist.
    ///
    /// Whether the received bytes are interpretable is not a transport concern;
    /// interpretation failures belong to the protocol layer above.
    func receive() async throws -> AsyncThrowingStream<Data, any Error>
}
