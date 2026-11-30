package main

import (
	"bytes"
	"context"
	"io"
	"sync/atomic"

	"github.com/charmbracelet/x/vt"
	"github.com/specialistvlad/clistream/internal/client"
	"github.com/specialistvlad/clistream/internal/terminalstream"
	"github.com/specialistvlad/clistream/internal/terminalview"
	"github.com/specialistvlad/clistream/internal/wire"
)

type terminalRecord struct {
	data  []byte
	event wire.Message
	done  bool
	code  int
	err   error
}
type viewport struct {
	term           *vt.Emulator
	remote         *client.Attachment
	mode           string
	output         chan terminalRecord
	cancel         context.CancelFunc
	inputDone      chan struct{}
	projection     terminalview.Viewport
	replaying      atomic.Bool
	geometry       terminalstream.Geometry
	requestPending bool
	confirmedGrid  uint64
}

func newViewport(a *client.Attachment, mode string, w, h int) *viewport {
	ctx, cancel := context.WithCancel(context.Background())
	v := &viewport{term: vt.NewEmulator(w, h), remote: a, mode: mode, output: make(chan terminalRecord, 32), cancel: cancel, inputDone: make(chan struct{})}
	v.replaying.Store(mode == "pty")
	go func() {
		defer close(v.inputDone)
		// Keep draining terminal replies until shutdown even if a run has just exited.
		client.CopyInput(v.term, func(b []byte) error {
			if ctx.Err() == nil && !v.replaying.Load() {
				a.Send(wire.Message{Op: "data", Data: b})
			}
			return nil
		})
	}()
	go func() {
		defer close(v.output)
		code, err := a.ReceiveEvents(func(event wire.Message) error {
			data := event.Data
			if mode == "pipe" {
				data = bytes.ReplaceAll(data, []byte("\n"), []byte("\r\n"))
			}
			select {
			case v.output <- terminalRecord{data: data, event: event}:
				return nil
			case <-ctx.Done():
				return ctx.Err()
			}
		})
		select {
		case v.output <- terminalRecord{done: true, code: code, err: err}:
		case <-ctx.Done():
		}
	}()
	return v
}
func (v *viewport) close() {
	v.cancel()
	v.remote.Close()
	v.term.InputPipe().(io.Closer).Close()
	<-v.inputDone
	v.term.Close()
}
func (v *viewport) resize(w, h int) {
	if v.mode == "pipe" {
		v.term.Resize(w, h)
	} else {
		v.projection.LayoutChanged()
	}
}
func (v *viewport) apply(record terminalRecord) {
	v.projection.Apply(v.term, record.event)
	if record.event.Op == "live" {
		v.replaying.Store(false)
	}
	if len(record.data) > 0 {
		if v.mode == "pty" {
			record.data = v.geometry.Filter(record.data)
		}
		v.term.Write(record.data)
	}
}
