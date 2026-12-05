package tg

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"sync"
	"time"

	"github.com/gotd/td/session"
	"github.com/gotd/td/telegram"
	"github.com/gotd/td/telegram/auth"
	"github.com/gotd/td/telegram/downloader"
	"github.com/gotd/td/tg"
)

// ErrNotConfigured is returned until an api_id/api_hash pair has been saved.
var ErrNotConfigured = errors.New("telegram: api_id/api_hash not configured")

// ErrNotAuthorized is returned when a call needs a logged-in account.
var ErrNotAuthorized = errors.New("telegram: not authorized")

// partSize must stay a multiple of 4 KiB and match the downloader default so a
// ranged request can be served from an aligned offset.
const partSize = 512 * 1024

// Status is what the settings screen polls.
type Status struct {
	Configured bool   `json:"configured"`
	Authorized bool   `json:"authorized"`
	Mode       string `json:"mode,omitempty"`
	Name       string `json:"name,omitempty"`
	Username   string `json:"username,omitempty"`
	UserID     int64  `json:"userId,omitempty"`
	Bot        bool   `json:"bot,omitempty"`
	Running    bool   `json:"running"`
	Error      string `json:"error,omitempty"`
}

// CodeRequest is returned by SendCode and must be echoed back with the code.
type CodeRequest struct {
	CodeHash string `json:"codeHash"`
	Delivery string `json:"delivery"`
	Length   int    `json:"length,omitempty"`
}

// ChannelInfo is one entry of the channel picker.
type ChannelInfo struct {
	ID         int64  `json:"id"`
	AccessHash int64  `json:"accessHash"`
	Title      string `json:"title"`
	Username   string `json:"username,omitempty"`
	Kind       string `json:"kind"`
}

// PeerRef addresses a chat without keeping an access hash in the URL.
type PeerRef struct {
	Username   string `json:"username,omitempty"`
	ID         int64  `json:"id,omitempty"`
	AccessHash int64  `json:"accessHash,omitempty"`
}

// StreamOptions describes one ranged read of a Telegram file.
type StreamOptions struct {
	Location tg.InputFileLocationClass
	Size     int64
	Offset   int64
	Threads  int
	Refresh  func(context.Context) (tg.InputFileLocationClass, error)
}

type cachedMedia struct {
	info    Media
	loc     tg.InputFileLocationClass
	thumb   tg.InputFileLocationClass
	expires time.Time
}

// Manager owns the single MTProto connection and serialises login state.
type Manager struct {
	dir string

	mu      sync.Mutex
	creds   credentials
	client  *telegram.Client
	cancel  context.CancelFunc
	ready   chan struct{}
	done    chan struct{}
	lastErr error

	downloader *downloader.Downloader

	cacheMu sync.Mutex
	cache   map[string]cachedMedia
	avatars map[int64]avatarEntry
	// avatarSem caps concurrent photo downloads: a chat list asks for every
	// avatar at once, and each miss is an MTProto RPC plus a file transfer.
	avatarSem chan struct{}
}

// NewManager loads the stored credentials. A broken credentials file is not
// fatal: the manager stays unconfigured and the UI can rewrite it.
func NewManager(dir string) *Manager {
	m := &Manager{
		dir:        dir,
		downloader: downloader.NewDownloader().WithAllowCDN(true),
		cache:      make(map[string]cachedMedia),
	}
	if creds, err := loadCredentials(dir); err == nil {
		m.creds = creds
	}
	return m
}

// Dir reports where sessions and credentials live, for diagnostics.
func (m *Manager) Dir() string { return m.dir }

// credsConfigured reports whether an api_id/api_hash pair is available.
func (m *Manager) credsConfigured() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.creds.APIID != 0 && m.creds.APIHash != ""
}

