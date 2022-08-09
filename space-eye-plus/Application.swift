//
//  Application.swift
//  space-eye-plus
//
//  Created by Michael Galliers on 8/8/22.
//

import Foundation
import Cocoa

class Application: NSApplication {
    let strongDelegate = AppDelegate()

    override init() {
        super.init()
        self.delegate = strongDelegate
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
