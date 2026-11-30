// Package client is shared by the command-line and Apple frontends.
package client

import (
	"context"
	"errors"
	"fmt"
	"io"
	"sync"
	"time"

	"github.com/quic-go/quic-go"
	"github.com/specialistvlad/clistream/internal/identity"
	"github.com/specialistvlad/clistream/internal/wire"
)

func Connect(dir string) (*quic.Conn, error) {
	p, e := identity.Load(dir)
	if e != nil {
		return nil, e
	}
	return ConnectTo(dir, p)
}

func ConnectTo(dir string, p identity.Profile) (*quic.Conn, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	return identity.Dial(ctx, dir, p)
}
func List(c *quic.Conn) ([]wire.Session, error) {
	s, r, e := wire.Open(c, wire.Message{Op: "list"})
	if e != nil {
		return nil, e
	}
	s.Close()
	return r.Sessions, nil
}

type Attachment struct {
	stable  *terminalAttachment
	input   *quic.Stream
	mu      sync.Mutex
	outputs map[string]*quic.Stream
}

func Attach(c *quic.Conn, id string) (*Attachment, error) {
	return attach(c, id, true)
}

// Preview subscribes to output without opening the shared input stream.
func Preview(c *quic.Conn, id string) (*Attachment, error) {
	return attach(c, id, false)
}

func attach(c *quic.Conn, id string, interactive bool) (*Attachment, error) {
	items, e := List(c)
	if e != nil {
		return nil, e
	}
	mode := ""
	for _, i := range items {
		if i.ID == id {
			mode = i.Mode
		}
	}
	if mode == "" {
		return nil, errors.New("session unavailable")
	}
	if mode == "pty" {
		return attachTerminal(c, id, interactive)
	}
	channels := []string{"stdout", "stderr"}
	a := &Attachment{outputs: map[string]*quic.Stream{}}
	if interactive {
		channels = append(channels, "stdin")
	}
	for _, ch := range channels {
		s, _, e := wire.Open(c, wire.Message{Op: "open", ID: id, Channel: ch})
		if e != nil {
			a.Close()
			return nil, e
		}
		if ch == "stdin" {
			a.input = s
		} else {
			a.outputs[ch] = s
		}
	}
	return a, nil
}
func (a *Attachment) Close() {
	if a.stable != nil {
		a.stable.close()
		return
	}
	if a.input != nil {
		a.input.CancelRead(wire.DetachCode)
		a.input.CancelWrite(wire.DetachCode)
	}
	for _, s := range a.outputs {
		s.CancelRead(wire.DetachCode)
		s.CancelWrite(wire.DetachCode)
	}
}
func (a *Attachment) Send(m wire.Message) error {
	_, err := a.Request(m)
	return err
}

func (a *Attachment) Request(m wire.Message) (wire.Message, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.stable != nil {
		return a.stable.send(m)
	}
	if a.input == nil {
		return wire.Message{}, errors.New("read-only attachment")
	}
	a.input.SetDeadline(time.Now().Add(10 * time.Second))
	if e := wire.Write(a.input, m); e != nil {
		return wire.Message{}, e
	}
	r, e := wire.Read(a.input)
	if e != nil {
		return r, e
	}
	if r.Op != "ok" {
		return r, fmt.Errorf("input rejected: %s", r.Error)
	}
	return r, nil
}
func (a *Attachment) Receive(fn func(string, []byte) error) (int, error) {
	return a.ReceiveEvents(func(m wire.Message) error {
		if m.Op == "data" {
			return fn(m.Channel, m.Data)
		}
		return nil
	})
}

func (a *Attachment) ReceiveEvents(fn func(wire.Message) error) (int, error) {
	if a.stable != nil {
		return a.stable.receive(fn)
	}
	type result struct {
		code int
		e    error
	}
	results := make(chan result, len(a.outputs))
	for ch, s := range a.outputs {
		go func() {
			for {
				m, e := wire.Read(s)
				if e == nil {
					switch m.Op {
					case "data":
						m.Channel = ch
						e = fn(m)
					case "exit":
						wire.Write(s, wire.Message{Op: "ack"})
						s.Close()
						results <- result{m.Code, nil}
						return
					default:
						e = fmt.Errorf("output ended: %s", m.Error)
					}
				}
				if e != nil {
					results <- result{1, e}
					return
				}
			}
		}()
	}
	code := 0
	var firstErr error
	for range a.outputs {
		r := <-results
		if r.e != nil && firstErr == nil {
			firstErr = r.e
			// Stop other streams and join their readers before callers release callback state.
			a.Close()
		}
		code = r.code
	}
	if firstErr != nil {
		return 1, firstErr
	}
	return code, nil
}
func CopyInput(r io.Reader, send func([]byte) error) error {
	buf := make([]byte, 32768)
	for {
		n, e := r.Read(buf)
		if n > 0 {
			if err := send(buf[:n]); err != nil {
				return err
			}
		}
		if e != nil {
			return e
		}
	}
}
