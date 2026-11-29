import Foundation
import Testing

@testable import Routeline

@Suite struct WebLinksTests {
  @Test func everyLinkIsAnHTTPSAddressWithAHost() {
    for url in WebLinks.all {
      #expect(url.scheme == "https", "\(url) is not https")
      #expect(url.host?.isEmpty == false, "\(url) has no host")
    }
  }

  @Test func thePrivacyPolicyAndSupportPagesAreThoseOfTheSite() {
    #expect(WebLinks.privacyPolicy.absoluteString == "https://tinylevers.pages.dev/routeline/privacy/")
    #expect(WebLinks.support.absoluteString == "https://tinylevers.pages.dev/routeline/support/")
  }
}
