//
//  ChannelTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
import JSLink

@Suite("Channel", .timeLimit(.minutes(1)))
struct ChannelTests {
    /// A link whose waiting read ignores cancellation until it is let go.
    private struct StubbornLink: Link {
        let entered = Tally()
        let opened = Tally()
        
        func send(_ message: Data) async throws { }
        
        func receive() async throws -> AsyncThrowingStream<Data, any Error> {
            AsyncThrowingStream(unfolding: {
                entered.increment()
                // An unstructured task does not inherit the cancellation of the read.
                _ = await Task { try? await opened.reached(1) }.value
                
                return nil
            })
        }
    }
    
    // MARK: - Property
    private let sut = Channel<Data>()
    
    // MARK: - Initializer
    // MARK: - Test
    @Test("send reaches the member right after attach returns")
    func sendFollowsAttach() async throws {
        // Given
        let transport = ProbeTransport()
        
        // When
        try await sut.attach(transport, as: "a")
        try await sut.send(Data([1]), to: "a")
        
        // Then
        #expect(await sut.ids == ["a"])
        #expect(transport.sent == [Data([1])])
    }
    
    @Test("A transport held as any Transport becomes a member")
    func attachesAnyTransport() async throws {
        // Given
        let probe = ProbeTransport()
        let transport: any Transport = probe
        
        // When
        try await sut.attach(transport, as: "a")
        try await sut.send(Data([1]), to: "a")
        
        // Then
        #expect(probe.sent == [Data([1])])
    }
    
    @Test("send throws for an id that is not a member")
    func sendToUnknownIDThrows() async throws {
        await #expect(throws: ChannelError.unknownID) { try await sut.send(Data(), to: "a") }
    }
    
    @Test("send throws what the member's link threw, and the member stays")
    func sendThrowsRefusal() async throws {
        // Given
        let transport = ProbeTransport(onSend: { _ in throw ProbeError.refused })
        try await sut.attach(transport, as: "a")
        
        // When, Then
        await #expect(throws: ProbeError.refused) { try await sut.send(Data(), to: "a") }
        #expect(await sut.ids == ["a"])
    }
    
    @Test("Messages carry the id of their member")
    func messagesCarryID() async throws {
        // Given
        let left = ProbeTransport(), right = ProbeTransport()
        try await sut.attach(left, as: "left")
        try await sut.attach(right, as: "right")
        left.deliver(Data([1]))
        right.deliver(Data([2]))
        
        // When
        var received: [String: Data] = [:]
        for await (id, message) in try await sut.receive() {
            received[id] = message
            if received.count == 2 { break }
        }
        
        // Then
        #expect(received == ["left": Data([1]), "right": Data([2])])
    }
    
    // MARK: End of a member
    
    @Test("The death of a member does not spread")
    func deathDoesNotSpread() async throws {
        // Given
        let dying = ProbeTransport(), living = ProbeTransport()
        let task = try await sut.attach(dying, as: "dying")
        try await sut.attach(living, as: "living")
        
        // When
        dying.finish(throwing: ProbeError.died)
        await #expect(throws: ProbeError.died) { try await task.value }
        
        living.deliver(Data([1]))
        var iterator = try await sut.receive().makeAsyncIterator()
        let received = await iterator.next()
        try await sut.send(Data([2]), to: "living")
        
        // Then
        #expect(await sut.ids == ["living"])
        #expect(received?.id == "living")
        #expect(received?.message == Data([1]))
        #expect(living.sent == [Data([2])])
    }
    
    @Test("The task returns on graceful closure, and the id can be used again")
    func closureFreesID() async throws {
        // Given
        let old = ProbeTransport(), new = ProbeTransport()
        let task = try await sut.attach(old, as: "a")
        
        // When
        old.finish()
        try await task.value
        try await sut.attach(new, as: "a")
        try await sut.send(Data([1]), to: "a")
        
        // Then
        #expect(old.sent.isEmpty)
        #expect(new.sent == [Data([1])])
    }
    
