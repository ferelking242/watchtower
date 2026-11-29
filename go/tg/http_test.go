package tg

import "testing"

func TestParseRange(t *testing.T) {
	const size = 1000

	cases := []struct {
		name    string
		header  string
		want    byteRange
		partial bool
		wantErr bool
	}{
		{name: "no header", header: "", want: byteRange{0, size}},
		{name: "closed range", header: "bytes=0-99", want: byteRange{0, 100}, partial: true},
		{name: "open ended", header: "bytes=100-", want: byteRange{100, 900}, partial: true},
		{name: "suffix", header: "bytes=-500", want: byteRange{500, 500}, partial: true},
		{name: "suffix larger than file", header: "bytes=-5000", want: byteRange{0, size}, partial: true},
		{name: "whole file explicit", header: "bytes=0-", want: byteRange{0, size}, partial: true},
		{name: "end clamped", header: "bytes=900-5000", want: byteRange{900, 100}, partial: true},
		{name: "start past end", header: "bytes=1000-", wantErr: true},
		{name: "reversed", header: "bytes=500-100", wantErr: true},
		{name: "garbage", header: "bytes=abc-def", wantErr: true},
		{name: "multi range falls back", header: "bytes=0-10,20-30", want: byteRange{0, size}},
		{name: "unknown unit", header: "items=0-10", want: byteRange{0, size}},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, partial, err := parseRange(tc.header, size)
			if tc.wantErr {
				if err == nil {
					t.Fatalf("expected an error, got %+v", got)
				}
				return
			}
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if got != tc.want {
				t.Fatalf("got %+v, want %+v", got, tc.want)
			}
			if partial != tc.partial {
				t.Fatalf("partial = %v, want %v", partial, tc.partial)
			}
		})
	}
}

func TestParseRangeUnknownSize(t *testing.T) {
	got, partial, err := parseRange("bytes=1024-", 0)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !partial || got.start != 1024 {
		t.Fatalf("got %+v partial=%v", got, partial)
	}
}

func TestIsLoopback(t *testing.T) {
	for _, addr := range []string{"127.0.0.1:5555", "127.0.0.1", "[::1]:8080"} {
		if !isLoopback(addr) {
			t.Fatalf("%q should be loopback", addr)
		}
	}
	for _, addr := range []string{"192.168.1.10:5555", "10.0.0.1", "", "example.com:80"} {
		if isLoopback(addr) {
			t.Fatalf("%q should not be loopback", addr)
		}
	}
}
