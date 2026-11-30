// Package main exposes the shared Go client to Swift through a small C ABI.
package main

/*
#include <stdlib.h>
*/
import "C"
import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"slices"
	"strings"
	"sync"

	"github.com/quic-go/quic-go"
	"github.com/specialistvlad/clistream/internal/client"
	"github.com/specialistvlad/clistream/internal/commandline"
	"github.com/specialistvlad/clistream/internal/forward"
	"github.com/specialistvlad/clistream/internal/identity"
	"github.com/specialistvlad/clistream/internal/terminalstream"
	"github.com/specialistvlad/clistream/internal/wire"
)

type request struct {
	Recursive                             bool
	Path, LocalPath, Destination, Version string
	Line                                  string
	Run                                   string
	Revision                              uint64
	Command                               [][]byte
	Op, Dir, Link, ID, Name, Handle       string
	Data                                  []byte
	Cols, Rows                            uint16
}
type response struct {
	Entry                           *wire.FileEntry   `json:",omitempty"`
	Entries                         *[]wire.FileEntry `json:",omitempty"`
	ErrorKind                       string            `json:",omitempty"`
	Line                            string            `json:",omitempty"`
	Pin                             string            `json:",omitempty"`
	RTTMicros                       int64             `json:",omitempty"`
	Grid                            *wire.PTYGrid     `json:",omitempty"`
	Live                            bool              `json:",omitempty"`
	Supervisors                     []wire.Supervisor `json:",omitempty"`
	Command                         [][]byte          `json:",omitempty"`
	Run                             string            `json:",omitempty"`
	Error, Handle, Channel, Address string            `json:",omitempty"`
	Sessions                        []wire.Session    `json:",omitempty"`
	Data                            []byte            `json:",omitempty"`
	Exit                            *int              `json:",omitempty"`
}
type handle struct {
	conn     *quic.Conn
	attach   *client.Attachment
	events   chan response
	done     chan struct{}
	listener *forward.Listener
}

var handles sync.Map

