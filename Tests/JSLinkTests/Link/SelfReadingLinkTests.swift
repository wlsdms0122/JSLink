//
//  SelfReadingLinkTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
import JSLink

/// A layer that needs receiving to keep its promise, written with public types only.
@Suite("Self-reading layer", .timeLimit(.minutes(1)))
struct SelfReadingLinkTests {
    // MARK: - Property
    private let codec = JSONCodec()
    
    // MARK: - Initializer
    // MARK: - Test
    @Test("send does not deadlock while the open receive side is not read")
    func sendDoesNotDeadlock() async throws {
        // Given
        let (near, far) = LoopTransport.pair()
        let sut = ReliableLink<_, String>(over: CodecLink(over: near, codec: codec), limit: 8)
        let peer = ReliableLink<_, String>(over: CodecLink(over: far, codec: codec), limit: 8)
        let inbox = try await sut.receive()
        let peerInbox = try await peer.receive()
        
        // When
        try await sut.send("ping")
        try await peer.send("pong")
        
        var iterator = inbox.makeAsyncIterator()
        var peerIterator = peerInbox.makeAsyncIterator()
        let received = try await iterator.next()
        let peerReceived = try await peerIterator.next()
        
        // Then
        #expect(received == "pong")
        #expect(peerReceived == "ping")
    }
    
    @Test("Dropping the top lets the bottom go")
    func droppingReachesBottom() async throws {
        // Given
        let transport = ProbeTransport()
        let sut = ReliableLink<_, String>(over: CodecLink(over: transport, codec: codec), limit: 8)
        
        // When
        do {
            let inbox = try await sut.receive()
            try await transport.pulls.reached(1)
            withExtendedLifetime(inbox) { }
        }
        
        // Then
        try await transport.releases.reached(1)
        #expect(transport.releases.count == 1)
    }
    
    @Test("Reaching the limit ends the link instead of waiting for room")
    func overflowEndsLink() async throws {
        // Given
        let transport = ProbeTransport()
        let sut = ReliableLink<_, String>(over: CodecLink(over: transport, codec: codec), limit: 1)
        transport.deliver(try codec.encode(Reliable.data(1, "kept")))
        transport.deliver(try codec.encode(Reliable.data(2, "over")))
        
        // When
        let inbox = try await sut.receive()
        try await transport.releases.reached(1)
        
        // Then
        var iterator = inbox.makeAsyncIterator()
        #expect(try await iterator.next() == "kept")
        await #expect(throws: ReliableLink<CodecLink<ProbeTransport, Reliable<String>>, String>.Failure.overflow) {
            try await iterator.next()
        }
        #expect(transport.sent.count == 1)
    }
    
    // MARK: - Private
}
