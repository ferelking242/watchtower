package tg

import (
	"context"
	"fmt"
	"time"

	"github.com/gotd/td/tg"
)

// Dialog is one row of the chat list, with everything the home screen paints:
// the avatar, the unread badge, the pin, and a preview of the last message.
type Dialog struct {
	ID         int64  `json:"id"`
	AccessHash int64  `json:"accessHash,omitempty"`
	Title      string `json:"title"`
	Username   string `json:"username,omitempty"`
	// Kind is channel, group, chat, user, bot or self.
	Kind       string `json:"kind"`
	HasPhoto   bool   `json:"photo,omitempty"`
	Verified   bool   `json:"verified,omitempty"`
	Members    int    `json:"members,omitempty"`
	Unread     int    `json:"unread,omitempty"`
	Mentions   int    `json:"mentions,omitempty"`
	Pinned     bool   `json:"pinned,omitempty"`
	Muted      bool   `json:"muted,omitempty"`
	LastID     int    `json:"lastId,omitempty"`
	LastDate   int    `json:"lastDate,omitempty"`
	LastText   string `json:"lastText,omitempty"`
	LastSender string `json:"lastSender,omitempty"`
	LastKind   string `json:"lastKind,omitempty"`
	LastOut    bool   `json:"lastOut,omitempty"`
	HasMedia   bool   `json:"hasMedia,omitempty"`
}

// Message is one bubble of a chat.
type Message struct {
	ID       int    `json:"id"`
	Date     int    `json:"date"`
	Text     string `json:"text,omitempty"`
	Out      bool   `json:"out,omitempty"`
	Sender   string `json:"sender,omitempty"`
	SenderID int64  `json:"senderId,omitempty"`
	Service  string `json:"service,omitempty"`
	Views    int    `json:"views,omitempty"`
	Grouped  int64  `json:"grouped,omitempty"`
	Edited   bool   `json:"edited,omitempty"`
	Forward  string `json:"forward,omitempty"`
	ReplyTo  int    `json:"replyTo,omitempty"`
	Media    *Media `json:"media,omitempty"`
}

// avatarEntry caches a peer photo so the list does not re-download it on every
// scroll; the location is what the streamer needs, the bytes are what the app
// asks for.
type avatarEntry struct {
	loc     tg.InputFileLocationClass
	bytes   []byte
	fetched time.Time
}

func (m *Manager) avatarCache() map[int64]avatarEntry {
	if m.avatars == nil {
		m.avatars = make(map[int64]avatarEntry)
	}
	return m.avatars
}