func (m *Manager) Configure(apiID int, apiHash string) error {
	if apiID <= 0 {
		return errors.New("telegram: api_id must be a positive integer")
	}
	if len(apiHash) < 16 {
		return errors.New("telegram: api_hash looks invalid")
	}
	m.mu.Lock()
	changed := m.creds.APIID != apiID || m.creds.APIHash != apiHash
	m.creds.APIID = apiID
	m.creds.APIHash = apiHash
	creds := m.creds
	m.mu.Unlock()
	if changed {
		// The running client was built with the previous application; keeping
		// it would sign in with credentials the user just replaced.
		m.restart()
	}
	return saveCredentials(m.dir, creds)
}

func (m *Manager) setMode(mode, phone string) {
	m.mu.Lock()
	m.creds.Mode = mode
	if phone != "" {
		m.creds.Phone = phone
	}
	creds := m.creds
	m.mu.Unlock()
	_ = saveCredentials(m.dir, creds)
}

// run owns the gotd client for its whole lifetime. Run reconnects on its own;
// this goroutine only reports the terminal error and clears the handle.
func (m *Manager) run(ctx context.Context, c *telegram.Client, ready, done chan struct{}) {
	defer close(done)
	var once sync.Once
	closeReady := func() { once.Do(func() { close(ready) }) }

	err := c.Run(ctx, func(ctx context.Context) error {
		logf("connect: ready")
		closeReady()
		<-ctx.Done()
		return ctx.Err()
	})
	closeReady()
	if err != nil && !errors.Is(err, context.Canceled) {
		logf("connect: stopped: %v", err)
	}

	m.mu.Lock()
	if err != nil && !errors.Is(err, context.Canceled) {
		m.lastErr = err
	}
	if m.client == c {
		m.client = nil
		m.cancel = nil
		m.ready = nil
		m.done = nil
	}
	m.mu.Unlock()
}

// ensure starts the client if needed and waits until it is connected.
func (m *Manager) ensure(ctx context.Context) (*telegram.Client, error) {
	m.mu.Lock()
	if m.creds.APIID == 0 || m.creds.APIHash == "" {
		m.mu.Unlock()
		return nil, ErrNotConfigured
	}
	if m.client == nil {
		c := telegram.NewClient(m.creds.APIID, m.creds.APIHash, telegram.Options{
			SessionStorage: &session.FileStorage{Path: sessionPath(m.dir)},
			AllowCDN:       true,
			// gotd defaults to 15 s, which a slow mobile link misses: the login
			// then dies with "migrate to dc: context deadline exceeded" while
			// the account itself is perfectly fine.
			MigrationTimeout: migrateTimeout,
		})
		runCtx, cancel := context.WithCancel(context.Background())
		ready := make(chan struct{})
		done := make(chan struct{})
		m.client, m.cancel, m.ready, m.done = c, cancel, ready, done
		m.lastErr = nil
		logf("connect: creating client api_id=%d", m.creds.APIID)
		go m.run(runCtx, c, ready, done)
	}
	c, ready := m.client, m.ready
	m.mu.Unlock()

	select {
	case <-ready:
	case <-ctx.Done():
		return nil, ctx.Err()
	}

	m.mu.Lock()
	dead, lastErr := m.client != c, m.lastErr
	m.mu.Unlock()
	if dead {
		if lastErr != nil {
			return nil, fmt.Errorf("telegram: connection failed: %w", lastErr)
		}
		return nil, errors.New("telegram: connection failed")
	}
	return c, nil
}

func (m *Manager) api(ctx context.Context) (*tg.Client, error) {
	c, err := m.ensure(ctx)
	if err != nil {
		return nil, err
	}
	return c.API(), nil
}

// Close drops the connection; the session file stays on disk.
func (m *Manager) Close() {
	m.mu.Lock()
	cancel := m.cancel
	m.mu.Unlock()
	if cancel != nil {
		cancel()
	}
}

