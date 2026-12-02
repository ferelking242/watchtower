package tg

import (
	"fmt"
	"sync"
	"time"
)

// On Android the Go process has no console: os.Stderr goes nowhere, so a login
// that fails on the device leaves no trace. Everything worth knowing is kept in
// this ring buffer instead, and /tg/logs hands it to the app.
const logRingSize = 400

var (
	logMu   sync.Mutex
	logRing []string
)

func logf(format string, args ...any) {
	line := time.Now().Format("15:04:05.000") + " " + fmt.Sprintf(format, args...)
	logMu.Lock()
	logRing = append(logRing, line)
	if len(logRing) > logRingSize {
		logRing = logRing[len(logRing)-logRingSize:]
	}
	logMu.Unlock()
}

func logLines() []string {
	logMu.Lock()
	defer logMu.Unlock()
	out := make([]string, len(logRing))
	copy(out, logRing)
	return out
}
