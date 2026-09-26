// Command opros serves the "Финансовая грамотность" survey, stores answers and exposes
// the public results page for the LCT 2026 jury.
//
// Storage is an append-only JSONL file: every save appends the full snapshot of
// one response, and the latest snapshot per id wins. It is compacted on start.
// No IP address or other personal data is stored.
package main

import (
	"bufio"
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"embed"
	"encoding/csv"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io/fs"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

//go:embed static
var staticFS embed.FS

// privateFS holds team-only pages and code. It is never mounted on the file server:
// every byte of it goes out through a handler that checked the key first.
//
//go:embed private
var privateFS embed.FS

type option struct {
	T string `json:"t"`
}

type question struct {
	Type  string   `json:"type"`
	Q     string   `json:"q"`
	O     []option `json:"o"`
	Items []option `json:"items"`
	Cols  []string `json:"cols"`
	Max   int      `json:"max"`
	Other bool     `json:"other"`
	// Was maps retired option texts to their replacements, so a respondent who picked
	// an old wording before a rename is not rejected mid-survey.
	Was map[string]string `json:"was"`
}

type branch struct {
	Sections []struct {
		IDs []string `json:"ids"`
	} `json:"sections"`
}

type survey struct {
	Branches  map[string]branch   `json:"branches"`
	Final     []string            `json:"final"`
	Questions map[string]question `json:"questions"`
}

// order lists question ids in a stable order for CSV columns.
func (s *survey) order() []string {
	seen := map[string]bool{}
	var ids []string
	add := func(id string) {
		if !seen[id] {
			seen[id] = true
			ids = append(ids, id)
		}
	}
	add("age")
	for _, b := range []string{"u7", "kid", "teen", "older", "adult", "parent", "teacher", "grown"} {
		for _, sec := range s.Branches[b].Sections {
			for _, id := range sec.IDs {
				add(id)
			}
		}
	}
	for _, id := range s.Final {
		add(id)
	}
	return ids
}

type response struct {
	ID      string                     `json:"id"`
	Created time.Time                  `json:"created"`
	Updated time.Time                  `json:"updated"`
	Branch  string                     `json:"branch"`
	Answers map[string]json.RawMessage `json:"answers"`
	Reached []string                   `json:"reached"`
	Times   map[string]int             `json:"times"`
	Done    bool                       `json:"done"`
	Src     string                     `json:"src"`
	Consent string                     `json:"consent"`
	Deleted bool                       `json:"deleted,omitempty"`
	// Dev is a random id the browser keeps in localStorage: several answers from one
	// phone are then visible without storing anything about the person or the device.
	Dev string `json:"dev,omitempty"`
	// Excluded is set by the team on review (too fast, trolling); such answers stay on
	// disk but drop out of every result. Clients cannot set or clear it.
	Excluded bool `json:"excluded,omitempty"`
	// Flags are computed for the team's review only and never stored.
	Flags []string `json:"flags,omitempty"`
}

type store struct {
	mu   sync.Mutex
	path string
	file *os.File
	byID map[string]*response
}

func openStore(path string) (*store, error) {
	s := &store{path: path, byID: map[string]*response{}}
	if f, err := os.Open(path); err == nil {
		sc := bufio.NewScanner(f)
		sc.Buffer(make([]byte, 64*1024), 1024*1024)
		for sc.Scan() {
			var r response
			if json.Unmarshal(sc.Bytes(), &r) == nil && r.ID != "" {
				if r.Deleted {
					delete(s.byID, r.ID)
				} else {
					s.byID[r.ID] = &r
				}
			}
		}
		f.Close()
		if err := sc.Err(); err != nil {
			return nil, err
		}
	}
	// Before compaction rewrites the log, keep the file exactly as it was: a bad deploy
	// or a bug in loading must never cost answers (Denis, 24.09).
	if err := backupFile(path, 30); err != nil {
		return nil, err
	}
	// Compact: rewrite one line per response, then append from there.
	tmp := path + ".tmp"
	out, err := os.Create(tmp)
	if err != nil {
		return nil, err
	}
	w := bufio.NewWriter(out)
	for _, r := range s.sorted() {
		b, _ := json.Marshal(r)
		w.Write(append(b, '\n'))
	}
	if err := w.Flush(); err != nil {
		return nil, err
	}
	out.Close()
	if err := os.Rename(tmp, path); err != nil {
		return nil, err
	}
	s.file, err = os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0o600)
	return s, err
}

