import Foundation
import Testing
@testable import NotchPet

struct ProviderHealthTests {
    @Test func missingOrUnknownReportsAreNeverHealthy() {
        let operational = Data(#"{"status":{"indicator":"none"}}"#.utf8)
        #expect(ProviderHealth.decode(operational) == ProviderHealth.none)
        #expect(ProviderHealth.decode(Data(#"{"status":{"indicator":"major"}}"#.utf8)) == .major)
        #expect(ProviderHealth.decode(Data(#"{"status":{"indicator":"unknown"}}"#.utf8)) == nil)
        #expect(ProviderHealth.decode(Data("{}".utf8)) == nil)
        #expect(ProviderHealth.decode(operational + Data(repeating: 32, count: 32_768)) == nil)
    }
}