func (h *handle) emit(r response) bool {
	select {
	case h.events <- r:
		return true
	case <-h.done:
		return false
	}
}
func (h *handle) run() {
	var geometry terminalstream.Geometry
	code, e := h.attach.ReceiveEvents(func(event wire.Message) error {
		if event.Channel == "pty" {
			event.Data = geometry.Filter(event.Data)
		}
		if !h.emit(response{Channel: event.Channel, Data: event.Data, Grid: event.Grid, Live: event.Op == "live"}) {
			return context.Canceled
		}
		return nil
	})
	r := response{Exit: &code}
	if e != nil {
		r.Error = e.Error()
	}
	h.emit(r)
}
func call(q request) (response, error) {
	var r response
	if strings.HasPrefix(q.Op, "workspace-") {
		return workspaceCall(q)
	}
	switch q.Op {
	case "format-command":
		return response{Line: commandline.Format(q.Command)}, nil
	case "parse-command":
		argv, err := commandline.Parse(q.Line)
		return response{Command: argv}, err
	case "inspect-invitation":
		i, e := identity.ParseInvitation(q.Link)
		if e != nil {
			return r, e
		}
		if i.Role != "" && i.Role != "client" {
			return r, errors.New("expected a client pairing invitation")
		}
		return response{Address: i.Address, Pin: i.Pin}, nil
	case "pair":
		return r, identity.Pair(context.Background(), q.Dir, q.Link, "client")
	case "result", "supervisors", "command", "run-command", "start", "stop", "restart":
		c, err := client.Connect(q.Dir)
		if err != nil {
			return r, err
		}
		defer c.CloseWithError(0, "")
		if q.Op == "supervisors" {
			caps, err := wire.Capabilities(c)
			if err != nil {
				return r, err
			}
			if slices.Contains(caps, wire.Workspace) {
				var msg wire.Message
				msg, err = wire.Request(c, wire.Message{Op: "workspace-supervisors"})
				r.Supervisors = msg.Supervisors
			} else {
				r.Supervisors, err = client.Supervisors(c, slices.Contains(caps, wire.ManagedSupervisors), slices.Contains(caps, wire.EditCommand), slices.Contains(caps, wire.RunResult))
			}
			r.RTTMicros = c.ConnectionStats().SmoothedRTT.Microseconds()
			return r, err
		}
		if q.Op == "result" {
			result, err := client.Result(c, q.ID, q.Run, q.Revision)
			if err != nil {
				return r, err
			}
			return response{Data: []byte(result.Text), Exit: &result.Exit}, nil
		}
		msg, err := wire.Request(c, wire.Message{Op: q.Op, ID: q.ID, Revision: q.Revision, Run: q.Run, Command: q.Command, Cols: q.Cols, Rows: q.Rows})
		return response{Command: msg.Command, Run: msg.Run}, err
	case "list", "attach", "preview", "forward":
		c, e := client.Connect(q.Dir)
		if e != nil {
			return r, e
		}
		if q.Op == "list" {
			defer c.CloseWithError(0, "")
			r.Sessions, e = client.List(c)
			return r, e
		}
		h := &handle{conn: c, events: make(chan response, 32), done: make(chan struct{})}
		if q.Op != "forward" {
			if q.Op == "preview" {
				h.attach, e = client.Preview(c, q.ID)
			} else {
				h.attach, e = client.Attach(c, q.ID)
			}
			if e == nil {
				go h.run()
			}
		} else {
			var items []wire.Session
			items, e = client.List(c)
			if e == nil {
				e = errors.New("unknown export")
				for _, s := range items {
					if proto, ok := s.Ports[q.Name]; s.ID == q.ID && ok {
						h.listener, e = forward.Start(c, q.ID, q.Name, proto, "127.0.0.1:0")
						break
					}
				}
			}
			if e == nil {
				r.Address = h.listener.Address
			}
		}
		if e != nil {
			c.CloseWithError(0, "")
			return r, e
		}
		b := make([]byte, 16)
		rand.Read(b)
		r.Handle = hex.EncodeToString(b)
		handles.Store(r.Handle, h)
		return r, nil
	}
	v, ok := handles.Load(q.Handle)
	if !ok {
		return r, errors.New("attachment closed")
	}
	h := v.(*handle)
	switch q.Op {
	case "stats":
		return response{RTTMicros: h.conn.ConnectionStats().SmoothedRTT.Microseconds()}, h.conn.Context().Err()
	case "close":
		if _, ok := handles.LoadAndDelete(q.Handle); ok {
			close(h.done)
			if h.attach != nil {
				h.attach.Close()
			}
			if h.listener != nil {
				h.listener.Close()
			}
			h.conn.CloseWithError(0, "detached")
		}
		return r, nil
	}
	if h.attach == nil {
		return r, errors.New("terminal attachment required")
	}
	switch q.Op {
	case "next":
		select {
		case r = <-h.events:
			return r, nil
		case <-h.done:
			return r, context.Canceled
		}
	case "input":
		return r, h.attach.Send(wire.Message{Op: "data", Data: q.Data})
	case "set-grid", "follow-grid", "update-grid", "keep-grid":
		reply, err := h.attach.Request(wire.Message{Op: q.Op, Cols: q.Cols, Rows: q.Rows, Revision: q.Revision})
		return response{Grid: reply.Grid}, err
	case "eof":
		return r, h.attach.Send(wire.Message{Op: "eof"})
	}
	return r, fmt.Errorf("unknown client operation %q", q.Op)
}

//export CSCall
func CSCall(raw *C.char) *C.char {
	var q request
	var r response
	e := json.Unmarshal([]byte(C.GoString(raw)), &q)
	if e == nil {
		r, e = call(q)
	}
	if e != nil {
		r.Error = e.Error()
		var timeout net.Error
		if q.Op == "command" && errors.As(e, &timeout) && timeout.Timeout() {
			r.ErrorKind = "transport-timeout"
		}
	}
	b, _ := json.Marshal(r)
	return C.CString(string(b))
}
func main() {}
