package session

import (
	"context"
	"errors"
	"sync"

	"github.com/charmbracelet/x/ansi"
	"github.com/specialistvlad/clistream/internal/wire"
)

const historyBytes = 1024 * 1024

type history struct {
	mu        sync.Mutex
	next      chan struct{}
	chunks    []wire.Message
	anchor    *wire.PTYGrid
	grid      wire.PTYGrid
	owner     uint64
	viewers   uint64
	start     int64
	size      int
	parser    *ansi.Parser
	alternate bool
	finished  bool
	code      int
}

func newHistory() *history { return &history{next: make(chan struct{})} }
func newTerminalHistory() *history {
	h := newHistory()
	h.parser = ansi.NewParser()
	h.parser.SetDataSize(64)
	h.parser.SetHandler(ansi.Handler{HandleCsi: func(cmd ansi.Cmd, params ansi.Params) {
		if cmd.Prefix() != '?' || cmd.Final() != 'h' {
			return
		}
		for _, p := range params {
			switch p.Param(0) {
			case 47, 1047, 1049:
				h.alternate = true
			}
		}
	}})
	return h
}
func (h *history) wake() { close(h.next); h.next = make(chan struct{}) }
func (h *history) Write(p []byte) (int, error) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.parser != nil && !h.alternate {
		h.parser.Parse(p)
	}
	for left := p; len(left) > 0; {
		n := min(len(left), 32768)
		h.append(wire.Message{Op: "data", Data: append([]byte(nil), left[:n]...)})
		left = left[n:]
	}
	h.wake()
	return len(p), nil
}

func (h *history) append(record wire.Message) {
	h.chunks = append(h.chunks, record)
	h.size += len(record.Data)
	for h.size > historyBytes || len(h.chunks) > 4096 {
		dropped := h.chunks[0]
		h.size -= len(dropped.Data)
		if dropped.Grid != nil {
			h.anchor = dropped.Grid
		}
		h.chunks[0] = wire.Message{}
		h.chunks = h.chunks[1:]
		h.start++
	}
}
func (h *history) finish(code int) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.owner != 0 {
		h.publishGrid(0, h.grid.Cols, h.grid.Rows)
	}
	h.finished = true
	h.code = code
	h.wake()
}
func (h *history) stream(ctx context.Context, send func(wire.Message) error) error {
	return h.streamEvents(ctx, false, 0, send)
}

func (h *history) streamEvents(ctx context.Context, geometry bool, viewer uint64, send func(wire.Message) error) error {
	h.mu.Lock()
	pos := h.start
	endOfReplay := h.start + int64(len(h.chunks))
	anchor := h.anchor
	initial := h.presentation(viewer)
	h.mu.Unlock()
	replaying := geometry
	if geometry {
		if err := send(wire.Message{Op: "grid", Grid: anchor}); err != nil {
			return err
		}
	}
	for {
		h.mu.Lock()
		i := pos - h.start
		if i < 0 {
			h.mu.Unlock()
			return errors.New("output exceeded replay buffer; reattach")
		}
		if replaying && pos == endOfReplay {
			h.mu.Unlock()
			if err := send(wire.Message{Op: "live", Grid: &initial}); err != nil {
				return err
			}
			replaying = false
			continue
		}
		if i < int64(len(h.chunks)) {
			record := h.chunks[i]
			if geometry && record.Grid != nil && !replaying {
				g := *record.Grid
				if record.Request == viewer && viewer != 0 {
					g.Mode = wire.PTYLocal
				}
				record.Grid = &g
			}
			record.Request = 0
			h.mu.Unlock()
			if geometry || record.Op == "data" {
				if err := send(record); err != nil {
					return err
				}
			}
			pos++
			continue
		}
		ch, end, code := h.next, h.finished, h.code
		h.mu.Unlock()
		if end {
			return send(wire.Message{Op: "exit", Code: code})
		}
		select {
		case <-ctx.Done():
			return context.Cause(ctx)
		case <-ch:
		}
	}
}
