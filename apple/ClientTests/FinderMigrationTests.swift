#if os(macOS) || os(iOS)
  import Foundation
  import XCTest

  @testable import CLIStream

  extension ClientTests {
    #if os(iOS)
    func testFilesLocationNamesForServersAndHosts() {
      let names = FinderID.displayNames([
        ("a", FinderID.locationName("build:7443")), ("b", FinderID.locationName("build：7443")),
        ("c", FinderID.locationName(".build/host")),
      ])
      XCTAssertEqual(names["a"], "build：7443")
      XCTAssertEqual(names["b"], "build：7443 (2)")
      XCTAssertEqual(names["c"], "․build∕host")
    }
    #endif

    func testFinderResolvesOnlyTheMatchingRootEnrollment() throws {
      let files = FileManager.default
      let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? files.removeItem(at: root) }
      let legacy = String(repeating: "a", count: 64)
      let current = String(repeating: "b", count: 64)
      let unknown = String(repeating: "c", count: 64)
      let nested = try FinderStorage.credentialDirectory(current, in: root)
      try files.createDirectory(at: nested, withIntermediateDirectories: true)
      for (dir, pin) in [(root, legacy), (nested, current)] {
        try JSONEncoder().encode(["Pin": pin, "Address": "localhost:7443"])
          .write(to: dir.appendingPathComponent("server.json"))
      }
      XCTAssertEqual(try FinderStorage.existingEnrollment(legacy, in: root).path, root.path)
      XCTAssertEqual(try FinderStorage.existingEnrollment(current, in: root).path, nested.path)
      XCTAssertThrowsError(try FinderStorage.existingEnrollment(unknown, in: root))
    }

    @MainActor func testSavedPairingsKeepEndpointIdentityAndLegacyKeys() throws {
      let files = FileManager.default
      let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? files.removeItem(at: root) }
      let pin = String(repeating: "a", count: 64)
      let replacement = String(repeating: "b", count: 64)
      let original = FinderStorage.Enrollment(Address: "127.0.0.1:7443", Pin: pin)
      let alias = FinderStorage.Enrollment(Address: "localhost:7443", Pin: pin)
      let older = FinderStorage.Enrollment(Address: original.Address, Pin: replacement)
      XCTAssertNotEqual(original.id, alias.id)
      XCTAssertNotEqual(original.id, older.id)

      let legacyID = pin
      for (id, record) in [(older.id, older), (legacyID, original), (alias.id, alias)] {
        let folder = try FinderStorage.credentialDirectory(id, in: root)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let metadata = folder.appendingPathComponent("server.json")
        try JSONEncoder().encode(["Pin": record.Pin, "Address": record.Address]).write(to: metadata)
        try files.setAttributes([.modificationDate: Date(timeIntervalSince1970: id == older.id ? 1000 : 2000)],
          ofItemAtPath: metadata.path)
        try Data(id.utf8).write(to: folder.appendingPathComponent("key.pem"))
        XCTAssertEqual(try FinderStorage.existingEnrollment(id, in: root), folder)
      }
      let workspace = Workspace(directory: root.path)
      workspace.load()
      XCTAssertEqual(Set(workspace.profiles.map(\.id)), [legacyID, alias.id])
      let saved = try XCTUnwrap(workspace.profiles.first { $0.id == legacyID })
      XCTAssertEqual(try String(contentsOfFile: saved.directory + "/key.pem", encoding: .utf8), legacyID)
      try workspace.remove(saved)
      let relaunched = Workspace(directory: root.path)
      relaunched.load()
      XCTAssertEqual(relaunched.profiles.map(\.id), [alias.id])
      XCTAssertThrowsError(try FinderStorage.existingEnrollment(older.id, in: root))
    }

    @MainActor func testMigratesProfilesWithoutChangingKeysOrRevivingRemovedServers() throws {
      let files = FileManager.default
      let temp = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      defer { try? files.removeItem(at: temp) }
      let legacy = temp.appendingPathComponent("old")
      let group = temp.appendingPathComponent("group")
      try files.createDirectory(at: group, withIntermediateDirectories: true)
      let a = String(repeating: "a", count: 64)
      let b = String(repeating: "b", count: 64)
      let profiles = [
        (legacy, a), (legacy.appendingPathComponent("Servers").appendingPathComponent(b), b),
      ]
      for (folder, pin) in profiles {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let record = try JSONSerialization.data(withJSONObject: [
          "Pin": pin, "Address": "localhost:7443",
        ])
        try record.write(to: folder.appendingPathComponent("server.json"))
        try Data(pin.utf8).write(to: folder.appendingPathComponent("key.pem"))
      }
      // Reproduce a crash after publishing both files and removing only the old private key.
      let partial = try FinderStorage.credentialDirectory(a, in: group)
      try files.createDirectory(at: partial, withIntermediateDirectories: true)
      for file in ["key.pem", "server.json"] {
        try files.copyItem(
          at: legacy.appendingPathComponent(file), to: partial.appendingPathComponent(file))
      }
      try files.removeItem(at: legacy.appendingPathComponent("key.pem"))
      try FinderWorkspace.migrate(legacy: legacy, to: group)
      for (source, pin) in profiles {
        let migrated = try FinderStorage.credentialDirectory(pin, in: group)
        XCTAssertEqual(
          try Data(contentsOf: migrated.appendingPathComponent("key.pem")), Data(pin.utf8))
        XCTAssertFalse(files.fileExists(atPath: source.appendingPathComponent("server.json").path))
        XCTAssertFalse(files.fileExists(atPath: source.appendingPathComponent("key.pem").path))
      }
      try files.removeItem(at: partial)
      try FinderWorkspace.migrate(legacy: legacy, to: group)
      XCTAssertFalse(files.fileExists(atPath: partial.path))
      XCTAssertTrue(
        files.fileExists(atPath: try FinderStorage.credentialDirectory(b, in: group).path))
    }
  }
#endif
