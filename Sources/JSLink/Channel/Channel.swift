//
//  Channel.swift
//  JSLink
//
//  Created by JSilver on 5/25/26.
//

import Foundation

public actor Channel<E: Envelope>: Sendable {
    // MARK: - Property
    /// The unique identifier of the channel.
    public let id: String
    /// Attached connetions.
    private var states: [String: ConnectionState] = [:]
    
    private var continuation: AsyncStream<(E, String)>.Continuation? {
        didSet {
            oldValue?.finish()
        }
    }

    // MARK: - Initializer
    public init(id: String) {
        self.id = id
    }

    // MARK: - Public
    public func attach(connection: Connection, as id: String) async throws {
        states[id] = ConnectionState(
            connection: connection,
            task: try await receive(from: connection, as: id)
        )
    }
    
    public func detach(id: String) {
        guard let connection = states[id] else { return }
        
        states[id] = nil
        
        connection.task.cancel()
    }
    
    public func send(_ envelope: E, to id: String? = nil) async throws {
        if let id {
            guard let state = states[id] else { throw ChannelError.unknownID }
            // Send data to the connection.
            try await send(envelope, to: state.connection)
        } else {
            // Broadcast data to all connections if the id not specified.
            for state in states.values {
                try await send(envelope, to: state.connection)
            }
        }
    }

    public func receive() async throws -> AsyncStream<(E, String)> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }
    
    // MARK: - Private
    private func send(_ envelope: E, to connection: Connection) async throws {
        let data = try connection.codec.encode(envelope)
        try await connection.transport.send(data)
    }
    
    private func receive(
        from connection: Connection,
        as id: String
    ) async throws -> Task<Void, any Error> {
        let stream = try await connection.transport.receive()
        
        return Task { [weak self] in
            do {
                for try await data in stream {
                    do {
                        let envelope = try connection.codec.decode(E.self, from: data)
                        await self?.continuation?.yield((envelope, id))
                    } catch {
                        try? await self?.send(E.error(JSLinkError(code: .decodingFailed, message: error.localizedDescription)), to: connection)
                    }
                }
            } catch {
                // Link died abnormally. Same exit path as graceful finish.
            }
            
            await self?.detach(id: id)
        }
    }
}
