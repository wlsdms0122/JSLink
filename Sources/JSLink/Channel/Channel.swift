//
//  Channel.swift
//  JSLink
//
//  Created by JSilver on 5/25/26.
//

import Foundation

/// Gathers many links into one place to read.
///
/// A channel is where stacking stops: it is not a conversation between two ends,
/// so it is not a link. The end of a member is not the end of the channel.
///
/// At most one message per member is held until it is read, and members take turns
/// in the order their messages came. A member is not pulled further meanwhile, so
/// its end is seen only after its earlier messages were read.
///
/// When the peer changes, change the id too. A reply to a message from the old peer
/// would otherwise reach the new one.
///
/// Releasing the channel gives up receiving from every member and ends the stream
/// of `receive()`.
public actor Channel<Message: Sendable> {
    // MARK: - Property
    private var members: [String: Member<Message>] = [:]
    private let handoff = Handoff<(id: String, message: Message)>()
    
    /// The ids of the attached members. An id whose link is still being opened is not included.
    public var ids: Set<String> { Set(members.filter { $0.value.task != nil }.keys) }
    
    // MARK: - Initializer
    public init() { }
    
    // MARK: - Public
    /// Returns once the link is a member and its receive side is open.
    /// The task ends when the member does: it returns on graceful closure, throws on
    /// abnormal death, and throws `CancellationError` when the member was detached.
    ///
    /// The id is taken from the moment of the call, and is free again when the
    /// receive side could not be opened. Detaching the id meanwhile makes this call
    /// throw `CancellationError`.
    @discardableResult
    public func attach(_ link: some Link<Message>, as id: String) async throws -> Task<Void, any Error> {
        guard members[id] == nil else { throw ChannelError.duplicateID }
        
        let member = Member(link: link)
        members[id] = member
        
        let stream: AsyncThrowingStream<Message, any Error>
        do {
            stream = try await link.receive()
        } catch {
            remove(id: id, attachment: member.attachment)
            throw error
        }
        
        guard members[id]?.attachment == member.attachment else { throw CancellationError() }
        
        let task = receive(from: stream, as: id, attachment: member.attachment)
        members[id]?.task = task
        
        return task
    }
    
    /// Gives up receiving from the member and frees its id. The link is not closed.
    ///
    /// The message the member was waiting to hand over is lost.
    public func detach(id: String) {
        members.removeValue(forKey: id)?.task?.cancel()
    }
    
    /// Sends to one member. Throws `ChannelError.unknownID` when there is none,
    /// and otherwise what the link throws.
    ///
    /// The member whose message was just read may have ended already, so an answer
    /// to it can throw while the other members go on.
    public func send(_ message: Message, to id: String) async throws {
        guard let member = members[id], member.task != nil else { throw ChannelError.unknownID }
        
        try await member.link.send(message)
    }
    
    /// Opens the stream of messages from every member.
    ///
    /// It is read from one place at a time. Throws `ChannelError.alreadyReceiving`
    /// while an earlier stream is held, and can be opened again once that is released.
    public func receive() throws -> AsyncStream<(id: String, message: Message)> {
        guard let reader = HandoffReader(handoff) else { throw ChannelError.alreadyReceiving }
        
        return AsyncStream(unfolding: { await reader.next() })
    }
    
    // MARK: - Private
    private func receive(
        from stream: AsyncThrowingStream<Message, any Error>,
        as id: String,
        attachment: UUID
    ) -> Task<Void, any Error> {
        Task { [weak self, handoff] in
            let result: Result<Void, any Error>
            do {
                for try await message in stream {
                    try await handoff.put((id, message))
                }
                
                result = .success(())
            } catch {
                result = .failure(error)
            }
            
            await self?.remove(id: id, attachment: attachment)
            
            // A cancelled read may end in any way the link likes.
            try Task.checkCancellation()
            try result.get()
        }
    }
    
    private func remove(id: String, attachment: UUID) {
        guard members[id]?.attachment == attachment else { return }
        
        members[id] = nil
    }
    
    deinit {
        members.values.forEach { $0.task?.cancel() }
        handoff.finish()
    }
}