// remove withdraws a response: a tombstone line is appended and the snapshot
// dropped, so the next compaction erases it from the file entirely.
func (s *store) remove(id string) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, ok := s.byID[id]; !ok {
		return false, nil
	}
	b, _ := json.Marshal(response{ID: id, Deleted: true})
	if _, err := s.file.Write(append(b, '\n')); err != nil {
		return false, err
	}
	delete(s.byID, id)
	return true, nil
}

// backupFile copies path into a backups/ folder next to it with a timestamp and keeps
// the newest keep copies. A missing file is not an error: there is nothing to lose yet.
func backupFile(path string, keep int) error {
	src, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) || (err == nil && len(src) == 0) {
		return nil
	}
	if err != nil {
		return err
	}
	dir := filepath.Join(filepath.Dir(path), "backups")
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	name := filepath.Join(dir, filepath.Base(path)+"."+time.Now().UTC().Format("20060102-150405")+".bak")
	if err := os.WriteFile(name, src, 0o600); err != nil {
		return err
	}
	old, _ := filepath.Glob(filepath.Join(dir, filepath.Base(path)+".*.bak"))
	sort.Strings(old)
	for len(old) > keep {
		os.Remove(old[0])
		old = old[1:]
	}
	return nil
}

func (s *store) sorted() []*response {
	list := make([]*response, 0, len(s.byID))
	for _, r := range s.byID {
		list = append(list, r)
	}
	sort.Slice(list, func(i, j int) bool { return list[i].Created.Before(list[j].Created) })
	return list
}

func (s *store) save(r *response) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	now := time.Now().UTC()
	if old, ok := s.byID[r.ID]; ok {
		r.Created = old.Created
		r.Excluded = old.Excluded
		if old.Src != "" {
			r.Src = old.Src
		}
	} else {
		r.Created = now
	}
	r.Updated = now
	b, err := json.Marshal(r)
	if err != nil {
		return err
	}
	if _, err := s.file.Write(append(b, '\n')); err != nil {
		return err
	}
	s.byID[r.ID] = r
	return nil
}

// public returns copies safe to publish. The real id is the write key for a
// response, so outsiders only see a one-way hash of it. Free text written by
// children (text answers and "Другое: …") is private: only its presence is
// published, the words stay on the server (read via ssh).
func (s *store) public(sv *survey) []response {
	s.mu.Lock()
	defer s.mu.Unlock()
	var list []*response
	for _, r := range s.sorted() {
		if !r.Excluded {
			list = append(list, r)
		}
	}
	out := make([]response, len(list))
	for i, r := range list {
		out[i] = *r
		out[i].Dev = ""
		out[i].ID = publicID(r.ID)
		out[i].Answers = make(map[string]json.RawMessage, len(r.Answers))
		for id, raw := range r.Answers {
			var v string
			switch {
			case sv.Questions[id].Type == "text":
				raw = json.RawMessage(`"` + hiddenText + `"`)
			case json.Unmarshal(raw, &v) == nil && strings.HasPrefix(v, otherPrefix):
				raw = json.RawMessage(`"Другое"`)
			default:
				raw = hideOther(sv.Questions[id].renamed(raw))
			}
			out[i].Answers[id] = raw
		}
	}
	return out
}

// renamed rewrites retired option texts in a stored answer, so results made before and
// after a rename count together. Answers already saved keep their original text on disk.
func (q question) renamed(raw json.RawMessage) json.RawMessage {
	if len(q.Was) == 0 {
		return raw
	}
	var one string
	if json.Unmarshal(raw, &one) == nil {
		if nv, ok := q.Was[one]; ok {
			out, _ := json.Marshal(nv)
			return out
		}
		return raw
	}
	var many []string
	if json.Unmarshal(raw, &many) == nil {
		for i, x := range many {
			if nv, ok := q.Was[x]; ok {
				many[i] = nv
			}
		}
		out, _ := json.Marshal(many)
		return out
	}
	return raw
}

// review returns every answer for the team's moderation list, excluded ones included,
// with free text as written. The real id never leaves: rows are addressed by publicID.
func (s *store) review(sv *survey) []response {
	s.mu.Lock()
	defer s.mu.Unlock()
	list := s.sorted()
	devCount := map[string]int{}
	for _, r := range list {
		if r.Dev != "" {
			devCount[r.Dev]++
		}
	}
	out := make([]response, len(list))
	for i, r := range list {
		out[i] = *r
		out[i].Flags = sv.flags(r, devCount)
		out[i].ID = publicID(r.ID)
		if r.Dev != "" {
			out[i].Dev = publicID(r.Dev)
		}
	}
	return out
}

