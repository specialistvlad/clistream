package main

import (
	"bytes"
	"context"
	"fmt"
	"image"
	"io"
	"math"
	"os"
	"sync/atomic"
	"time"

	tea "charm.land/bubbletea/v2"
	uv "github.com/charmbracelet/ultraviolet"
	"github.com/charmbracelet/x/vt"
	"github.com/specialistvlad/clistream/internal/activity"
	"github.com/specialistvlad/clistream/internal/client"
	"github.com/specialistvlad/clistream/internal/files"
	"github.com/specialistvlad/clistream/internal/session"
	"github.com/specialistvlad/clistream/internal/terminalstream"
	"github.com/specialistvlad/clistream/internal/terminalview"
	"github.com/specialistvlad/clistream/internal/wire"
	"golang.org/x/term"
)

type connectionStatus struct {
	label   string
	retryAt time.Time
}
type childDisplay struct {
	name, mode string
	ready      chan struct{}
	process    *session.Process
	view       *session.TerminalView
	cancel     context.CancelFunc
	live       atomic.Bool
}
type attachOnly struct{}
type childStarted struct{}
type childStopped struct{ label string }
type childOutput struct {
	child *childDisplay
	data  []byte
	event wire.Message
}
type console struct {
	journal               *activity.Log
	logOnly               bool
	instance, lastSession string
	program               *tea.Program
	dimensions            atomic.Uint32
}
type consoleWriter struct {
	c     *console
	child *childDisplay
}

func (w consoleWriter) Write(data []byte) (int, error) {
	b := bytes.Clone(data)
	if w.child.mode == "pipe" {
		b = bytes.ReplaceAll(b, []byte("\n"), []byte("\r\n"))
	}
	w.c.program.Send(childOutput{child: w.child, data: b})
	return len(data), nil
}

func (c *console) status(label string, delay time.Duration) {
	event := "connection_failed"
	switch label {
	case "Connecting":
		event = "connecting"
	case "Connected":
		event = "connected"
	case "Reconnecting":
		event = "retry"
	}
	c.record(activity.Event{Name: event, RetrySeconds: int(delay.Seconds())})
	s := connectionStatus{label: label}
	if delay > 0 {
		s.retryAt = time.Now().Add(delay)
	}
	if c.program != nil {
		c.program.Send(s)
	} else if c.logOnly {
		return
	} else if delay > 0 {
		fmt.Fprintf(os.Stderr, "%s in %s\n", label, delay)
	} else if label != "Connected" && label != "Connecting" {
		fmt.Fprintln(os.Stderr, label)
	}
}
func (c *console) session(id string) {
	c.lastSession = id
	if !c.logOnly && (c.program == nil || !term.IsTerminal(int(os.Stderr.Fd()))) {
		fmt.Fprintln(os.Stderr, "session", id)
	}
}
func (c *console) stopped(label string) {
	if c.program != nil {
		c.program.Send(childStopped{label})
	}
}
func (c *console) start(runID, path string, args []string, mode string, ports map[string]string, root *files.Root, managed bool, name string, cols, rows uint16) (*session.Process, error) {
	output := session.LocalOutput{Stdout: os.Stdout, Stderr: os.Stderr, Cols: 80, Rows: 24}
	if c.logOnly {
		output.DetachTerminal = true
		output.Stdout = io.Discard
		output.Stderr = io.Discard
	}
	var child *childDisplay
	if c.program != nil {
		size := c.dimensions.Load()
		output.Cols = uint16(size >> 16)
		output.Rows = uint16(size)
		child = &childDisplay{name: name, mode: mode, ready: make(chan struct{})}
		output.Stdout = consoleWriter{c, child}
		if mode == "pty" {
			output.Stdout = io.Discard
		}
		if term.IsTerminal(int(os.Stderr.Fd())) {
			output.Stderr = output.Stdout
		}
		c.program.Send(child)
	}
	if cols > 0 && rows > 0 {
		output.Cols, output.Rows = cols, rows
	}
	p, err := session.Start(path, args, mode, ports, root, managed, output, func(operation, outcome string) {
		c.record(activity.Event{Name: "channel", Session: runID, Operation: operation, Outcome: outcome})
	})
	event := "child_started"
	if err != nil {
		event = "launch_failed"
	}
	c.record(activity.Event{Name: event, Session: runID})
	if child != nil {
		child.process = p
		var ctx context.Context
		if err == nil && mode == "pty" {
			ctx, child.cancel = context.WithCancel(context.Background())
			child.view = p.OpenTerminalView()
		}
		close(child.ready)
		if err == nil {
			c.program.Send(childStarted{})
			if child.view != nil {
				go func() {
					defer child.view.Close()
					_ = child.view.Receive(ctx, func(event wire.Message) error {
						c.program.Send(childOutput{child: child, data: event.Data, event: event})
						return ctx.Err()
					})
				}()
			}
		} else {
			c.stopped("Launch failed")
		}
	}
	return p, err
}

