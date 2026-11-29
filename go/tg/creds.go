package tg

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
)

// credentials holds the application-level Telegram credentials. They are not a
// secret (api_hash ships inside every client), but the session file next to
// them is: it contains the account auth key.
type credentials struct {
	APIID   int    `json:"apiId"`
	APIHash string `json:"apiHash"`
	Mode    string `json:"mode,omitempty"`
	Phone   string `json:"phone,omitempty"`
}

func credentialsPath(dir string) string {
	return filepath.Join(dir, "credentials.json")
}

func sessionPath(dir string) string {
	return filepath.Join(dir, "session.bin")
}

func loadCredentials(dir string) (credentials, error) {
	var c credentials
	data, err := os.ReadFile(credentialsPath(dir))
	if os.IsNotExist(err) {
		return c, nil
	}
	if err != nil {
		return c, err
	}
	if err := json.Unmarshal(data, &c); err != nil {
		return credentials{}, err
	}
	return c, nil
}

var saveMux sync.Mutex

func saveCredentials(dir string, c credentials) error {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	data, err := json.Marshal(c)
	if err != nil {
		return err
	}

	saveMux.Lock()
	defer saveMux.Unlock()

	tmp, err := os.CreateTemp(dir, "credentials-*.json")
	if err != nil {
		return err
	}
	name := tmp.Name()
	defer os.Remove(name)

	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return err
	}
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(name, credentialsPath(dir))
}
