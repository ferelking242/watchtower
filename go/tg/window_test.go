package tg

import (
	"bytes"
	"errors"
	"io"
	"testing"
	"time"
)

func TestWindowReleasesPartsInOffsetOrder(t *testing.T) {
	const part = 4
	w := newWindow(0, 8*part, 2)

	payload := [][]byte{
		[]byte("aaaa"), []byte("bbbb"), []byte("cccc"), []byte("dddd"),
		[]byte("eeee"), []byte("ffff"), []byte("gggg"), []byte("hhhh"),
	}

	// Write out of order, like gotd's parallel workers do.
	go func() {
		order := []int{3, 1, 0, 2, 7, 5, 4, 6}
		for _, i := range order {
			if _, err := w.WriteAt(payload[i], int64(i*part)); err != nil {
				return
			}
		}
		w.CloseWithError(nil)
	}()

	got, err := io.ReadAll(w)
	if err != nil {
		t.Fatalf("read: %v", err)
	}
	want := bytes.Join(payload, nil)
	if !bytes.Equal(got, want) {
		t.Fatalf("got %q, want %q", got, want)
	}
}

func TestWindowAppliesBackpressure(t *testing.T) {
	const part = 8
	w := newWindow(0, 4*part, 1)

	written := make(chan int, 4)
	go func() {
		for i := 0; i < 4; i++ {
			if _, err := w.WriteAt(bytes.Repeat([]byte{byte('a' + i)}, part), int64(i*part)); err != nil {
				return
			}
			written <- i
		}
		w.CloseWithError(nil)
	}()

	select {
	case <-written:
	case <-time.After(2 * time.Second):
		t.Fatal("first write should not block")
	}
	// The buffer holds one part, so the second write must wait for a read.
	select {
	case <-written:
		t.Fatal("writer should be blocked while the window is full")
	case <-time.After(100 * time.Millisecond):
	}

	buf := make([]byte, part)
	if _, err := io.ReadFull(w, buf); err != nil {
		t.Fatalf("read: %v", err)
	}
	select {
	case <-written:
	case <-time.After(2 * time.Second):
		t.Fatal("reader should unblock the writer")
	}
}

func TestWindowPropagatesProducerError(t *testing.T) {
	w := newWindow(0, 1024, 4)
	boom := errors.New("boom")
	w.CloseWithError(boom)

	_, err := w.Read(make([]byte, 16))
	if !errors.Is(err, boom) {
		t.Fatalf("got %v, want %v", err, boom)
	}
}

func TestWindowReaderSkipsLeadingBytes(t *testing.T) {
	const part = 4
	w := newWindow(0, 3*part, 4)
	for i := 0; i < 3; i++ {
		if _, err := w.WriteAt([]byte{byte('0' + i), byte('0' + i), byte('0' + i), byte('0' + i)}, int64(i*part)); err != nil {
			t.Fatal(err)
		}
	}
	w.CloseWithError(nil)

	r := &windowReader{w: w, skip: 5}
	got, err := io.ReadAll(r)
	if err != nil {
		t.Fatalf("read: %v", err)
	}
	if want := "1112222"; string(got) != want {
		t.Fatalf("got %q, want %q", got, want)
	}
}

func TestWindowStopsAtLimit(t *testing.T) {
	w := newWindow(0, 4, 4)
	if _, err := w.WriteAt([]byte("abcd"), 0); err != nil {
		t.Fatal(err)
	}
	// A part past the declared size is never emitted.
	if _, err := w.WriteAt([]byte("efgh"), 4); err != nil {
		t.Fatal(err)
	}
	got, err := io.ReadAll(w)
	if err != nil {
		t.Fatalf("read: %v", err)
	}
	if string(got) != "abcd" {
		t.Fatalf("got %q, want %q", got, "abcd")
	}
}
