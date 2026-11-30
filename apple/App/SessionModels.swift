import Foundation

struct SessionInfo: Codable, Identifiable, Equatable {
  let ID, Name, Mode, Host, OS: String
  let Ports: [String: String]?
  var PortAddresses: [String: String]?
  var supervisor: String?
  var revision: UInt64?
  var editable: Bool?
  var hasResult: Bool?
  var workspace: Bool?
  var exitCode: Int?
  var id: String { supervisor ?? self.ID }
  var running: Bool { !self.ID.isEmpty }

}

struct SupervisorInfo: Decodable {
  let ID: String
  let Revision: UInt64
  let Info: SessionInfo
  let EditableCommand: Bool?
  let RunResult: Bool?
  let Workspace: Bool?
  let Exit: Int?
}

struct Reply: Decodable {
  var Grid: TerminalGrid?
  var Live: Bool?
  var Line: String?
  var Supervisors: [SupervisorInfo]?
  var Command: [Data]?
  var Run: String?
  var Error: String?
  var ErrorKind: String?
  var Handle: String?
  var Sessions: [SessionInfo]?
  var Address: String?
  var Pin: String?
  var RTTMicros: Int64?
  var Data: Foundation.Data?
  var Channel: String?
  var Exit: Int?
}
