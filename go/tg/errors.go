package tg

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/gotd/td/telegram"
	"github.com/gotd/td/telegram/auth"
	"github.com/gotd/td/tgerr"
)

// migrateTimeout bounds one data-center switch. gotd defaults to 15 s, which a
// slow mobile link misses: the login then dies with "migrate to dc: context
// deadline exceeded" while the account itself is fine.
const migrateTimeout = 90 * time.Second

// loginAttempts is how many times a login call is retried after a data-center
// switch. gotd keeps the target DC in memory, so a retry goes straight to the
// new connection instead of migrating again.
const loginAttempts = 3

// isPasswordNeeded reports whether a sign-in stopped at the two-step password.
// gotd replaces SESSION_PASSWORD_NEEDED with its own sentinel before the RPC
// error reaches us, so checking the RPC type alone missed every 2FA account and
// left the login stuck on the code step with "password auth needed".
func isPasswordNeeded(err error) bool {
	return errors.Is(err, auth.ErrPasswordAuthNeeded) || tgerr.Is(err, "SESSION_PASSWORD_NEEDED")
}

// isMigrateFailure reports the wrapped error gotd returns when the redirect to
// another data center did not settle in time.
func isMigrateFailure(err error) bool {
	return err != nil && strings.Contains(err.Error(), "migrate to dc")
}

// callLogin runs fn and retries it when the data-center switch timed out.
// Everything else is returned as is.
func callLogin[T any](m *Manager, ctx context.Context, fn func(context.Context, *telegram.Client) (T, error)) (T, error) {
	var zero T
	var err error
	for attempt := 0; attempt < loginAttempts; attempt++ {
		if attempt > 0 {
			select {
			case <-ctx.Done():
				return zero, err
			case <-time.After(2 * time.Second):
			}
		}
		c, e := m.ensure(ctx)
		if e != nil {
			return zero, e
		}
		var v T
		v, err = fn(ctx, c)
		if err == nil {
			return v, nil
		}
		if !isMigrateFailure(err) {
			return zero, err
		}
	}
	return zero, err
}

// describeError turns a gotd RPC error into one sentence the login screen can
// show. gotd answers with constants ("PHONE_CODE_INVALID"), which a user cannot
// act on.
func describeError(err error) string {
	if err == nil {
		return ""
	}
	switch {
	// Checked first: the migration error wraps a context deadline, and the
	// generic sentence would hide the one action that fixes it (retry).
	case isMigrateFailure(err):
		return "Telegram moved this account to another data center and the switch timed out. Try again: the next attempt connects there directly."
	case errors.Is(err, context.DeadlineExceeded):
		return "Telegram did not answer in time. Check the connection, then try again."
	case errors.Is(err, context.Canceled):
		return "The request was cancelled."
	}

	if errors.Is(err, auth.ErrPasswordAuthNeeded) {
		return "This account has two-step verification: enter its password."
	}

	var signUp *auth.SignUpRequired
	if errors.As(err, &signUp) {
		return "This number has no Telegram account yet. Create it in the Telegram app first."
	}

	if e, ok := tgerr.As(err); ok {
		switch {
		case strings.HasPrefix(e.Type, "FLOOD_WAIT_"):
			return fmt.Sprintf("Too many attempts. Telegram asks for a %s pause.", humanWait(e.Argument))
		case e.IsOneOf("PHONE_CODE_INVALID", "PHONE_CODE_EMPTY", "PHONE_CODE_HASH_EMPTY"):
			return "That code is not valid. Check the digits and try again."
		case e.IsOneOf("PHONE_CODE_EXPIRED"):
			return "That code expired. Ask Telegram for a new one."
		case e.IsOneOf("PASSWORD_HASH_INVALID", "PASSWORD_EMPTY"):
			return "Wrong two-step password."
		case e.IsOneOf("PHONE_NUMBER_INVALID", "PHONE_NUMBER_EMPTY"):
			return "That phone number is not valid. Use the international format, +242…"
		case e.IsOneOf("PHONE_NUMBER_BANNED"):
			return "Telegram banned this number."
		case e.IsOneOf("PHONE_NUMBER_UNOCCUPIED"):
			return "This number has no Telegram account."
		case e.IsOneOf("PHONE_PASSWORD_FLOOD"):
			return "Too many wrong passwords. Telegram asks to wait before trying again."
		case e.IsOneOf("SESSION_PASSWORD_NEEDED"):
			return "This account has two-step verification: enter its password."
		case e.IsOneOf("AUTH_KEY_UNREGISTERED", "AUTH_KEY_INVALID", "SESSION_REVOKED", "SESSION_EXPIRED"):
			return "The Telegram session expired. Sign in again."
		case e.IsOneOf("API_ID_INVALID", "API_ID_PUBLISHED_FLOOD"):
			return "Telegram rejects this api_id/api_hash pair. Check the values from my.telegram.org."
		case e.IsOneOf("USER_DEACTIVATED_BAN"):
			return "This account is banned by Telegram."
		}
		if e.Type != "" {
			return fmt.Sprintf("Telegram refused the request (%s).", e.Type)
		}
	}
	return err.Error()
}

func humanWait(seconds int) string {
	if seconds <= 0 {
		return "short"
	}
	d := time.Duration(seconds) * time.Second
	switch {
	case d < time.Minute:
		return fmt.Sprintf("%d s", seconds)
	case d < time.Hour:
		m, s := int(d.Minutes()), int(d.Seconds())%60
		if s == 0 {
			return fmt.Sprintf("%d min", m)
		}
		return fmt.Sprintf("%d min %d s", m, s)
	default:
		return fmt.Sprintf("%d h", int(d.Hours()))
	}
}
