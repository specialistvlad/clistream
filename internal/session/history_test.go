package session

import (
	"bytes"
	"context"
	"testing"

	"github.com/specialistvlad/clistream/internal/wire"
)

func TestSlowSubscriberCanReattachWithinBoundedHistory(t *testing.T) {
	h := newHistory()
	h.Write([]byte("initial"))
	ctx, cancel := context.WithCancel(t.Context())
	defer cancel()
	started := make(chan struct{})
	release := make(chan struct{})
	done := make(chan error, 1)
	go func() {
		done <- h.stream(ctx, func(wire.Message) error {
			close(started)
			<-release
			return nil
		})
	}()
	<-started
	data := bytes.Repeat([]byte{0x71}, historyBytes+32768)
	h.Write(data)
	close(release)
	if err := <-done; err == nil {
		t.Fatal("overrun must be reported to the slow subscriber")
	}
	h.finish(7)
	var replay bytes.Buffer
	var exitCode int
	err := h.stream(ctx, func(m wire.Message) error {
		switch m.Op {
		case "data":
			replay.Write(m.Data)
		case "exit":
			exitCode = m.Code
		}
		return nil
	})
	if err != nil || exitCode != 7 || !bytes.Equal(replay.Bytes(), data[len(data)-historyBytes:]) {
		t.Fatalf("replay length %d, exit %d, err %v", replay.Len(), exitCode, err)
	}
}

func TestAlternateScreenSurvivesHistoryTruncation(t *testing.T) {
	h := newTerminalHistory()
	h.Write([]byte("\x1b[?10"))
	h.Write([]byte("49h"))
	h.Write(bytes.Repeat([]byte("x"), historyBytes+32768))
	h.Write([]byte("\x1b[?1049l"))
	if !h.alternate || h.start == 0 {
		t.Fatal("lost the alternate-screen flag when the entry sequence scrolled out")
	}
}

func TestPTYReplayUsesGridAtEvictionBoundary(t *testing.T) {
	h := newTerminalHistory()
	h.grid = wire.PTYGrid{Cols: 80, Rows: 24, Revision: 1, Mode: wire.PTYFixed}
	initial := h.grid
	h.anchor = &initial
	h.Write([]byte("old grid"))
	h.publishGrid(12, 120, 37)
	h.Write(bytes.Repeat([]byte("a"), historyBytes))
	h.publishGrid(0, 65, 20)
	h.Write([]byte("new grid"))
	h.finish(19)
	var observed []wire.Message
	err := h.streamEvents(t.Context(), true, 12, func(m wire.Message) error {
		if m.Op != "data" {
			observed = append(observed, m)
		}
		return nil
	})
	if err != nil || len(observed) != 4 || observed[0].Grid.Cols != 120 ||
		observed[1].Grid.Cols != 65 || observed[2].Op != "live" ||
		observed[2].Grid.Mode != wire.PTYFixed || observed[3].Code != 19 {
		t.Fatalf("unexpected geometry replay %#v: %v", observed, err)
	}
}