// Dialogs lists the chats the account takes part in, most recent first, with
// the preview of the last message and the unread counters.
func (m *Manager) Dialogs(ctx context.Context, limit int) ([]Dialog, error) {
	api, err := m.api(ctx)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 300 {
		limit = 200
	}
	resp, err := api.MessagesGetDialogs(ctx, &tg.MessagesGetDialogsRequest{
		OffsetPeer: &tg.InputPeerEmpty{},
		Limit:      limit,
	})
	if err != nil {
		return nil, err
	}

	var (
		rows  []tg.DialogClass
		msgs  []tg.MessageClass
		chats []tg.ChatClass
		users []tg.UserClass
	)
	switch v := resp.(type) {
	case *tg.MessagesDialogs:
		rows, msgs, chats, users = v.Dialogs, v.Messages, v.Chats, v.Users
	case *tg.MessagesDialogsSlice:
		rows, msgs, chats, users = v.Dialogs, v.Messages, v.Chats, v.Users
	default:
		return []Dialog{}, nil
	}

	channels := make(map[int64]*tg.Channel, len(chats))
	groups := make(map[int64]*tg.Chat, len(chats))
	for _, raw := range chats {
		switch ch := raw.(type) {
		case *tg.Channel:
			channels[ch.ID] = ch
		case *tg.Chat:
			groups[ch.ID] = ch
		}
	}
	people := make(map[int64]*tg.User, len(users))
	for _, raw := range users {
		if u, ok := raw.(*tg.User); ok {
			people[u.ID] = u
		}
	}
	last := make(map[int]tg.MessageClass, len(msgs))
	for _, raw := range msgs {
		if id := messageID(raw); id != 0 {
			last[id] = raw
		}
	}

	out := make([]Dialog, 0, len(rows))
	for _, rawRow := range rows {
		row, ok := rawRow.(*tg.Dialog)
		if !ok {
			// DialogFolder: folders are not chats.
			continue
		}
		d := Dialog{
			Unread:   row.UnreadCount,
			Mentions: row.UnreadMentionsCount,
			Pinned:   row.Pinned,
			LastID:   row.TopMessage,
		}
		if until, ok := row.NotifySettings.GetMuteUntil(); ok && until > int(time.Now().Unix()) {
			d.Muted = true
		}

		switch p := row.Peer.(type) {
		case *tg.PeerChannel:
			ch, ok := channels[p.ChannelID]
			if !ok || ch.Left {
				continue
			}
			d.ID, d.AccessHash = ch.ID, ch.AccessHash
			d.Title, d.Username, d.Verified = ch.Title, ch.Username, ch.Verified
			d.Kind = "channel"
			if ch.Megagroup {
				d.Kind = "group"
			}
			if n, ok := ch.GetParticipantsCount(); ok {
				d.Members = n
			}
			if photo, ok := chatPhotoID(ch.Photo); ok {
				d.HasPhoto = true
				m.rememberAvatar(d.ID, &tg.InputPeerPhotoFileLocation{
					Peer:    &tg.InputPeerChannel{ChannelID: ch.ID, AccessHash: ch.AccessHash},
					PhotoID: photo,
				})
			}
		case *tg.PeerChat:
			gr, ok := groups[p.ChatID]
			if !ok || gr.Left {
				continue
			}
			d.ID, d.Title = -gr.ID, gr.Title
			d.Kind, d.Members = "chat", gr.ParticipantsCount
			if photo, ok := chatPhotoID(gr.Photo); ok {
				d.HasPhoto = true
				m.rememberAvatar(d.ID, &tg.InputPeerPhotoFileLocation{
					Peer:    &tg.InputPeerChat{ChatID: gr.ID},
					PhotoID: photo,
				})
			}
		case *tg.PeerUser:
			u, ok := people[p.UserID]
			if !ok || u.Deleted {
				continue
			}
			d.ID, d.AccessHash = u.ID, u.AccessHash
			d.Title, d.Username, d.Verified = personName(u), u.Username, u.Verified
			d.Kind = "user"
			if u.Bot {
				d.Kind = "bot"
			}
			if u.Self {
				d.Kind, d.Title = "self", "Saved Messages"
			}
			if photo, ok := userPhotoID(u.Photo); ok {
				d.HasPhoto = true
				m.rememberAvatar(d.ID, &tg.InputPeerPhotoFileLocation{
					Peer:    &tg.InputPeerUser{UserID: u.ID, AccessHash: u.AccessHash},
					PhotoID: photo,
				})
			}
		default:
			continue
		}

		if d.Username != "" {
			m.cacheMu.Lock()
			loc := m.avatarCache()[d.ID].loc
			m.cacheMu.Unlock()
			if loc != nil {
				m.rememberAvatar(avatarKey(PeerRef{Username: d.Username}), loc)
			}
		}

		if msg, ok := last[row.TopMessage]; ok {
			text, kind, date, out, sender := preview(msg, people, groups, channels)
			d.LastText, d.LastKind, d.LastDate = text, kind, date
			d.LastOut, d.LastSender = out, sender
			d.HasMedia = kind != "text" && kind != "service"
		}
		out = append(out, d)
	}
	return out, nil
}

