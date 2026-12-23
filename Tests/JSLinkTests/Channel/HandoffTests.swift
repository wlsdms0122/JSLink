//
//  HandoffTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
@testable import JSLink

/// Runs on the main actor, whose jobs run in order: once `settle()` returns, every
/// task started before it has run up to where it waits.
@MainActor
@Suite("Handoff", .timeLimit(.minutes(1)))
struct HandoffTests {
    // MARK: - Property
    private let sut = Handoff<String>()
    
    // MARK: - Initializer
    // MARK: - Test
    @Test("put returns once its element is taken")
    func putWaitsUntilTaken() async throws {
        // Given
        let returned = Tally()
        let putting = Task {
            try await sut.put("a")
            returned.increment()
        }
        await settle()
        let returnedEarly = returned.count
        
        // When
        let element = await sut.take()
        try await putting.value
        
        // Then
        #expect(returnedEarly == 0)
        #expect(element == "a")
    }
    
    @Test("put gives its element to a waiting take")
    func putServesWaitingTake() async throws {
        // Given
        let taking = Task { await sut.take() }
        await settle()
        
        // When
        try await sut.put("a")
        
        // Then
        #expect(await taking.value == "a")
    }
    
    @Test("A busy producer takes turns with a waiting one")
    func producersTakeTurns() async throws {
        // Given
        let busy = Task {
            for _ in 0..<3 {
                try await sut.put("busy")
            }
        }
        let quiet = Task { try await sut.put("quiet") }
        await settle()
        
        // When
        var taken: [String?] = []
        for _ in 0..<4 {
            taken.append(await sut.take())
        }
        try await busy.value
        try await quiet.value
        
        // Then
        #expect(taken == ["busy", "quiet", "busy", "busy"])
    }
    
    @Test("A cancelled put throws, and its element is lost")
    func cancelledPutLosesElement() async throws {
        // Given
        let cancelled = Task { try await sut.put("lost") }
        let kept = Task { try await sut.put("kept") }
        await settle()
        
        // When
        cancelled.cancel()
        
        // Then
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await sut.take() == "kept")
        try await kept.value
    }
    
    @Test("A put or take that starts cancelled does not wait")
    func startingCancelledDoesNotWait() async throws {
        // Given
        let putting = Task { try await sut.put("lost") }
        let taking = Task { await sut.take() }
        
        // When
        putting.cancel()
        taking.cancel()
        
        // Then
        await #expect(throws: CancellationError.self) { try await putting.value }
        #expect(await taking.value == nil)
    }
    
    @Test("A cancelled take leaves nothing behind")
    func cancelledTakeLosesNothing() async throws {
        // Given
        let taking = Task { await sut.take() }
        await settle()
        taking.cancel()
        let cancelled = await taking.value
        
        // When
        let putting = Task { try await sut.put("a") }
        let element = await sut.take()
        try await putting.value
        
        // Then
        #expect(cancelled == nil)
        #expect(element == "a")
    }
    
    @Test("finish lets a waiting put go, and refuses later ones")
    func finishLetsPutGo() async throws {
        // Given
        let putting = Task { try await sut.put("a") }
        await settle()
        
        // When
        sut.finish()
        
        // Then
        await #expect(throws: CancellationError.self) { try await putting.value }
        await #expect(throws: CancellationError.self) { try await sut.put("b") }
        #expect(await sut.take() == nil)
    }
    
    @Test("finish lets a waiting take go")
    func finishLetsTakeGo() async throws {
        // Given
        let taking = Task { await sut.take() }
        await settle()
        
        // When
        sut.finish()
        
        // Then
        #expect(await taking.value == nil)
    }
    
    // MARK: - Private
    private func settle() async {
        await Task { }.value
    }
}
