//
//  Handoff.swift
//  JSLink
//
//  Created by JSilver on 12/24/26.
//

import Foundation
import os

/// Passes elements from many producers to one consumer without a buffer.
///
/// A producer waits until its element is taken, so each holds at most one.
/// Elements are taken in the order they were put.
final class Handoff<Element: Sendable>: Sendable {
    private struct Offer {
        let id: UUID
        let element: Element
        let continuation: CheckedContinuation<Void, any Error>
    }
    
    private struct State {
        var offers: [Offer] = []
        var consumer: CheckedContinuation<Element?, Never>?
        var isFinished = false
        var isClaimed = false
    }
    
    // MARK: - Property
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    
    // MARK: - Initializer
    // MARK: - Public
    /// Returns once the element is taken. When cancelled or finished before that,
    /// throws `CancellationError` and the element is lost.
    nonisolated(nonsending) func put(_ element: Element) async throws {
        let id = UUID()
        
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                offer(Offer(id: id, element: element, continuation: continuation))
            }
        } onCancel: {
            withdraw(id)
        }
    }
    
    /// Waits for the earliest element. Returns `nil` when cancelled or finished.
    nonisolated(nonsending) func take() async -> Element? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                accept(continuation)
            }
        } onCancel: {
            dismissConsumer()
        }
    }
    
    /// Ends the handoff. Whoever waits is let go.
    func finish() {
        let (offers, consumer) = state.withLockUnchecked { state in
            defer {
                state.offers = []
                state.consumer = nil
            }
            state.isFinished = true
            
            return (state.offers, state.consumer)
        }
        
        offers.forEach { $0.continuation.resume(throwing: CancellationError()) }
        consumer?.resume(returning: nil)
    }
    
    /// Takes the consumer's place. Returns `false` when it is already taken.
    func claim() -> Bool {
        state.withLockUnchecked { state in
            guard !state.isClaimed else { return false }
            
            state.isClaimed = true
            return true
        }
    }
    
    /// Gives the consumer's place back.
    func unclaim() {
        state.withLockUnchecked { $0.isClaimed = false }
    }
    
    // MARK: - Private
    private func offer(_ offer: Offer) {
        // `onCancel` may have run before the offer was made. The cancelled flag is
        // set before it runs, so reading the flag inside the lock misses neither order.
        let resume: () -> Void = state.withLockUnchecked { state in
            guard !state.isFinished && !Task.isCancelled else {
                return { offer.continuation.resume(throwing: CancellationError()) }
            }
            
            guard let consumer = state.consumer else {
                state.offers.append(offer)
                return { }
            }
            
            state.consumer = nil
            return {
                consumer.resume(returning: offer.element)
                offer.continuation.resume()
            }
        }
        
        resume()
    }
    
    private func withdraw(_ id: UUID) {
        let offer = state.withLockUnchecked { state in
            state.offers.firstIndex { $0.id == id }.map { state.offers.remove(at: $0) }
        }
        
        offer?.continuation.resume(throwing: CancellationError())
    }
    
    private func accept(_ consumer: CheckedContinuation<Element?, Never>) {
        let resume: () -> Void = state.withLockUnchecked { state in
            guard state.consumer == nil else {
                fatalError("A channel is read from one place; next() was called while another call was waiting.")
            }
            
            guard !state.isFinished && !Task.isCancelled else {
                return { consumer.resume(returning: nil) }
            }
            
            guard !state.offers.isEmpty else {
                state.consumer = consumer
                return { }
            }
            
            let offer = state.offers.removeFirst()
            return {
                consumer.resume(returning: offer.element)
                offer.continuation.resume()
            }
        }
        
        resume()
    }
    
    private func dismissConsumer() {
        let consumer = state.withLockUnchecked { state in
            defer { state.consumer = nil }
            return state.consumer
        }
        
        consumer?.resume(returning: nil)
    }
}
