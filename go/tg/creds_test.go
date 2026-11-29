package tg

import (
	"os"
	"path/filepath"
	"testing"
)

func TestCredentialsRoundTrip(t *testing.T) {
	dir := t.TempDir()

	if _, err := loadCredentials(dir); err != nil {
		t.Fatalf("missing file should not be an error: %v", err)
	}

	want := credentials{APIID: 12345, APIHash: "0123456789abcdef0123456789abcdef", Mode: "user", Phone: "+33600000000"}
	if err := saveCredentials(dir, want); err != nil {
		t.Fatalf("save: %v", err)
	}

	got, err := loadCredentials(dir)
	if err != nil {
		t.Fatalf("load: %v", err)
	}
	if got != want {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestCredentialsFileIsPrivate(t *testing.T) {
	dir := t.TempDir()
	if err := saveCredentials(dir, credentials{APIID: 1, APIHash: "0123456789abcdef"}); err != nil {
		t.Fatalf("save: %v", err)
	}

	info, err := os.Stat(filepath.Join(dir, "credentials.json"))
	if err != nil {
		t.Fatalf("stat: %v", err)
	}
	if perm := info.Mode().Perm(); perm != 0o600 {
		t.Fatalf("permissions = %o, want 600", perm)
	}
}

func TestNewManagerWithoutCredentialsIsUnconfigured(t *testing.T) {
	m := NewManager(t.TempDir())
	st := m.Status(t.Context())
	if st.Configured {
		t.Fatal("a fresh manager must not look configured")
	}
	if st.Authorized {
		t.Fatal("a fresh manager must not look authorized")
	}
}

func TestConfigureValidatesInput(t *testing.T) {
	dir := t.TempDir()
	m := NewManager(dir)
	if err := m.Configure(0, "0123456789abcdef"); err == nil {
		t.Fatal("api_id 0 must be rejected")
	}
	if err := m.Configure(123, "short"); err == nil {
		t.Fatal("a truncated api_hash must be rejected")
	}
	if err := m.Configure(123, "0123456789abcdef0123456789abcdef"); err != nil {
		t.Fatalf("valid credentials rejected: %v", err)
	}

	stored, err := loadCredentials(dir)
	if err != nil {
		t.Fatalf("load: %v", err)
	}
	if stored.APIID != 123 || stored.APIHash != "0123456789abcdef0123456789abcdef" {
		t.Fatalf("stored = %+v", stored)
	}
	// A manager restarted on the same directory picks the credentials up
	// without touching the network.
	if again := NewManager(dir); !again.credsConfigured() {
		t.Fatal("restarted manager should load stored credentials")
	}
}