// restart drops the connection and waits for its goroutine, so the next ensure
// builds a client from the session file instead of racing the old one.
func (m *Manager) restart() {
	m.mu.Lock()
	cancel, done := m.cancel, m.done
	m.client, m.cancel, m.ready, m.done = nil, nil, nil, nil
	m.mu.Unlock()
	if cancel != nil {
		cancel()
	}
	if done != nil {
		select {
		case <-done:
		case <-time.After(5 * time.Second):
		}
	}
}

// Status reports configuration and login state without blocking on the network
// longer than the caller allows.
func (m *Manager) Status(ctx context.Context) Status {
	m.mu.Lock()
	st := Status{
		Configured: m.creds.APIID != 0 && m.creds.APIHash != "",
		Mode:       m.creds.Mode,
		Running:    m.client != nil,
	}
	if m.lastErr != nil {
		st.Error = describeError(m.lastErr)
	}
	m.mu.Unlock()
	if !st.Configured {
		return st
	}

	c, err := m.ensure(ctx)
	if err != nil {
		st.Error = describeError(err)
		return st
	}
	s, err := c.Auth().Status(ctx)
	if err != nil {
		st.Error = describeError(err)
		return st
	}
	if s.Authorized && s.User != nil {
		st.Authorized = true
		st.UserID = s.User.ID
		st.Bot = s.User.Bot
		st.Username = s.User.Username
		st.Name = s.User.FirstName
		if s.User.LastName != "" {
			st.Name += " " + s.User.LastName
		}
	}
	return st
}

// LoginBot authorizes as a bot. A bot cannot read a user's chats; it only sees
// the channels it was added to.
func (m *Manager) LoginBot(ctx context.Context, token string) error {
	if token == "" {
		return errors.New("telegram: empty bot token")
	}
	logf("bot: signing in")
	_, err := callLogin(m, ctx, func(ctx context.Context, c *telegram.Client) (*tg.AuthAuthorization, error) {
		return c.Auth().Bot(ctx, token)
	})
	if err != nil {
		logf("bot: failed: %v", err)
		return err
	}
	logf("bot: signed in")
	m.setMode("bot", "")
	return nil
}

// SendCode starts a phone login and returns the hash the code must be sent with.
func (m *Manager) SendCode(ctx context.Context, phone string) (CodeRequest, error) {
	if phone == "" {
		return CodeRequest{}, errors.New("telegram: empty phone number")
	}
	sent, err := callLogin(m, ctx, func(ctx context.Context, c *telegram.Client) (tg.AuthSentCodeClass, error) {
		return c.Auth().SendCode(ctx, phone, auth.SendCodeOptions{})
	})
	if err != nil {
		return CodeRequest{}, err
	}

	out := CodeRequest{Delivery: "other"}
	switch v := sent.(type) {
	case *tg.AuthSentCode:
		out.CodeHash = v.PhoneCodeHash
		switch t := v.Type.(type) {
		case *tg.AuthSentCodeTypeApp:
			out.Delivery, out.Length = "app", t.Length
		case *tg.AuthSentCodeTypeSMS:
			out.Delivery, out.Length = "sms", t.Length
		case *tg.AuthSentCodeTypeCall:
			out.Delivery, out.Length = "call", t.Length
		case *tg.AuthSentCodeTypeFlashCall:
			out.Delivery = "flashcall"
		case *tg.AuthSentCodeTypeMissedCall:
			out.Delivery = "missedcall"
		case *tg.AuthSentCodeTypeEmailCode:
			out.Delivery = "email"
		case *tg.AuthSentCodeTypeFragmentSMS:
			out.Delivery = "fragment"
		case *tg.AuthSentCodeTypeFirebaseSMS:
			out.Delivery = "firebase"
		}
	case *tg.AuthSentCodeSuccess:
		// Already authorized: nothing else to do.
		m.setMode("user", phone)
		return CodeRequest{Delivery: "none"}, nil
	default:
		return CodeRequest{}, errors.New("telegram: unexpected sent-code response")
	}
	m.setMode("user", phone)
	return out, nil
}

