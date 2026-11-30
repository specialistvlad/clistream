package client

import (
	"errors"
	"slices"
	"sync"
	"time"

	"github.com/quic-go/quic-go"
	"github.com/specialistvlad/clistream/internal/wire"
)

type terminalAttachment struct {
	stream      *quic.Stream
	interactive bool
	events      chan wire.Message
	stopped     chan struct{}
	done        chan struct{}
	closeOnce   sync.Once
	writeMu     sync.Mutex
	replyMu     sync.Mutex
	sequence    uint64
	reply       chan wire.Message
	err         error
}

func attachTerminal(c *quic.Conn, id string, interactive bool) (*Attachment, error) {
	caps, err := wire.Capabilities(c)
	if err != nil {
		return nil, err
	}
	if !slices.Contains(caps, wire.StablePTYGrid) {
		return nil, errors.New("update the server to attach to this PTY")
	}
	channel := wire.PTYPreview
	if interactive {
		channel = wire.PTYAttach
	}
	s, response, err := wire.Open(c, wire.Message{
		Op: "open", ID: id, Channel: channel, Capabilities: []string{wire.StablePTYGrid},
	})
	if err != nil {
		return nil, err
	}
	if !slices.Contains(response.Capabilities, wire.StablePTYGrid) {
		wire.Abort(s)
		return nil, errors.New("update the supervisor to attach to this PTY")
	}
	a := &terminalAttachment{
		stream: s, interactive: interactive, events: make(chan wire.Message, 32),
		stopped: make(chan struct{}), done: make(chan struct{}),
	}
	go a.read()
	return &Attachment{stable: a}, nil
}

func (a *terminalAttachment) close() {
	a.closeOnce.Do(func() {
		close(a.stopped)
		a.stream.CancelRead(wire.DetachCode)
		a.stream.CancelWrite(wire.DetachCode)
	})
}

func (a *terminalAttachment) write(m wire.Message) error {
	a.writeMu.Lock()
	defer a.writeMu.Unlock()
	a.stream.SetWriteDeadline(time.Now().Add(10 * time.Second))
	return wire.Write(a.stream, m)
}

func (a *terminalAttachment) read() {
	defer close(a.events)
	defer close(a.done)
	for {
		m, err := wire.Read(a.stream)
		if err != nil {
			a.err = err
			return
		}
		switch m.Op {
		case "reply":
			a.replyMu.Lock()
			if m.Request == a.sequence && a.reply != nil {
				a.reply <- m
				a.reply = nil
			}
			a.replyMu.Unlock()
			continue
		case "data":
			m.Channel = "pty"
		case "grid", "live":
			if m.Grid == nil || !m.Grid.Valid() {
				a.err = errors.New("invalid shared terminal grid")
				return
			}
		case "exit":
			a.writeMu.Lock()
			a.stream.SetWriteDeadline(time.Now().Add(10 * time.Second))
			_ = wire.Write(a.stream, wire.Message{Op: "ack"})
			_ = a.stream.Close()
			a.writeMu.Unlock()
		case "error":
			a.err = m.Rejection()
			return
		default:
			a.err = errors.New("invalid PTY event")
			return
		}
		select {
		case a.events <- m:
		case <-a.stopped:
			return
		}
		if m.Op == "exit" {
			return
		}
	}
}

func (a *terminalAttachment) send(m wire.Message) (wire.Message, error) {
	if !a.interactive {
		return wire.Message{}, errors.New("read-only attachment")
	}
	reply := make(chan wire.Message, 1)
	a.replyMu.Lock()
	a.sequence++
	m.Request = a.sequence
	a.reply = reply
	a.replyMu.Unlock()
	if err := a.write(m); err != nil {
		return wire.Message{}, err
	}
	timeout := time.NewTimer(10 * time.Second)
	defer timeout.Stop()
	select {
	case r := <-reply:
		if r.Error != "" {
			return r, r.Rejection()
		}
		return r, nil
	case <-a.done:
		return wire.Message{}, errors.New("terminal attachment closed")
	case <-timeout.C:
		return wire.Message{}, errors.New("terminal request unconfirmed; wait for the current grid before trying again")
	}
}

func (a *terminalAttachment) receive(fn func(wire.Message) error) (int, error) {
	for m := range a.events {
		if m.Op == "exit" {
			return m.Code, nil
		}
		if err := fn(m); err != nil {
			a.close()
			return 1, err
		}
	}
	return 1, a.err
}
