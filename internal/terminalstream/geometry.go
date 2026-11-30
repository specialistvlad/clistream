// Package terminalstream prepares shared terminal output for local emulators.
package terminalstream

import (
	"bytes"
	"strconv"

	"github.com/charmbracelet/x/ansi"
	"github.com/charmbracelet/x/ansi/parser"
)

// Geometry keeps display-side grid changes out of the emulator. The PTY
// journal remains byte-for-byte available to a redirected CLI attachment.
type Geometry struct {
	parser *ansi.Parser
	escape []byte
}

func (g *Geometry) Filter(data []byte) []byte {
	if g.parser == nil {
		g.parser = ansi.NewParser()
		g.parser.SetDataSize(64)
	}
	out := make([]byte, 0, len(data))
	for _, b := range data {
		before := g.parser.State()
		action := g.parser.Advance(b)
		after := g.parser.State()
		if len(g.escape) == 0 && (before == parser.Utf8State || (b != ansi.ESC && b != ansi.CSI)) {
			out = append(out, b)
			continue
		}
		if (b == ansi.ESC || b == ansi.CSI) && action == parser.ClearAction {
			out = append(out, g.escape...)
			g.escape = g.escape[:0]
		}
		if action == parser.ExecuteAction && after == before && len(g.escape) > 0 {
			out = append(out, b)
			continue
		}
		g.escape = append(g.escape, b)
		switch after {
		case parser.EscapeState, parser.CsiEntryState, parser.CsiParamState, parser.CsiIntermediateState:
			if len(g.escape) <= 4096 {
				continue
			}
		}
		if action == parser.DispatchAction && ansi.HasCsiPrefix(g.escape) {
			out = append(out, fixedGeometry(g.escape)...)
		} else {
			out = append(out, g.escape...)
		}
		g.escape = g.escape[:0]
	}
	return out
}

func fixedGeometry(sequence []byte) []byte {
	prefix := 1
	if sequence[0] == ansi.ESC {
		prefix = 2
	}
	if len(sequence) <= prefix {
		return sequence
	}
	body, command := sequence[prefix:len(sequence)-1], sequence[len(sequence)-1]
	if command == 't' {
		op, _, _ := bytes.Cut(body, []byte(";"))
		if n, _ := strconv.Atoi(string(op)); n == 4 || n == 8 {
			return nil
		}
	}
	if len(body) < 2 || body[0] != '?' || (command != 'h' && command != 'l') {
		return sequence
	}
	parts := bytes.Split(body[1:], []byte(";"))
	kept := parts[:0]
	for _, part := range parts {
		n, _ := strconv.Atoi(string(part))
		if n != 3 {
			kept = append(kept, part)
		}
	}
	if len(kept) == len(parts) {
		return sequence
	}
	if len(kept) == 0 {
		return nil
	}
	result := append([]byte(nil), sequence[:prefix+1]...)
	result = append(result, bytes.Join(kept, []byte(";"))...)
	return append(result, command)
}
