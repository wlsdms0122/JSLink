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
///
/// `send` throws when the message could not be handed to the medium: the link is
/// dead or the medium refused it. Delivery guarantees are beyond the transport
/// layer; if required, they belong to the protocol layer (e.g. acknowledgement).
///
/// Whether the received bytes are interpretable is not a transport concern;
/// interpretation failures belong to the layers above.
///
/// A medium that pushes cannot be slowed down by its reader. Its transport states
/// the limit of its buffer, what happens when the limit is exceeded, and what
/// becomes of messages that arrive before the receive side is opened.
public protocol Transport: Link where Message == Data { }