type supervisorModel struct {
	console                     *console
	cancel                      context.CancelFunc
	address, name, state        string
	journalPath, journalWarning string
	local, singleRun            bool
	width, height               int
	conn                        connectionStatus
	child                       *childDisplay
	running                     bool
	emulator                    *vt.Emulator
	inputDone                   chan struct{}
	projection                  terminalview.Viewport
	geometry                    terminalstream.Geometry
	gridError                   string
}
type clockTick struct{}

func tick() tea.Cmd {
	return tea.Tick(100*time.Millisecond, func(time.Time) tea.Msg { return clockTick{} })
}
func (m *supervisorModel) Init() tea.Cmd { return tick() }
func (m *supervisorModel) close() {
	if m.child != nil {
		<-m.child.ready
		if m.child.cancel != nil {
			m.child.cancel()
		}
	}
	if m.emulator != nil {
		m.emulator.InputPipe().(io.Closer).Close()
		<-m.inputDone
		m.emulator.Close()
		m.emulator = nil
	}
}
func (m *supervisorModel) resize() {
	cols, rows := max(1, m.width), max(1, m.height-2)
	m.console.dimensions.Store(uint32(cols)<<16 | uint32(rows))
	if m.emulator != nil && m.child.mode == "pipe" {
		m.emulator.Resize(cols, rows)
	}
	m.projection.LayoutChanged()
}

