//
//  LinkTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
import JSLink

/// The obligations of a layer, held by stacks of zero, one and three layers.
@Suite("Link obligations", .timeLimit(.minutes(1)))
struct LinkTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("Messages arrive whole, with the same boundaries", arguments: Stack.allCases)
    func messagesArriveWhole(stack: Stack) async throws {
        // Given
        let (near, far) = LoopTransport.pair()
        let sut = stack.link(over: near)
        let peer = stack.link(over: far)
        let messages = [Data(), Data([0]), Data("a\nb".utf8), Data(repeating: 7, count: 100_000), Data()]
        
        // When
        for message in messages {
            try await peer.send(message)
        }
        far.close()
        
        var received: [Data] = []
        for try await message in try await sut.receive() {
            received.append(message)
        }
        
        // Then
        #expect(received == messages)
    }
    
    @Test("Nothing follows a graceful closure", arguments: Stack.allCases)
    func nothingFollowsClosure(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        transport.deliver(try await stack.wire(Data([1])))
        transport.finish()
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        let first = try await iterator.next()
        let end = try await iterator.next()
        let afterEnd = try await iterator.next()
        
        // Then
        #expect(first == Data([1]))
        #expect(end == nil)
        #expect(afterEnd == nil)
    }
    
    @Test("Death arrives as the same error, and nothing follows it", arguments: Stack.allCases)
    func deathArrivesAsIs(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        transport.deliver(try await stack.wire(Data([1])))
        transport.finish(throwing: ProbeError.died)
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        let first = try await iterator.next()
        
        // Then
        #expect(first == Data([1]))
        await #expect(throws: ProbeError.died) { try await iterator.next() }
        #expect(try await iterator.next() == nil)
    }
    
    @Test("A failure to open the receive side is thrown as is", arguments: Stack.allCases)
    func openingFailureIsThrown(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport(onReceive: { throw ProbeError.refused })
        let sut = stack.link(over: transport)
        
        // When, Then
        await #expect(throws: ProbeError.refused) { _ = try await sut.receive() }
    }
    
    @Test("send returns only after the medium took the message", arguments: Stack.allCases)
    func sendWaitsForMedium(stack: Stack) async throws {
        // Given
        let entered = Tally(), opened = Tally(), returned = Tally()
        let transport = ProbeTransport(onSend: { _ in
            entered.increment()
            try await opened.reached(1)
        })
        let sut = stack.link(over: transport)
        
        // When
        let sending = Task {
            try await sut.send(Data([1]))
            returned.increment()
        }
        try await entered.reached(1)
        let returnedEarly = returned.count
        
        opened.increment()
        try await sending.value
        
        // Then
        #expect(returnedEarly == 0)
        #expect(transport.sent.count == 1)
    }
    
    @Test("send throws what the medium threw", arguments: Stack.allCases)
    func sendThrowsRefusal(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport(onSend: { _ in throw ProbeError.refused })
        let sut = stack.link(over: transport)
        
        // When, Then
        await #expect(throws: ProbeError.refused) { try await sut.send(Data([1])) }
        #expect(transport.sent.isEmpty)
    }
    
    @Test("The bottom is pulled only as often as the top", arguments: Stack.allCases)
    func bottomIsPulledOnDemand(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        let wire = try await stack.wire(Data([1]))
        for _ in 0..<1_000 {
            transport.deliver(wire)
        }
        
        // When
        let stream = try await sut.receive()
        let pullsOnOpen = transport.pulls.count
        
        var iterator = stream.makeAsyncIterator()
        for _ in 0..<3 {
            _ = try await iterator.next()
        }
        
        // Then
        #expect(pullsOnOpen == 0)
        #expect(transport.pulls.count == 3)
    }
    
    @Test("Cancelling a waiting read lets the bottom go", arguments: Stack.allCases)
    func cancellationReachesBottom(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        let stream = try await sut.receive()
        
        // When
        let reading = Task { () -> Data? in
            var iterator = stream.makeAsyncIterator()
            return try await iterator.next()
        }
        try await transport.pulls.reached(1)
        reading.cancel()
        
        // Then
        #expect(try await reading.value == nil)
        try await transport.releases.reached(1)
        #expect(transport.releases.count == 1)
    }
    
    @Test("Leaving the loop lets the bottom go", arguments: Stack.allCases)
    func leavingReachesBottom(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        transport.deliver(try await stack.wire(Data([1])))
        transport.deliver(try await stack.wire(Data([2])))
        
        // When
        for try await _ in try await sut.receive() {
            break
        }
        
        // Then
        try await transport.releases.reached(1)
        #expect(transport.releases.count == 1)
    }
    
    @Test("Dropping a stream that was never read lets the bottom go", arguments: Stack.allCases)
    func droppingReachesBottom(stack: Stack) async throws {
        // Given
        let transport = ProbeTransport()
        let sut = stack.link(over: transport)
        
        // When
        _ = try await sut.receive()
        
        // Then
        try await transport.releases.reached(1)
        #expect(transport.releases.count == 1)
    }
    
    // MARK: - Private
}
