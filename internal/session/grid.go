package session

import (
	"context"
	"errors"
	"sync"
	"time"

	"github.com/creack/pty"
	"github.com/quic-go/quic-go"
	"github.com/specialistvlad/clistream/internal/wire"
)

func (h *history) presentation(viewer uint64) wire.PTYGrid {
	grid := h.grid
	if viewer != 0 && h.owner == viewer {
		grid.Mode = wire.PTYLocal
	}
	return grid
}

func (p *Process) Grid() wire.PTYGrid {
	h := p.out["pty"]
	if h == nil {
		return wire.PTYGrid{}
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	return h.grid
}

// TerminalView identifies a single viewer for the lifetime of this child.
type TerminalView struct {
	process *Process
	id      uint64
	closed  bool
}

func (p *Process) OpenTerminalView() *TerminalView {
	h := p.out["pty"]
	h.mu.Lock()
	defer h.mu.Unlock()
	h.viewers++
	return &TerminalView{process: p, id: h.viewers}
}

func (v *TerminalView) Close() {
	h := v.process.out["pty"]
	h.mu.Lock()
	defer h.mu.Unlock()
	v.closed = true
	if h.owner == v.id {
		h.publishGrid(0, h.grid.Cols, h.grid.Rows)
	}
}

func (v *TerminalView) Receive(ctx context.Context, send func(wire.Message) error) error {
	return v.process.out["pty"].streamEvents(ctx, true, v.id, send)
}

func (h *history) publishGrid(owner uint64, cols, rows uint16) {
	mode := wire.PTYFixed
	if owner != 0 {
		mode = wire.PTYRemote
	}
	h.owner = owner
	h.grid = wire.PTYGrid{Cols: cols, Rows: rows, Revision: h.grid.Revision + 1, Mode: mode}
	grid := h.grid
	h.append(wire.Message{Op: "grid", Grid: &grid, Request: owner})
	h.wake()
}

func (v *TerminalView) SetGrid(m wire.Message) (wire.PTYGrid, error) {
	h := v.process.out["pty"]
	h.mu.Lock()
	defer h.mu.Unlock()
	grid := h.presentation(v.id)
	if v.closed || h.finished || m.Revision != grid.Revision {
		return grid, errors.New("shared terminal changed; try again")
	}
	owner := h.owner
	switch m.Op {
	case "set-grid", "keep-grid":
		owner = 0
	case "follow-grid":
		owner = v.id
	case "update-grid":
		if owner != v.id {
			return grid, errors.New("this view no longer controls the shared terminal")
		}
	default:
		return grid, errors.New("invalid grid operation")
	}
	if m.Op == "keep-grid" {
		m.Cols, m.Rows = grid.Cols, grid.Rows
	}
	if !(wire.PTYGrid{Cols: m.Cols, Rows: m.Rows}).Valid() {
		return grid, errors.New("unsupported shared terminal size")
	}
	changed := m.Cols != grid.Cols || m.Rows != grid.Rows
	if changed {
		if err := pty.Setsize(v.process.terminal, &pty.Winsize{Cols: m.Cols, Rows: m.Rows}); err != nil {
			return grid, errors.New("could not resize the shared terminal")
		}
	}
	if changed || owner != h.owner {
		h.publishGrid(owner, m.Cols, m.Rows)
	}
	return h.presentation(v.id), nil
}

func (p *Process) handleTerminal(s *quic.Stream, interactive bool) error {
	p.mu.Lock()
	if p.closing {
		p.mu.Unlock()
		return errors.New("process exited")
	}
	p.readers.Add(1)
	p.mu.Unlock()
	defer p.readers.Done()
	if err := wire.Write(s, wire.Message{Op: "ok", Capabilities: []string{wire.StablePTYGrid}}); err != nil {
		return err
	}
	if p.observe != nil {
		p.observe("pty", "opened")
	}
	view := p.OpenTerminalView()
	defer view.Close()
	ctx, cancel := context.WithCancel(s.Context())
	defer cancel()
	var writeMu sync.Mutex
	send := func(m wire.Message) error {
		writeMu.Lock()
		defer writeMu.Unlock()
		return wire.Write(s, m)
	}
	input := make(chan error, 1)
	go func() {
		err := view.readInput(s, interactive, send)
		input <- err
		cancel()
		if wire.IsDetach(err) {
			s.CancelWrite(wire.DetachCode)
		} else if err != nil {
			s.CancelWrite(1)
		}
	}()
	err := view.Receive(ctx, send)
	if err != nil {
		select {
		case inputErr := <-input:
			return inputErr
		default:
			return err
		}
	}
	s.SetReadDeadline(time.Now().Add(3 * time.Second))
	return <-input
}

func (v *TerminalView) readInput(s *quic.Stream, interactive bool, send func(wire.Message) error) error {
	for {
		m, err := wire.Read(s)
		if err != nil {
			return err
		}
		if m.Op == "ack" {
			return nil
		}
		if !interactive || m.Request == 0 {
			return errors.New("interactive PTY attachment required")
		}
		reply := wire.Message{Op: "reply", Request: m.Request}
		if m.Op == "data" {
			err = v.process.Input(m.Data)
		} else {
			grid, gridErr := v.SetGrid(m)
			reply.Grid, err = &grid, gridErr
		}
		if err != nil {
			reply.Error = err.Error()
		}
		if err := send(reply); err != nil {
			return err
		}
	}
}