// Messages reads one page of a chat, newest first. offsetID paginates: pass the
// oldest id already on screen to get what came before it.
func (m *Manager) Messages(ctx context.Context, ref PeerRef, limit, offsetID int) ([]Message, error) {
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

	people := make(map[int64]*tg.User)
	groups := make(map[int64]*tg.Chat)
	channels := make(map[int64]*tg.Channel)
	switch v := resp.(type) {
	case *tg.MessagesMessages:
		indexChats(v.Chats, v.Users, channels, groups, people)
	case *tg.MessagesChannelMessages:
		indexChats(v.Chats, v.Users, channels, groups, people)
	case *tg.MessagesMessagesSlice:
		indexChats(v.Chats, v.Users, channels, groups, people)
	}

	out := make([]Message, 0, limit)
	for _, raw := range messagesOf(resp) {
		switch msg := raw.(type) {
		case *tg.Message:
			item := Message{
				ID:     msg.ID,
				Date:   msg.Date,
				Text:   msg.Message,
				Out:    msg.Out,
				Views:  msg.Views,
				Edited: msg.EditDate != 0,
			}
			if msg.GroupedID != 0 {
				item.Grouped = msg.GroupedID
			}
			if msg.FromID != nil {
				item.SenderID = peerID(msg.FromID)
				item.Sender = peerTitle(msg.FromID, people, groups, channels)
			}
			if reply, ok := msg.ReplyTo.(*tg.MessageReplyHeader); ok {
				item.ReplyTo = reply.ReplyToMsgID
			}
			if name := forwardName(msg.FwdFrom); name != "" {
				item.Forward = name
			}
			if info, _, _, ok := extractMedia(msg); ok {
				item.Media = &info
			}
			out = append(out, item)
		case *tg.MessageService:
			out = append(out, Message{
				ID:       msg.ID,
				Date:     msg.Date,
				Service:  serviceText(msg.Action),
				SenderID: peerID(msg.FromID),
			})
		}
	}
	return out, nil
}

// Avatar returns the profile photo bytes of a peer, downloading it once and
// keeping it for the session. Missing photos are not an error: the app falls
// back to coloured initials.
func (m *Manager) Avatar(ctx context.Context, ref PeerRef) ([]byte, error) {
	key := avatarKey(ref)

	m.cacheMu.Lock()
	entry, ok := m.avatarCache()[key]
	m.cacheMu.Unlock()
	if ok && entry.bytes != nil && time.Since(entry.fetched) < 6*time.Hour {
		return entry.bytes, nil
	}

	select {
	case m.avatarLimiter() <- struct{}{}:
		defer func() { <-m.avatarLimiter() }()
	case <-ctx.Done():
		return nil, ctx.Err()
	}

	if !ok || entry.loc == nil {
		// The list has not been read yet: one dialogs call fills the cache.
		if _, err := m.Dialogs(ctx, 200); err != nil {
			return nil, err
		}
		m.cacheMu.Lock()
		entry, ok = m.avatarCache()[key]
		m.cacheMu.Unlock()
		if !ok || entry.loc == nil {
			return nil, errNoAvatar
		}
	}

	rc, err := m.Stream(ctx, StreamOptions{Location: entry.loc, Threads: 2})
	if err != nil {
		return nil, err
	}
	defer rc.Close()
	data, err := readAllLimited(rc, 4<<20)
	if err != nil {
		return nil, err
	}

	m.cacheMu.Lock()
	if m.avatars == nil {
		m.avatars = make(map[int64]avatarEntry)
	}
	m.avatars[key] = avatarEntry{loc: entry.loc, bytes: data, fetched: time.Now()}
	m.cacheMu.Unlock()
	return data, nil
}

// avatarKey is the cache key of a peer photo. Public chats are addressed by
// their @name in the URL, so the photo is stored under both keys.
func avatarKey(ref PeerRef) int64 {
	if ref.ID != 0 {
		return ref.ID
	}
	if ref.Username == "" {
		return 0
	}
	key := int64(len(ref.Username) + 1_000_000)
	for _, c := range ref.Username {
		key = key*31 + int64(c)
	}
	return key
}

func (m *Manager) rememberAvatar(id int64, loc tg.InputFileLocationClass) {
	m.cacheMu.Lock()
	defer m.cacheMu.Unlock()
	m.avatarCache()[id] = avatarEntry{loc: loc}
}

// ResetAvatars forgets the photo cache, used after a sign-out.
func (m *Manager) ResetAvatars() {
	m.cacheMu.Lock()
	m.avatars = nil
	m.cacheMu.Unlock()
}

var errNoAvatar = fmt.Errorf("telegram: no profile photo")

// avatarLimiter lazily creates the avatar semaphore so a zero-value Manager
// (tests) still works.
func (m *Manager) avatarLimiter() chan struct{} {
	m.cacheMu.Lock()
	defer m.cacheMu.Unlock()
	if m.avatarSem == nil {
		m.avatarSem = make(chan struct{}, 4)
	}
	return m.avatarSem
}