    @Test("The end of a member is seen after its earlier messages were read")
    func endFollowsMessages() async throws {
        // Given
        let transport = ProbeTransport()
        transport.deliver(Data([1]))
        transport.finish()
        let task = try await sut.attach(transport, as: "a")
        try await transport.pulls.reached(1)
        let idsBeforeReading = await sut.ids
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        let received = await iterator.next()
        try await task.value
        
        // Then
        #expect(idsBeforeReading == ["a"])
        #expect(received?.message == Data([1]))
        #expect(await sut.ids.isEmpty)
    }
    
    // MARK: Backpressure
    
    @Test("A member is pulled at most one message ahead of the reader")
    func memberIsPulledOneAhead() async throws {
        // Given
        let transport = ProbeTransport()
        for _ in 0..<100 {
            transport.deliver(Data([1]))
        }
        try await sut.attach(transport, as: "a")
        try await transport.pulls.reached(1)
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        var ahead = [transport.pulls.count]
        for read in 1...50 {
            _ = await iterator.next()
            ahead.append(transport.pulls.count - read)
        }
        
        // Then
        #expect(ahead.allSatisfy { $0 <= 1 })
    }
    
    @Test("A busy member does not starve another")
    func busyMemberDoesNotStarve() async throws {
        // Given
        let busy = ProbeTransport(), quiet = ProbeTransport()
        for _ in 0..<10 {
            busy.deliver(Data([1]))
        }
        quiet.deliver(Data([2]))
        try await sut.attach(busy, as: "busy")
        try await sut.attach(quiet, as: "quiet")
        
        // When
        for await (id, _) in try await sut.receive() {
            if id == "quiet" { break }
            busy.deliver(Data([1]))
        }
        
        // Then: a starved member never ends the loop, and the time limit fails.
    }
    
    // MARK: Ids
    
    @Test("An id in use is refused, and its member stays")
    func usedIDIsRefused() async throws {
        // Given
        let first = ProbeTransport(), second = ProbeTransport()
        try await sut.attach(first, as: "a")
        
        // When
        await #expect(throws: ChannelError.duplicateID) { try await sut.attach(second, as: "a") }
        try await sut.send(Data([1]), to: "a")
        
        // Then
        #expect(first.sent == [Data([1])])
        #expect(second.sent.isEmpty)
    }
    
    @Test("An id is in use while its link is being opened, but it is not a member yet")
    func openingIDIsRefused() async throws {
        // Given
        let entered = Tally(), opened = Tally()
        let slow = ProbeTransport(onReceive: {
            entered.increment()
            try await opened.reached(1)
        })
        let attaching = Task { try await sut.attach(slow, as: "a") }
        try await entered.reached(1)
        
        // When
        await #expect(throws: ChannelError.duplicateID) { try await sut.attach(ProbeTransport(), as: "a") }
        await #expect(throws: ChannelError.unknownID) { try await sut.send(Data([1]), to: "a") }
        let idsWhileOpening = await sut.ids
        
        opened.increment()
        _ = try await attaching.value
        
        // Then
        #expect(idsWhileOpening.isEmpty)
        #expect(await sut.ids == ["a"])
    }
    
    @Test("A link that could not be opened leaves its id free")
    func failedOpeningFreesID() async throws {
        // Given
        let broken = ProbeTransport(onReceive: { throw ProbeError.refused })
        
        // When
        await #expect(throws: ProbeError.refused) { try await sut.attach(broken, as: "a") }
        try await sut.attach(ProbeTransport(), as: "a")
        
        // Then
        #expect(await sut.ids == ["a"])
    }
    
    // MARK: Detaching
    
    @Test("detach frees the id at once and gives up receiving, but leaves the link open")
    func detachGivesUpReceiving() async throws {
        // Given
        let transport = ProbeTransport()
        let task = try await sut.attach(transport, as: "a")
        try await transport.pulls.reached(1)
        
        // When
        await sut.detach(id: "a")
        let idsAfterDetach = await sut.ids
        
        // Then
        #expect(idsAfterDetach.isEmpty)
        await #expect(throws: CancellationError.self) { try await task.value }
        try await transport.releases.reached(1)
        
        try await transport.send(Data([1]))
        #expect(transport.sent == [Data([1])])
    }
    
