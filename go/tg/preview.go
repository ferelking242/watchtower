package tg

import (
	"fmt"
	"io"
	"strings"

	"github.com/gotd/td/tg"
)

// messageID is the id carried by any message kind, used to match a dialog with
// the message it previews.
func messageID(m tg.MessageClass) int {
	switch v := m.(type) {
	case *tg.Message:
		return v.ID
	case *tg.MessageService:
		return v.ID
	}
	return 0
}

func chatPhotoID(photo tg.ChatPhotoClass) (int64, bool) {
	if p, ok := photo.(*tg.ChatPhoto); ok && p.PhotoID != 0 {
		return p.PhotoID, true
	}
	return 0, false
}

func userPhotoID(photo tg.UserProfilePhotoClass) (int64, bool) {
	if p, ok := photo.(*tg.UserProfilePhoto); ok && p.PhotoID != 0 {
		return p.PhotoID, true
	}
	return 0, false
}

func personName(u *tg.User) string {
	name := strings.TrimSpace(u.FirstName + " " + u.LastName)
	if name == "" {
		name = u.Username
	}
	if name == "" {
		name = fmt.Sprintf("User %d", u.ID)
	}
	return name
}

// indexChats fills the lookup tables of one history response.
func indexChats(
	chats []tg.ChatClass,
	users []tg.UserClass,
	channels map[int64]*tg.Channel,
	groups map[int64]*tg.Chat,
	people map[int64]*tg.User,
) {
	for _, raw := range chats {
		switch ch := raw.(type) {
		case *tg.Channel:
			channels[ch.ID] = ch
		case *tg.Chat:
			groups[ch.ID] = ch
		}
	}
	for _, raw := range users {
		if u, ok := raw.(*tg.User); ok {
			people[u.ID] = u
		}
	}
}

func peerID(peer tg.PeerClass) int64 {
	switch p := peer.(type) {
	case *tg.PeerUser:
		return p.UserID
	case *tg.PeerChat:
		return -p.ChatID
	case *tg.PeerChannel:
		return p.ChannelID
	}
	return 0
}

// peerTitle resolves the display name behind a from-id, so a group message can
// say who wrote it.
func peerTitle(
	peer tg.PeerClass,
	people map[int64]*tg.User,
	groups map[int64]*tg.Chat,
	channels map[int64]*tg.Channel,
) string {
	switch p := peer.(type) {
	case *tg.PeerUser:
		if u, ok := people[p.UserID]; ok {
			return personName(u)
		}
	case *tg.PeerChat:
		if c, ok := groups[p.ChatID]; ok {
			return c.Title
		}
	case *tg.PeerChannel:
		if c, ok := channels[p.ChannelID]; ok {
			return c.Title
		}
	}
	return ""
}

func forwardName(fwd tg.MessageFwdHeader) string {
	if fwd.FromName != "" {
		return fwd.FromName
	}
	if fwd.PostAuthor != "" {
		return fwd.PostAuthor
	}
	return ""
}

// serviceText turns a service action into the sentence Telegram shows in the
// middle of the chat.
func serviceText(action tg.MessageActionClass) string {
	switch a := action.(type) {
	case *tg.MessageActionChatCreate:
		return "Group created"
	case *tg.MessageActionChannelCreate:
		return "Channel created"
	case *tg.MessageActionChatEditTitle:
		return "Title changed to " + a.Title
	case *tg.MessageActionChatAddUser:
		if len(a.Users) == 1 {
			return "Member added"
		}
		return fmt.Sprintf("%d members added", len(a.Users))
	case *tg.MessageActionChatDeleteUser:
		return "Member left"
	case *tg.MessageActionChatJoinedByLink:
		return "Joined by invite link"
	case *tg.MessageActionPinMessage:
		return "Message pinned"
	case *tg.MessageActionChatEditPhoto:
		return "Photo changed"
	case *tg.MessageActionPhoneCall:
		if a.Video {
			return "Video call"
		}
		return "Phone call"
	case *tg.MessageActionGroupCall:
		return "Voice chat started"
	case *tg.MessageActionTopicCreate:
		return "Topic created"
	case *tg.MessageActionSetMessagesTTL:
		return "Auto-delete timer changed"
	case *tg.MessageActionEmpty:
		return ""
	}
	return "Service message"
}

// preview builds the one-line summary a chat row shows for its last message.
func preview(
	m tg.MessageClass,
	people map[int64]*tg.User,
	groups map[int64]*tg.Chat,
	channels map[int64]*tg.Channel,
) (text, kind string, date int, out bool, sender string) {
	switch msg := m.(type) {
	case *tg.Message:
		sender = peerTitle(msg.FromID, people, groups, channels)
		if msg.Post {
			sender = ""
		}
		date, out = msg.Date, msg.Out
		if body := oneLine(msg.Message); body != "" {
			return body, "text", date, out, sender
		}
		label, mediaKind := mediaLabel(msg.Media)
		return label, mediaKind, date, out, sender
	case *tg.MessageService:
		return serviceText(msg.Action), "service", msg.Date, false, ""
	}
	return "", "text", 0, false, ""
}

// mediaLabel names what a media-only message holds, the way the chat list does.
func mediaLabel(media tg.MessageMediaClass) (label, kind string) {
	switch m := media.(type) {
	case *tg.MessageMediaPhoto:
		return "Photo", "photo"
	case *tg.MessageMediaDocument:
		doc, ok := m.Document.AsNotEmpty()
		if !ok {
			return "File", "file"
		}
		kind := "file"
		label := "File"
		for _, attr := range doc.Attributes {
			switch a := attr.(type) {
			case *tg.DocumentAttributeVideo:
				if a.RoundMessage {
					return "Video message", "video"
				}
				return "Video", "video"
			case *tg.DocumentAttributeAudio:
				if a.Voice {
					return "Voice message", "voice"
				}
				return "Audio", "audio"
			case *tg.DocumentAttributeSticker:
				return "Sticker", "sticker"
			case *tg.DocumentAttributeAnimated:
				return "GIF", "gif"
			case *tg.DocumentAttributeFilename:
				label = a.FileName
			}
		}
		return label, kind
	case *tg.MessageMediaPoll:
		return "Poll", "poll"
	case *tg.MessageMediaGeo, *tg.MessageMediaGeoLive:
		return "Location", "location"
	case *tg.MessageMediaContact:
		return "Contact", "contact"
	case *tg.MessageMediaWebPage:
		return "Link", "link"
	case *tg.MessageMediaGame:
		return "Game", "game"
	}
	return "Media", "file"
}

func oneLine(text string) string {
	text = strings.ReplaceAll(text, "\r", "")
	text = strings.ReplaceAll(text, "\n", " ")
	text = strings.TrimSpace(text)
	if len(text) > 160 {
		text = text[:160] + "…"
	}
	return text
}

// readAllLimited reads a small file (a profile photo) with a hard ceiling so a
// misbehaving server cannot exhaust the app's memory.
func readAllLimited(r io.Reader, limit int64) ([]byte, error) {
	buf, err := io.ReadAll(io.LimitReader(r, limit+1))
	if err != nil {
		return nil, err
	}
	if int64(len(buf)) > limit {
		return nil, fmt.Errorf("telegram: file larger than %d bytes", limit)
	}
	return buf, nil
}
