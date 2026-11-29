package tg

import (
	"fmt"
	"strings"

	"github.com/gotd/td/tg"
)

// Media is the flattened description of one downloadable item posted in a
// channel. It is what the app browses and what the stream endpoint needs.
type Media struct {
	MessageID int    `json:"messageId"`
	Date      int    `json:"date"`
	Name      string `json:"name"`
	Mime      string `json:"mime"`
	Kind      string `json:"kind"`
	Size      int64  `json:"size"`
	Duration  int    `json:"duration,omitempty"`
	Width     int    `json:"width,omitempty"`
	Height    int    `json:"height,omitempty"`
	HasThumb  bool   `json:"hasThumb"`
	Grouped   bool   `json:"grouped,omitempty"`
	Caption   string `json:"caption,omitempty"`
}

const (
	KindVideo    = "video"
	KindAudio    = "audio"
	KindPhoto    = "photo"
	KindDocument = "document"
)

// photoSize is the subset of tg.PhotoSizeClass the app cares about.
type photoSize struct {
	typ  string
	w    int
	h    int
	size int
}

// largestThumb returns the biggest usable thumbnail of a photo or document.
func largestThumb(sizes []tg.PhotoSizeClass) (photoSize, bool) {
	var best photoSize
	var found bool
	for _, raw := range sizes {
		var cur photoSize
		switch s := raw.(type) {
		case *tg.PhotoSize:
			cur = photoSize{typ: s.Type, w: s.W, h: s.H, size: s.Size}
		case *tg.PhotoSizeProgressive:
			cur = photoSize{typ: s.Type, w: s.W, h: s.H}
			if n := len(s.Sizes); n > 0 {
				cur.size = s.Sizes[n-1]
			}
		default:
			continue
		}
		if cur.typ == "" || cur.typ == "i" || cur.w == 0 {
			// "i" is the inline stripped preview: unusable as a cover.
			continue
		}
		if !found || cur.w*cur.h > best.w*best.h {
			best, found = cur, true
		}
	}
	return best, found
}

func extFromMime(mime string) string {
	switch {
	case mime == "video/mp4":
		return ".mp4"
	case mime == "video/x-matroska":
		return ".mkv"
	case mime == "video/webm":
		return ".webm"
	case mime == "image/jpeg":
		return ".jpg"
	case mime == "image/png":
		return ".png"
	case mime == "image/webp":
		return ".webp"
	case mime == "application/pdf":
		return ".pdf"
	case mime == "application/zip":
		return ".zip"
	case mime == "audio/mpeg":
		return ".mp3"
	case mime == "audio/flac":
		return ".flac"
	case mime == "audio/ogg":
		return ".ogg"
	case mime == "audio/mp4":
		return ".m4a"
	}
	return ""
}

// fallbackName builds a stable, extension-carrying name when the post has no
// file name attribute (typical for channel videos uploaded from a phone).
func fallbackName(kind string, messageID int, mime string) string {
	ext := extFromMime(mime)
	if ext == "" {
		switch kind {
		case KindVideo:
			ext = ".mp4"
		case KindAudio:
			ext = ".mp3"
		case KindPhoto:
			ext = ".jpg"
		default:
			ext = ".bin"
		}
	}
	return fmt.Sprintf("%s_%d%s", kind, messageID, ext)
}

// sanitizeName keeps a name safe for a URL path segment and a file on disk.
func sanitizeName(name string) string {
	name = strings.ReplaceAll(name, "\\", "_")
	name = strings.ReplaceAll(name, "/", "_")
	name = strings.TrimSpace(name)
	if name == "" || name == "." || name == ".." {
		return ""
	}
	return name
}

// messageCaption returns the text of a post, used as a title in the UI.
func messageCaption(msg *tg.Message) string {
	if msg.Message == "" {
		return ""
	}
	text := strings.ReplaceAll(msg.Message, "\n", " ")
	if len(text) > 300 {
		text = text[:300]
	}
	return text
}

// extractMedia flattens a channel message into a Media plus the file locations
// needed to stream the item and its thumbnail.
func extractMedia(msg *tg.Message) (Media, tg.InputFileLocationClass, tg.InputFileLocationClass, bool) {
	info := Media{
		MessageID: msg.ID,
		Date:      msg.Date,
		Caption:   messageCaption(msg),
	}

	switch media := msg.Media.(type) {
	case *tg.MessageMediaDocument:
		doc, ok := media.Document.AsNotEmpty()
		if !ok {
			return info, nil, nil, false
		}
		info.Size = doc.Size
		info.Mime = doc.MimeType
		info.Kind = KindDocument

		for _, attr := range doc.Attributes {
			switch a := attr.(type) {
			case *tg.DocumentAttributeFilename:
				if name := sanitizeName(a.FileName); name != "" {
					info.Name = name
				}
			case *tg.DocumentAttributeVideo:
				info.Kind = KindVideo
				info.Duration = int(a.Duration + 0.5)
				info.Width = a.W
				info.Height = a.H
			case *tg.DocumentAttributeAudio:
				info.Kind = KindAudio
				info.Duration = a.Duration
			case *tg.DocumentAttributeAnimated:
				info.Kind = KindVideo
			}
		}
		if strings.HasPrefix(doc.MimeType, "image/") && info.Kind == KindDocument {
			info.Kind = KindPhoto
		}
		if info.Name == "" {
			info.Name = fallbackName(info.Kind, msg.ID, doc.MimeType)
		}

		loc := &tg.InputDocumentFileLocation{
			ID:            doc.ID,
			AccessHash:    doc.AccessHash,
			FileReference: doc.FileReference,
		}
		var thumb tg.InputFileLocationClass
		if best, ok := largestThumb(doc.Thumbs); ok {
			info.HasThumb = true
			thumb = &tg.InputDocumentFileLocation{
				ID:            doc.ID,
				AccessHash:    doc.AccessHash,
				FileReference: doc.FileReference,
				ThumbSize:     best.typ,
			}
		}
		return info, loc, thumb, true

	case *tg.MessageMediaPhoto:
		photo, ok := media.Photo.AsNotEmpty()
		if !ok {
			return info, nil, nil, false
		}
		best, ok := largestThumb(photo.Sizes)
		if !ok {
			return info, nil, nil, false
		}
		info.Kind = KindPhoto
		info.Mime = "image/jpeg"
		info.Name = fallbackName(KindPhoto, msg.ID, info.Mime)
		info.Size = int64(best.size)
		info.Width = best.w
		info.Height = best.h
		info.HasThumb = true

		loc := &tg.InputPhotoFileLocation{
			ID:            photo.ID,
			AccessHash:    photo.AccessHash,
			FileReference: photo.FileReference,
			ThumbSize:     best.typ,
		}
		return info, loc, loc, true
	}

	return info, nil, nil, false
}

// isMediaMessage reports whether a message carries something playable.
func isMediaMessage(msg *tg.Message) bool {
	switch msg.Media.(type) {
	case *tg.MessageMediaDocument, *tg.MessageMediaPhoto:
		return true
	}
	return false
}