// SignIn completes the phone login. passwordNeeded is true when the account has
// two-step verification enabled and SignInPassword must be called next.
func (m *Manager) SignIn(ctx context.Context, phone, code, codeHash string) (passwordNeeded bool, err error) {
	logf("signIn: phone=%s code=%d digits", phone, len(code))
	res, err := callLogin(m, ctx, func(ctx context.Context, c *telegram.Client) (bool, error) {
		if _, err := c.Auth().SignIn(ctx, phone, code, codeHash); err != nil {
			if isPasswordNeeded(err) {
				return true, nil
			}
			return false, err
		}
		return false, nil
	})
	if err != nil {
		logf("signIn: failed: %v", err)
		return false, err
	}
	if res {
		logf("signIn: two-step password required")
		return true, nil
	}
	logf("signIn: signed in")
	m.setMode("user", phone)
	return false, nil
}

// SignInPassword finishes a login protected by two-step verification.
func (m *Manager) SignInPassword(ctx context.Context, password string) error {
	logf("password: submitting %d characters", len(password))
	_, err := callLogin(m, ctx, func(ctx context.Context, c *telegram.Client) (*tg.AuthAuthorization, error) {
		return c.Auth().Password(ctx, password)
	})
	if err != nil {
		logf("password: failed: %v", err)
		return err
	}
	logf("password: accepted, session authorized")
	m.setMode("user", "")
	return nil
}

// Logout removes the local session and forgets the authorization server-side.
func (m *Manager) Logout(ctx context.Context) error {
	m.mu.Lock()
	c := m.client
	cancel := m.cancel
	m.mu.Unlock()

	var err error
	if c != nil {
		if _, e := c.API().AuthLogOut(ctx); e != nil {
			err = e
		}
	}
	if cancel != nil {
		cancel()
	}
	m.mu.Lock()
	m.creds.Mode = ""
	m.creds.Phone = ""
	creds := m.creds
	m.client, m.cancel, m.ready = nil, nil, nil
	m.mu.Unlock()

	_ = saveCredentials(m.dir, creds)
	_ = removeFile(sessionPath(m.dir))
	return err
}

// Channels lists the chats the account can browse.
func (m *Manager) Channels(ctx context.Context, limit int) ([]ChannelInfo, error) {
	api, err := m.api(ctx)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 500 {
		limit = 200
	}
	resp, err := api.MessagesGetDialogs(ctx, &tg.MessagesGetDialogsRequest{
		OffsetPeer: &tg.InputPeerEmpty{},
		Limit:      limit,
	})
	if err != nil {
		return nil, err
	}

	var chats []tg.ChatClass
	switch v := resp.(type) {
	case *tg.MessagesDialogs:
		chats = v.Chats
	case *tg.MessagesDialogsSlice:
		chats = v.Chats
	case *tg.MessagesDialogsNotModified:
		return nil, nil
	}

	out := make([]ChannelInfo, 0, len(chats))
	for _, raw := range chats {
		switch ch := raw.(type) {
		case *tg.Channel:
			if ch.Left {
				continue
			}
			kind := "channel"
			if ch.Megagroup {
				kind = "group"
			}
			out = append(out, ChannelInfo{
				ID:         ch.ID,
				AccessHash: ch.AccessHash,
				Title:      ch.Title,
				Username:   ch.Username,
				Kind:       kind,
			})
		case *tg.Chat:
			// Basic groups have no access hash: peer() recognises them by a
			// negative id, which is the convention Telegram itself uses.
			out = append(out, ChannelInfo{
				ID:    -ch.ID,
				Title: ch.Title,
				Kind:  "chat",
			})
		}
	}
	return out, nil
}

