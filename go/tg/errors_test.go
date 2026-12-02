package tg

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"testing"

	"github.com/gotd/td/telegram/auth"
	"github.com/gotd/td/tgerr"
)

func TestDescribeError(t *testing.T) {
	cases := []struct {
		name string
		err  error
		want string
	}{
		{
			name: "wrong code",
			err:  tgerr.New(400, "PHONE_CODE_INVALID"),
			want: "That code is not valid. Check the digits and try again.",
		},
		{
			name: "expired code",
			err:  tgerr.New(400, "PHONE_CODE_EXPIRED"),
			want: "That code expired. Ask Telegram for a new one.",
		},
		{
			name: "wrong password",
			err:  tgerr.New(400, "PASSWORD_HASH_INVALID"),
			want: "Wrong two-step password.",
		},
		{
			name: "unoccupied number",
			err:  tgerr.New(400, "PHONE_NUMBER_UNOCCUPIED"),
			want: "This number has no Telegram account.",
		},
		{
			name: "flood wait",
			err:  &tgerr.Error{Code: 420, Type: "FLOOD_WAIT_90", Argument: 90},
			want: "Too many attempts. Telegram asks for a 1 min 30 s pause.",
		},
		{
			name: "deadline",
			err:  context.DeadlineExceeded,
			want: "Telegram did not answer in time. Check the connection, then try again.",
		},
		{
			name: "migration",
			err:  fmt.Errorf("migrate to dc: %w", context.DeadlineExceeded),
			want: "Telegram moved this account to another data center and the switch timed out. Try again: the next attempt connects there directly.",
		},
		{
			name: "unknown rpc",
			err:  tgerr.New(400, "SOMETHING_NEW"),
			want: "Telegram refused the request (SOMETHING_NEW).",
		},
		{
			name: "sign up required",
			err:  &auth.SignUpRequired{},
			want: "This number has no Telegram account yet. Create it in the Telegram app first.",
		},
		{
			// gotd converts SESSION_PASSWORD_NEEDED into this sentinel.
			name: "two-step sentinel",
			err:  auth.ErrPasswordAuthNeeded,
			want: "This account has two-step verification: enter its password.",
		},
		{
			name: "plain error",
			err:  errors.New("telegram: empty phone number"),
			want: "telegram: empty phone number",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := describeError(tc.err); got != tc.want {
				t.Fatalf("describeError(%v) = %q, want %q", tc.err, got, tc.want)
			}
		})
	}
}

// gotd hands back its own sentinel instead of SESSION_PASSWORD_NEEDED; missing
// it is what kept 2FA accounts on the code step.
func TestIsPasswordNeeded(t *testing.T) {
	if !isPasswordNeeded(auth.ErrPasswordAuthNeeded) {
		t.Fatal("gotd sentinel not recognised")
	}
	if !isPasswordNeeded(fmt.Errorf("sign in: %w", auth.ErrPasswordAuthNeeded)) {
		t.Fatal("wrapped sentinel not recognised")
	}
	if !isPasswordNeeded(tgerr.New(400, "SESSION_PASSWORD_NEEDED")) {
		t.Fatal("raw RPC error not recognised")
	}
	if isPasswordNeeded(tgerr.New(400, "PHONE_CODE_INVALID")) {
		t.Fatal("wrong code reported as two-step")
	}
	if isPasswordNeeded(nil) {
		t.Fatal("nil reported as two-step")
	}
}

func TestIsMigrateFailure(t *testing.T) {
	if isMigrateFailure(nil) {
		t.Fatal("nil is not a migration failure")
	}
	if !isMigrateFailure(fmt.Errorf("migrate to dc: %w", context.DeadlineExceeded)) {
		t.Fatal("wrapped migration error not recognised")
	}
	if isMigrateFailure(errors.New("PHONE_CODE_INVALID")) {
		t.Fatal("plain RPC error recognised as migration")
	}
}

func TestHumanWait(t *testing.T) {
	for _, tc := range []struct {
		seconds int
		want    string
	}{
		{0, "short"},
		{45, "45 s"},
		{60, "1 min"},
		{90, "1 min 30 s"},
		{7200, "2 h"},
	} {
		if got := humanWait(tc.seconds); got != tc.want {
			t.Errorf("humanWait(%d) = %q, want %q", tc.seconds, got, tc.want)
		}
	}
}

// The login screen shows these sentences verbatim: a raw gotd constant would
// leak a debug string into the UI.
func TestDescribeErrorNeverReturnsRPCConstant(t *testing.T) {
	for _, code := range []string{"PHONE_CODE_INVALID", "FLOOD_WAIT_5"} {
		got := describeError(tgerr.New(400, code))
		if strings.Contains(got, code) {
			t.Errorf("describeError(%s) leaked the RPC constant: %q", code, got)
		}
	}
}

func TestLogRingKeepsLastLines(t *testing.T) {
	logMu.Lock()
	saved := logRing
	logRing = nil
	logMu.Unlock()
	t.Cleanup(func() {
		logMu.Lock()
		logRing = saved
		logMu.Unlock()
	})

	for i := 0; i < logRingSize+25; i++ {
		logf("line %d", i)
	}
	lines := logLines()
	if len(lines) != logRingSize {
		t.Fatalf("kept %d lines, want %d", len(lines), logRingSize)
	}
	if !strings.Contains(lines[len(lines)-1], fmt.Sprintf("line %d", logRingSize+24)) {
		t.Fatalf("last line is %q", lines[len(lines)-1])
	}
	if !strings.Contains(lines[0], "line 25") {
		t.Fatalf("first kept line is %q", lines[0])
	}
}
