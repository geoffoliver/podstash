//
//  HTMLLinkStylingTests.swift
//  PodstashTests
//
//  Episode descriptions are parsed from HTML, which bakes an explicit color into every link.
//  Links are re-colored to the app's accent color; with no color at all, macOS falls back to
//  the system link blue rather than the tint.
//

import Foundation
import SwiftUI
import Testing
@testable import Podstash

#if os(macOS)
import AppKit
private typealias PlatformColor = NSColor
#else
import UIKit
private typealias PlatformColor = UIColor
#endif

@Suite("HTMLLinkStyling")
struct HTMLLinkStylingTests {

    private func parsed(_ ns: NSAttributedString) -> AttributedString {
        AttributedString(ns)
    }

    private func roundTrip(_ s: AttributedString) -> NSAttributedString {
        NSAttributedString(s)
    }

    @Test("Link runs lose their baked-in color")
    func linkColorCleared() {
        let ns = NSMutableAttributedString(string: "Support us on Patreon")
        let linkRange = NSRange(location: 14, length: 7)
        ns.addAttribute(.foregroundColor, value: PlatformColor.gray, range: NSRange(location: 0, length: 14))
        ns.addAttribute(.foregroundColor, value: PlatformColor.blue, range: linkRange)
        ns.addAttribute(.link, value: URL(string: "https://patreon.com")!, range: linkRange)

        let result = roundTrip(HTMLLinkStyling.tintingLinks(parsed(ns)))

        #expect(result.attribute(.foregroundColor, at: 16, effectiveRange: nil) == nil)
        #expect(result.attribute(.link, at: 16, effectiveRange: nil) != nil)
    }

    @Test("Link runs are colored with the accent color")
    func linkUsesAccentColor() {
        let ns = NSMutableAttributedString(string: "Support us on Patreon")
        let linkRange = NSRange(location: 14, length: 7)
        ns.addAttribute(.foregroundColor, value: PlatformColor.blue, range: linkRange)
        ns.addAttribute(.link, value: URL(string: "https://patreon.com")!, range: linkRange)

        let result = HTMLLinkStyling.tintingLinks(parsed(ns))
        let linkRun = result.runs.first { $0.link != nil }

        #expect(linkRun?.foregroundColor == Color.accentColor)
    }

    @Test("Non-link text keeps its color")
    func plainTextColorKept() {
        let ns = NSMutableAttributedString(string: "Support us on Patreon")
        ns.addAttribute(.foregroundColor, value: PlatformColor.gray, range: NSRange(location: 0, length: 14))
        ns.addAttribute(.link, value: URL(string: "https://patreon.com")!, range: NSRange(location: 14, length: 7))

        let result = roundTrip(HTMLLinkStyling.tintingLinks(parsed(ns)))

        #expect(result.attribute(.foregroundColor, at: 2, effectiveRange: nil) as? PlatformColor == PlatformColor.gray)
    }
}
