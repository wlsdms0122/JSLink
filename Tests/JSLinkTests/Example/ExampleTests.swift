//
//  ExampleTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import CryptoKit
import Foundation
import Testing
import JSLink

/// The code of the README, run over real pipes and over a bottom driven by the test.
@Suite("README examples", .timeLimit(.minutes(1)))
struct ExampleTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("The thinnest stack talks to a peer until the peer closes")
    func thinnestStack() async throws {
        // Given
        let forth = Pipe(), back = Pipe()
        let near = PipeTransport(input: back.fileHandleForReading, output: forth.fileHandleForWriting)
        let far = PipeTransport(input: forth.fileHandleForReading, output: back.fileHandleForWriting)
        let peer = CodecLink(Note.self, over: far, codec: .json())
        
        // When
        let talking = Task { try await talk(over: near) }
        
        var iterator = try await peer.receive().makeAsyncIterator()
        let received = try await iterator.next()
        try await peer.send(Note(text: "bye"))
        try back.fileHandleForWriting.close()
        
        // Then
        #expect(received?.text == "hello")
        try await talking.value
    }
    
    @Test("A medium cut in the middle of a message ends the link with an error")
    func truncatedMessageEndsLink() async throws {
        // Given
        let pipe = Pipe()
        let sut = PipeTransport(input: pipe.fileHandleForReading, output: pipe.fileHandleForWriting)
        try await sut.send(Data([1, 0x0A, 2]))
        try pipe.fileHandleForWriting.write(contentsOf: Data([0, 0, 0, 9, 1]))
        try pipe.fileHandleForWriting.close()
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        let first = try await iterator.next()
        
        // Then
        #expect(first == Data([1, 0x0A, 2]))
        await #expect(throws: PipeError.truncated) { try await iterator.next() }
    }
    
    @Test("send throws after the peer closed its reading end")
    func sendToClosedPipeThrows() async throws {
        // Given
        let forth = Pipe(), back = Pipe()
        let sut = PipeTransport(input: back.fileHandleForReading, output: forth.fileHandleForWriting)
        
        // When
        try forth.fileHandleForReading.close()
        
        // Then
        await #expect(throws: (any Error).self) { try await sut.send(Data([1])) }
    }
    
    @Test("The receive side opens while a send waits for the peer to read")
    func receiveOpensDuringSend() async throws {
        // Given
        let forth = Pipe(), back = Pipe()
        let sut = PipeTransport(input: back.fileHandleForReading, output: forth.fileHandleForWriting)
        let peer = PipeTransport(input: forth.fileHandleForReading, output: back.fileHandleForWriting)
        let large = Data(repeating: 7, count: 200_000)
        let sending = Task { try await sut.send(large) }
        
        // Returns once the pipe holds a part of the message, without taking it.
        var readable = pollfd(fd: forth.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        _ = poll(&readable, 1, -1)
        
        // When
        var iterator = try await sut.receive().makeAsyncIterator()
        try await peer.send(Data([1]))
        let received = try await iterator.next()
        
        var peerIterator = try await peer.receive().makeAsyncIterator()
        let peerReceived = try await peerIterator.next()
        try await sending.value
        
        // Then
        #expect(received == Data([1]))
        #expect(peerReceived == large)
    }
    
    @Test("Stacks of several layers are gathered by a channel")
    func stackedLayers() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let (nearA, farA) = pair()
        let (nearB, farB) = pair()
        let answering = Task { try await answer(["a": nearA, "b": nearB], key: key) }
        
        // When
        var replies: [String] = []
        for (far, text) in [(farA, "from a"), (farB, "from b")] {
            let peer = CodecLink(Note.self, over: SealLink(lower: far, key: key), codec: .json())
            try await peer.send(Note(text: text))
            
            var iterator = try await peer.receive().makeAsyncIterator()
            replies.append(try await iterator.next()?.text ?? "")
        }
        answering.cancel()
        try await answering.value
        
        // Then
        #expect(replies == ["FROM A", "FROM B"])
    }
    
    @Test("A peer that leaves without its answer does not keep the others from theirs")
    func leavingPeerDoesNotEndOthers() async throws {
        // Given
        let key = SymmetricKey(size: .bits256)
        let answered = Tally()
        let leaving = ProbeTransport(onSend: { _ in throw ProbeError.died })
        let staying = ProbeTransport(onSend: { _ in answered.increment() })
        leaving.deliver(try await sealed(Note(text: "bye"), with: key))
        leaving.finish()
        
        let answering = Task { try await answer(["leaving": leaving, "staying": staying], key: key) }
        
        // The second pull comes after the loop took the message of the first.
        try await leaving.pulls.reached(2)
        
        // When
        staying.deliver(try await sealed(Note(text: "hello"), with: key))
        try await answered.reached(1)
        answering.cancel()
        try await answering.value
        
        // Then
        #expect(staying.sent.count == 1)
    }
    
    // MARK: - Private
    private func talk(over transport: PipeTransport) async throws {
        let link = CodecLink(Note.self, over: transport, codec: .json())
        
        try await link.send(Note(text: "hello"))
        
        for try await note in try await link.receive() {
            print(note.text)
        }
    }
    
    private func answer(_ transports: [String: some Transport], key: SymmetricKey) async throws {
        let channel = Channel<Note>()
        
        for (id, transport) in transports {
            let sealed = SealLink(lower: transport, key: key)
            try await channel.attach(CodecLink(over: sealed, codec: .json()), as: id)
        }
        
        for await (id, note) in try await channel.receive() {
            do {
                try await channel.send(Note(text: note.text.uppercased()), to: id)
            } catch {
                print("\(id) was not answered: \(error)")
            }
        }
    }
    
    /// The bytes of a note as the stack of `answer` reads them.
    private func sealed(_ note: Note, with key: SymmetricKey) async throws -> Data {
        let transport = ProbeTransport()
        try await CodecLink(over: SealLink(lower: transport, key: key), codec: .json()).send(note)
        
        return transport.sent[0]
    }
    
    private func pair() -> (PipeTransport, PipeTransport) {
        let forth = Pipe(), back = Pipe()
        
        return (
            PipeTransport(input: back.fileHandleForReading, output: forth.fileHandleForWriting),
            PipeTransport(input: forth.fileHandleForReading, output: back.fileHandleForWriting)
        )
    }
}
