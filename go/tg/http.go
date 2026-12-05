package tg

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime"
	"net"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/gotd/td/tg"
)

// requestTimeout bounds every control call. Streaming is exempt: a film can
// legitimately last hours.
const requestTimeout = 45 * time.Second

// loginTimeout covers a data-center switch plus the code round trip. The first
// login of an account can be redirected to another DC, and cutting that short
// is exactly what made "send code" fail on slow links.
const loginTimeout = 3 * time.Minute

// Register wires the Telegram API under /tg/ on the local server.
func Register(mux *http.ServeMux, m *Manager) {
	h := &handler{m: m}
	mux.HandleFunc("/tg/status", h.guard(h.status))
	mux.HandleFunc("/tg/config", h.guard(h.config))
	mux.HandleFunc("/tg/login/bot", h.guard(h.loginBot))
	mux.HandleFunc("/tg/login/phone", h.guard(h.loginPhone))
	mux.HandleFunc("/tg/login/code", h.guard(h.loginCode))
	mux.HandleFunc("/tg/login/password", h.guard(h.loginPassword))
	mux.HandleFunc("/tg/logout", h.guard(h.logout))
	mux.HandleFunc("/tg/channels", h.guard(h.channels))
	mux.HandleFunc("/tg/dialogs", h.guard(h.dialogs))
	mux.HandleFunc("/tg/messages", h.guard(h.messages))
	mux.HandleFunc("/tg/avatar", h.guard(h.avatar))
	mux.HandleFunc("/tg/files", h.guard(h.files))
	mux.HandleFunc("/tg/thumb", h.guard(h.thumb))
	mux.HandleFunc("/tg/stream", h.guard(h.stream))
	// "/tg/stream/<file name>" exists so the player shows a readable title and
	// mpv sees the real extension instead of an opaque endpoint.
	mux.HandleFunc("/tg/stream/", h.guard(h.stream))
	mux.HandleFunc("/tg/logs", h.guard(h.logs))
}

type handler struct {
	m *Manager
}

// guard keeps the account session reachable only from the device itself. The
// Go server is meant to listen on 127.0.0.1, but a misconfiguration must not
// expose a logged-in Telegram account to the LAN.
func (h *handler) guard(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if !isLoopback(r.RemoteAddr) {
			logf("%s %s: refused, not loopback (%s)", r.Method, r.URL.Path, r.RemoteAddr)
			writeError(w, http.StatusForbidden, "telegram endpoints are loopback-only")
			return
		}
		start := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next(recorder, r)
		logf("%s %s -> %d in %s", r.Method, r.URL.RequestURI(), recorder.status,
			time.Since(start).Round(time.Millisecond))
	}
}

// statusRecorder remembers the status code so guard can log it; the handlers
// write straight to the wrapped ResponseWriter.
type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.status = code
	r.ResponseWriter.WriteHeader(code)
}

// logs returns the bridge's own trace. On Android nothing reaches logcat, so
// this is how a failed login on a TV is diagnosed.
func (h *handler) logs(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{"lines": logLines()})
}

func isLoopback(addr string) bool {
	host, _, err := net.SplitHostPort(addr)
	if err != nil {
		host = addr
	}
	if host == "" {
		return false
	}
	ip := net.ParseIP(strings.Trim(host, "[]"))
	return ip != nil && ip.IsLoopback()
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]any{"error": msg})
}

func (h *handler) ctx(r *http.Request) (context.Context, context.CancelFunc) {
	return context.WithTimeout(r.Context(), requestTimeout)
}

func (h *handler) loginCtx(r *http.Request) (context.Context, context.CancelFunc) {
	return context.WithTimeout(r.Context(), loginTimeout)
}

func decode(r *http.Request, v any) error {
	defer r.Body.Close()
	dec := json.NewDecoder(io.LimitReader(r.Body, 1<<16))
	return dec.Decode(v)
}

func (h *handler) status(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	writeJSON(w, http.StatusOK, h.m.Status(ctx))
}

