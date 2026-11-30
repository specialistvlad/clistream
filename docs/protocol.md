# CLIStream wire protocol v1

Each supervisor and client initiates a QUIC connection to the broker. TLS 1.3 negotiates ALPN `clistream/1+snappy`. ALPN selects both protocol and compression. There is no uncompressed mode or 0-RTT session resumption.

## Device identity and enrollment

The broker requests a TLS client certificate. TLS CertificateVerify proves possession of the private key. The broker identifies a device by hex-encoded SHA-256 of the certificate's DER SubjectPublicKeyInfo.

The local administration interface issues invitations valid for three minutes, or for a requested lifetime of at most 168 hours (the request's `Valid` field, a Go duration). Publish the signed v2 token as `clistream://HOST/?token=TOKEN`. Use the host from the advertised endpoint, bracket IPv6 literals, and percent-escape a zone delimiter. The port is carried inside the signed payload. The receiver verifies the signature and matches the URL against the signed endpoint’s host before dialing. Go receivers also accept the earlier `clistream://pair/v2/TOKEN` form. Enrolled peers continue to use wire protocol v1 and ALPN `clistream/1+snappy`. Encode the concatenated payload and signature as one unpadded base64url string. The payload consists of the 32-byte Ed25519 public key, eight-byte big-endian Unix expiry in seconds, 32-byte random invitation ID and remaining UTF-8 host:port. The 64-byte Ed25519 signature covers ASCII `clistream/pair/v2`, one zero byte and the payload. The client verifies the signature and pins the TLS peer to the SHA-256 digest of the signer's DER SubjectPublicKeyInfo.

The client sends the complete signed link as the `pair` token over the pinned connection. On every enrollment request the broker verifies the signature, its own pin, outstanding ID and server-clock expiry before enrolling the peer key. Multiple devices may use a link concurrently. Re-enrolling an enrolled key succeeds. Displayed endpoints share an ID. Replacing the display invalidates the display's own outstanding IDs. Restarting clears the default invitations. An invitation longer than the default is kept in `invitations.json` (its ID and Unix expiry) and survives a restart until it expires or the `uninvite` action cancels it; the `invitations` action lists them.

Every enrolled key can publish and control sessions, including keys enrolled with a client or supervisor role before the upgrade. Revocation disconnects active connections and removes the enrollment. Updated clients can also redeem signed v1 role-specific links and original unsigned fragment links on older daemons. For a fragment link, the client sends the opaque token over the pinned connection. Those servers retain their original role and single-use checks.

The Apple clients use the verified payload's host and port as the paired address. Distinct advertised endpoints can share a server key and remain separate local enrollments. Every connection uses the pin saved for that enrollment.

The broker terminates both TLS connections and can read relayed data. Enrolled clients share all sessions on this daemon. Use separate daemons for separate trust domains. Invitation possession authorizes enrollment and the custom URL scheme requires trust in the app handling the link.

## Records

Every application record, including enrollment, filesystem and tunnel data, is UTF-8 JSON compressed independently as a Snappy block, preceded by a four-byte big-endian compressed length. Decoders verify both compressed and expanded limits before allocation. The maximum JSON size is 131072 bytes. Independent records share no compression dictionary. Binary fields use JSON base64. Lengths and traffic timing are visible on the network. Field names and types are specified by `internal/wire.Message`. Unknown fields, malformed records and unsupported operations fail. Each request opens a QUIC bidirectional stream. Its first response is `ok` or `error`.

| First operation | Role | Purpose |
|---|---|---|
| pair(Token) | Invited | Enroll the presented key |
| list | Enrolled device | Session descriptors in Sessions |
| register(Info) | Enrolled device | Assign a session ID for this connection |
| open(ID, Channel, Path?) | Enrolled device | Broker opens matching stream back to the supervisor |

Supervisors launched with `--once` use `register` for a single attach-only run. Lifecycle requests target managed supervisor registrations.

## Negotiated supervisor controls

A peer probes with `{"Op":"capabilities"}`. An enrolled peer receives an `ok` with `Capabilities` containing `managed-supervisors-v1`. A legacy operation rejection selects the existing register/list/open paths. Session descriptors contain `ID`, `Name`, `Mode`, `Host`, `OS` and `Ports`. Previous brokers and supervisors emit two retired fields, `Driver` and `Version`, which current strict decoders reject. Upgrade the three Go commands together.

| Operation | Request and response |
|---|---|
| `publish` | The supervisor sends `Supervisor` with its 24-hex-character lifetime `ID`, increasing `Revision` and session descriptor `Info`. A running child has its own 24-hex-character `Info.ID`. An empty run ID marks a stopped supervisor, with optional `Exit` or `Failed`. Reconnection republishes the current revision on the new connection. |
| `supervisors` | The broker returns `Supervisors` sorted by supervisor ID. A legacy registration has revision zero, indicating Attach only. Ordinary `list` returns running session descriptors. |
| `command-supervisors` | A broker advertising `edit-command-v1` lists per-supervisor `EditableCommand` support. The legacy listing omits this field. Publishers announce the capability on registration. |
| `command`, `run-command` | For a capable managed supervisor, fetch or submit the complete `Command` vector (JSON array of base64 byte strings, executable first). Both requests require supervisor ID, expected revision and current run. A client may retry the read-only `command` with the same identity after a transport timeout. A successful `run-command` returns the replacement `Run`. A preflight failure preserves the child. A launch failure returns the stopped revision. After a lost `run-command` acknowledgement, refresh and await a new operator action. |
| `arguments` | Fetch the current argument vector in `Args` when the operator opens the editor. This legacy operation edits arguments only. An omitted vector represents zero arguments. |
| `start`, `stop`, `restart`, `apply` | Supply controller `ID`, expected `Revision` and current `Run` (empty while stopped). Only `apply` supplies replacement `Args`. The supervisor validates the snapshot and serializes transitions. An error or missing acknowledgement requires a fresh listing before another operator decision. |

The broker removes a connection's registrations on disconnect. It publishes changes to its running-session and supervisor views together. Attachment, existing CLI file channels and tunnel streams continue to use the run ID. The supervisor closes old channels before launching a replacement. The activity journal omits successful supervisor-table polls. It records publications, failed requests and management actions. Each `supervisor_request` includes the action, requesting device and connection, target supervisor and current run where available, duration and outcome. A missing upstream reply records an `unconfirmed` outcome.

## Channel operations

- **stdin** accepts pipe data or eof. Each request receives an acknowledgment. Closing the attachment leaves shared input open. Explicit eof closes the pipe for all participants.
- **stdout, stderr** stream pipe data followed by exit(Code). The receiver acknowledges exit. Each new subscriber replays up to the last MiB or 4096 records. A subscriber overtaken by the history buffer must reattach.
- **pty-attach, pty-preview** carry a stable-grid PTY over a bidirectional QUIC stream. The broker and supervisor advertise `stable-pty-grid-v1`. The client sends that capability on the open and requires it in the acknowledgement. An incapable broker or supervisor requires an upgrade. A stable supervisor rejects legacy `pty` and `stdin` opens for its PTY runs.
- **port/name** exchanges data records. The supervisor chooses the endpoint from local launch flags. TCP uses stream FIN for half-close. Each UDP record carries one complete datagram over reliable QUIC streams.
- **fs/list** streams entry metadata followed by end. **fs/get** streams data followed by end. **fs/put** accepts data followed by explicit end, then replies ok after publishing the file. FIN alone aborts an incomplete upload. A destination must be new. All three use paths relative to the session's shared folder. A supervisor launched with `--files=FALSE` rejects the channel open with `file sharing is disabled`. The supervisor determines that folder locally. A client sends `.` to list its contents in either startup mode. [Session folder selection](requirements.md#session-folder-selection)

An error on one logical stream can end that operation independently. Disconnecting a client detaches its streams. A supervisor connection owns its registration. Broker restart removes live registrations. Both supervisor modes use capped exponential backoff. A one-shot supervisor receives a fresh session ID for its surviving child. A managed supervisor first publishes its stopped registration before launching its initial child. On reconnect it republishes the same supervisor ID and the surviving run ID, or the stopped revision if the child has exited. Refresh the client list and attach again.

### Stable PTY grid

The supervisor starts the PTY with its launch grid, or 80 columns by 24 rows if it has no usable launch size. A managed replacement starts Fixed at the previous PTY grid. The broker translates the legacy presence of launch dimensions into a mode hint when forwarding lifecycle actions to a capable supervisor.

The first `grid` event supplies the dimensions at the oldest retained output. Replay contains historical `grid` and `data` records in order. `live` gives the dimensions, revision and sizing mode at the end of that replay. Later `grid` events carry `Cols`, `Rows`, `Revision` and the receiving view’s `Mode` inside `Grid`. Modes are `fixed`, `following-this-view` and `following-another-view`. The 1 MiB and 4096-record replay limits apply to the terminal journal. `exit` is acknowledged with `ack`.

An interactive attachment sends `data`, `set-grid`, `follow-grid`, `update-grid` or `keep-grid` with a nonzero `Request` number. Grid requests carry the expected grid `Revision` and, except for `keep-grid`, the proposed dimensions. Supported dimensions are 2–512 columns and 1–256 rows. `reply` echoes the request number and optionally contains an error and the view’s current grid. `set-grid` applies one resize and leaves the result Fixed. `follow-grid` applies a size and gives that attachment automatic sizing authority. Only that attachment may send `update-grid`. `keep-grid` and loss of the controller retain the current dimensions in Fixed mode. Successful dimension changes apply at the PTY and enter the journal before later terminal bytes. Ownership-only changes publish a new revision without an extra resize.

## Broker activity events

The daemon emits the same event record to stderr and its journal by default. Logging uses information already visible to the v1 broker. Each accepted QUIC connection gets a random `connection_id` and an initial role of `unknown`. A successful registration identifies a supervisor, and a list or open request identifies client activity. Pairing alone leaves the role unknown. A shared device key can therefore appear on concurrent connections with different roles. Connections rejected during the TLS handshake precede broker acceptance.

`daemon_start`, `listener_ready` and `daemon_stop` bound daemon activity. `admin_request` records the action and outcome, including invitation issuance (`invite`) and replacement (`display`). The broker records `pair`, `session_register`, `session_list`, `session_removed`, and `request_rejected` for malformed or unknown requests. Failed channel opens generate `channel_rejected`. Successful opens generate `channel_open` and `channel_close` with a QUIC stream ID scoped to the connection.

A file-channel outcome of `confirmed` means the broker observed the supervisor's final acknowledgement or end record. It makes no claim about saving a download on the client. Output channels report `exited` and the child’s `exit_code` when the supervisor sends an exit record. Other channel outcomes include `closed`, `interrupted` and `failed`. A client intentionally detaches its terminal streams with QUIC stream reset code 2. The broker passes this code through to the supervisor so both journals can record a normal close. Older peers still release the streams but can report a generic reset. Named exports are described only as TCP or UDP. No logging metadata is transmitted on the wire.

Supervisor journals record operations as observed on the host, including local child exit status and completion or failure of file and forwarding operations. The instance ID groups events through reconnects and replacement runs. Presentation mode and local journal records are host-local settings.

## Completed runs and filesystem commands

Brokers and managed supervisors advertise `run-result-v1`. The negotiated `result-supervisors` listing indicates per-supervisor support. An enrolled client opens `result` with the supervisor ID and the acknowledged run ID. A stopped selection can supply the current revision and an empty run. The supervisor returns bounded data from the matching completed run and its exit status. A `truncated` record indicates discarded history. Alternate-screen runs return only their exit status with channel `alternate`. Output stays in supervisor memory. Remote starts carry the client terminal dimensions in `Cols` and `Rows`. Auto mode selects pipes when dimensions are absent.

`fs/upload` stages a copy like `fs/put` and atomically replaces the destination. It carries the local basename in `Args` for directory destinations. `fs/cp` and `fs/mv` use `Path` for the source and one destination in `Args`. `fs/rm`, `fs/mkdir` and `fs/rmdir` use one shared `Path`. All operations target the selected child run and require an enabled workspace.

The Apple bridge implements its local `preview` request by opening only output channels on the wire. Selecting a CLI in the native workspace opens an interactive attachment. Interactive Apple sessions use the negotiated supervisor revision for lifecycle commands and the child run ID for terminal streams and port forwards.

The native client reads the smoothed RTT from the QUIC connection to the broker. This is local transport telemetry. Multiple enrollments use the existing protocol independently, and supervisor identifiers are scoped to the authenticated broker.

## Replicated workspaces

The Mac Finder provider and iOS Files provider use the same workspace operations and version checks.

A broker advertising `workspace-v1` accepts `workspace-supervisors`. Each supporting supervisor with an enabled workspace sets `Workspace` on its descriptor. The new listing can also include the configured loopback endpoint for each named port in `Info.PortAddresses`. Legacy listing operations keep their original field sets.

Open a `workspace` request with the managed supervisor ID or the current attach-only registration ID, a channel and a relative path. A managed workspace remains available while its child is stopped. The broker checks enrollment and the advertised capability before forwarding the stream. The supervisor applies the same pinned-root checks as the existing file service.

| Channel | Exchange |
| --- | --- |
| `workspace/list`, `workspace/stat` | Read directory entries or one item. Entries include an opaque ID and version, name, kind, size and modification time. |
| `workspace/fetch` | Receive one file as streamed data and a final end record. An expected version detects changes during a read. |
| `workspace/create`, `workspace/replace` | Send contents after the initial acknowledgement. Confirm success only on the final acknowledgement after publication. Create requires a new name. Replace checks the expected version again before publishing. |
| `workspace/mkdir`, `workspace/move`, `workspace/remove` | Create a directory, move an item to the destination relative path in `Args`, or delete an item. Move and remove require the expected version. |

Provider errors include a machine-readable `ErrorKind` so Finder can distinguish a stale version, a name collision, an unavailable peer and denied access. Paths and contents stay out of activity logs. The original `fs/` operations continue to serve the Go CLI.

For a directory, `workspace/remove` normally requires it to be empty. With `Recursive` set, the supervisor validates the descendants against the workspace restrictions, atomically moves the directory to a reserved staging name, then removes its contents. A crash during cleanup can leave that private staging directory on the host.
