//
//  PodcastSearchPolicyTests.swift
//  PodstashTests
//

import Testing
@testable import Podstash

@Suite("PodcastSearchPolicy")
struct PodcastSearchPolicyTests {

    @Test("Empty term can't be searched")
    func emptyTerm() {
        #expect(PodcastSearchPolicy.canSearch("") == false)
    }

    @Test("Whitespace-only term can't be searched")
    func whitespaceTerm() {
        #expect(PodcastSearchPolicy.canSearch("   \n\t") == false)
    }

    @Test("A real term can be searched")
    func realTerm() {
        #expect(PodcastSearchPolicy.canSearch("  bailout ") == true)
    }
}
