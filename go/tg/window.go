package tg

import (
	"errors"
	"io"
	"math"
	"sync"
)

// errWindowClosed is reported by Read once the producer failed and no buffered
// part is left to serve.
var errWindowClosed = errors.New("tg: download window closed")

// window is the bridge between gotd's parallel downloader and a sequential
// HTTP response.
//
// The downloader calls WriteAt concurrently, at 512 KiB-aligned offsets and in
// no particular order. The HTTP handler reads sequentially. window buffers a
// bounded number of parts, releases them in offset order, and blocks the
// writer once the buffer is full so a slow client cannot make memory grow.
type window struct {
	mu     sync.Mutex
	cond   *sync.Cond
	parts  map[int64][]byte
	next   int64
	cursor int
	limit  int64
	max    int
	err    error
	done   bool
}

func newWindow(start, limit int64, maxParts int) *window {
	if limit <= 0 {
		limit = math.MaxInt64
	}
	if maxParts <= 0 {
		maxParts = 8
	}
	w := &window{
		parts: make(map[int64][]byte),
		next:  start,
		limit: limit,
		max:   maxParts,
	}
	w.cond = sync.NewCond(&w.mu)
	return w
}

// WriteAt implements io.WriterAt.
func (w *window) WriteAt(p []byte, off int64) (int, error) {
	if len(p) == 0 {
		return 0, nil
	}

	w.mu.Lock()
	defer w.mu.Unlock()

	// Block only while the window is full and this part is not the one the
	// consumer is waiting for. Admitting the next needed part unconditionally
	// is what makes the ring deadlock-free: a reader that never gets `next`
	// could never free a slot, so `next` must always be accepted.
	for len(w.parts) >= w.max && !w.done && off != w.next {
		w.cond.Wait()
	}
	if w.done {
		return 0, io.ErrClosedPipe
	}
	// A part the consumer already emitted is not needed any more.
	if off < w.next {
		return len(p), nil
	}

	buf := make([]byte, len(p))
	copy(buf, p)
	w.parts[off] = buf
	w.cond.Broadcast()
	return len(p), nil
}

// Read implements io.Reader, emitting parts in offset order.
func (w *window) Read(p []byte) (int, error) {
	w.mu.Lock()
	defer w.mu.Unlock()

	for {
		if w.next >= w.limit {
			return 0, io.EOF
		}
		if part, ok := w.parts[w.next]; ok {
			n := copy(p, part[w.cursor:])
			w.cursor += n
			if w.cursor == len(part) {
				delete(w.parts, w.next)
				w.next += int64(len(part))
				w.cursor = 0
			}
			w.cond.Broadcast()
			return n, nil
		}
		if w.done {
			if w.err != nil {
				return 0, w.err
			}
			return 0, io.EOF
		}
		w.cond.Wait()
	}
}

// CloseWithError marks the producer as finished. A nil err means a clean end of
// stream; Read then returns io.EOF once the buffer drains.
func (w *window) CloseWithError(err error) {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.done {
		return
	}
	w.done = true
	w.err = err
	w.cond.Broadcast()
}

// buffered reports how many parts are waiting, for tests and diagnostics.
func (w *window) buffered() int {
	w.mu.Lock()
	defer w.mu.Unlock()
	return len(w.parts)
}

// windowReader drops the leading bytes produced before the requested offset,
// so callers get a reader positioned exactly where the HTTP range starts.
type windowReader struct {
	w    *window
	skip int64
}

func (r *windowReader) Read(p []byte) (int, error) {
	for r.skip > 0 && len(p) > 0 {
		n, err := r.w.Read(p[:minInt64(int64(len(p)), r.skip)])
		r.skip -= int64(n)
		if err != nil {
			return 0, err
		}
	}
	return r.w.Read(p)
}

func minInt64(a, b int64) int64 {
	if a < b {
		return a
	}
	return b
}

type cancelReader struct {
	io.Reader
	cancel func()
	once   sync.Once
}

func (r *cancelReader) Close() error {
	r.once.Do(r.cancel)
	return nil
}
