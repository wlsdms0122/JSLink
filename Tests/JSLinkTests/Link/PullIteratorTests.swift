//
//  PullIteratorTests.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import Testing
@testable import JSLink

@Suite("PullIterator", .timeLimit(.minutes(1)))
struct PullIteratorTests {
    /// A sequence that would go on after its end if it were asked again.
    private struct Script: AsyncSequence, Sendable {
        struct AsyncIterator: AsyncIteratorProtocol {
            var steps: ArraySlice<Result<Int?, ProbeError>>
            
            mutating func next() async throws -> Int? {
                try steps.popFirst()?.get()
            }
        }
        
        let steps: [Result<Int?, ProbeError>]
        
        func makeAsyncIterator() -> AsyncIterator {
            AsyncIterator(steps: steps[...])
        }
    }
    
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("The base is not asked again after nil")
    func endsOnceAfterNil() async throws {
        // Given
        let sut = PullIterator(Script(steps: [.success(1), .success(nil), .success(2)]))
        
        // When
        let first = try await sut.next()
        let end = try await sut.next()
        let afterEnd = try await sut.next()
        
        // Then
        #expect(first == 1)
        #expect(end == nil)
        #expect(afterEnd == nil)
    }
    
    @Test("The base is not asked again after an error")
    func endsOnceAfterError() async throws {
        // Given
        let sut = PullIterator(Script(steps: [.success(1), .failure(.died), .success(2)]))
        
        // When
        let first = try await sut.next()
        
        // Then
        #expect(first == 1)
        await #expect(throws: ProbeError.died) { try await sut.next() }
        #expect(try await sut.next() == nil)
    }
    
    // MARK: - Private
}
