//
//  ProbeError.swift
//  JSLinkTests
//
//  Created by JSilver on 12/24/26.
//

import Foundation

enum ProbeError: Error, Equatable {
    case died
    case refused
    case alreadyOpened
}
