//
//  HTMLLinkStyling.swift
//  Podstash
//

import Foundation
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// NSAttributedString's HTML importer bakes an explicit foreground color into every link run.
/// That platform color is cleared and replaced with the app's accent color (brand purple).
/// Clearing alone isn't enough: with no color set, macOS draws links in the system link blue
/// rather than the tint.
enum HTMLLinkStyling {
    static func tintingLinks(_ input: AttributedString) -> AttributedString {
        var output = input
        for run in input.runs where run.link != nil {
            output[run.range].foregroundColor = .accentColor
            #if os(macOS)
            output[run.range].appKit.foregroundColor = nil
            #else
            output[run.range].uiKit.foregroundColor = nil
            #endif
        }
        return output
    }
}
