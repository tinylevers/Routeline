import Foundation

/// Every web address the app can open, in one place. They open only from Settings > Licences, never from the map or a sheet.
enum WebLinks {
  static let privacyPolicy = URL(string: "https://tinylevers.pages.dev/routeline/privacy/")!
  static let support = URL(string: "https://tinylevers.pages.dev/routeline/support/")!
  static let sourceCode = URL(string: "https://github.com/tinylevers/Routeline")!
  static let openStreetMapCopyright = URL(string: "https://www.openstreetmap.org/copyright")!

  static let all = [privacyPolicy, support, sourceCode, openStreetMapCopyright]
}
