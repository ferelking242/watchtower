package tg

import (
	"strings"
	"testing"

	"github.com/gotd/td/tg"
)

func TestOneLine(t *testing.T) {
	if got := oneLine("  hello\nworld  "); got != "hello world" {
		t.Fatalf("oneLine = %q", got)
	}
	long := strings.Repeat("a", 200)
	got := oneLine(long)
	if len([]rune(got)) != 161 || !strings.HasSuffix(got, "…") {
		t.Fatalf("long line not truncated: %d runes", len([]rune(got)))
	}
}

func TestMediaLabel(t *testing.T) {
	doc := func(attrs ...tg.DocumentAttributeClass) *tg.MessageMediaDocument {
		return &tg.MessageMediaDocument{
			Document: &tg.Document{ID: 1, Attributes: attrs},
		}
	}
	cases := []struct {
		name  string
		media tg.MessageMediaClass
		kind  string
	}{
		{"photo", &tg.MessageMediaPhoto{}, "photo"},
		{"video", doc(&tg.DocumentAttributeVideo{}), "video"},
		{"round video", doc(&tg.DocumentAttributeVideo{RoundMessage: true}), "video"},
		{"audio", doc(&tg.DocumentAttributeAudio{}), "audio"},
		{"voice", doc(&tg.DocumentAttributeAudio{Voice: true}), "voice"},
		{"sticker", doc(&tg.DocumentAttributeSticker{}), "sticker"},
		{"gif", doc(&tg.DocumentAttributeAnimated{}), "gif"},
		{"file", doc(&tg.DocumentAttributeFilename{FileName: "notes.pdf"}), "file"},
		{"poll", &tg.MessageMediaPoll{}, "poll"},
	}
	for _, c := range cases {
		if _, kind := mediaLabel(c.media); kind != c.kind {
			t.Errorf("%s: kind = %q, want %q", c.name, kind, c.kind)
		}
	}
	if label, _ := mediaLabel(doc(&tg.DocumentAttributeFilename{FileName: "notes.pdf"})); label != "notes.pdf" {
		t.Errorf("file label = %q", label)
	}
}

func TestPreview(t *testing.T) {
	people := map[int64]*tg.User{7: {ID: 7, FirstName: "Ada"}}

	text := &tg.Message{ID: 1, Date: 1700000000, Message: "hi\nthere", FromID: &tg.PeerUser{UserID: 7}}
	body, kind, date, out, sender := preview(text, people, nil, nil)
	if body != "hi there" || kind != "text" || date != 1700000000 || out || sender != "Ada" {
		t.Fatalf("text preview = %q %q %d %v %q", body, kind, date, out, sender)
	}

	photo := &tg.Message{ID: 2, Date: 1700000001, Media: &tg.MessageMediaPhoto{}, Out: true}
	body, kind, _, out, _ = preview(photo, people, nil, nil)
	if body != "Photo" || kind != "photo" || !out {
		t.Fatalf("photo preview = %q %q out=%v", body, kind, out)
	}

	service := &tg.MessageService{ID: 3, Date: 1700000002, Action: &tg.MessageActionPinMessage{}}
	body, kind, _, _, _ = preview(service, people, nil, nil)
	if body != "Message pinned" || kind != "service" {
		t.Fatalf("service preview = %q %q", body, kind)
	}
}

func TestServiceText(t *testing.T) {
	cases := map[string]tg.MessageActionClass{
		"Group created":             &tg.MessageActionChatCreate{},
		"Channel created":           &tg.MessageActionChannelCreate{},
		"Title changed to New":      &tg.MessageActionChatEditTitle{Title: "New"},
		"Message pinned":            &tg.MessageActionPinMessage{},
		"Video call":                &tg.MessageActionPhoneCall{Video: true},
		"Joined by invite link":     &tg.MessageActionChatJoinedByLink{},
		"Auto-delete timer changed": &tg.MessageActionSetMessagesTTL{},
		"Topic created":             &tg.MessageActionTopicCreate{},
		"Voice chat started":        &tg.MessageActionGroupCall{},
		"Photo changed":             &tg.MessageActionChatEditPhoto{},
		"Member left":               &tg.MessageActionChatDeleteUser{},
		"":                          &tg.MessageActionEmpty{},
	}
	for want, action := range cases {
		if got := serviceText(action); got != want {
			t.Errorf("serviceText(%T) = %q, want %q", action, got, want)
		}
	}
}

func TestPeerID(t *testing.T) {
	if got := peerID(&tg.PeerUser{UserID: 5}); got != 5 {
		t.Errorf("user peer id = %d", got)
	}
	if got := peerID(&tg.PeerChat{ChatID: 5}); got != -5 {
		t.Errorf("chat peer id = %d, want -5", got)
	}
	if got := peerID(&tg.PeerChannel{ChannelID: 9}); got != 9 {
		t.Errorf("channel peer id = %d", got)
	}
}

func TestPersonName(t *testing.T) {
	if got := personName(&tg.User{FirstName: "Ada", LastName: "Lovelace"}); got != "Ada Lovelace" {
		t.Errorf("name = %q", got)
	}
	if got := personName(&tg.User{Username: "ada"}); got != "ada" {
		t.Errorf("username fallback = %q", got)
	}
	if got := personName(&tg.User{ID: 42}); got != "User 42" {
		t.Errorf("id fallback = %q", got)
	}
}

func TestForwardName(t *testing.T) {
	if got := forwardName(tg.MessageFwdHeader{FromName: "Chan"}); got != "Chan" {
		t.Errorf("from name = %q", got)
	}
	if got := forwardName(tg.MessageFwdHeader{PostAuthor: "Ada"}); got != "Ada" {
		t.Errorf("post author = %q", got)
	}
}
