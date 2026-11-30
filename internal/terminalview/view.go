// Package terminalview draws child terminal cells below a two-row status header.
package terminalview

import (
	"fmt"
	"strings"
	"time"
	"unicode"

	tea "charm.land/bubbletea/v2"
	uv "github.com/charmbracelet/ultraviolet"
	"github.com/charmbracelet/x/vt"
	"github.com/specialistvlad/clistream/internal/wire"
)

func Printable(s string) string {
	return strings.Map(func(r rune) rune {
		if !unicode.IsPrint(r) {
			return '�'
		}
		return r
	}, s)
}

func Draw(s *uv.ScreenBuffer, v *vt.Emulator, view *tea.View) {
	Viewport{}.Draw(s, v, view)
}

// Viewport projects a fixed terminal grid into a terminal with fixed-size cells.
type Viewport struct {
	Grid          wire.PTYGrid
	Live, Menu    bool
	x, y          int
	layoutChanged time.Time
}

func (p *Viewport) Apply(term *vt.Emulator, event wire.Message) {
	if event.Grid == nil {
		return
	}
	grid := *event.Grid
	if event.Op == "live" {
		p.Live = true
	}
	if grid.Cols != p.Grid.Cols || grid.Rows != p.Grid.Rows {
		term.Resize(int(grid.Cols), int(grid.Rows))
	}
	p.Grid = grid
}

func (p *Viewport) LayoutChanged() { p.layoutChanged = time.Now() }

func (p *Viewport) Settled(now time.Time, w, h int) wire.Message {
	if p.layoutChanged.IsZero() || now.Sub(p.layoutChanged) < 250*time.Millisecond {
		return wire.Message{}
	}
	p.layoutChanged = time.Time{}
	size := p.request("update-grid", w, h)
	if !p.Live || p.Grid.Mode != wire.PTYLocal || (size.Cols == p.Grid.Cols && size.Rows == p.Grid.Rows) {
		return wire.Message{}
	}
	return size
}

func (p *Viewport) request(op string, w, h int) wire.Message {
	return wire.Message{Op: op, Revision: p.Grid.Revision, Cols: uint16(min(max(w, 2), 512)), Rows: uint16(min(max(h, 1), 256))}
}

// Key handles only the local menu, preserving the child application's normal keys.
func (p *Viewport) Key(key string, w, h int, interactive bool) (wire.Message, bool) {
	if key == "alt+f8" {
		p.Menu = !p.Menu
		return wire.Message{}, true
	}
	if !p.Menu {
		return wire.Message{}, false
	}
	switch key {
	case "escape", "esc":
		p.Menu = false
	case "left":
		p.x = max(0, p.x-5)
	case "right":
		p.x = min(max(0, int(p.Grid.Cols)-w), p.x+5)
	case "up":
		p.y = max(0, p.y-3)
	case "down":
		p.y = min(max(0, int(p.Grid.Rows)-h), p.y+3)
	case "c":
		p.x, p.y = max(0, int(p.Grid.Cols)-w)/2, max(0, int(p.Grid.Rows)-h)/2
	case "s", "f", "k":
		if p.Live && interactive {
			ops := map[string]string{"s": "set-grid", "f": "follow-grid", "k": "keep-grid"}
			p.Menu = false
			return p.request(ops[key], w, h), true
		}
	}
	return wire.Message{}, true
}

func (p Viewport) Status() string {
	if !p.Live {
		return "Loading terminal…"
	}
	mode := "Fixed"
	switch p.Grid.Mode {
	case wire.PTYLocal:
		mode = "Following this view"
	case wire.PTYRemote:
		mode = "Following another view"
	}
	return fmt.Sprintf("%d × %d · %s", p.Grid.Cols, p.Grid.Rows, mode)
}

func (p Viewport) MenuHelp(interactive bool) string {
	if interactive {
		return "Arrows Pan  C Center  S Use View Size  F Follow  K Keep Size  Esc Close"
	}
	return "Arrows Pan  C Center  Esc Close"
}

func (p Viewport) offset(term *vt.Emulator, w, h int) (int, int) {
	return min(p.x, max(0, term.Width()-w)), min(p.y, max(0, term.Height()-h))
}

func (p Viewport) Draw(s *uv.ScreenBuffer, v *vt.Emulator, view *tea.View) {
	w, h := s.Width(), max(0, s.Height()-2)
	left, top := p.offset(v, w, h)
	for y := 0; y < min(v.Height(), h); y++ {
		for x := 0; x < min(w, v.Width()); {
			c := v.CellAt(left+x, top+y)
			step := 1
			if c != nil {
				c = c.Clone()
				c.Link = uv.Link{}
				c.Content = Printable(c.Content)
				if x+c.Width <= w {
					s.SetCell(x, y+2, c)
				}
				step = max(1, c.Width)
			}
			x += step
		}
	}
	if !v.CursorHidden() {
		cursor := v.CursorPosition()
		x, y := cursor.X-left, cursor.Y-top
		if x >= 0 && y >= 0 && x < w && y < h {
			view.Cursor = tea.NewCursor(x, y+2)
		}
	}
}

func Mouse(term *vt.Emulator, event uv.MouseEvent) {
	Viewport{}.Mouse(term, event, term.Width(), term.Height())
}

func (p Viewport) Mouse(term *vt.Emulator, event uv.MouseEvent, w, h int) {
	if p.Menu {
		return
	}
	m := event.Mouse()
	m.Y -= 2
	if m.X < 0 || m.Y < 0 || m.X >= min(w, term.Width()) || m.Y >= min(h, term.Height()) {
		return
	}
	left, top := p.offset(term, w, h)
	m.X += left
	m.Y += top
	switch event.(type) {
	case uv.MouseClickEvent:
		term.SendMouse(uv.MouseClickEvent(m))
	case uv.MouseReleaseEvent:
		term.SendMouse(uv.MouseReleaseEvent(m))
	case uv.MouseMotionEvent:
		term.SendMouse(uv.MouseMotionEvent(m))
	case uv.MouseWheelEvent:
		term.SendMouse(uv.MouseWheelEvent(m))
	}
}
