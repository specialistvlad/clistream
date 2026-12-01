# Verification record

The acceptance suites launch the compiled daemon, supervisor and client with temporary device keys, a private administration socket and real QUIC connections. The Apple tests run the built app and its linked Go client. Test processes use a separate bundle identifier.

The audit maps requirements to existing checks and identifies pending coverage. [Requirements audit](test-results/requirements-audit.md) · [Case-by-case execution evidence](test-results/requirements-audit.json)

To run one Apple UI suite on an isolated Mac, open **Actions → Test → Run workflow**, choose a device or the shared session, and run it on `main`. To repeat individual cases on a device, enter their XCTest names separated by commas, for example `NativeSessionTests/testEOFAndCompletedOutput,NativeSessionTests/testTwoServersRouteInputIndependently`. Leave the field empty for the full suite. Clear **Capture the screen gallery** to run the same interaction assertions without collecting screenshots. A push to `main` normally runs the full matrix.

## Paired addresses

Both Apple schemes compiled with `build-for-testing`. The Go tests and end-to-end suite passed locally on macOS and on hosted Linux and macOS. A headless storage check resolved both legacy and new Finder enrollment directories.

The hosted Mac cases passed hostname and IP pairing, renewal, rejection, relaunch, removal, row spacing, independent input and Tree and List. Finder and terminal controls also passed against a Linux supervisor. The command editor and native tabs passed in the follow-up run. [Focused Mac results](https://github.com/specialistvlad/clistream/actions/runs/46538528356) · [Mac follow-up](https://github.com/specialistvlad/clistream/actions/runs/46548421292) · [Hosted gallery](https://github.com/specialistvlad/clistream/actions/runs/46542552507/artifacts/15438768673)

The shared suite passed with Mac, iPhone, iPad and the Go CLI. It exercised pairing, shared grid changes, independent input and returning to the first server. The harness waits for the phone to verify its echo before the other devices look for it. [Shared results](https://github.com/specialistvlad/clistream/actions/runs/46542551346)

The focused iPhone, iPad and Duo suites passed enrollment migration, grouping and removal, and independent input on two servers. The first iPad Pro run passed migration before its UI runner crashed during preparation. The iOS 27.0 rerun used an iPad Pro and passed the pairing cases. The iPad Files round trip failed against both Mac and Linux supervisors. The Linux-backed iPad terminal controls check also failed. [iPhone results](https://github.com/specialistvlad/clistream/actions/runs/46541936930) · [Duo results](https://github.com/specialistvlad/clistream/actions/runs/46541472931) · [iPad results](https://github.com/specialistvlad/clistream/actions/runs/46547450804)

The broader matrix reported failures in mobile Files, lifecycle, keyboard and other UI cases. [Hosted matrix](https://github.com/specialistvlad/clistream/actions/runs/46542552507)

## Stable terminal grids · November 30, 2026

The Go integration suite passed on macOS and Linux. Two viewers and a late joiner observe ordered grid changes. The coverage checks actual child dimensions, resize signal counts, an outdated request, a write from a non-controller, owner detach and a managed restart that retains the last grid. The release archive, Linux deployment and previous-binary pipe compatibility checks passed. Both Apple schemes compile with Xcode 27.1.

The full hosted macOS job passed, including terminal controls against a Linux supervisor. The iPhone terminal input case passed manual and automatic sizing, zoom, keyboard input, and pointer placement after rotation. The iPhone and iPad resize progress cases passed. The iPad rotation case exposed a layout change that could arrive before Follow was confirmed. The Apple client now queues that layout change and tracks scene orientation independently of window size. The pre-seeded Duo failed to migrate. A fresh iOS 27.1 Duo booted and passed the terminal input case across both displays. That case now also checks resize progress. The first shared run exposed a timeout while other devices were attaching. Grid readiness now uses the same timeout as the other shared stages. The updated Apple cases and shared run still need hosted results. [Mac matrix](https://github.com/specialistvlad/clistream/actions/runs/46489028613) · [iPhone terminal input](https://github.com/specialistvlad/clistream/actions/runs/46489082903) · [iPhone resize progress](https://github.com/specialistvlad/clistream/actions/runs/46493480744) · [iPad resize progress](https://github.com/specialistvlad/clistream/actions/runs/46498480365) · [Duo terminal input](https://github.com/specialistvlad/clistream/actions/runs/46493480650)

## Native action progress and duplicate-click protection

The macOS and iOS Simulator schemes compiled with Xcode 27.1 using `build-for-testing`. The hosted regression cases cover a delayed enrollment rejection, a delayed restart that clears progress when the replacement attaches, per-session exclusion, and the attachment handshake used by forwarded ports. The full hosted matrix and accessibility checks remain pending.

## Local screenshot gallery

Open `docs/screenshots/index.html` in the checkout used for capture. The gallery groups full-resolution PNGs by the native Mac app, iPhone, iPad, iPhone Duo, and the Go terminal client on macOS and Linux. The hosted Apple matrix exports named PNGs from the running apps. Gallery artifacts are available for three days. The terminal captures use output from the compiled Go programs connected to a pseudo-terminal. Git ignores the entire gallery, so a fresh clone contains only the published README animation.

## Apple design revision · November 24, 2026

The macOS and iOS Simulator schemes compiled with Xcode 27.1 using `build-for-testing`. Local `make test e2e` and the hosted macOS and Linux Go jobs passed. The Mac gallery passed its file check. The first Mac UI run reported one failure in Edit Arguments and Restart. The test now addresses the sheet’s confirmation by identifier because the toolbar also has a Restart control. [Initial hosted matrix](https://github.com/specialistvlad/clistream/actions/runs/45311058676)

The focused Mac command-editor case passed. The first Mac run also passed the Finder round trips against Mac and Linux hosts. On iPhone, pairing review, immediate lifecycle and swipe actions, command editing, and port forwarding passed. The keyboard gallery captured the system’s first-use swipe-typing introduction, which blocked the accessory. The test now dismisses it before capturing. The standalone Files case remains open. The shared run timed out at the three-viewer rendezvous. [Mac editor rerun](https://github.com/specialistvlad/clistream/actions/runs/45313837230) · [iPhone results](https://github.com/specialistvlad/clistream/actions/runs/45311058676/job/138166599169) · [Shared results](https://github.com/specialistvlad/clistream/actions/runs/45311058676/job/138166599055)

Both the iOS 27.2 Duo run and a fresh iOS 27.1 run failed simulator data migration before XCTest started. Duo UI and gallery verification remain open. [Duo retry](https://github.com/specialistvlad/clistream/actions/runs/45312693750)

The follow-up sets the Mac menu label style explicitly, changes Open to a native button, separates the iPad GitHub control, and omits mobile lifecycle actions for attach-only and revoked sessions. Both Xcode schemes compiled with `build-for-testing`. The focused Mac and iPad checks passed. The hosted screenshots show the Mac menu symbols and Open button and a standalone iPad GitHub circle. [Mac checks](https://github.com/specialistvlad/clistream/actions/runs/45330638120) · [iPad checks](https://github.com/specialistvlad/clistream/actions/runs/45330430283)

## Mobile redesign and Files · November 23, 2026

| Target | Verified on hosted runners | Still open |
|---|---|---|
| iPhone Pro | All eleven design boards captured in light and dark. The system Paste control displayed the verified server on first launch, in Add Server and in the scanner. Separate camera tests covered unavailable and denied access, invalid QR input, valid QR review and explicit pairing. A fresh invitation restored the revoked terminal and the child echoed input again. The broader run passed 24 cases and exercised all six grouping layouts before server removal. [Re-pairing](https://github.com/specialistvlad/clistream/actions/runs/45257178046) · [Paste and scanner](https://github.com/specialistvlad/clistream/actions/runs/45252865616) · [Full iPhone report](https://github.com/specialistvlad/clistream/actions/runs/45243809058/job/137937458784) | Standalone Files writes, full suite |
| iPad | Regular-width sidebar, live terminal, top-bar connection status and trailing Ports inspector passed. System Paste, QR review, managed lifecycle, search, swipe and re-pairing passed on iPad. A later focused run passed raw-command editing and restart, and VoiceOver navigation to Ports and the terminal. [Focused iPad interactions](https://github.com/specialistvlad/clistream/actions/runs/45269938086) · The full run passed 23 cases. Both iPad design boards, the Session menu and keyboard were captured upright after each appearance settled. [Full iPad report](https://github.com/specialistvlad/clistream/actions/runs/45257124002/job/137990021530) · [iPad results and screenshots](https://github.com/specialistvlad/clistream/actions/runs/45257123692) | Standalone Files writes against both hosts, two-server navigation, large-text selection and audit, full suite |
| Duo | All four design boards and the partially open pose in both appearances. The full fold test passed, checking keyboard input at the supervisor and its echo in each pose. Adaptive toolbars, Ports, swipe lifecycle and revocation repair also passed. On iOS 27.1 the inner and outer toolbar test passed, including individual control identifiers. A separate Duo run passed native Paste from the scanner, first launch and Add Server with verified clipboard text. [Duo Paste](https://github.com/specialistvlad/clistream/actions/runs/45282139830) · [Focused Duo checks](https://github.com/specialistvlad/clistream/actions/runs/45278023214) · [Duo results](https://github.com/specialistvlad/clistream/actions/runs/45243809058/job/137937458829) | Standalone Files writes, full suite |
| macOS | All 24 required native cases, complete design gallery and a separate Finder write round trip against Linux. The optional real-CLI driver case was skipped. [Mac results](https://github.com/specialistvlad/clistream/actions/runs/45274533279/job/138047023270) | — |
| Four clients | iPad paired and rendered child output | Complete the concurrent Mac, iPhone, iPad and Go CLI exchange. The minimum-runtime runner shut down its iPad before launching XCTest. [Shared runner](https://github.com/specialistvlad/clistream/actions/runs/45274533279/job/138047023310) |

All 17 mobile design screens now have hosted captures in both appearances. The Duo gallery also includes the partially open display. The iOS and macOS schemes compiled locally with Xcode 27.1. The simulator app embeds CLIStreamFiles.appex. The Go race tests, vet and end-to-end suite passed on macOS and in a Debian container with Go 1.27.4 (`make test e2e`). The UI suites and all visual captures run on isolated GitHub runners. The focused iPhone suite covers QR review, paste, search and swipe actions. The iPad Files test checks real remote changes against both macOS and Linux supervisors. [iPhone acceptance](https://github.com/specialistvlad/clistream/actions/runs/45230753695) · [iPad Files acceptance](https://github.com/specialistvlad/clistream/actions/runs/45230753802)

Device archive signing currently requires the Apple Developer team to assign `group.com.vlk.clistream.workspace` to both `com.vlk.clistream` and `com.vlk.clistream.files`. The generated development profiles included an empty App Groups entitlement. Physical camera recognition, a signed Files-enabled device installation and a passing full hosted matrix remain pending.

The first focused iPhone run passed Add Server and the search, swipe, stop, start and restart sequence. The camera-unavailable screen appeared, but the pasted invitation did not enable Pair. The simulator fixture now verifies the clipboard before tapping Paste. Eight captures covered the server list, swipe actions, unavailable camera and first launch in both appearances. The first-launch captures showed a redundant search field and undersized actions. The empty state now places full-width system buttons at the bottom. [iPhone results and gallery](https://github.com/specialistvlad/clistream/actions/runs/45230753695)

The shared provider passed the Mac Finder round trip against a Linux supervisor. The Mac suite passed 23 cases. One surviving-profile case lost focus to the sidebar when typing immediately after session selection. The fix assigns focus after the outline selection and when the terminal joins its window. The Duo runner lost access to its installed simulator runtime before launching either test target. [Mac and Linux results](https://github.com/specialistvlad/clistream/actions/runs/45231804588/job/137893965274) · [Duo runner diagnostics](https://github.com/specialistvlad/clistream/actions/runs/45231804588/job/137893965375)

The first full iPhone run passed 21 cases and captured ten of its eleven design boards in both appearances. Review exposed a keyboard button covering the status line at large text sizes and a revoked session showing “Reconnecting…”. The button now sits above the status line, and a revoked session shows “Disconnected” with a pairing action. The iPhone opened the CLIStream location in Files, but the test failed while locating a directory. The iPad Files cases stopped at session selection on both supervisors. [iPhone suite and screenshots](https://github.com/specialistvlad/clistream/actions/runs/45231804588/job/137893965316) · [iPad Files results](https://github.com/specialistvlad/clistream/actions/runs/45230753802)

The focused Mac rerun passed the surviving-profile input check. A fresh Duo runner passed search, swipe lifecycle actions, both toolbar layouts and the regular-width Ports inspector. Its gallery covers the four Duo design boards and the partially open display in both appearances. The separate fold-continuity case missed a PTY echo. It now taps the software keyboard on the active panel and checks the byte at the supervisor as well as its visible echo. [Mac focus verification](https://github.com/specialistvlad/clistream/actions/runs/45238235196) · [Duo interactions and gallery](https://github.com/specialistvlad/clistream/actions/runs/45237537860)

The iPhone passed signed-link review and the large-text navigation and editing audit. Its standalone Files window showed an empty CLIStream location. On iPad, both supervisors reached the directory check. The Linux screenshot showed Files waiting at its own **Turn On “CLIStream”?** prompt. The test now accepts that first-use prompt and still requires independent evidence of remote file edits. In the shared run, the iPad paired and displayed real child output. The iPhone XCTest channel disconnected before its first case. The hosted harness now recovers that specific startup failure once. The mobile provider and the four-client exchange await a passing end-to-end run. [iPhone interactions](https://github.com/specialistvlad/clistream/actions/runs/45239887838) · [iPad and Linux Files](https://github.com/specialistvlad/clistream/actions/runs/45238927992) · [Shared runner](https://github.com/specialistvlad/clistream/actions/runs/45243809058/job/137937458668)

The focused iPad Files run reached the enabled location on both macOS and Linux hosts. The extension enumerated one server and cached the server, host and workspace. Files displayed an empty location, so this run does not verify remote edits. [iPad Files results](https://github.com/specialistvlad/clistream/actions/runs/45249318187)

On iPhone, a tap collapsed and expanded the server, and a long press opened its menu. The removal test cancelled once and then confirmed Remove. XCTest initially timed out searching for the old row after confirmation. The rerun passed all six grouping layouts, collapse and expand, both removal choices and the final welcome screen. [Completed iPhone server removal](https://github.com/specialistvlad/clistream/actions/runs/45269652537) · On iPad, Files still showed no server after the extension returned one. The missing-item error in the provider log was for the optional trash container. The app now refreshes the working set when Files enables the location, and the first-use test asks the enabled domain for the selected workspace's system path. [iPhone server menu](https://github.com/specialistvlad/clistream/actions/runs/45263392521) · [iPad Files diagnostics](https://github.com/specialistvlad/clistream/actions/runs/45263392697)

The iPhone system File Provider dump referenced the same server, host and workspace as the extension catalog, but standalone Files still failed at directory navigation. A subsequent test could not confirm that the app could read the system-assigned directory after enabling the provider. **Show in Files** uses the catalog path if the system URL is unavailable. The mobile provider also supplies explicit read, write and directory traversal flags for the local replica. [Enabled-domain result](https://github.com/specialistvlad/clistream/actions/runs/45274560606) · Remote file writes on iOS remain unverified. [System and provider results](https://github.com/specialistvlad/clistream/actions/runs/45269652537)

On the next shared run, the iPad paired and rendered the child, then the runner lost its mounted iOS 27.2 runtime while booting the iPhone. Xcode could no longer find the device. The shared job now selects the oldest installed iOS 27 runtime that supports each model. The individual iPhone, iPad and Duo jobs continue to select the newest. [Shared job log](https://github.com/specialistvlad/clistream/actions/runs/45257124002/job/137990021870)

The iOS 27.0 iPhone showed the catalog path after enablement. Apple’s system dump contained all three virtual folders. The app received POSIX error 1 while refreshing the system path, and the standalone Files screenshot showed an empty location before the first server. The same symptom occurred on iOS 27.2. Remote writes and signed-device behavior remain open. [iOS 27.0 and first-directory screenshot](https://github.com/specialistvlad/clistream/actions/runs/45279211868)

The hosted Duo failed during both attempts to migrate a clean iOS 27.2 simulator, before XCTest launched. The manual Test workflow now accepts an optional installed runtime version to exercise the same binary on a second iOS 27 runtime. Automatic jobs retain their device selection. [Duo startup log](https://github.com/specialistvlad/clistream/actions/runs/45275169397)

## Mac redesign and Finder · November 23, 2026

The Go daemon, supervisor and CLI passed race-enabled tests, end-to-end tests and release archive checks on Linux and macOS. The Linux runner also passed the container deployment tests. The old-binary compatibility suite passed locally on macOS. [Linux results](https://github.com/specialistvlad/clistream/actions/runs/45136905954/job/137567468495) · [Mac results](https://github.com/specialistvlad/clistream/actions/runs/45136905954/job/137567468920)

Both Apple schemes compiled with `build-for-testing` locally. Mac archive `2611231511`, built from `37a0f7b`, passed strict code-signature verification for the app and its embedded Finder extension, including their App Group and network entitlements. The archive check also verified that Apple's File Provider testing entitlement was absent from both shipping bundles.

The hosted Mac passed profile migration, native tab reuse, tree and list grouping, latency, TCP and UDP forwarding, command editing, EOF, and retained output. The focused Control-C test observed exactly one new ETX byte in the remote PTY and its hex echo in SwiftTerm. Later cases verified search, Restart and Stop on a different CLI from the selected one, inline server rename during the managed lifecycle, and automatic reattachment after re-pairing. [Mac suite](https://github.com/specialistvlad/clistream/actions/runs/45146909935/job/137598734830) · [Physical Control-C](https://github.com/specialistvlad/clistream/actions/runs/45148749726/job/137604479512) · [Focused desktop results](https://github.com/specialistvlad/clistream/actions/runs/45153521074/job/137620614969)

The full native Mac suite passed all 23 required cases in one run. The same run exported 56 screenshots and passed the gallery completeness check. Visual review covered all 13 rows of the Mac design specification in light and dark appearance. The 36 required images include both context menus, all five main menus, the focused rename field, the Ports inspector, pairing, and the destructive confirmations. The screenshots use programs on the test host, including a shell and `comm`. [Mac suite and gallery](https://github.com/specialistvlad/clistream/actions/runs/45164626817/job/137658616145)

A two-window test opened an attach-only session, verified that Restart was disabled there, and used ⌘R after returning to the managed session. Another test paired through File → Paste Invitation, cancelled a rename and a removal, confirmed removal, and exchanged terminal input on the surviving server after relaunch. Removing the last server brought back the welcome screen. [Key-window and profile tests](https://github.com/specialistvlad/clistream/actions/runs/45161382333)

The full iPhone run passed all 19 required cases and exported 28 screenshots. The optional integration case requires externally supplied Claude and Codex sessions and skipped on this runner. [iPhone suite](https://github.com/specialistvlad/clistream/actions/runs/45151855737/job/137616302244)

On iPhone, a live child echoed input before access was revoked. Delivering a fresh invitation to the open app restored that terminal automatically, and the same child echoed the next line. The compact Ports sheet also passed its forwarding and accessibility checks with its title and Done button visible. [Re-pairing an open terminal](https://github.com/specialistvlad/clistream/actions/runs/45186201787/job/137732355711) · [Ports and accessibility](https://github.com/specialistvlad/clistream/actions/runs/45174130558/job/137691219490)

The iPad passed 18 required cases in the full matrix. Its EOF case timed out contacting the fixture. A focused hosted rerun passed the complete EOF interaction, retained output and screenshot capture, bringing coverage to all 19 required cases across the two runs. [iPad suite](https://github.com/specialistvlad/clistream/actions/runs/45151855737/job/137616302651) · [EOF and completed output](https://github.com/specialistvlad/clistream/actions/runs/45161097075/job/137646472393)

The iPad later reproduced a successful restart followed by a warning that the supervisor had changed. The client now validates the acknowledged run against its own fresh listing. The iPad then displayed the quoted and empty arguments from the replacement child and echoed new input. Managed Stop/Start and revocation recovery passed on the same runner. Its EOF case timed out in XCTest while reading the interface. [iPad restart, lifecycle and re-pairing](https://github.com/specialistvlad/clistream/actions/runs/45186947338/job/137745462759)

On Duo, the terminal child received all four arrow sequences, Escape and Control-C from the outer display. The same test verified keyboard, resize and pointer input on the open display. Eighteen of 20 required cases passed together, including re-pairing, switching servers and touch accessibility. The fold pose and command editor timed out in that run. An independent fold test followed one live PTY through closed, partially open, open, and closed again and verified a different byte at each position. [Duo suite](https://github.com/specialistvlad/clistream/actions/runs/45186947338/job/137745462455) · [Four-pose continuity](https://github.com/specialistvlad/clistream/actions/runs/45165979327/job/137662909964)

Finder on a clean hosted Mac enabled CLIStream under Locations and opened the selected program. The same round trip passed against a macOS supervisor in 1m 31s and a Debian Linux supervisor in 1m 12s. The first server was offline during the Linux run. Finder uploaded a file, read a host-side edit while the child was stopped, moved the file into a new folder, saved it, and deleted the file and folder. The supervisor checked the bytes and paths after each mutation. Restarting the child preserved the location, and disabling workspace access hid the Finder action. [Mac and Linux Finder results](https://github.com/specialistvlad/clistream/actions/runs/45175308893/job/137694895076)

In a later Linux run, Finder deleted the file and then rejected deletion of its empty parent because the host's directory version had advanced. The provider now verifies the directory identity and issues a nonrecursive, version-checked removal. Regression tests on macOS and Linux also verified that a newly added child survives that request. The complete Finder interaction then passed again in 1m 29s on macOS and 1m 8s on Debian. The native desktop suite independently passed all 23 required cases and exported 56 screenshots. [Both Finder hosts after the fix](https://github.com/specialistvlad/clistream/actions/runs/45197171608/job/137770637259) · [Native suite and gallery](https://github.com/specialistvlad/clistream/actions/runs/45186947338/job/137745462629)

One subsequent hosted Mac job passed all 23 required cases, both real Finder workspaces and the complete light/dark gallery together. The Linux Finder interaction took 1m 16s. The Duo also passed first launch and the complete four-position fold in its full suite and captured the focused Restart sheet with both actions visible above the keyboard. [Complete Mac job](https://github.com/specialistvlad/clistream/actions/runs/45200962332/job/137784714284) · [Duo suite and captures](https://github.com/specialistvlad/clistream/actions/runs/45200962332/job/137784713835)

## Native terminal workspace · November 22, 2026

Both Go jobs passed their release archive checks and end-to-end suites on macOS and Linux. The Linux job also passed the container deployment checks. [Go matrix](https://github.com/specialistvlad/clistream/actions/runs/45014110837)

The complete Mac suite passed all 16 required cases, including the toolbar, restart sheet, tabs, EOF and retained output. The two-server case paired from the active Mac window, stopped one server, observed Retry, and sent input to the other server. [Mac suite](https://github.com/specialistvlad/clistream/actions/runs/45014110837/job/137182607079)

The iPhone passed all 19 required cases in an earlier full run and across two runs on the final app revision. The final gallery run passed offline recovery and independent routing. The run without screenshots passed the other 18 cases, including lifecycle controls and restarting with quoted and empty arguments, but timed out waiting for Retry. The optional external CLI driver case was skipped. [Full iPhone pass](https://github.com/specialistvlad/clistream/actions/runs/45004232027/job/137152145096) · [Final gallery run](https://github.com/specialistvlad/clistream/actions/runs/45014110837/job/137182607204) · [Final run without screenshots](https://github.com/specialistvlad/clistream/actions/runs/45019224521/job/137198201067)

The full iPad run passed all 19 required cases. The system Dynamic Type setting was changed for the large-text test and restored afterward. The focused run also passed touch selection, paste, the accessibility audit, and Retry on the offline server while the other terminal remained usable. [iPad suite](https://github.com/specialistvlad/clistream/actions/runs/45014110837/job/137182607178) · [iPad accessibility and offline checks](https://github.com/specialistvlad/clistream/actions/runs/45014111450)

The Duo passed 19 required cases together. A focused fold test passed the remaining case, preserving the same terminal across closed, partially open, fully open, and closed positions, with a different byte echoed at each position. A separate gallery run captured the outer screen at 0° and the inner screen near 85° and 180°. [Duo suite](https://github.com/specialistvlad/clistream/actions/runs/45004232027/job/137152145146) · [Fold verification](https://github.com/specialistvlad/clistream/actions/runs/45015618057) · [Display captures](https://github.com/specialistvlad/clistream/actions/runs/45011300946)

The final full Duo rerun without screenshots passed 16 of 20 required cases. Fold continuity, editing arguments and restarting, independent server routing, and expired pairing failed in this run. Each passed in the runs linked above. A consistently green full Duo run remains outstanding. [Final Duo run without screenshots](https://github.com/specialistvlad/clistream/actions/runs/45018283535/job/137195278598)

The isolated four-client test passed with the native Mac, iPhone and iPad apps and an independent Go terminal client attached to the same pipe. All four exchanged input. The Mac switched to a PTY and then to a second server while the other three continued using the original child. When the Mac returned, it saw the phone’s input from its time away. [Four-client test](https://github.com/specialistvlad/clistream/actions/runs/45019186229)

## TestFlight 0.1.0 (2611251808)

The signed mobile beta from `ccf1e29` removes the dedicated Paste button from Add Server. The scanner’s Paste button and the invitation field remain available. The beta also includes the sidebar reveal and Offline text scaling changes. Local `make test e2e` and the iOS Simulator `build-for-testing` passed. The hosted mobile reruns were pending at release. The prior matrix had failures in mobile Files, Duo startup, shared viewers and other mobile UI cases. [iPhone checks](https://github.com/specialistvlad/clistream/actions/runs/45671560772) · [iPad checks](https://github.com/specialistvlad/clistream/actions/runs/45672032821) · [Full matrix](https://github.com/specialistvlad/clistream/actions/runs/45672033259)

The archive uses the Files-free beta configuration. App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed access for the **Vlad** internal group. [iOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/ios/e0335879-6f1a-4542-a652-47385bcb014c)

## TestFlight 0.1.0 (2611240800)

The mobile beta was archived from `24ae2c3` without Files. It includes mobile terminal focus and Dynamic Type changes. Both Apple schemes compiled locally. The hosted Mac native UI step and gallery passed. Mobile, Duo and shared UI results were pending at upload. The preceding matrix failed in mobile Files browsing, Duo simulator migration, shared Mac Control-C input, and other native UI cases. The Linux workspace VM also failed to boot on the iPad runner. [Matrix before the fixes](https://github.com/specialistvlad/clistream/actions/runs/45340612506) · [Follow-up matrix](https://github.com/specialistvlad/clistream/actions/runs/45352370564)

App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed access for the **Vlad** internal group. [iOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/ios/9d2d6945-0cc0-426c-a37b-1023602ae2e1)

## TestFlight 0.1.0 (2611240603)

The November 24 mobile beta was archived from `fd0fee7` with the Files-free release configuration. The hosted iPhone checks passed search and swipe actions and switching between sessions on two servers. The latter verified that the first server’s terminal was visible and accepted fresh input after switching back. App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed access for the **Vlad** internal group. [Focused iPhone checks](https://github.com/specialistvlad/clistream/actions/runs/45337627291) · [iOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/ios/c7b7ad83-17a6-4f75-847c-86a25080782b)

## TestFlight 0.1.0 (2611240553)

The follow-up macOS beta was archived from `030b9b1` with Finder. App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed access for the **Vlad** internal group. The mobile follow-up shipped as build `2611240603`. [macOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/macos/3c05997f-a8f1-43dc-bf86-939e99ffe663) · [Hosted matrix](https://github.com/specialistvlad/clistream/actions/runs/45330416491)

## TestFlight 0.1.0 (2611240242)

The November 24 macOS beta was archived from `f654f8d` with the Finder extension. App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed access for the **Vlad** internal group. [macOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/macos/9fcac915-3b0e-4962-b0a9-e24ee0dccccf)

## TestFlight 0.1.0 (2611232303)

The iPhone, iPad and Duo redesign is available to the **Vlad** internal tester group. App Store Connect reported `VALID` and `IN_BETA_TESTING` and confirmed group access. [iOS build in TestFlight](https://appstoreconnect.apple.com/apps/6837168864/testflight/ios/b420800b-5396-432e-8c46-8fb706b15f85)

This beta was archived from `632987f` with release-only changes to omit the Files extension, its App Groups entitlement, its registration and the **Show in Files** action. The signed archive passed strict signature verification for the universal iOS app. Its pairing directory, saved-server lookup and enrollment code matched build `2611231650`. The Files-enabled archive still requires the provisioning change described above.

## TestFlight 0.1.0 (2611231650)

The native macOS app with its Finder extension and the universal iPhone and iPad app were archived from `32b02f4`. Both archives passed strict code-signature verification. App Store Connect reported `VALID` and `IN_BETA_TESTING` for both builds and confirmed access for the existing internal tester group. The builds use the preceding beta’s encryption declaration. The full hosted test matrix for this revision was still pending at upload. [TestFlight builds](https://appstoreconnect.apple.com/apps/6837168864/testflight) · [Hosted checks for the uploaded revision](https://github.com/specialistvlad/clistream/actions/runs/45220689577)

## TestFlight 0.1.0 (2611221901)

The iOS and native macOS archives were built from revision `3dcb2ce`, signature-checked, and uploaded to App Store Connect. Both builds finished processing and are available to the existing internal tester group. The same export-compliance declaration used for the previous builds was applied after checking that the encryption code and dependencies had not changed. The hosted UI results for this revision are recorded above.

## TestFlight 0.1.0 (2611220152)

App Store Connect processed the native macOS and universal iOS builds and made both available to the internal tester group. Release verification passed 16 required Mac cases, 19 each on iPhone and iPad simulators, and 20 on Duo. The four-client exchange used the Mac, iPhone, iPad, and a separate Go CLI. The optional external CLI driver case was skipped. Physical-device installation and camera handoff require separate verification. [Release review](https://github.com/specialistvlad/clistream/pull/3)

The dated entries below preserve the commands and results from the revisions that produced them. For commands in the current checkout, use [Reproduction](#reproduction).

## Release review · November 21, 2026

Ubuntu 26.04 reproduced the privacy fixture failure when its multicall `cat` rejected a renamed executable. The fixture now launches a privately named shell wrapper. A regression test uses a long hostname and verifies the terminal still shows the child's exit status. The Apple CI matrix uses GitHub's `xcode-27` runner with Xcode 27.2 and boots the selected simulator before launching XCTest.

The packaged-client run exposed a race while switching pipe sessions. The client now cancels the other streams on the first receive error and waits for their callbacks before returning. The multi-host deployment fixture runs its containers as the owner of the bind-mounted workspaces with all capabilities dropped.

The shared-viewer harness builds one test plan per SDK before starting the simulators and timing the four-client exchange. A local run passed on all four participants. The result reporter includes source filenames and line numbers for XCTest failures so a hosted failure can be traced without publishing invitations or console contents.

## Multi-server workspace · November 21, 2026

On macOS and Debian Linux arm64, race-enabled Go tests, vet and end-to-end tests passed. The Mac UI paired two separate brokers publishing the same program, entered markers into each terminal, stopped the second broker and exchanged more input with the first child. The Mac UI and app-hosted suites also verified adoption and re-pairing of an existing enrollment with the original key, all six tree/list grouping combinations, live Light/Dark changes, native tabs and windows, draft retention and connection latency. A desktop rerun verified renaming a server, relaunching, and reconnecting to the correct child. One overlapping run timed out while XCTest synthesized typing on the Mac during the Duo’s Device Hub automation. The isolated rerun passed.

The iPhone 18 Pro and iPad Pro simulators each passed all 19 required cases in one run, including two-server routing, accessibility, expired invitations, terminal input and scrollback, and TCP and UDP forwarding. The optional external Claude and Codex driver case was skipped on both devices.

The Duo simulator passed 18 required cases in its full run and both remaining cases in focused reruns. Device Hub folded the attached terminal through Closed, Partially Open, Open and back to Closed. The focused checks verified switching back to a live server after a different broker went offline and copying a wrapped two-word selection at large text size by dragging the native selection handle. Physical-device verification and sessions with external Claude and Codex drivers remain outstanding.

A Mac, iPhone, iPad and an independent Go CLI exchanged markers in one pipe. The Mac switched to a PTY and then to a child on a second server. The phone sent input to the original pipe while the Mac was on the second server. The iPad, Go CLI and returning Mac all observed the original child’s reply. A separate Duo UI run paired to a Linux daemon and verified terminal input and both TCP and UDP forwarding.

## Native client parity · November 20, 2026

The race-enabled Go packages, vet and end-to-end suite passed on macOS and Debian Linux arm64. The deployment suite and compatibility checks against both previous releases passed on macOS.

The iPhone 18 Pro and iPad Pro UI suites exercised reusable and expired invitations, real pipe and PTY children, EOF and retained results, command edits with an empty argument, stop/start/restart, and TCP and UDP forwarding. VoiceOver focus navigation passed on both devices. Each full run passed fourteen tests and skipped the optional external model drivers. Both remaining cases passed on each device in focused Xcode 27.2 runs. The fresh iPad simulator captured hardware Control-D, PTY resize and pointer events after rotation. The touch tests copied, expanded and pasted a selection and ran the accessibility audit. A separate iPhone run revoked the enrolled viewer and recovered through a fresh pairing invitation.

The final native macOS suite passed all thirteen required cases in one run, including four app-hosted cases. The optional external model-driver case was skipped. The desktop UI tests verified manual and link pairing, the read-only preview, hiding and showing the sidebar, Return and double-click tab reuse with a retained draft, command editing and restart, stop/start, EOF and retained output, revocation recovery, forwarding and PTY input.

The shared run passed on all three UI runners and the independent Go CLI. All four exchanged markers through one pipe. The Mac then switched to a PTY and sent Control-C while the phone typed into the original pipe. The iPad, Go CLI and returning Mac saw the phone’s output.

The Duo simulator passed individual pairing, lifecycle, forwarding and input checks. A separate Duo run paired to a Linux daemon and supervisor and exchanged pipe input and forwarded TCP and UDP traffic. On a fresh Duo simulator, Device Hub changed the pose from Closed through Partially Open and Open, then back to Closed. The terminal resized and the child echoed a distinct control byte at each pose on the same attachment. Focused Duo UI runs also passed touch selection, paste and accessibility, and verified that opening the device changed the child PTY grid while preserving pointer input. These focused runs cover the three cases that failed in the initial Duo suite. Physical devices have not been verified.

## README walkthrough and animated demo

On macOS and Debian Linux arm64, `make test e2e` passed. `TestTwoViewersSwitchIndependently` used two Go clients and two supervised CLI apps. Both clients saw `18 passed` and `19 passed`. After one switched back and typed `TODO` into the editor, the other received `20 passed` from the watcher. The cross-host deployment suite also passed.

A separate smoke check on each OS enrolled the supervisor using `clistreamd invite`, launched `/bin/sh`, exchanged shell output, uploaded and downloaded a file, compared its contents and exercised start and stop. The smoke checks used an ephemeral loopback port. The 18-second GIF was inspected at 640 and 360 pixels wide. The rendered prompt text matched frame by frame across the Mac, laptop and iPad during Codex typing, then across the Mac and laptop during Claude Code typing. The Mac carries the keyboard marker and blinking input caret. The iPad is an illustration. Native app updates and runtime verification remain deferred.

## Interactive client frame with pipe children

On macOS and Linux arm64, `make test e2e` passed the race-enabled package tests, vet and 46 end-to-end cases. A real client PTY attached to a child that verified its stdin and stdout were pipes. The terminal capture showed the client header during streaming, after exit, while scrolling to the final stdout and stderr lines, and when reopening the result. The client stayed in the alternate screen throughout those transitions. The cross-host deployment suite also passed. Native app work and verification remain deferred.

## Session commands and completed output · November 20, 2026

On macOS arm64 and Linux arm64, `make test e2e` passed the race-enabled package tests, vet, requirements trace and 45 end-to-end cases. Both systems exercised immediate command replacement, stable session IDs, copying and renaming inside the workspace, atomic concurrent replacement, custom logging, and a fast command that produced 120 lines and exited with status 7. The macOS run also launched the installed Codex CLI with `--help`. The dashboard displayed the result and returned to an interactive shell in the same session.

`make test-deployment` passed across four Linux containers and with a native macOS CLI stopping, starting, restarting, editing and attaching to a Linux session. The historical-peer compatibility suite passed on macOS. Native app changes and verification on Mac, iPhone and iPad were deferred.

## Supervisor rename, grouped help and workspace controls · November 20, 2026

On macOS and Linux arm64, `make test e2e` passed the race-enabled package tests, vet, requirements trace and 43 CLI cases. The CLI cases checked help with an unpaired account, rejected retired spellings and invalid operands, and executed both pairing commands printed by the daemon. Mixed-version checks on both systems enrolled through the historical supervisor executable and launched `clistreams` with that account’s existing identity.

Two supervisors started from the same directory shared different files under the same remote name. Downloads and uploads reached the selected workspace, the child used the original launch directory, and the selected folder survived a managed restart and broker reconnect. Missing folders, regular files, FIFOs and conflicting options failed before launch. With files disabled, listing, upload and download failed explicitly while a client exchanged terminal input and fetched a page through a forwarded TCP port.

The four-host Linux deployment and macOS client to Linux supervisor checks passed. All four checksummed release archives contained the license, README and three executables (`clistream`, `clistreamd`, `clistreams`). Both native arm64 archives passed the 43-case acceptance suite. The amd64 archives were cross-built and inspected.

Native macOS, iPhone and iPad changes and tests remain deferred. The Apple fixture still invokes the retired supervisor name and flags. Its migration and native workspace verification remain pending.

## Hostname pairing URLs · November 20, 2026

The macOS and Linux arm64 runs of `make test e2e` passed. The new identity checks covered DNS, IPv4, IPv6, scoped IPv6 and custom ports. They verified the earlier v2 link form and rejected a modified host or token. The terminal test redeemed the displayed quoted link, replaced it with the daemon’s **p** command, rejected the superseded invitation and exchanged input with the paired supervisor. The four-container Linux deployment, native macOS CLI to Linux supervisor deployment, and macOS mixed-version suite passed. Native Apple pairing was deferred.

## Go command and tooling housekeeping · November 20, 2026

With Go 1.27.4 on macOS arm64 and Debian Linux arm64, `make test e2e` passed the race-enabled package tests, vet, requirements trace and 41 end-to-end cases. The command tests exercised double-dash options, help, retired option rejection, direct argument passing, automatic and explicit I/O modes, and account-default identity migration. The session listing omitted both retired metadata keys.

`make test-compatibility` ran on both platforms against binaries from `bd2d7ab` and `50cbcaa`. A previous Go client listed and attached to a current session. A current broker rejected an older supervisor’s descriptor, and a current CLI rejected an older daemon’s nonempty listing. A previous client exchanged data with the current supervisor through each older daemon. Deploy matching Go binaries for full functionality.

`make test-deployment` passed with four isolated Linux containers and with a native macOS CLI attaching to a Linux supervisor through a Linux daemon. Two builds of the four macOS and Linux amd64 and arm64 archives produced identical SHA-256 manifests. `make test-dist` verified each native arm64 archive and ran all 41 cases against its extracted binaries. The amd64 archives were cross-built and checksum-verified.

Native macOS, iPhone and iPad work was explicitly deferred. Their current session decoder requires the removed keys for a nonempty listing. The shared test runner imports the retired Python harness, the optional provider fixture imports the retired emulator, and the fixtures call removed options. Native verification requires corresponding decoder and test-tooling updates. The earlier Apple entries below describe their original builds.

## Returning home from an attachment · November 20, 2026

The Go dashboard attached to a live child, returned home with Ctrl-G and attached again. In PTY and pipe modes, the supervisor feed and journal recorded normal channel closures, and the broker journal reported matching outcomes. The reattached client exchanged input and output with the running child. The regression runs in `test_home_closes_terminal_channels`. A separate dashboard test observed a supervisor appear and disappear on successive refreshes, then checked that publication was logged and successful polls were absent from both stderr and the journal.

## Default supervisor activity feed · November 20, 2026

Real terminal and pipe tests verified that plain launches showed readable operations, kept child output off the host console, and left the child available for remote input after local typing and EOF. A foreground Ctrl-C check verified orderly shutdown and terminal restoration. The tests compared a file-download event in the feed and private journal, checked that payload and path markers were absent, verified distinct journals for concurrent supervisors, and continued supervision when the journal directory was unavailable. Interactive replacement and broker reconnects reused the same journal. The shared writer’s rotation and failure cases passed under the race detector.

The Linux deployment and mixed-version Go compatibility suites passed. Both CLI platform suites exercised 48 cases with two optional skips on macOS and five on Linux. Native Apple testing remains deferred.

## Local supervisor console and connection recovery · November 20, 2026

Real PTYs exercised cold startup with an unavailable broker, cancellation before launch, two broker outages, input while disconnected, reattachment to the same run, and publication of a child’s offline exit. The child’s launch record contained exactly one PID. Other cases verified editable remote restart in a read-only local view, clear and alternate-screen sequences, translated mouse input, paste, Ctrl-C, Ctrl-D, resize, attach-only exit during backoff, and rejection of a wrong server pin. A controlled Go clock checked the retry schedule through the 30-second cap, reset and cancellation.

The Go race and vet checks and CLI suites ran on macOS and Linux. The Linux deployment suite and mixed-version CLI checks covered multiple hosts and older peers. Native Apple implementation and testing remain deferred.

## Server console activity · November 20, 2026

The daemon test compared every default stderr event byte for byte with the file journal, including timestamps, from startup through shutdown. A foreground PTY showed a live pairing event. Closing a stderr pipe still allowed a client request and a clean shutdown with a final file record. Rotation, concurrent writers, file opt-out, file failure and payload privacy were also exercised. Both Go platform suites passed (39 CLI cases, with two optional skips on macOS and five on Linux), as did the Linux multi-host deployment and the shared Go, Mac, iPhone and iPad simulator session.

## Bubble Tea dashboard and command widget · November 20, 2026

A real PTY test typed ` --help` into a prefilled `codex` command and decoded successive terminal updates to verify the visible text and cursor after each key. A second PTY test corrected a character in the middle, resized and submitted the command. The replacement reported one argument, `--help`. The Go race tests also checked grapheme deletion, horizontal scrolling, the fixed header and emulator output. The macOS and Linux CLI suites each ran 38 cases, with two optional skips on macOS and five on Linux. Mixed-version compatibility and the shared Mac, iPhone simulator, iPad simulator and Go session passed.

## Single-line Start and Restart · November 20, 2026

The macOS and Linux `make test e2e` runs passed, including the Go race tests and vet. The CLI suite ran 37 cases per platform with two optional skips on macOS and five on Linux. The dashboard tests changed the executable, preserved empty and spaced arguments, reloaded the last command after broker reconnection, rejected a stale concurrent request and attached to the acknowledged replacement. Invalid syntax and a missing executable left the current run available. An executable with a missing interpreter failed after the old run ended, and correcting the draft successfully started another run.

The Linux multi-host deployment passed. Compatibility tests passed with pre-managed binaries from `bd2d7ab` and managed binaries from `50cbcaa`, exercising an older dashboard, supervisor and daemon independently. The four-client Apple harness observed the old exit on native macOS, iPhone and iPad simulators, and the Go CLI. The dashboard attached automatically and all four devices exchanged input on the replacement. [Apple execution record](test-results/acceptance.json)

## Single-run supervision · November 20, 2026

`make test e2e` passed on macOS arm64 and Debian Linux arm64. Of 37 CLI cases, macOS passed 35 with two optional provider skips, and Linux passed 32 with five optional driver or provider skips. The new two-viewer PTY case launched a shell with `-no-remote-restart`. One viewer disconnected, the other continued sending input, and the first reattached to the same run. Ctrl-D then ended the shell, both attachments ended, the supervisor returned status 23, and the session disappeared. A broker test verified that enrolled-device lifecycle requests against a single-run registration are rejected. Both previous-binary compatibility cases passed on macOS.

## Header and app switching · November 20, 2026

`make test e2e` passed on macOS arm64 and Debian Linux arm64. Of 36 CLI cases, macOS passed 34 with two optional provider skips. Linux passed 31 with five optional driver or provider skips. The real-PTY navigation case identified the receiving child after each switch among three running apps, checked wraparound, the previous-app shortcut, plain Escape delivery and Ctrl-G return to the table. The renderer test checked the two header rows during remote screen changes and verified output reached the bottom row. Both compatibility cases passed against binaries from `bd2d7ab`.

After removing the alternate previous-app shortcut, the macOS renderer tests and real-PTY navigation test passed. The active child received the raw Ctrl-^ byte, and Ctrl-[ still selected the previous app.

## Framed terminal and managed supervisors · November 20, 2026

| Environment | Executed check | Result |
|---|---|---|
| macOS 27.2 arm64, Go 1.27.4 | `make test e2e` | Race-enabled Go tests, vet and requirements trace passed. 33 CLI cases passed and two optional live-provider cases skipped. |
| Debian Bookworm arm64, Go 1.27.4 | `make test e2e` | Go tests, vet and requirements trace passed. 30 CLI cases passed and five optional driver or provider cases skipped. |
| Four Linux containers | `make test-deployment` | Two managed supervisors registered on separate hosts. Their session-specific input, workspace downloads and activity records matched the selected host. |
| macOS, binaries from `bd2d7ab` | `CLISTREAM_LEGACY_BIN=/path/to/previous/bin python3 tests/compatibility.py` | Both directions passed. The new dashboard attached through the previous daemon, the new supervisor returned the child status there, and the previous CLI and supervisor interoperated with the new daemon. |
| Native Mac, iPhone 17 Pro and iPad Pro 11-inch (M5) simulators, Go CLI | `apple/test-shared.py`, Xcode 27.1 | Four enrolled viewers exchanged input and observed all writers. A dashboard restart ended each old attachment with status 128. All four attached to the new run and repeated the exchange. Closing pipe input ended the replacement with status 0. |

The PTY harness sent alternate-screen and clear sequences, rapid output, a pasted detach byte, Ctrl-C, a mouse click and a resize. The child received the expected bytes, viewport-relative mouse position and dimensions. A separate test decoded the outer renderer’s output and checked the title and footer cells before and after scrolling and detaching. A stale concurrent restart was rejected. Losing the requesting client while the old run was awaiting an exit acknowledgement produced exactly one replacement. The CLI recovered to the table after broker restart. Other checks covered edited empty and spaced arguments, launch failure, cancellation, old file and tunnel references, argument privacy and local termination. The four new CLI cases also passed against race-instrumented macOS binaries.

Apple evidence comes from the simulator test host and app-hosted Mac XCTest. The live-provider skips require credentials or quota. The Linux driver skips require the supported Claude Code and Codex CLI executables. These are the remaining skips from the requested suites. [Feature specification](terminal-client-design.md) · [Machine-readable audit](test-results/requirements-audit.json)

## Server activity logging on November 20, 2026

| Environment | Executed checks and outcomes |
|---|---|
| macOS arm64, Go 1.27.4 | `make test e2e` passed the race-enabled Go suites, vet, requirements trace and 29 of 31 CLI cases. The two optional live-provider cases were skipped. |
| Linux arm64, Go 1.27.4, Debian Bookworm container | The same command passed the Go suites, vet, requirements trace and 26 of 31 CLI cases. Five optional cases require installed model CLIs or live provider access. |
| Four Linux containers | `make test-deployment` passed. The broker log identified two distinct supervisor keys and connections. Confirmed download events carried the session ID of the supervisor that served each host's file. |
| Native Mac, iPhone 17 Pro and iPad mini simulators, and CLI | `apple/test-shared.py` passed. Four distinct enrolled keys opened input channels on the same child and the log recorded a client disconnect for each connection. The hosted Mac case also exercised repeat redemption of the v2 invitation. The mobile pairing UI and physical-camera checks remain separate. |

File tests verified append across restart, mode 0600, concurrent JSON records, five-backup rotation, and fallback on open, write and rotation failure. CLI tests exercised live file and terminal operations with a failed log destination, stderr opt-out with and without an existing log, and private values on both output destinations. Connection tests covered busy refusal, enrollment timeout, peer error, active revocation, reconnect under the same fingerprint, exit status and orderly shutdown. [Executable checks for F11](test-results/requirements-audit.md)

## Folder selection update on November 20, 2026

The recorded file-transfer tests exercised the supervisor's startup working directory. Revised F9 also allows an explicit folder at startup. Implementation and testing of that option are pending. The acceptance check will launch two sessions from one directory, give one session a different folder, and compare what the CLI and Apple clients list, download and upload against the contents of each host folder. [Revised requirement](requirements.md#session-folder-selection)

## Shared pairing links on November 20, 2026

At commit `4571796`, the local Go race tests and vet passed. The CLI suite passed 25 of 27 cases. The two skipped cases require live Claude or Codex provider access. The Go race tests exercised concurrent enrollment on multiple listeners, signature tampering, server-clock expiry and replacement. The CLI suite used the exact link from the daemon terminal to publish a process and exchange input and output from a separate identity. Tests also covered revocation, re-enrollment, restart, both pairing directions, concurrent first use, legacy migration, conflicting servers and explicit state directories.

A separate upgrade check enrolled the previous client and supervisor, restarted the upgraded daemon on the same state and reconnected both original binaries. The updated Go tools also paired against the previous daemon under its role-specific, single-use rules. Apple acceptance for v2 is pending. The Apple UI pairing case still expects a v1 URL and a rejection on its second redemption. At that revision the hosted enrollment test also expected reuse to fail. The server logging run above verifies the updated Mac assertion. The historical results below cover the earlier invitation rules.

The hosted Go jobs passed on Ubuntu and macOS for the same commit. The four Apple jobs were still running when this record was updated on November 20. [CI run for 4571796](https://github.com/specialistvlad/clistream/actions/runs/44800568684)

## Previous v1 pairing checks on November 20, 2026

| Environment | Checks |
|---|---|
| macOS CLI | A fresh interactive daemon printed a shell-safe command. A second terminal replaced its invitation with **p**. The CLI rejected the old link, enrolled with the replacement, waited for the first session, reconnected using its saved key, and offered a numbered choice with two sessions. Background startup kept invitations out of redirected output. |
| Broker and Linux deployment | Race-enabled Go tests checked signature tampering, expiry against the server clock and concurrent redemption of two signed endpoints for one device slot. Four Linux containers exercised loopback and a selected network interface with the compiled clients and supervisors. |
| iPhone 17 Pro and iPad mini simulators, iOS 26.4.1 | XCTest opened a link decoded from the daemon’s QR code, checked the displayed server address, canceled, pasted the same link and paired. Reusing the link failed. A separate test waited out the full three-minute lifetime before attempting enrollment with an unused link. |
| Native macOS | App-hosted XCTest exercised the Go bridge and device enrollment against a running daemon. |

Run `make test e2e` for current Go and CLI checks and `make test-deployment` for Linux. To reproduce the v1 mobile checks, check out the v1 pairing revision (`a633846`). For each mobile form factor on that revision, run `make apple` and then `SIMULATOR_ID="$DEVICE_ID" CLISTREAM_TEST_SUITES="pairing pairing-expiry" apple/test-device.sh iOS`. Use `CLISTREAM_TEST_SUITES=hosted apple/test-device.sh macOS` for the native Mac checks.

Opening a custom link directly on a simulator exercises the app’s URL handler. Tapping a message containing that link and scanning with a physical camera still require a device with the updated app installed.

## Requirements audit on November 19, 2026

| Executed check | Result |
|---|---|
| Go on macOS arm64 | Race-enabled package tests and vet passed. The trace check resolved test references for F1–F10 and N1–N7. |
| Real daemon, supervisor and CLI on macOS | 20 of 21 passed. The live Anthropic case was skipped in this run. A separate real provider request reached the account's weekly usage limit. Both interactive CLI executables, the emulated Claude exchange and live Codex passed. |
| Packaged executables | Each Darwin architecture passed 19 cases and skipped the two live-provider cases. Each Linux architecture passed 16 and skipped five optional model-client cases. All four archives matched SHA-256 and carried the MIT notice. Linux amd64 ran under emulation. |
| Network interference | 2,232 verified round trips in 120 seconds with 450 intentionally dropped datagrams and a mid-session source-port change. The separate loopback test measured a median key echo of 2.31 ms. |
| Four Linux containers | Two supervisors registered independently and each returned the files in its working directory. The fixture also verified that its container mounts protected a host sentinel. That check describes the test deployment. |
| Native Mac app on macOS 27.2 | All seven cases passed across targeted runs. The driver case used the installed Claude Code and Codex executables. The two desktop UI cases exercised keyboard-only attachment, return from Files, native Open/Save panels, pointer input and window resizing. |
| Four simultaneous clients | Mac, iPhone, iPad and CLI each sent a distinct line to the same child. All clients observed each line on both output channels. This passed locally on the audit revision and on a GitHub-hosted Mac. [Hosted execution](https://github.com/specialistvlad/clistream/actions/runs/44677340259/job/136092198839) |
| Dependency scan | `govulncheck` reported zero reachable known vulnerabilities. It identified 11 module-level advisories outside the application's call paths. |
| Signed Apple build 2611200557 | Both archives passed deep, strict code-signature verification and contained the original MIT notice. The Mac executable contains arm64 and x86_64. |

The iPhone 17 Pro and iPad mini (A17 Pro) simulators on 26.4.1 each passed the five app-hosted cases, including both installed CLI drivers, plus the file, terminal, touch-editing and scroll scenarios across targeted runs. The scroll case registers enough real CLI processes to fill the session list. It verifies that a swipe changes the visible rows, that a terminal swipe exposes earlier numbered lines, and that showing and hiding the keyboard leaves the child's input empty.

On iOS 27.0, XCTest also enabled VoiceOver on iPhone and iPad and read the spoken labels for the nested folder, Upload and Done. On the compact iPhone layout, the file actions had to be part of the current navigation page for VoiceOver to reach them from the file list. [Apple VoiceOver testing API](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice)

The Mac UI suite opens the pairing form with Command-K, enters the decoded invitation into its secure field, selects the first pipe from the sidebar using Command-1 and the down arrow, then sends a command. The supervisor receives a second command after Files is dismissed. A separate test opens the pairing link directly, clicks the PTY, resizes the window and checks the cell received by the child.

The iPhone and iPad scenarios use real system UI for copy/paste, keyboard input, file pickers and navigation. The touch test extends a selection using the system handle, sends the pasted text to the remote process, cancels a partial back swipe, completes a second swipe and runs Apple's accessibility audit. The fixture compares the two distinct pasted strings at the child. The terminal fixture checks the reported cell and records window sizes in the child process.

## Earlier baseline on November 19, 2026

| Suite | Environment | Result |
|---|---|---|
| Go tests with the race detector and `go vet` | Go 1.27.4, macOS 27.2, arm64 | Passed |
| Three-binary acceptance, live Codex and two-minute network test | macOS arm64 | 17 passed, 1 skipped |
| Packaged macOS binaries | arm64 and translated amd64 | 16 passed and 2 live-provider cases skipped on each |
| Packaged Linux binaries | arm64 Linux VM and amd64 binaries under emulation in the VM | 14 passed and 4 optional model-CLI cases skipped on each |

All four distribution archives passed SHA-256 verification and contained a byte-for-byte copy of the project's MIT license. The Linux containers ran with external networking disabled. Each broker, client, supervisor, child process and emulated network path communicated inside the container.

The iPhone 17 Pro and iPad mini (A17 Pro) simulators ran OS 26.4.1. Each passed all six Apple tests. The native macOS 27.2 application also passed all six. All three suites enabled both installed model CLIs. Xcode 27.1 recorded the device, case name, duration and outcome for each run. [Machine-readable test results](test-results/acceptance.json)

In a separate concurrent run, all three Apple apps and a fourth, command-line client attached to one supervised process. The CLI waited for input from all three Apple clients before sending its own line. Each Apple client checked all four lines on both output channels before detaching. The CLI and the supervisor checked the same bytes locally. Concurrent test suite at that revision

A fresh Go vulnerability scan reported zero reachable known vulnerabilities. The scanner listed eleven advisories in modules in the dependency graph. Earlier interactive startup checks also captured the PTY screens of both supported CLI executables.

## Feature coverage

This table summarizes the earlier baseline, including the retired Apple file interface. Current Apple releases use session and forwarding controls. Workspace file commands ship in the Go client.

| Feature | Evidence |
|---|---|
| Pairing and authentication | The Go suite redeems one v2 link from independent devices, checks expiry and replacement, rejects mismatched pins and unknown keys, and verifies durable enrollment. Revoking an attached viewer disconnects it while another viewer continues. The November 20 v1 record above covers Apple QR decoding and confirmation. |
| Pipe and PTY | The local terminal and remote clients exchange input, stdout and stderr with one child. The suite checks exit status, a 4 MiB binary round trip, PTY escape sequences, remote resize, detach, replay and reconnection after a broker restart. Loopback median single-key echo was 0.37 ms in one 21-sample run. |
| Compression | Negative tests exercise mandatory compression during TLS negotiation and again on an enrolled connection. A raw list request receives an error, then a compressed list succeeds on a different stream of the same connection. Codec tests also reject malformed, oversized and unknown-field messages. A 30,800-byte repetitive log sample used 2,047 application wire bytes. |
| Network interruption | For 120 seconds a UDP relay varied per-packet delay between 12 and 22 ms, dropped every 23rd datagram and changed the source port mid-session. The run checked 2,376 request/echo pairs byte-for-byte with 474 datagrams dropped. A separate test discarded all packets from the first handshake socket and verified recovery on a fresh socket. |
| Scoped file service | Tests compare uploaded and downloaded bytes, race two uploads to the same name, preserve an existing file and reject traversal, absolute paths, escaped symlinks and hard links. Filesystem tests exercise interrupted upload cleanup and replacement of the original directory pathname. |
| Port forwarding | TCP half-close and datagram boundaries, including empty and 1,400-byte UDP datagrams, are exercised through declared loopback exports. Apple-hosted tests exchange binary payloads through actual forwarded sockets. UI tests start and stop both forwarding controls. |
| Target-specific drivers | Claude Code 2.1.329 and Codex CLI 0.170.0 were detected by version. Remote clients supplied prompts, closed stdin, collected output and checked child exit status. Codex completed a live arithmetic request in a read-only ephemeral session. The real Claude executable completed nonce-based exchanges with a loopback Messages API emulator. A separate live Anthropic attempt reached the account's weekly usage limit. |
| Apple terminal and files | App-hosted tests drive SwiftTerm input and resize, inspect its rendered terminal buffer, and check exit status 23. A 240,019-byte upload/download is compared in the app and on the supervisor. The UI exports a random 150,013-byte file through the system picker and imports it into another directory. A separate CLI client verifies the Apple session output. |

The network results above describe an emulated path. QR decoding and deep-link handling were exercised without a physical camera.

## Reproduction

```sh
make test e2e
go test -v ./internal/wire ./internal/broker
go run golang.org/x/vuln/cmd/govulncheck@latest ./...
CLISTREAM_SOAK_SECONDS=120 make e2e
make dist test-dist
(cd dist && shasum -a 256 -c SHA256SUMS)
```

Set `CLISTREAM_LEGACY_BIN` and `CLISTREAM_MANAGED_V1_BIN` to binary directories built from `bd2d7ab` and `50cbcaa` to run `make test-compatibility`. Run `make test-deployment` with Docker for the four-container test and, on macOS, the native CLI to Linux supervisor check.

Build the native apps locally with Xcode, XcodeGen and Go. Run the UI commands below on the isolated macOS CI runner. The GitHub Actions Test workflow runs the native Mac, iPhone, iPad, Duo and shared-session jobs on separate runners. A second monitor shares the logged-in desktop’s keyboard and pointer focus.

```sh
make apple
xcrun simctl list devices available
SIMULATOR_ID="$IPHONE_SIMULATOR_ID" apple/test-native.sh
SIMULATOR_ID="$IPAD_SIMULATOR_ID" apple/test-native.sh
SIMULATOR_ID="$DUO_SIMULATOR_ID" apple/test-native.sh
SIMULATOR_ID="$DUO_SIMULATOR_ID" apple/test-linux-host.sh
apple/test-native.sh macOS
IPHONE_SIMULATOR_ID="$IPHONE_SIMULATOR_ID" IPAD_SIMULATOR_ID="$IPAD_SIMULATOR_ID" go run ./scripts/apple-ui shared
```

When several versions of Xcode are installed, export `DEVELOPER_DIR` for the intended installation before building and testing. A mismatch between the running CoreSimulator service and XCTest can prevent simulator apps from launching. The runner compiles the native test plans before booting each simulator, then installs and runs the built tests. Each device test prints its result bundle path. Open it in Xcode for screenshots and XCTest diagnostics. The Go reporter extracts case names, durations, and results. The shared runner uses the production app UI on three devices with a separate Go CLI viewer. The standalone iPad suite and gallery use the 13-inch iPad Pro. For the shared suite, CI selects an available iPad mini (A17 Pro), iPad (A16), or 13-inch iPad Pro, in that order, on the newest available iOS 27 runtime with a supported model. The isolated runner starts both brokers and registers the real supervised children before SDK builds and simulator migration. It boots the iPad first, installs the app and waits for the paired terminal to show child output. It then boots the iPhone and lets XCTest install the app and test runner. If CoreSimulator reports an interrupted iPhone boot service connection, the hosted runner reconnects once to that same device within its boot deadline. XCTest installs, launches, and drives each native app through its accessible controls. Each participant enters text with its own keyboard and checks the other writers’ output in the terminal. The Go CLI joins after the three native apps have attached. Each viewer observes the other writers before the Mac switches to its second server. On the Duo, AXe waits for the requested hinge angle and active display to settle before XCTest checks the terminal. The shared run requires an unlocked, automation-enabled Mac desktop.

## Distribution

The signed iOS and universal macOS archives for build `2611200557` passed `codesign --verify --deep --strict`. The license resource in each app was byte-for-byte identical to the repository MIT license. The two earlier TestFlight upload attempts reached App Store Connect and returned HTTP 403 with `FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED`. Subsequent iOS build `2611200610` entered internal beta testing. App Store Connect processed macOS build `2611200642` and requested export compliance information. A tester installation on physical hardware remains unverified. [Apple agreement guidance](https://developer.apple.com/help/app-store-connect/manage-agreements/sign-and-update-agreements/)
