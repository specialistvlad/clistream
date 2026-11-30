import CryptoKit
import FileProvider
import Foundation
import Security

// The acceptance app has its own bundle and group identifiers.
enum FinderStorage {
  struct Enrollment: Decodable {
    let Address, Pin: String

    // The address is the signed host and port. The pin is still the trust
    // anchor. Include both so a different address or key has its own slot.
    var id: String {
      SHA256.hash(data: Data(("clistream-enrollment\0" + Pin + "\0" + Address).utf8))
        .map { String(format: "%02x", $0) }.joined()
    }

    static func validID(_ value: String) -> Bool {
      value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static func load(in directory: URL) throws -> Enrollment {
      let record = directory.appendingPathComponent("server.json")
      let value = try JSONDecoder().decode(Enrollment.self, from: Data(contentsOf: record))
      guard validID(value.Pin), !value.Address.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
      return value
    }

    func storedID(in directory: URL, legacyRoot: Bool) throws -> String {
      let id = legacyRoot ? Pin : directory.lastPathComponent
      guard id == Pin || id == self.id else { throw CocoaError(.fileReadCorruptFile) }
      return id
    }
  }

  #if os(iOS)
  private final class BundleMarker: NSObject {}
  #endif
  static func container() throws -> URL {
    #if os(iOS)
    let bundle = Bundle(for: BundleMarker.self)
    let group: String
    if let extensionInfo = bundle.object(forInfoDictionaryKey: "NSExtension") as? [String: Any] {
      guard let declared = extensionInfo["NSExtensionFileProviderDocumentGroup"] as? String else {
        throw CocoaError(.fileReadNoPermission)
      }
      group = declared
    } else {
      guard let appID = bundle.bundleIdentifier else { throw CocoaError(.fileReadNoPermission) }
      group = "group." + appID + ".workspace"
    }
    #else
    guard let task = SecTaskCreateFromSelf(nil),
      let groups = SecTaskCopyValueForEntitlement(
        task, "com.apple.security.application-groups" as CFString, nil) as? [String],
      let group = groups.first(where: { $0.hasSuffix(".workspace") })
    else { throw CocoaError(.fileReadNoPermission) }
    #endif
    guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    else { throw CocoaError(.fileReadNoPermission) }
    var root = folder.appendingPathComponent("CLIStream", isDirectory: true)
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try root.setResourceValues(values)
    return root
  }

  static func credentialDirectory(_ id: String) throws -> URL {
    let root = try container()
    guard try servers(in: root).contains(where: { $0.id == id }) else {
      throw NSFileProviderError(.notAuthenticated)
    }
    return try existingEnrollment(id, in: root)
  }

  static func existingEnrollment(_ id: String, in root: URL) throws -> URL {
    let canonical = try credentialDirectory(id, in: root)
    for folder in [canonical, root] {
      let record = folder.appendingPathComponent("server.json")
      guard FileManager.default.fileExists(atPath: record.path) else { continue }
      let enrollment = try Enrollment.load(in: folder)
      if try enrollment.storedID(in: folder, legacyRoot: folder == root) == id {
        return folder
      }
    }
    throw NSFileProviderError(.notAuthenticated)
  }

  static func credentialDirectory(_ id: String, in root: URL) throws -> URL {
    guard Enrollment.validID(id) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return root.appendingPathComponent("Servers", isDirectory: true)
      .appendingPathComponent(id, isDirectory: true)
  }

  struct Server: Codable, Equatable {
    let id: String
    let name: String
    // Older catalogs use the pin as the location ID.
    enum CodingKeys: String, CodingKey { case id = "pin", name }
  }

  static func servers(in root: URL? = nil) throws -> [Server] {
    let url = try (root ?? container()).appendingPathComponent("finder-servers.json")
    do { return try JSONDecoder().decode([Server].self, from: Data(contentsOf: url)) } catch let
      error as CocoaError where error.code == .fileReadNoSuchFile
    { return [] }
  }

  static var domain: NSFileProviderDomain {
    let domain = NSFileProviderDomain(
      identifier: NSFileProviderDomainIdentifier("workspaces"), displayName: "CLIStream")
    domain.supportsSyncingTrash = false
    #if DEBUG && os(macOS)
      if let task = SecTaskCreateFromSelf(nil),
        SecTaskCopyValueForEntitlement(
          task, "com.apple.developer.fileprovider.testing-mode" as CFString, nil) as? Bool == true
      {
        domain.testingModes = [.alwaysEnabled]
      }
    #endif
    return domain
  }
}

enum FinderID {
  static let root = NSFileProviderItemIdentifier.rootContainer.rawValue
  static func make(_ parts: String...) -> String {
    parts.map { Data($0.utf8).base64EncodedString() }.joined(separator: ".")
  }
  static func workspace(_ serverID: String, _ id: String) -> String { make("workspace", serverID, id) }
  static func locationName(_ name: String) -> String {
    #if os(iOS)
    // These are virtual location names. Keep host:port addresses and leading
    // dots visible in Files without changing identities or remote filenames.
    let visible = name.replacingOccurrences(of: ":", with: "：")
    return visible.hasPrefix(".") ? "․" + visible.dropFirst() : visible
    #else
    return name
    #endif
  }
  static func displayNames(_ pairs: [(String, String)]) -> [String: String] {
    var used = Set<String>()
    var names = [String: String]()
    for (id, name) in pairs.sorted(by: { $0.0 < $1.0 }) {
      let raw = name.replacingOccurrences(of: "/", with: "∕")
      var stem = raw.isEmpty || raw == "." || raw == ".." ? "(\(raw))" : raw
      while stem.utf8.count > 240 { stem.removeLast() }
      var candidate = stem
      var suffix = 1
      while !used.insert(candidate.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        .precomposedStringWithCanonicalMapping).inserted {
        suffix += 1
        candidate = "\(stem) (\(suffix))"
      }
      names[id] = candidate
    }
    return names
  }
  static func server(of identifier: String) -> String? {
    let parts = identifier.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count >= 2, let id = Data(base64Encoded: String(parts[1])) else { return nil }
    return String(data: id, encoding: .utf8)
  }
}
