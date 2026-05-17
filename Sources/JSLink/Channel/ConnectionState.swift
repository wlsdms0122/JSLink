//
//  ConnectionState.swift
//  JSLink
//
//  Created by JSilver on 6/21/26.
//

import Foundation

struct ConnectionState: Sendable {
    // MARK: - Property
    let connection: Connection
    let task: Task<Void, any Error>
    
    // MARK: - Initializer
    init(connection: Connection, task: Task<Void, any Error>) {
        self.connection = connection
        self.task = task
    }
    
    // MARK: - Public
    
    // MARK: - Private
}
