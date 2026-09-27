package main

import (
	"crypto/rand"
	"encoding/base32"
	"encoding/json"
	"errors"
	"os"
	"strings"
	"sync"
	"time"
	"unicode/utf8"
)

// link is one named place the survey was sent to: a school, a class, a chat.
// Its tag marks the answers (?s=tag); Code is the random part of the results
// shortlink /r/{code}, so the short results address cannot be guessed from the tag.
type link struct {
	Tag      string    `json:"tag"`
	Name     string    `json:"name"`
	Code     string    `json:"code"`
	Created  time.Time `json:"created"`
	Archived bool      `json:"archived,omitempty"`
}

// linkStore keeps the links in one small JSON file next to the answers.
type linkStore struct {
	mu   sync.Mutex
	path string
	list []link
}

func openLinks(path string) (*linkStore, error) {
	ls := &linkStore{path: path}
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return ls, nil
	}
	if err != nil {
		return nil, err
	}
	return ls, json.Unmarshal(b, &ls.list)
}

// saveLocked writes through a temp file so a crash never leaves half a file.
func (ls *linkStore) saveLocked() error {
	if err := backupFile(ls.path, 30); err != nil {
		return err
	}
	b, err := json.MarshalIndent(ls.list, "", " ")
	if err != nil {
		return err
	}
	tmp := ls.path + ".tmp"
	if err := os.WriteFile(tmp, b, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, ls.path)
}

func (ls *linkStore) all() []link {
	ls.mu.Lock()
	defer ls.mu.Unlock()
	return append([]link(nil), ls.list...)
}

func (ls *linkStore) byCode(code string) (link, bool) {
	ls.mu.Lock()
	defer ls.mu.Unlock()
	for _, l := range ls.list {
		if l.Code == code {
			return l, true
		}
	}
	return link{}, false
}

func cleanName(name string) (string, error) {
	name = strings.TrimSpace(name)
	if name == "" || utf8.RuneCountInString(name) > 80 {
		return "", errors.New("название: от 1 до 80 знаков")
	}
	return name, nil
}

func (ls *linkStore) add(tag, name string) (link, error) {
	name, err := cleanName(name)
	if err != nil {
		return link{}, err
	}
	if tag == "" || !srcRe.MatchString(tag) {
		return link{}, errors.New("метка: латиница, цифры, «-» и «_», до 24 знаков")
	}
	ls.mu.Lock()
	defer ls.mu.Unlock()
	for _, l := range ls.list {
		if l.Tag == tag {
			return link{}, errors.New("такая метка уже есть")
		}
	}
	b := make([]byte, 5)
	if _, err := rand.Read(b); err != nil {
		return link{}, err
	}
	l := link{Tag: tag, Name: name, Code: strings.ToLower(base32.StdEncoding.EncodeToString(b)), Created: time.Now().UTC()}
	ls.list = append(ls.list, l)
	if err := ls.saveLocked(); err != nil {
		ls.list = ls.list[:len(ls.list)-1]
		return link{}, err
	}
	return l, nil
}

// update renames or (un)archives a link; the tag and codes never change, so links already sent keep working.
func (ls *linkStore) update(tag string, name *string, archived *bool) (link, error) {
	ls.mu.Lock()
	defer ls.mu.Unlock()
	for i := range ls.list {
		if ls.list[i].Tag != tag {
			continue
		}
		prev := ls.list[i]
		if name != nil {
			n, err := cleanName(*name)
			if err != nil {
				return link{}, err
			}
			ls.list[i].Name = n
		}
		if archived != nil {
			ls.list[i].Archived = *archived
		}
		if err := ls.saveLocked(); err != nil {
			ls.list[i] = prev
			return link{}, err
		}
		return ls.list[i], nil
	}
	return link{}, errors.New("нет такой метки")
}

// tagStats counts answers per tag ("" = came without a tag).
type tagStat struct {
	N        int       `json:"n"`
	Done     int       `json:"done"`
	Excluded int       `json:"excluded"`
	Last     time.Time `json:"last"`
}

func (s *store) tagStats() map[string]tagStat {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := map[string]tagStat{}
	for _, r := range s.byID {
		t := out[r.Src]
		if r.Excluded {
			t.Excluded++
			out[r.Src] = t
			continue
		}
		t.N++
		if r.Done {
			t.Done++
		}
		if r.Updated.After(t.Last) {
			t.Last = r.Updated
		}
		out[r.Src] = t
	}
	return out
}
