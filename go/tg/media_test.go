package tg

import (
	"testing"

	"github.com/gotd/td/tg"
)

func videoMessage() *tg.Message {
	return &tg.Message{
		ID:      42,
		Date:    1700000000,
		Message: "Episode 3\nsous-titres FR",
		Media: &tg.MessageMediaDocument{
			Document: &tg.Document{
				ID:            9001,
				AccessHash:    123456,
				FileReference: []byte{1, 2, 3},
				MimeType:      "video/x-matroska",
				Size:          734003200,
				Attributes: []tg.DocumentAttributeClass{
					&tg.DocumentAttributeFilename{FileName: "Show - 03 [1080p].mkv"},
					&tg.DocumentAttributeVideo{Duration: 1420.4, W: 1920, H: 1080},
				},
				Thumbs: []tg.PhotoSizeClass{
					&tg.PhotoSize{Type: "m", W: 320, H: 180, Size: 12000},
					&tg.PhotoSize{Type: "x", W: 1280, H: 720, Size: 90000},
					&tg.PhotoSize{Type: "i", W: 0, H: 0},
				},
			},
		},
	}
}

func TestExtractVideoDocument(t *testing.T) {
	info, loc, thumb, ok := extractMedia(videoMessage())
	if !ok {
		t.Fatal("expected media")
	}
	if info.Kind != KindVideo {
		t.Fatalf("kind = %q", info.Kind)
	}
	if info.Name != "Show - 03 [1080p].mkv" {
		t.Fatalf("name = %q", info.Name)
	}
	if info.Mime != "video/x-matroska" {
		t.Fatalf("mime = %q", info.Mime)
	}
	if info.Size != 734003200 {
		t.Fatalf("size = %d", info.Size)
	}
	if info.Duration != 1420 {
		t.Fatalf("duration = %d", info.Duration)
	}
	if info.Width != 1920 || info.Height != 1080 {
		t.Fatalf("dimensions = %dx%d", info.Width, info.Height)
	}
	if !info.HasThumb {
		t.Fatal("expected a thumbnail")
	}
	if info.Caption == "" {
		t.Fatal("expected a caption")
	}

	docLoc, ok := loc.(*tg.InputDocumentFileLocation)
	if !ok {
		t.Fatalf("location type = %T", loc)
	}
	if docLoc.ID != 9001 || docLoc.AccessHash != 123456 {
		t.Fatalf("location = %+v", docLoc)
	}
	if docLoc.ThumbSize != "" {
		t.Fatalf("full file location must not pin a thumb size, got %q", docLoc.ThumbSize)
	}

	thumbLoc, ok := thumb.(*tg.InputDocumentFileLocation)
	if !ok {
		t.Fatalf("thumb type = %T", thumb)
	}
	if thumbLoc.ThumbSize != "x" {
		t.Fatalf("thumb size = %q, want the largest usable one", thumbLoc.ThumbSize)
	}
}

func TestExtractAudioDocumentUsesFallbackName(t *testing.T) {
	msg := &tg.Message{
		ID: 7,
		Media: &tg.MessageMediaDocument{
			Document: &tg.Document{
				ID:         11,
				MimeType:   "audio/mpeg",
				Size:       4200000,
				Attributes: []tg.DocumentAttributeClass{&tg.DocumentAttributeAudio{Duration: 213}},
			},
		},
	}

	info, _, _, ok := extractMedia(msg)
	if !ok {
		t.Fatal("expected media")
	}
	if info.Kind != KindAudio {
		t.Fatalf("kind = %q", info.Kind)
	}
	if info.Name != "audio_7.mp3" {
		t.Fatalf("name = %q", info.Name)
	}
	if info.Duration != 213 {
		t.Fatalf("duration = %d", info.Duration)
	}
	if info.HasThumb {
		t.Fatal("no thumb expected")
	}
}

func TestExtractPhotoPicksLargestSize(t *testing.T) {
	msg := &tg.Message{
		ID: 99,
		Media: &tg.MessageMediaPhoto{
			Photo: &tg.Photo{
				ID:            555,
				AccessHash:    777,
				FileReference: []byte{9},
				Sizes: []tg.PhotoSizeClass{
					&tg.PhotoSize{Type: "m", W: 320, H: 320, Size: 20000},
					&tg.PhotoSize{Type: "y", W: 1280, H: 1280, Size: 250000},
				},
			},
		},
	}

	info, loc, thumb, ok := extractMedia(msg)
	if !ok {
		t.Fatal("expected media")
	}
	if info.Kind != KindPhoto {
		t.Fatalf("kind = %q", info.Kind)
	}
	if info.Size != 250000 {
		t.Fatalf("size = %d", info.Size)
	}
	if info.Name != "photo_99.jpg" {
		t.Fatalf("name = %q", info.Name)
	}
	photoLoc, ok := loc.(*tg.InputPhotoFileLocation)
	if !ok {
		t.Fatalf("location type = %T", loc)
	}
	if photoLoc.ThumbSize != "y" {
		t.Fatalf("thumb size = %q", photoLoc.ThumbSize)
	}
	if thumb == nil {
		t.Fatal("expected a thumb location")
	}
}

func TestExtractIgnoresNonMediaMessages(t *testing.T) {
	msg := &tg.Message{ID: 1, Message: "hello"}
	if _, _, _, ok := extractMedia(msg); ok {
		t.Fatal("text message must not be reported as media")
	}
	if isMediaMessage(msg) {
		t.Fatal("text message is not media")
	}
}

func TestSanitizeName(t *testing.T) {
	cases := map[string]string{
		"a/b\\c.mkv": "a_b_c.mkv",
		"  spaced  ": "spaced",
		"..":         "",
		"":           "",
	}
	for in, want := range cases {
		if got := sanitizeName(in); got != want {
			t.Fatalf("sanitizeName(%q) = %q, want %q", in, got, want)
		}
	}
}