// peer turns a PeerRef into an input peer, resolving public usernames when the
// UI only knows the @name.
func (m *Manager) peer(ctx context.Context, ref PeerRef) (tg.InputPeerClass, error) {
	if ref.Username != "" {
		api, err := m.api(ctx)
		if err != nil {
			return nil, err
		}
		resolved, err := api.ContactsResolveUsername(ctx, &tg.ContactsResolveUsernameRequest{Username: ref.Username})
		if err != nil {
			return nil, err
		}
		switch p := resolved.Peer.(type) {
		case *tg.PeerChannel:
			for _, raw := range resolved.Chats {
				if ch, ok := raw.(*tg.Channel); ok && ch.ID == p.ChannelID {
					return &tg.InputPeerChannel{ChannelID: ch.ID, AccessHash: ch.AccessHash}, nil
				}
			}
			return nil, fmt.Errorf("telegram: channel %q has no access hash", ref.Username)
		case *tg.PeerUser:
			for _, raw := range resolved.Users {
				if u, ok := raw.(*tg.User); ok && u.ID == p.UserID {
					return &tg.InputPeerUser{UserID: u.ID, AccessHash: u.AccessHash}, nil
				}
			}
			return nil, fmt.Errorf("telegram: user %q has no access hash", ref.Username)
		case *tg.PeerChat:
			return &tg.InputPeerChat{ChatID: p.ChatID}, nil
		}
		return nil, fmt.Errorf("telegram: unsupported peer for %q", ref.Username)
	}

	if ref.ID == 0 {
		return nil, errors.New("telegram: empty peer")
	}
	if ref.AccessHash != 0 {
		return &tg.InputPeerChannel{ChannelID: ref.ID, AccessHash: ref.AccessHash}, nil
	}
	if ref.ID < 0 {
		return &tg.InputPeerChat{ChatID: -ref.ID}, nil
	}
	return nil, errors.New("telegram: missing access hash for this peer")
}

// Files lists the playable posts of a peer, newest first.
func (m *Manager) Files(ctx context.Context, ref PeerRef, limit, offsetID int) ([]Media, error) {
	api, err := m.api(ctx)
	if err != nil {
		return nil, err
	}
	peer, err := m.peer(ctx, ref)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 100 {
		limit = 50
	}
	resp, err := api.MessagesGetHistory(ctx, &tg.MessagesGetHistoryRequest{
		Peer:     peer,
		OffsetID: offsetID,
		Limit:    limit,
	})
	if err != nil {
		return nil, err
	}

	out := make([]Media, 0, limit)
	for _, raw := range messagesOf(resp) {
		msg, ok := raw.(*tg.Message)
		if !ok || !isMediaMessage(msg) {
			continue
		}
		info, _, _, ok := extractMedia(msg)
		if !ok {
			continue
		}
		out = append(out, info)
	}
	return out, nil
}

func messagesOf(resp tg.MessagesMessagesClass) []tg.MessageClass {
	switch v := resp.(type) {
	case *tg.MessagesMessages:
		return v.Messages
	case *tg.MessagesMessagesSlice:
		return v.Messages
	case *tg.MessagesChannelMessages:
		return v.Messages
	}
	return nil
}

// messagesInPeer fetches specific messages, using the channel-scoped call for
// channels so private ones resolve without a global lookup.
func (m *Manager) messagesInPeer(ctx context.Context, peer tg.InputPeerClass, ids []int) ([]tg.MessageClass, error) {
	api, err := m.api(ctx)
	if err != nil {
		return nil, err
	}

	input := make([]tg.InputMessageClass, 0, len(ids))
	for _, id := range ids {
		input = append(input, &tg.InputMessageID{ID: id})
	}

	if ch, ok := peer.(*tg.InputPeerChannel); ok {
		resp, err := api.ChannelsGetMessages(ctx, &tg.ChannelsGetMessagesRequest{
			Channel: &tg.InputChannel{ChannelID: ch.ChannelID, AccessHash: ch.AccessHash},
			ID:      input,
		})
		if err != nil {
			return nil, err
		}
		return messagesOf(resp), nil
	}

	resp, err := api.MessagesGetMessages(ctx, input)
	if err != nil {
		return nil, err
	}
	return messagesOf(resp), nil
}

