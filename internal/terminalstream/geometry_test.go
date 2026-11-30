package terminalstream

import (
	"bytes"
	"testing"
)

func TestGeometryPreservesOtherTerminalControlsAcrossChunks(t *testing.T) {
	input := []byte("界🟟\x1b[?1049h\x1b[?3;1006h\x1b[?003l\x1b[8;40;120t\x1b[18t\x1b]0;title\x1b\\x")
	want := []byte("界🟟\x1b[?1049h\x1b[?1006h\x1b[18t\x1b]0;title\x1b\\x")
	for split := 0; split <= len(input); split++ {
		var g Geometry
		got := append(g.Filter(input[:split]), g.Filter(input[split:])...)
		if !bytes.Equal(got, want) {
			t.Fatalf("split %d: got %q, want %q", split, got, want)
		}
	}
	var g Geometry
	var got []byte
	for i := range input {
		got = append(got, g.Filter(input[i:i+1])...)
	}
	if !bytes.Equal(got, want) {
		t.Fatalf("byte-by-byte: got %q, want %q", got, want)
	}
}