func (h *handler) config(w http.ResponseWriter, r *http.Request) {
	var body struct {
		APIID   int    `json:"apiId"`
		APIHash string `json:"apiHash"`
	}
	if err := decode(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	if err := h.m.Configure(body.APIID, body.APIHash); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (h *handler) loginBot(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Token string `json:"token"`
	}
	if err := decode(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx, cancel := h.loginCtx(r)
	defer cancel()
	if err := h.m.LoginBot(ctx, strings.TrimSpace(body.Token)); err != nil {
		writeError(w, http.StatusBadRequest, describeError(err))
		return
	}
	writeJSON(w, http.StatusOK, h.m.Status(ctx))
}

func (h *handler) loginPhone(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Phone string `json:"phone"`
	}
	if err := decode(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx, cancel := h.loginCtx(r)
	defer cancel()
	req, err := h.m.SendCode(ctx, strings.TrimSpace(body.Phone))
	if err != nil {
		writeError(w, http.StatusBadRequest, describeError(err))
		return
	}
	writeJSON(w, http.StatusOK, req)
}

func (h *handler) loginCode(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Phone    string `json:"phone"`
		Code     string `json:"code"`
		CodeHash string `json:"codeHash"`
	}
	if err := decode(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx, cancel := h.loginCtx(r)
	defer cancel()
	needPassword, err := h.m.SignIn(ctx, body.Phone, strings.TrimSpace(body.Code), body.CodeHash)
	if err != nil {
		writeError(w, http.StatusBadRequest, describeError(err))
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true, "passwordNeeded": needPassword})
}

func (h *handler) loginPassword(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Password string `json:"password"`
	}
	if err := decode(r, &body); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	ctx, cancel := h.loginCtx(r)
	defer cancel()
	if err := h.m.SignInPassword(ctx, body.Password); err != nil {
		writeError(w, http.StatusBadRequest, describeError(err))
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (h *handler) logout(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.loginCtx(r)
	defer cancel()
	if err := h.m.Logout(ctx); err != nil {
		// The local session is already dropped, so this is not fatal.
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "warning": err.Error()})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
}

func (h *handler) channels(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	list, err := h.m.Channels(ctx, limit)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	if list == nil {
		list = []ChannelInfo{}
	}
	writeJSON(w, http.StatusOK, list)
}

func (h *handler) dialogs(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	list, err := h.m.Dialogs(ctx, limit)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	if list == nil {
		list = []Dialog{}
	}
	writeJSON(w, http.StatusOK, list)
}

func (h *handler) messages(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	offset, _ := strconv.Atoi(r.URL.Query().Get("offset"))
	list, err := h.m.Messages(ctx, peerFromQuery(r), limit, offset)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	if list == nil {
		list = []Message{}
	}
	writeJSON(w, http.StatusOK, list)
}

func (h *handler) avatar(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	data, err := h.m.Avatar(ctx, peerFromQuery(r))
	if err != nil {
		if errors.Is(err, errNoAvatar) {
			writeError(w, http.StatusNotFound, "no profile photo")
			return
		}
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	w.Header().Set("Content-Type", "image/jpeg")
	w.Header().Set("Cache-Control", "public, max-age=21600")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(data)
}

func peerFromQuery(r *http.Request) PeerRef {
	q := r.URL.Query()
	ref := PeerRef{Username: strings.TrimPrefix(q.Get("username"), "@")}
	ref.ID, _ = strconv.ParseInt(q.Get("id"), 10, 64)
	ref.AccessHash, _ = strconv.ParseInt(q.Get("accessHash"), 10, 64)
	return ref
}

func (h *handler) files(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()
	limit, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	offset, _ := strconv.Atoi(r.URL.Query().Get("offset"))
	list, err := h.m.Files(ctx, peerFromQuery(r), limit, offset)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	if list == nil {
		list = []Media{}
	}
	writeJSON(w, http.StatusOK, list)
}

func (h *handler) thumb(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := h.ctx(r)
	defer cancel()

	ref := peerFromQuery(r)
	msgID, _ := strconv.Atoi(r.URL.Query().Get("msg"))
	if msgID == 0 {
		writeError(w, http.StatusBadRequest, "missing msg")
		return
	}
	_, _, thumbLoc, err := h.m.Open(ctx, ref, msgID)
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	if thumbLoc == nil {
		writeError(w, http.StatusNotFound, "no thumbnail")
		return
	}

	rc, err := h.m.Stream(ctx, StreamOptions{Location: thumbLoc, Threads: 2})
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	defer rc.Close()

	w.Header().Set("Content-Type", "image/jpeg")
	w.Header().Set("Cache-Control", "public, max-age=86400")
	w.WriteHeader(http.StatusOK)
	_, _ = io.Copy(newFlushWriter(w), rc)
}

func (h *handler) stream(w http.ResponseWriter, r *http.Request) {
	ref := peerFromQuery(r)
	msgID, _ := strconv.Atoi(r.URL.Query().Get("msg"))
	if msgID == 0 {
		writeError(w, http.StatusBadRequest, "missing msg")
		return
	}

	ctx, cancel := h.ctx(r)
	info, loc, _, err := h.m.Open(ctx, ref, msgID)
	cancel()
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}

	name := sanitizeName(r.URL.Query().Get("name"))
	if name == "" {
		// r.URL.Path is already percent-decoded by net/http.
		if suffix := strings.TrimPrefix(r.URL.Path, "/tg/stream/"); suffix != r.URL.Path {
			name = sanitizeName(suffix)
		}
	}
	if name == "" {
		name = info.Name
	}
	contentType := info.Mime
	if contentType == "" {
		contentType = mime.TypeByExtension(filepath.Ext(name))
	}
	if contentType == "" {
		contentType = "application/octet-stream"
	}

	rng, partial, err := parseRange(r.Header.Get("Range"), info.Size)
	if err != nil {
		w.Header().Set("Content-Range", fmt.Sprintf("bytes */%d", info.Size))
		writeError(w, http.StatusRequestedRangeNotSatisfiable, err.Error())
		return
	}

	w.Header().Set("Accept-Ranges", "bytes")
	w.Header().Set("Content-Type", contentType)
	w.Header().Set("Content-Disposition", fmt.Sprintf("inline; filename=%q", name))
	w.Header().Set("Cache-Control", "no-store")

	status := http.StatusOK
	if partial {
		status = http.StatusPartialContent
		w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", rng.start, rng.start+rng.length-1, info.Size))
	}
	if info.Size > 0 {
		w.Header().Set("Content-Length", strconv.FormatInt(rng.length, 10))
	}

	// A 30 s server-wide write timeout would cut every film; this endpoint
	// streams for as long as the client keeps reading.
	_ = http.NewResponseController(w).SetWriteDeadline(time.Time{})

	refresh := func(ctx context.Context) (tg.InputFileLocationClass, error) {
		h.m.Invalidate(ref, msgID)
		_, fresh, _, err := h.m.Open(ctx, ref, msgID)
		return fresh, err
	}

	rc, err := h.m.Stream(r.Context(), StreamOptions{
		Location: loc,
		Size:     info.Size,
		Offset:   rng.start,
		Threads:  4,
		Refresh:  refresh,
	})
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	defer rc.Close()

	w.WriteHeader(status)
	// A zero length means the size is unknown (a document whose metadata
	// carries none), so stream to EOF instead of sending nothing.
	var src io.Reader = rc
	if rng.length > 0 {
		src = io.LimitReader(rc, rng.length)
	}
	_, _ = io.CopyBuffer(newFlushWriter(w), src, make([]byte, 128*1024))
}

// byteRange is a resolved HTTP range.
type byteRange struct {
	start  int64
	length int64
}

// parseRange understands the single-range forms a player sends: "bytes=a-b",
// "bytes=a-" and "bytes=-n". Multi-range requests fall back to the whole file.
func parseRange(header string, size int64) (byteRange, bool, error) {
	whole := byteRange{start: 0, length: size}
	if size < 0 {
		size = 0
	}
	if header == "" || !strings.HasPrefix(header, "bytes=") {
		return whole, false, nil
	}
	spec := strings.TrimPrefix(header, "bytes=")
	if strings.Contains(spec, ",") {
		return whole, false, nil
	}
	parts := strings.SplitN(spec, "-", 2)
	if len(parts) != 2 {
		return byteRange{}, false, errors.New("malformed range")
	}

	startText, endText := strings.TrimSpace(parts[0]), strings.TrimSpace(parts[1])
	if startText == "" {
		// Suffix range: the last n bytes.
		n, err := strconv.ParseInt(endText, 10, 64)
		if err != nil || n <= 0 {
			return byteRange{}, false, errors.New("malformed suffix range")
		}
		if size == 0 {
			return byteRange{start: 0, length: 0}, true, nil
		}
		if n > size {
			n = size
		}
		return byteRange{start: size - n, length: n}, true, nil
	}

	start, err := strconv.ParseInt(startText, 10, 64)
	if err != nil || start < 0 {
		return byteRange{}, false, errors.New("malformed range start")
	}
	if size > 0 && start >= size {
		return byteRange{}, false, fmt.Errorf("range starts beyond end of file (%d)", size)
	}

	if endText == "" {
		if size == 0 {
			return byteRange{start: start, length: 0}, true, nil
		}
		return byteRange{start: start, length: size - start}, true, nil
	}

	end, err := strconv.ParseInt(endText, 10, 64)
	if err != nil || end < start {
		return byteRange{}, false, errors.New("malformed range end")
	}
	if size > 0 && end >= size {
		end = size - 1
	}
	return byteRange{start: start, length: end - start + 1}, true, nil
}

// flushWriter pushes every chunk to the socket so the player starts decoding
// without waiting for a full buffer.
type flushWriter struct {
	w  io.Writer
	rc *http.ResponseController
}

func newFlushWriter(w http.ResponseWriter) *flushWriter {
	return &flushWriter{w: w, rc: http.NewResponseController(w)}
}

func (f *flushWriter) Write(p []byte) (int, error) {
	n, err := f.w.Write(p)
	if err == nil {
		_ = f.rc.Flush()
	}
	return n, err
}
