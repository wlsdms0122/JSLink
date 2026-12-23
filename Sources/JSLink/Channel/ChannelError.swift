//
//  ChannelError.swift
//  JSLink
//
//  Created by JSilver on 6/21/26.
//

import Foundation

public enum ChannelError: Error {
    case unknownID
    case duplicateID
    case alreadyReceiving
}