func (m *supervisorModel) requestGrid(request wire.Message) {
	if request.Op == "" {
		return
	}
	_, err := m.child.view.SetGrid(request)
	m.gridError = ""
	if err != nil {
		m.gridError = err.Error()
	}
}
func (m *supervisorModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch ev := msg.(type) {
	case clockTick:
		if m.running && m.local && m.child.view != nil {
			m.requestGrid(m.projection.Settled(time.Now(), m.width, max(1, m.height-2)))
		}
		return m, tick()
	case tea.WindowSizeMsg:
		if ev.Width <= 0 || ev.Height <= 0 {
			break
		}
		m.width, m.height = ev.Width, ev.Height
		m.resize()
	case attachOnly:
		m.singleRun = true
	case journalLocation:
		m.journalPath = string(ev)
	case journalFailure:
		m.journalWarning = string(ev)
	case connectionStatus:
		m.conn = ev
	case *childDisplay:
		m.close()
		m.child = ev
		m.projection = terminalview.Viewport{}
		m.geometry = terminalstream.Geometry{}
		m.gridError = ""
		m.name = ev.name
		m.state = "Starting"
		m.running = false
		v := vt.NewEmulator(max(1, m.width), max(1, m.height-2))
		m.emulator = v
		done := make(chan struct{})
		m.inputDone = done
		go func() {
			defer close(done)
			<-ev.ready
			client.CopyInput(v, func(b []byte) error {
				if ev.process != nil && m.local && (ev.mode == "pipe" || ev.live.Load()) {
					_ = ev.process.Input(b)
				}
				return nil
			})
		}()
	case childStarted:
		m.running = true
		m.state = "Running"
		m.resize()
	case childStopped:
		m.running = false
		m.state = ev.label
	case childOutput:
		if ev.child == m.child {
			m.projection.Apply(m.emulator, ev.event)
			if ev.event.Op == "live" {
				ev.child.live.Store(true)
			}
			if m.child.mode == "pty" {
				ev.data = m.geometry.Filter(ev.data)
			}
			m.emulator.Write(ev.data)
		}
	case tea.KeyPressMsg:
		if m.running && m.child.view != nil {
			if request, handled := m.projection.Key(ev.String(), m.width, max(1, m.height-2), m.local); handled {
				m.requestGrid(request)
				break
			}
		}
		if !m.running || !m.local {
			if ev.String() == "ctrl+c" {
				m.cancel()
			}
			break
		}
		if m.child.mode == "pipe" && ev.Code == tea.KeyEnter {
			m.emulator.SendText("\n")
		} else if m.child.mode == "pipe" && ev.String() == "ctrl+d" {
			m.child.process.EndInput()
		} else {
			m.emulator.SendKey(uv.KeyPressEvent(ev))
		}
	case tea.PasteMsg:
		if m.running && m.local && !m.projection.Menu {
			m.emulator.Paste(ev.Content)
		}
	case tea.MouseClickMsg:
		m.mouse(uv.MouseClickEvent(ev))
	case tea.MouseReleaseMsg:
		m.mouse(uv.MouseReleaseEvent(ev))
	case tea.MouseMotionMsg:
		m.mouse(uv.MouseMotionEvent(ev))
	case tea.MouseWheelMsg:
		m.mouse(uv.MouseWheelEvent(ev))
	}
	return m, nil
}
func (m *supervisorModel) mouse(e uv.MouseEvent) {
	if m.running && m.local {
		m.projection.Mouse(m.emulator, e, m.width, max(0, m.height-2))
	}
}
func (m *supervisorModel) View() tea.View {
	s := uv.NewScreenBuffer(max(1, m.width), max(1, m.height))
	v := tea.View{AltScreen: true}
	if m.emulator != nil {
		m.projection.Draw(&s, m.emulator, &v)
	}
	if m.running && m.local {
		v.MouseMode = tea.MouseModeAllMotion
	} else {
		v.Cursor = nil
	}
	conn := m.conn.label
	if !m.conn.retryAt.IsZero() {
		conn = fmt.Sprintf("%s in %ds", conn, max(0, int(math.Ceil(time.Until(m.conn.retryAt).Seconds()))))
	}
	status := m.state + " · " + conn
	if m.singleRun {
		status += " · Attach only"
	}
	if m.running && m.child != nil && m.child.view != nil {
		status += " · " + m.projection.Status()
		status += "   Alt-F8 View"
		if m.projection.Menu {
			status = m.projection.MenuHelp(m.local)
			v.Cursor = nil
		}
		if m.gridError != "" {
			status = m.gridError
		}
	}
	if !m.running {
		status += "   Ctrl-C Exit"
	} else if !m.local {
		status += "   Read only · Ctrl-C Exit"
	}
	for i, label := range []string{"CLIStream Supervisor │ " + m.name + " on " + m.address, status} {
		if i >= s.Height() {
			break
		}
		uv.NewStyledString(terminalview.Printable(label)).Draw(&s, image.Rect(0, i, s.Width(), i+1))
		for x := 0; x < s.Width(); {
			cell := s.CellAt(x, i).Clone()
			cell.Style.Attrs |= uv.AttrReverse
			s.SetCell(x, i, cell)
			x += max(1, cell.Width)
		}
	}
	if s.Height() > 2 && (m.journalWarning != "" || (!m.running && m.journalPath != "")) {
		text := m.journalWarning
		if text == "" {
			text = "Log " + m.journalPath
		}
		uv.NewStyledString(terminalview.Printable(text)).Draw(&s, image.Rect(0, 2, s.Width(), min(3, s.Height())))
	}
	v.Content = s.Render()
	return v
}
func startConsole(ctx context.Context, cancel context.CancelFunc, terminal, local bool, name, address string) (*console, func()) {
	c := &console{}
	if !terminal {
		return c, func() {}
	}
	w, h, err := term.GetSize(int(os.Stdout.Fd()))
	if err != nil || w < 1 || h < 1 {
		w, h = 80, 24
	}
	m := &supervisorModel{console: c, cancel: cancel, address: address, name: name, state: "Waiting to start", local: local, width: w, height: h, conn: connectionStatus{label: "Connecting"}}
	m.resize()
	c.program = tea.NewProgram(m, tea.WithContext(ctx), tea.WithoutSignalHandler(), tea.WithInput(os.Stdin), tea.WithOutput(os.Stdout))
	done := make(chan struct{})
	go func() {
		defer close(done)
		_, err := c.program.Run()
		if err != nil && ctx.Err() == nil {
			fmt.Fprintln(os.Stderr, err)
		}
		cancel()
	}()
	return c, func() { c.program.Quit(); <-done; m.close() }
}