// setExcluded marks answers by public id and appends their new state to the log.
func (s *store) setExcluded(pids []string, excluded bool) (int, error) {
	want := map[string]bool{}
	for _, p := range pids {
		want[p] = true
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	n := 0
	for id, r := range s.byID {
		if !want[publicID(id)] || r.Excluded == excluded {
			continue
		}
		c := *r
		c.Excluded = excluded
		b, err := json.Marshal(&c)
		if err != nil {
			return n, err
		}
		if _, err := s.file.Write(append(b, '\n')); err != nil {
			return n, err
		}
		s.byID[id] = &c
		n++
	}
	return n, nil
}

// hideOther replaces typed "Другое: …" entries of a many-choice answer with "Другое":
// children can write a name there, so the text is for the team only.
func hideOther(raw json.RawMessage) json.RawMessage {
	var many []string
	if json.Unmarshal(raw, &many) != nil {
		return raw
	}
	for i, x := range many {
		if strings.HasPrefix(x, otherPrefix) {
			many[i] = "Другое"
		}
	}
	out, _ := json.Marshal(many)
	return out
}

// minMS is the least time a careful answer takes, by question kind (Nastya, 24.09):
// sorting six items needs about 8 s, the puzzle 4 s, typing 3 s, a single tap 1.5 s.
func minMS(id string, q question) int {
	switch {
	case q.Type == "sort":
		return 8000
	case id == "puzzle":
		return 4000
	case q.Type == "text":
		return 3000
	case q.Type == "many":
		return 2500
	}
	return 1500
}

// flags marks an answer set the team should look at; it never drops anything by itself.
func (sv *survey) flags(r *response, devCount map[string]int) []string {
	var f []string
	fast, n := 0, 0
	for id, ms := range r.Times {
		q, ok := sv.Questions[id]
		if !ok || ms <= 0 {
			continue
		}
		n++
		if ms < minMS(id, q) {
			fast++
		}
	}
	if n >= 4 && fast*2 >= n {
		f = append(f, "быстро")
	}
	if ms := r.Times["need"]; ms > 0 && ms < 8000 {
		f = append(f, "сортировка за "+strconv.Itoa((ms+500)/1000)+" с")
	}
	// The same tile position again and again: a tap-through, not an answer.
	pos, total := map[int]int{}, 0
	for id, raw := range r.Answers {
		q := sv.Questions[id]
		var v string
		if q.Type != "one" || id == "age" || json.Unmarshal(raw, &v) != nil {
			continue
		}
		for i, o := range q.O {
			if o.T == v {
				pos[i]++
				total++
				break
			}
		}
	}
	top := 0
	for _, c := range pos {
		top = max(top, c)
	}
	if total >= 6 && top*5 >= total*4 {
		f = append(f, "одна позиция")
	}
	if r.Dev != "" && devCount[r.Dev] >= 3 {
		f = append(f, "один телефон ×"+strconv.Itoa(devCount[r.Dev]))
	}
	return f
}

func publicID(id string) string {
	sum := sha256.Sum256([]byte(id))
	return hex.EncodeToString(sum[:])[:10]
}

var (
	idRe    = regexp.MustCompile(`^[a-z0-9-]{8,40}$`)
	srcRe   = regexp.MustCompile(`^[a-z0-9_-]{0,24}$`)
	emailRe = regexp.MustCompile(`[\w.+-]+@[\w-]+\.[\w.]+`)
	phoneRe = regexp.MustCompile(`\+?\d[\d\s()-]{8,}\d`)
)

const (
	// surveyPath is the public survey address; assets stay at the root, so pages use relative links.
	surveyPath = "/lct-finni"
	// consentVersion names the text of /privacy the respondent agreed to.
	consentVersion = "2026-09-24"
	otherPrefix    = "Другое: "
	hiddenText     = "[текст скрыт]"
)

// scrub removes e-mails and phone numbers a child might type into a free-text field.
func scrub(s string) string {
	s = emailRe.ReplaceAllString(s, "[скрыто]")
	return phoneRe.ReplaceAllString(s, "[скрыто]")
}

func contains(list []option, v string) bool {
	for _, o := range list {
		if o.T == v {
			return true
		}
	}
	return false
}

// validate checks every answer against survey.json and scrubs free text in place.
func (sv *survey) validate(r *response) error {
	if !idRe.MatchString(r.ID) {
		return errors.New("bad id")
	}
	if r.Consent != consentVersion {
		return errors.New("no consent")
	}
	r.Deleted = false
	r.Excluded = false
	r.Flags = nil
	if r.Dev != "" && !idRe.MatchString(r.Dev) {
		r.Dev = ""
	}
	if !srcRe.MatchString(r.Src) {
		r.Src = ""
	}
	if _, ok := sv.Branches[r.Branch]; !ok && r.Branch != "" {
		return errors.New("bad branch")
	}
	if len(r.Answers) > 80 || len(r.Reached) > 80 || len(r.Times) > 80 {
		return errors.New("too many fields")
	}
	for id, raw := range r.Answers {
		q, ok := sv.Questions[id]
		if !ok {
			return errors.New("unknown question " + id)
		}
		switch q.Type {
		case "one":
			var v string
			if json.Unmarshal(raw, &v) != nil {
				return errors.New("bad value " + id)
			}
			if nv, ok := q.Was[v]; ok {
				v = nv
				r.Answers[id], _ = json.Marshal(v)
			}
			if !contains(q.O, v) {
				if !q.Other || !strings.HasPrefix(v, otherPrefix) || len([]rune(v)) > 120 {
					return errors.New("bad option " + id)
				}
				v = scrub(v)
				r.Answers[id], _ = json.Marshal(v)
			}
		case "many":
			var v []string
			// A question that became many-choice while someone was mid-survey still
			// arrives as one string from their browser: take it as a one-item list.
			var single string
			if json.Unmarshal(raw, &single) == nil {
				v = []string{single}
			} else if json.Unmarshal(raw, &v) != nil {
				return errors.New("bad value " + id)
			}
			if (q.Max > 0 && len(v) > q.Max) || len(v) > len(q.O)+1 {
				return errors.New("bad value " + id)
			}
			others := 0
			for i, x := range v {
				if nv, ok := q.Was[x]; ok {
					v[i] = nv
				}
				if contains(q.O, v[i]) {
					continue
				}
				if !q.Other || !strings.HasPrefix(v[i], otherPrefix) || len([]rune(v[i])) > 120 || others > 0 {
					return errors.New("bad option " + id)
				}
				others++
				v[i] = scrub(v[i])
			}
			r.Answers[id], _ = json.Marshal(v)
		case "sort":
			var v map[string]string
			if json.Unmarshal(raw, &v) != nil {
				return errors.New("bad value " + id)
			}
			for item, col := range v {
				ok := false
				for _, c := range q.Cols {
					ok = ok || c == col
				}
				if !contains(q.Items, item) || !ok {
					return errors.New("bad option " + id)
				}
			}
		case "text":
			var v string
			if json.Unmarshal(raw, &v) != nil || len([]rune(v)) > 500 {
				return errors.New("bad value " + id)
			}
			r.Answers[id], _ = json.Marshal(scrub(strings.TrimSpace(v)))
		}
	}
	for _, id := range r.Reached {
		if _, ok := sv.Questions[id]; !ok {
			return errors.New("unknown reached " + id)
		}
	}
	for id, ms := range r.Times {
		if _, ok := sv.Questions[id]; !ok {
			return errors.New("unknown time " + id)
		}
		if ms < 0 || ms > 600000 {
			r.Times[id] = 600000
		}
	}
	return nil
}

// limiter allows n requests per minute per client; IPs live only in memory.
type limiter struct {
	mu   sync.Mutex
	n    int
	hits map[string][]time.Time
}

func (l *limiter) allow(ip string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	keep := l.hits[ip][:0]
	for _, t := range l.hits[ip] {
		if now.Sub(t) < time.Minute {
			keep = append(keep, t)
		}
	}
	if len(keep) >= l.n {
		l.hits[ip] = keep
		return false
	}
	l.hits[ip] = append(keep, now)
	return true
}

func clientIP(r *http.Request) string {
	if f := r.Header.Get("X-Real-IP"); f != "" {
		return f
	}
	host, _, _ := net.SplitHostPort(r.RemoteAddr)
	return host
}

func cell(raw json.RawMessage) string {
	var s string
	if json.Unmarshal(raw, &s) == nil {
		return s
	}
	var list []string
	if json.Unmarshal(raw, &list) == nil {
		return strings.Join(list, "; ")
	}
	var m map[string]string
	if json.Unmarshal(raw, &m) == nil {
		keys := make([]string, 0, len(m))
		for k := range m {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		parts := make([]string, len(keys))
		for i, k := range keys {
			parts[i] = k + ": " + m[k]
		}
		return strings.Join(parts, "; ")
	}
	return string(raw)
}

func main() {
	dataDir := envOr("DATA_DIR", "data")
	addr := envOr("ADDR", "127.0.0.1:8090")
	metrika := os.Getenv("METRIKA_ID")
	// The hackathon freezes every submitted link at 29.09 23:59 MSK (organizers'
	// post [898], 22.09): after closeAt the survey takes no writes, so the jury
	// page cannot change after the deadline.
	closeAt, err := time.Parse(time.RFC3339, envOr("CLOSE_AT", "2026-09-29T20:00:00Z"))
	if err != nil {
		log.Fatal("CLOSE_AT: ", err)
	}
	closed := func() bool { return !time.Now().Before(closeAt) }
	if !regexp.MustCompile(`^\d{0,12}$`).MatchString(metrika) {
		log.Fatal("METRIKA_ID must be digits")
	}
	// Results are private (Denis, 24.09): the full page needs ITOGI_KEY in the link, and a
	// school or class gets a link signed for its own ?s= tag that shows only those answers.
	// Without a key the results are switched off entirely.
	itogiKey := os.Getenv("ITOGI_KEY")
	if itogiKey != "" && len(itogiKey) < 16 {
		log.Fatal("ITOGI_KEY must be at least 16 characters")
	}
	tagSig := func(tag string) string {
		m := hmac.New(sha256.New, []byte(itogiKey))
		m.Write([]byte("tag:" + tag))
		return hex.EncodeToString(m.Sum(nil))[:12]
	}

	raw, err := staticFS.ReadFile("static/survey.json")
	if err != nil {
		log.Fatal(err)
	}
	var sv survey
	if err := json.Unmarshal(raw, &sv); err != nil {
		log.Fatal("survey.json: ", err)
	}
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		log.Fatal(err)
	}
	st, err := openStore(filepath.Join(dataDir, "responses.jsonl"))
	if err != nil {
		log.Fatal(err)
	}
	links, err := openLinks(filepath.Join(dataDir, "links.json"))
	if err != nil {
		log.Fatal("links.json: ", err)
	}
	// A whole class on school Wi-Fi shares one IP, so the tight limit is per
	// response and the per-IP ceiling only stops floods.
	perIP := &limiter{n: 3000, hits: map[string][]time.Time{}}
	perID := &limiter{n: 60, hits: map[string][]time.Time{}}

	sub, _ := fs.Sub(staticFS, "static")
	files := http.FileServer(http.FS(sub))
	page := func(name string) http.HandlerFunc {
		b, err := fs.ReadFile(sub, name)
		if err != nil {
			log.Fatal(err)
		}
		b = bytes.Replace(b, []byte("<!--METRIKA-->"), []byte(metrikaSnippet(metrika)), 1)
		return func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Header().Set("Cache-Control", "no-cache")
			w.Write(b)
		}
	}

	mux := http.NewServeMux()
	// The survey lives under a name that says what it is; the bare root and a trailing
	// slash redirect there, keeping ?s= chat tags from links already sent out.
	toSurvey := func(w http.ResponseWriter, r *http.Request) {
		target := surveyPath
		if r.URL.RawQuery != "" {
			target += "?" + r.URL.RawQuery
		}
		http.Redirect(w, r, target, http.StatusFound)
	}
	mux.HandleFunc("GET /{$}", toSurvey)
	mux.HandleFunc("GET "+surveyPath+"/{$}", toSurvey)
	mux.HandleFunc("GET "+surveyPath, page("index.html"))
	// visible returns the responses a results request may see: all of them for the key,
	// one tag's for a signed tag link, nothing otherwise.
	visible := func(r *http.Request) ([]response, bool) {
		if itogiKey == "" {
			return nil, false
		}
		q := r.URL.Query()
		if k := q.Get("k"); k != "" && hmac.Equal([]byte(k), []byte(itogiKey)) {
			return st.public(&sv), true
		}
		// A shareable sample (Denis, 24.09): half of all answers, chosen by the parity of the
		// hashed id — unrelated to what anyone answered, and stable as new answers arrive.
		// The page says it is a sample; it does not pretend to be everyone.
		half := func(rs response) bool { return strings.IndexByte("02468ace", rs.ID[len(rs.ID)-1]) >= 0 }
		if v := q.Get("v"); v != "" && hmac.Equal([]byte(v), []byte(tagSig("*half"))) {
			var out []response
			for _, rs := range st.public(&sv) {
				if half(rs) {
					out = append(out, rs)
				}
			}
			return out, true
		}
		// The same sample inside one tag: h=tag.sig shows half of that tag's answers.
		if tag, sig, ok := strings.Cut(q.Get("h"), "."); ok && tag != "" && srcRe.MatchString(tag) && hmac.Equal([]byte(sig), []byte(tagSig("*half:"+tag))) {
			var out []response
			for _, rs := range st.public(&sv) {
				if rs.Src == tag && half(rs) {
					out = append(out, rs)
				}
			}
			return out, true
		}
		tag, sig, ok := strings.Cut(q.Get("t"), ".")
		if !ok || tag == "" || !srcRe.MatchString(tag) || !hmac.Equal([]byte(sig), []byte(tagSig(tag))) {
			return nil, false
		}
		var out []response
		for _, rs := range st.public(&sv) {
			if rs.Src == tag {
				out = append(out, rs)
			}
		}
		return out, true
	}
	isTeam := func(r *http.Request) bool {
		k := r.URL.Query().Get("k")
		return itogiKey != "" && k != "" && hmac.Equal([]byte(k), []byte(itogiKey))
	}
	// Failed key or code guesses are limited per IP, so links cannot be enumerated.
	guesses := &limiter{n: 30, hits: map[string][]time.Time{}}
	deny := func(w http.ResponseWriter, r *http.Request) {
		if !guesses.allow(clientIP(r)) {
			http.Error(w, "too many requests", http.StatusTooManyRequests)
			return
		}
		http.NotFound(w, r)
	}

	// The team page gets the report, research, links and raw-data blocks plus their code;
	// a school or partner page gets the same file with those blocks cut out on the server.
	itogiTeam, itogiTag := itogiPages()
	mux.HandleFunc("GET /itogi", func(w http.ResponseWriter, r *http.Request) {
		if _, ok := visible(r); !ok {
			deny(w, r)
			return
		}
		b := itogiTag
		if isTeam(r) {
			b = itogiTeam
		}
		writePrivate(w, b)
	})
	mux.HandleFunc("GET /api/changes", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		b, _ := privateFS.ReadFile("private/changes.json")
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		w.Write(b)
	})

	// Shortlinks: /s/{tag} opens the survey with that tag; /r/{code} opens that tag's results.
	mux.HandleFunc("GET /s/{tag}", func(w http.ResponseWriter, r *http.Request) {
		tag := r.PathValue("tag")
		if tag == "" || !srcRe.MatchString(tag) {
			http.NotFound(w, r)
			return
		}
		http.Redirect(w, r, surveyPath+"?s="+tag, http.StatusFound)
	})
	mux.HandleFunc("GET /r/{code}", func(w http.ResponseWriter, r *http.Request) {
		l, ok := links.byCode(r.PathValue("code"))
		if !ok || itogiKey == "" {
			deny(w, r)
			return
		}
		w.Header().Set("X-Robots-Tag", "noindex")
		http.Redirect(w, r, "/itogi?t="+l.Tag+"."+tagSig(l.Tag), http.StatusFound)
	})

	// Admin: the team's list of links, same key as the full results.
	adminPage := inlineScript(readPrivate("admin.html"), "<!--ADMINJS-->", readPrivate("admin.js"))
	mux.HandleFunc("GET /admin", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		writePrivate(w, adminPage)
	})

	type linkView struct {
		link
		tagStat
		Results string `json:"results"`
		Half    string `json:"half"`
		Known   bool   `json:"known"`
	}
	mux.HandleFunc("GET /api/links", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		stats := st.tagStats()
		out := []linkView{}
		seen := map[string]bool{}
		for _, l := range links.all() {
			seen[l.Tag] = true
			out = append(out, linkView{link: l, tagStat: stats[l.Tag], Results: "/itogi?t=" + l.Tag + "." + tagSig(l.Tag), Half: "/itogi?h=" + l.Tag + "." + tagSig("*half:"+l.Tag), Known: true})
		}
		// Tags that got answers but were never registered (typed by hand, old links) still show up.
		for tag, s := range stats {
			if !seen[tag] {
				v := linkView{link: link{Tag: tag}, tagStat: s}
				if tag != "" {
					v.Results = "/itogi?t=" + tag + "." + tagSig(tag)
				}
				out = append(out, v)
			}
		}
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		json.NewEncoder(w).Encode(out)
	})
	mux.HandleFunc("POST /api/links", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		var body struct {
			Tag      string  `json:"tag"`
			Name     *string `json:"name"`
			Archived *bool   `json:"archived"`
			Update   bool    `json:"update"`
		}
		if json.NewDecoder(http.MaxBytesReader(w, r.Body, 2048)).Decode(&body) != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		var l link
		var err error
		if body.Update {
			l, err = links.update(body.Tag, body.Name, body.Archived)
		} else {
			name := ""
			if body.Name != nil {
				name = *body.Name
			}
			l, err = links.add(strings.ToLower(strings.TrimSpace(body.Tag)), name)
		}
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(l)
	})

	mux.HandleFunc("GET /api/review", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		json.NewEncoder(w).Encode(st.review(&sv))
	})
	mux.HandleFunc("POST /api/review", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		var body struct {
			IDs      []string `json:"ids"`
			Excluded bool     `json:"excluded"`
		}
		if json.NewDecoder(http.MaxBytesReader(w, r.Body, 64*1024)).Decode(&body) != nil || len(body.IDs) == 0 || len(body.IDs) > 2000 {
			http.Error(w, "bad request", http.StatusBadRequest)
			return
		}
		n, err := st.setExcluded(body.IDs, body.Excluded)
		if err != nil {
			http.Error(w, "save failed", http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]int{"changed": n})
	})

	mux.HandleFunc("GET /api/views", func(w http.ResponseWriter, r *http.Request) {
		if !isTeam(r) {
			deny(w, r)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]string{"half": "/itogi?v=" + tagSig("*half")})
	})

	mux.HandleFunc("GET /api/taglink", func(w http.ResponseWriter, r *http.Request) {
		k, tag := r.URL.Query().Get("k"), r.URL.Query().Get("s")
		if itogiKey == "" || !hmac.Equal([]byte(k), []byte(itogiKey)) || tag == "" || !srcRe.MatchString(tag) {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]string{
			"survey":  surveyPath + "?s=" + tag,
			"results": "/itogi?t=" + tag + "." + tagSig(tag),
		})
	})
	mux.HandleFunc("GET /privacy", page("privacy.html"))
	mux.Handle("GET /", files)
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok")) })

	mux.HandleFunc("GET /api/status", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		json.NewEncoder(w).Encode(map[string]any{"open": !closed(), "closeAt": closeAt})
	})

	mux.HandleFunc("POST /api/r", func(w http.ResponseWriter, r *http.Request) {
		if closed() {
			http.Error(w, "survey closed", http.StatusGone)
			return
		}
		if !perIP.allow(clientIP(r)) {
			http.Error(w, "slow down", http.StatusTooManyRequests)
			return
		}
		var resp response
		dec := json.NewDecoder(http.MaxBytesReader(w, r.Body, 32*1024))
		if err := dec.Decode(&resp); err != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		if !perID.allow(resp.ID) {
			http.Error(w, "slow down", http.StatusTooManyRequests)
			return
		}
		if err := sv.validate(&resp); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		if err := st.save(&resp); err != nil {
			log.Print("save: ", err)
			http.Error(w, "save failed", http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	})

	mux.HandleFunc("POST /api/r/delete", func(w http.ResponseWriter, r *http.Request) {
		if closed() {
			http.Error(w, "survey closed", http.StatusGone)
			return
		}
		if !perIP.allow(clientIP(r)) {
			http.Error(w, "slow down", http.StatusTooManyRequests)
			return
		}
		var body struct {
			ID string `json:"id"`
		}
		if json.NewDecoder(http.MaxBytesReader(w, r.Body, 1024)).Decode(&body) != nil || !idRe.MatchString(body.ID) {
			http.Error(w, "bad id", http.StatusBadRequest)
			return
		}
		ok, err := st.remove(body.ID)
		if err != nil {
			log.Print("delete: ", err)
			http.Error(w, "delete failed", http.StatusInternalServerError)
			return
		}
		if !ok {
			http.Error(w, "not found", http.StatusNotFound)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	})

	mux.HandleFunc("GET /api/responses", func(w http.ResponseWriter, r *http.Request) {
		list, ok := visible(r)
		if !ok {
			deny(w, r)
			return
		}
		if list == nil {
			list = []response{}
		}
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Robots-Tag", "noindex")
		json.NewEncoder(w).Encode(list)
	})

	mux.HandleFunc("GET /itogi/otvety.csv", func(w http.ResponseWriter, r *http.Request) {
		// Raw rows are the team's only: school and partner links get charts, not a download.
		list, ok := visible(r)
		if !ok || !isTeam(r) {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/csv; charset=utf-8")
		w.Header().Set("Content-Disposition", `attachment; filename="finansovaya-gramotnost-otvety.csv"`)
		w.Write([]byte{0xEF, 0xBB, 0xBF}) // BOM: Excel opens UTF-8 Cyrillic correctly
		cw := csv.NewWriter(w)
		ids := sv.order()
		head := []string{"id", "начат_utc", "обновлён_utc", "завершён", "ветка", "источник"}
		for _, id := range ids {
			head = append(head, id+" · "+sv.Questions[id].Q)
		}
		cw.Write(head)
		for _, rs := range list {
			done := "нет"
			if rs.Done {
				done = "да"
			}
			row := []string{rs.ID, rs.Created.Format(time.RFC3339), rs.Updated.Format(time.RFC3339), done, rs.Branch, rs.Src}
			for _, id := range ids {
				v := ""
				if a, ok := rs.Answers[id]; ok {
					v = cell(a)
				}
				row = append(row, v)
			}
			cw.Write(row)
		}
		cw.Flush()
	})

	log.Printf("opros listening on %s (metrika=%q, results key set: %v, %d responses, closes %s)", addr, metrika, itogiKey != "", len(st.byID), closeAt.Format(time.RFC3339))
	log.Fatal(http.ListenAndServe(addr, headers(mux)))
}

func headers(h http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Referrer-Policy", "strict-origin-when-cross-origin")
		w.Header().Set("Content-Security-Policy",
			"default-src 'self'; script-src 'self' 'unsafe-inline' https://mc.yandex.ru https://mc.yandex.com https://yastatic.net; "+
				"img-src 'self' data: https://mc.yandex.ru https://mc.yandex.com; connect-src 'self' https://mc.yandex.ru https://mc.yandex.com wss://mc.yandex.ru; "+
				"frame-src blob: https://mc.yandex.ru https://mc.yandex.com; child-src blob: https://mc.yandex.ru https://mc.yandex.com; "+
				"style-src 'self' 'unsafe-inline'; font-src 'self'; frame-ancestors 'none'")
		h.ServeHTTP(w, r)
	})
}

// metrikaSnippet is the standard Yandex Metrica tag with Webvisor switched off:
// session recording of children is not something we want to collect.
func readPrivate(name string) []byte {
	b, err := privateFS.ReadFile("private/" + name)
	if err != nil {
		log.Fatal(err)
	}
	return b
}

// inlineScript puts team code straight into the page, so it is never a public file.
func inlineScript(page []byte, marker string, js []byte) []byte {
	if bytes.Contains(js, []byte("</script")) {
		log.Fatal("inline script must not contain </script")
	}
	return bytes.Replace(page, []byte(marker), append(append([]byte("<script>"), js...), []byte("</script>")...), 1)
}

var teamBlock = regexp.MustCompile(`(?s)<!--TEAM-->.*?<!--/TEAM-->`)

// itogiPages builds the results page twice: whole for the team, and with every
// <!--TEAM--> block removed for school and partner links.
func itogiPages() (team, tag []byte) {
	page := bytes.Replace(readPrivate("itogi.html"), []byte("<!--METRIKA-->"), nil, 1)
	team = inlineScript(page, "<!--TEAMJS-->", readPrivate("itogi-team.js"))
	tag = bytes.Replace(teamBlock.ReplaceAll(page, nil), []byte("<!--TEAMJS-->"), nil, 1)
	return team, tag
}

// writePrivate serves a private page: no Metrica (the key sits in the URL and would land
// in visit reports), no search indexing, no caching.
func writePrivate(w http.ResponseWriter, b []byte) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Robots-Tag", "noindex")
	w.Write(b)
}

func metrikaSnippet(id string) string {
	if id == "" {
		return ""
	}
	return `<script>(function(m,e,t,r,i,k,a){m[i]=m[i]||function(){(m[i].a=m[i].a||[]).push(arguments)};` +
		`m[i].l=1*new Date();for(var j=0;j<document.scripts.length;j++){if(document.scripts[j].src===r){return;}}` +
		`k=e.createElement(t),a=e.getElementsByTagName(t)[0],k.async=1,k.src=r,a.parentNode.insertBefore(k,a)})` +
		`(window,document,"script","https://mc.yandex.ru/metrika/tag.js?id=` + id + `","ym");` +
		// Webvisor stays off whatever the counter settings say: /privacy promises no screen recording.
		`ym(` + id + `,"init",{ssr:true,clickmap:true,trackLinks:true,accurateTrackBounce:true,webvisor:false,referrer:document.referrer,url:location.href});` +
		`window.METRIKA_ID=` + id + `;</script>`
}

func envOr(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}
