//
//  CodecLinkTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
import JSLink

@Suite("CodecLink", .timeLimit(.minutes(1)))
struct CodecLinkTests {
    private enum Reading: Codable, Equatable, Sendable {
        case value(Int)
        case unreadable(Data)
    }
    
    // MARK: - Property
    private let codec = JSONCodec()
    
    // MARK: - Initializer
    // MARK: - Test
    @Test("The bytes on the wire are what the codec encoded")
    func wireIsWhatCodecEncoded() async throws {
        // Given
        let transport = ProbeTransport()
        let sut = CodecLink([String].self, over: transport, codec: codec)
        
        // When
        try await sut.send(["hello", "world"])
        
        // Then
        #expect(transport.sent == [try codec.encode(["hello", "world"])])
    }
    
    @Test("Received bytes are decoded")
    func receivedBytesAreDecoded() async throws {
        // Given
        let transport = ProbeTransport()
        let sut = CodecLink(Int.self, over: transport, codec: codec)
        transport.deliver(Data("1".utf8))
        transport.deliver(Data("2".utf8))
        transport.finish()
        
        // When
        var received: [Int] = []
        for try await message in try await sut.receive() {
            received.append(message)
        }
        
        // Then
        #expect(received == [1, 2])
    }
    
    @Test("An unreadable message ends the link and sends nothing", arguments: ["\"text\"", "{ broken"])
    func unreadableMessageEndsLink(wire: String) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = CodecLink(Int.self, over: transport, codec: codec)
        transport.deliver(Data(wire.utf8))
        transport.deliver(Data("2".utf8))
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        
        // Then
        await #expect(throws: DecodingError.self) { try await iterator.next() }
        #expect(try await iterator.next() == nil)
        #expect(transport.pulls.count == 1)
        #expect(transport.sent.isEmpty)
        
        try await transport.releases.reached(1)
        #expect(transport.releases.count == 1)
    }
    
    @Test("The link lives on when unreadable gives a value", arguments: ["\"text\"", "{ broken"])
    func unreadableValueKeepsLink(wire: String) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = CodecLink(
            Reading.self,
            over: transport,
            codec: codec,
            unreadable: { data, _ in .unreadable(data) }
        )
        transport.deliver(Data(wire.utf8))
        transport.deliver(try codec.encode(Reading.value(2)))
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        let first = try await iterator.next()
        let second = try await iterator.next()
        
        // Then
        #expect(first == .unreadable(Data(wire.utf8)))
        #expect(second == .value(2))
        #expect(transport.sent.isEmpty)
    }
    
    @Test("A message that cannot be encoded fails its send alone")
    func encodingFailureKeepsLink() async throws {
        // Given
        let transport = ProbeTransport()
        let sut = CodecLink(Double.self, over: transport, codec: codec)
        transport.deliver(Data("3.5".utf8))
        
        // When
        await #expect(throws: EncodingError.self) { try await sut.send(.infinity) }
        try await sut.send(1.5)
        
        var iterator = try await sut.receive().makeAsyncIterator()
        let received = try await iterator.next()
        
        // Then
        #expect(transport.sent == [Data("1.5".utf8)])
        #expect(received == 3.5)
    }
    
    @Test("Layers stack over transports held as any Transport")
    func stacksOverAnyTransport() async throws {
        // Given
        let pair = LoopTransport.pair()
        let transports: [any Transport] = [pair.0, pair.1]
        let links = transports.map { transport in
            CodecLink(Int.self, over: MaskLink(over: transport, mask: 0x5A), codec: codec)
        }
        let direct: [CodecLink<Int>] = transports.map { CodecLink(over: $0, codec: codec) }
        
        // When
        try await links[0].send(1)
        try await direct[1].send(2)
        
        var iterator = try await links[1].receive().makeAsyncIterator()
        var directIterator = try await direct[0].receive().makeAsyncIterator()
        let received = try await iterator.next()
        let directReceived = try await directIterator.next()
        
        // Then
        #expect(received == 1)
        #expect(directReceived == 2)
    }
    
    // MARK: - Private
}