    @Test("detach does not wait for a message that nobody reads")
    func detachDropsHeldMessage() async throws {
        // Given
        let transport = ProbeTransport()
        transport.deliver(Data([1]))
        let task = try await sut.attach(transport, as: "a")
        try await transport.pulls.reached(1)
        
        // When
        await sut.detach(id: "a")
        
        // Then
        await #expect(throws: CancellationError.self) { try await task.value }
    }
    
    @Test("Cancelling the member's task ends it like detaching")
    func cancellingTaskEndsMember() async throws {
        // Given
        let transport = ProbeTransport()
        let task = try await sut.attach(transport, as: "a")
        try await transport.pulls.reached(1)
        
        // When
        task.cancel()
        
        // Then
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await sut.ids.isEmpty)
    }
    
    @Test("The late end of a detached member leaves the new one alone")
    func lateEndLeavesNewMember() async throws {
        // Given
        let old = StubbornLink(), new = ProbeTransport()
        let task = try await sut.attach(old, as: "a")
        try await old.entered.reached(1)
        await sut.detach(id: "a")
        try await sut.attach(new, as: "a")
        
        // When
        old.opened.increment()
        await #expect(throws: CancellationError.self) { try await task.value }
        try await sut.send(Data([1]), to: "a")
        
        // Then
        #expect(await sut.ids == ["a"])
        #expect(new.sent == [Data([1])])
    }
    
    @Test("Detaching an id that is being opened makes its attach throw")
    func detachWhileOpening() async throws {
        // Given
        let entered = Tally(), opened = Tally()
        let slow = ProbeTransport(onReceive: {
            entered.increment()
            try await opened.reached(1)
        })
        let new = ProbeTransport()
        let attaching = Task { try await sut.attach(slow, as: "a") }
        try await entered.reached(1)
        
        // When
        await sut.detach(id: "a")
        try await sut.attach(new, as: "a")
        opened.increment()
        
        // Then
        await #expect(throws: CancellationError.self) { _ = try await attaching.value }
        try await slow.releases.reached(1)
        
        try await sut.send(Data([1]), to: "a")
        #expect(new.sent == [Data([1])])
    }
    
    // MARK: Reading
    
    @Test("A second reader is refused, and the place is free the moment the first is released")
    func receiveReopensAtOnce() async throws {
        for _ in 0..<100 {
            // Given
            let stream = try await sut.receive()
            
            // When, Then
            await #expect(throws: ChannelError.alreadyReceiving) { _ = try await sut.receive() }
            withExtendedLifetime(stream) { }
        }
    }
    
    @Test("A new reader continues where the last one left")
    func newReaderContinues() async throws {
        // Given
        let transport = ProbeTransport()
        transport.deliver(Data([1]))
        transport.deliver(Data([2]))
        try await sut.attach(transport, as: "a")
        
        // When
        var received: [Data] = []
        for _ in 0..<2 {
            for await (_, message) in try await sut.receive() {
                received.append(message)
                break
            }
        }
        
        // Then
        #expect(received == [Data([1]), Data([2])])
    }
    
    @Test("The place is free once a cancelled reader returned")
    func cancelledReaderFreesPlace() async throws {
        // Given
        let reading = Task {
            for await _ in try await sut.receive() { }
        }
        
        // When
        reading.cancel()
        try await reading.value
        
        // Then
        _ = try await sut.receive()
    }
    
    // MARK: Lifetime
    
    @Test("Releasing the channel lets its members go and ends its stream", arguments: [true, false])
    func releasingChannelLetsMembersGo(isHoldingMessage: Bool) async throws {
        // Given
        let transport = ProbeTransport()
        if isHoldingMessage {
            transport.deliver(Data([1]))
        }
        
        var sut: Channel<Data>? = Channel()
        let task = try await sut?.attach(transport, as: "a")
        let stream = try await sut?.receive()
        try await transport.pulls.reached(1)
        
        // When
        sut = nil
        
        // Then
        try await transport.releases.reached(1)
        await #expect(throws: CancellationError.self) { try await task?.value }
        
        var iterator = stream?.makeAsyncIterator()
        #expect(await iterator?.next() == nil)
    }
    
    // MARK: - Private
}
