//
//  JSLinkError.swift
//  JSLink
//
//  Created by JSilver on 8/2/26.
//

import Foundation

public struct JSLinkError: Error, Sendable, Codable {
    public struct Code: RawRepresentable, Sendable, Codable {
        // MARK: - Property
        public let rawValue: String
        
        // MARK: - Initializer
        public init(rawValue: String) {
            self.rawValue = rawValue
        }
        
        // MARK: - Public
        // MARK: - Private
    }
    
    // MARK: - Property
    public let code: Code
    public let message: String
    
    // MARK: - Initializer
    public init(code: Code, message: String) {
        self.code = code
        self.message = message
    }
    
    // MARK: - Public
    // MARK: - Private
}

public extension JSLinkError.Code {
    static let decodingFailed = JSLinkError.Code(rawValue: "decodingFailed")
}