// Open resolves one message into its streamable description. The result is
// cached because a player issues a new HTTP request for every seek.
func (m *Manager) Open(ctx context.Context, ref PeerRef, messageID int) (Media, tg.InputFileLocationClass, tg.InputFileLocationClass, error) {
	key := fmt.Sprintf("%s|%d|%d|%d", ref.Username, ref.ID, ref.AccessHash, messageID)
	if cached, ok := m.cached(key); ok {
		return cached.info, cached.loc, cached.thumb, nil
	}

	peer, err := m.peer(ctx, ref)
	if err != nil {
		return Media{}, nil, nil, err
	}
	msgs, err := m.messagesInPeer(ctx, peer, []int{messageID})
	if err != nil {
		return Media{}, nil, nil, err
	}
	for _, raw := range msgs {
		msg, ok := raw.(*tg.Message)
		if !ok || msg.ID != messageID {
			continue
		}
		info, loc, thumb, ok := extractMedia(msg)
		if !ok {
			return Media{}, nil, nil, errors.New("telegram: message has no downloadable media")
		}
		m.remember(key, cachedMedia{info: info, loc: loc, thumb: thumb, expires: time.Now().Add(10 * time.Minute)})
		return info, loc, thumb, nil
	}
	return Media{}, nil, nil, fmt.Errorf("telegram: message %d not found", messageID)
}

func (m *Manager) cached(key string) (cachedMedia, bool) {
	m.cacheMu.Lock()
	defer m.cacheMu.Unlock()
	entry, ok := m.cache[key]
	if !ok || time.Now().After(entry.expires) {
		delete(m.cache, key)
		return cachedMedia{}, false
	}
	return entry, true
}

func (m *Manager) remember(key string, entry cachedMedia) {
	m.cacheMu.Lock()
	defer m.cacheMu.Unlock()
	if len(m.cache) > 256 {
		for k := range m.cache {
			delete(m.cache, k)
			if len(m.cache) <= 128 {
				break
			}
		}
	}
	m.cache[key] = entry
}

// Invalidate drops a cached location, used after a FILE_REFERENCE error.
func (m *Manager) Invalidate(ref PeerRef, messageID int) {
	key := fmt.Sprintf("%s|%d|%d|%d", ref.Username, ref.ID, ref.AccessHash, messageID)
	m.cacheMu.Lock()
	delete(m.cache, key)
	m.cacheMu.Unlock()
}

// Stream returns a reader positioned at opts.Offset. Parts are fetched in
// parallel by gotd and released in order through a bounded window, so playback
// starts immediately and memory stays flat.
func (m *Manager) Stream(ctx context.Context, opts StreamOptions) (io.ReadCloser, error) {
	api, err := m.api(ctx)
	if err != nil {
		return nil, err
	}
	if opts.Location == nil {
		return nil, errors.New("telegram: nil file location")
	}

	threads := opts.Threads
	if threads <= 0 {
		threads = 4
	}
	offset := opts.Offset
	if offset < 0 {
		offset = 0
	}
	aligned := offset - offset%partSize

	win := newWindow(aligned, opts.Size, 8)
	runCtx, cancel := context.WithCancel(ctx)

	builder := m.downloader.Download(api, opts.Location).
		WithThreads(threads).
		WithOffset(aligned).
		WithSize(opts.Size)
	if opts.Refresh != nil {
		builder = builder.WithRefresh(opts.Refresh)
	}

	go func() {
		_, err := builder.Parallel(runCtx, win)
		win.CloseWithError(err)
	}()

	return &cancelReader{Reader: &windowReader{w: win, skip: offset - aligned}, cancel: cancel}, nil
}

func removeFile(path string) error {
	err := os.Remove(path)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	return nil
}
