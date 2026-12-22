// Command release publishes an exported ManyTime.app as a GitLab release.
//
// Run it from the ManyTime repo:
//
//	go run scripts/release/main.go "Versions/ManyTime 1.7.0/ManyTime.app"
//	go run scripts/release/main.go -publish -notes "* Fixed a thing" "Versions/ManyTime 1.7.0/ManyTime.app"
//
// Without -publish it only runs the checks. With -publish it zips the app,
// uploads the zip, creates the tag and release, downloads the zip again the way
// Homebrew will, and prints the lines to change in the cask.
//
// It needs macOS and glab, signed in with `glab auth login`. It never replaces
// an existing tag, release or uploaded file, so it is safe to run again after a
// failure.
package main

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"hash/crc32"
	"io"
	"io/fs"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

const (
	appName     = "ManyTime"
	bundleID    = "com.dmurtari.ManyTime"
	gitlabHost  = "gitlab.com"
	projectPath = "dmurtari/ManyTime"
	mainBranch  = "main"
	pbxproj     = "ManyTime.xcodeproj/project.pbxproj"
)

// webURL is a variable so that a test build can point it elsewhere.
var webURL = "https://" + gitlabHost

var versionPattern = regexp.MustCompile(`^\d+\.\d+\.\d+$`)

func main() {
	publish := flag.Bool("publish", false, "publish the release (default: only run the checks)")
	notes := flag.String("notes", "", "release notes, in Markdown")
	notesFile := flag.String("notes-file", "", "read the release notes from this file")
	commit := flag.String("commit", "HEAD", "the commit the app was built from")
	flag.Usage = func() {
		fmt.Fprintln(os.Stderr, "Usage: go run scripts/release/main.go [flags] path/to/ManyTime.app")
		flag.PrintDefaults()
	}
	flag.Parse()
	if flag.NArg() != 1 {
		flag.Usage()
		os.Exit(2)
	}

	if err := run(flag.Arg(0), *commit, *notes, *notesFile, *publish); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}

func run(app, commitish, notes, notesFile string, publish bool) error {
	for _, tool := range []string{"git", "glab", "ditto", "plutil"} {
		if _, err := exec.LookPath(tool); err != nil {
			return fmt.Errorf("%s is not installed", tool)
		}
	}
	notes, err := readNotes(notes, notesFile)
	if err != nil {
		return err
	}
	if publish && notes == "" {
		return errors.New("add release notes with -notes or -notes-file")
	}

	// Tab completion adds a trailing slash, which would put the zip inside the app.
	app = filepath.Clean(app)
	version, err := appVersion(app)
	if err != nil {
		return err
	}
	sha, err := checkCommit(commitish, version)
	if err != nil {
		return err
	}
	project, err := getProject()
	if err != nil {
		return err
	}
	releases, err := listReleases(project.ID)
	if err != nil {
		return err
	}
	for _, r := range releases {
		if r.TagName == version {
			return fmt.Errorf("%s is already released on GitLab", version)
		}
	}
	if err := checkTag(version, sha); err != nil {
		return err
	}

	subject, err := output("git", "log", "-1", "--format=%h %s", sha)
	if err != nil {
		return err
	}
	zipPath := filepath.Join(filepath.Dir(app), fmt.Sprintf("%s-%s.zip", appName, version))
	fmt.Printf("Version:  %s\nCommit:   %s\nZip:      %s\nProject:  %s/%s\n",
		version, subject, zipPath, webURL, projectPath)

	if !publish {
		if len(releases) > 0 {
			printChanges(releases[0].TagName, sha)
		}
		fmt.Println("\nAll checks passed. Nothing was changed. Add -publish and -notes to release it.")
		return nil
	}

	// Everything above only reads. From here on, things change.
	if err := makeZip(app, zipPath); err != nil {
		return err
	}
	sum, err := fileSHA256(zipPath)
	if err != nil {
		return err
	}
	if err := upload(project.ID, version, zipPath, sum); err != nil {
		return err
	}
	if err := createRelease(project.ID, version, sha, notes, filepath.Base(zipPath)); err != nil {
		return err
	}
	fmt.Printf("Released: %s/%s/-/releases/%s\n", webURL, projectPath, version)

	if err := checkDownload(version, filepath.Base(zipPath), sum); err != nil {
		return fmt.Errorf("the release exists, but don't update the cask yet: %w", err)
	}
	fmt.Println("Checked:  the public download matches the zip")
	fmt.Printf("\nIn homebrew-tap/Casks/manytime.rb, set:\n\n  version %q\n  sha256 %q\n", version, sum)
	return nil
}

func readNotes(notes, file string) (string, error) {
	if file == "" {
		return strings.TrimSpace(notes), nil
	}
	if notes != "" {
		return "", errors.New("use -notes or -notes-file, not both")
	}
	b, err := os.ReadFile(file)
	return strings.TrimSpace(string(b)), err
}

// ---------------------------------------------------------------- the app

func appVersion(app string) (string, error) {
	if filepath.Base(app) != appName+".app" {
		return "", fmt.Errorf("%q is not a path to %s.app", app, appName)
	}
	plist := filepath.Join(app, "Contents", "Info.plist")
	if _, err := os.Stat(plist); err != nil {
		return "", err
	}
	id, err := output("plutil", "-extract", "CFBundleIdentifier", "raw", plist)
	if err != nil {
		return "", err
	}
	if id != bundleID {
		return "", fmt.Errorf("the app's bundle ID is %q, expected %q", id, bundleID)
	}
	version, err := output("plutil", "-extract", "CFBundleShortVersionString", "raw", plist)
	if err != nil {
		return "", err
	}
	if !versionPattern.MatchString(version) {
		return "", fmt.Errorf("the app's version is %q, expected something like 1.7.0", version)
	}
	return version, nil
}

// makeZip zips the app, or reuses a zip that is already there. Either way the
// zip must hold exactly the files that are in the app.
func makeZip(app, zipPath string) error {
	_, err := os.Stat(zipPath)
	switch {
	case err == nil:
		fmt.Println("Reusing:  the zip that is already there, if it matches the app")
	case errors.Is(err, fs.ErrNotExist):
		// ditto keeps symlinks, resource forks and signatures intact.
		if _, err := output("ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", app, zipPath); err != nil {
			return err
		}
	default:
		return err
	}
	if err := compareZip(app, zipPath); err != nil {
		return fmt.Errorf("%s doesn't match the app (delete it to make a new one): %w", zipPath, err)
	}
	return nil
}

func compareZip(app, zipPath string) error {
	r, err := zip.OpenReader(zipPath)
	if err != nil {
		return err
	}
	defer r.Close()

	zipped := map[string]*zip.File{}
	for _, f := range r.File {
		if !f.FileInfo().IsDir() && !strings.HasPrefix(f.Name, "__MACOSX/") {
			zipped[f.Name] = f
		}
	}
	err = filepath.WalkDir(app, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() {
			return err
		}
		rel, err := filepath.Rel(filepath.Dir(app), path)
		if err != nil {
			return err
		}
		name := filepath.ToSlash(rel)
		f, ok := zipped[name]
		if !ok {
			return fmt.Errorf("%s is missing from the zip", name)
		}
		delete(zipped, name)

		var content []byte
		if d.Type()&fs.ModeSymlink != 0 {
			target, err := os.Readlink(path)
			if err != nil {
				return err
			}
			content = []byte(target)
		} else if content, err = os.ReadFile(path); err != nil {
			return err
		}
		if crc32.ChecksumIEEE(content) != f.CRC32 {
			return fmt.Errorf("%s is different in the zip", name)
		}
		return nil
	})
	if err != nil {
		return err
	}
	for name := range zipped {
		return fmt.Errorf("%s is only in the zip", name)
	}
	return nil
}

func fileSHA256(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	return readerSHA256(f)
}

func readerSHA256(r io.Reader) (string, error) {
	h := sha256.New()
	if _, err := io.Copy(h, r); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

// ---------------------------------------------------------------- git

// checkCommit makes sure the tag will land on a pushed commit whose Xcode
// project has the same version as the app. It returns the full commit hash.
func checkCommit(commitish, version string) (string, error) {
	remote, err := output("git", "remote", "get-url", "origin")
	if err != nil {
		return "", err
	}
	if !strings.HasSuffix(strings.TrimSuffix(remote, ".git"), projectPath) || !strings.Contains(remote, gitlabHost) {
		return "", fmt.Errorf("origin is not %s/%s. Run this from the %s repo", gitlabHost, projectPath, appName)
	}
	if commitish == "HEAD" {
		dirty, err := output("git", "status", "--porcelain", "--untracked-files=no")
		if err != nil {
			return "", err
		}
		if dirty != "" {
			return "", errors.New("there are uncommitted changes. Commit them, or name the commit you built with -commit")
		}
	}
	sha, err := output("git", "rev-parse", "--verify", "--quiet", "--end-of-options", commitish+"^{commit}")
	if err != nil {
		return "", fmt.Errorf("there is no commit %q", commitish)
	}
	if _, err := output("git", "fetch", "--quiet", "origin"); err != nil {
		return "", err
	}
	if err := exec.Command("git", "merge-base", "--is-ancestor", sha, "origin/"+mainBranch).Run(); err != nil {
		return "", fmt.Errorf("commit %.7s is not on origin/%s. Push it first", sha, mainBranch)
	}
	project, err := output("git", "show", sha+":"+pbxproj)
	if err != nil {
		return "", err
	}
	if !strings.Contains(project, "MARKETING_VERSION = "+version+";") {
		return "", fmt.Errorf("the app is %s, but the Xcode project at commit %.7s has a different version. "+
			"Commit and push the version change, or name the right commit with -commit", version, sha)
	}
	return sha, nil
}

// checkTag allows a missing tag, or one that is already on the right commit.
func checkTag(version, sha string) error {
	out, err := output("git", "ls-remote", "origin", "refs/tags/"+version, "refs/tags/"+version+"^{}")
	if err != nil {
		return err
	}
	if out == "" {
		return nil
	}
	// For an annotated tag, the last line (^{}) is the commit it points to.
	lines := strings.Split(out, "\n")
	if tagged := strings.Fields(lines[len(lines)-1])[0]; tagged != sha {
		return fmt.Errorf("tag %s already exists on commit %.7s, not %.7s", version, tagged, sha)
	}
	return nil
}

func printChanges(lastTag, sha string) {
	changes, err := output("git", "log", "--format=  * %s", lastTag+".."+sha, "--")
	if err == nil && changes != "" {
		fmt.Printf("\nCommits since %s:\n%s\n", lastTag, changes)
	}
}

// ---------------------------------------------------------------- GitLab

type project struct {
	ID         int    `json:"id"`
	Visibility string `json:"visibility"`
}

type release struct {
	TagName string `json:"tag_name"`
}

func getProject() (project, error) {
	var p project
	if err := api(&p, "projects/"+strings.ReplaceAll(projectPath, "/", "%2F")); err != nil {
		return p, err
	}
	if p.ID == 0 {
		return p, errors.New("GitLab did not return the project")
	}
	if p.Visibility != "public" {
		return p, fmt.Errorf("%s is %s on GitLab, so Homebrew could not download from it", projectPath, p.Visibility)
	}
	return p, nil
}

// listReleases returns the newest 100 releases, newest first.
func listReleases(id int) ([]release, error) {
	var rs []release
	err := api(&rs, fmt.Sprintf("projects/%d/releases?per_page=100", id))
	return rs, err
}

func packageFile(id int, version, name string) string {
	return fmt.Sprintf("projects/%d/packages/generic/%s/%s/%s", id, appName, version, name)
}

// uploadedSHA256 returns the hash of a file already in the package registry,
// or "" if there is none.
func uploadedSHA256(id int, version, name string) (string, error) {
	var packages []struct {
		ID      int    `json:"id"`
		Name    string `json:"name"`
		Version string `json:"version"`
	}
	err := api(&packages, fmt.Sprintf(
		"projects/%d/packages?package_type=generic&package_name=%s&package_version=%s", id, appName, version))
	if err != nil {
		return "", err
	}
	for _, p := range packages {
		if p.Name != appName || p.Version != version {
			continue
		}
		var files []struct {
			ID     int    `json:"id"`
			Name   string `json:"file_name"`
			SHA256 string `json:"file_sha256"`
		}
		if err := api(&files, fmt.Sprintf("projects/%d/packages/%d/package_files?per_page=100", id, p.ID)); err != nil {
			return "", err
		}
		newest, sum := -1, ""
		for _, f := range files {
			if f.Name == name && f.ID > newest {
				newest, sum = f.ID, f.SHA256
			}
		}
		if newest >= 0 && sum == "" {
			return "", fmt.Errorf("GitLab has %s but reports no checksum for it", name)
		}
		return sum, nil
	}
	return "", nil
}

func upload(id int, version, zipPath, sum string) error {
	name := filepath.Base(zipPath)
	have, err := uploadedSHA256(id, version, name)
	if err != nil {
		return err
	}
	if have == "" {
		err := api(nil, packageFile(id, version, name),
			"-X", "PUT", "-H", "Content-Type: application/octet-stream", "--input", zipPath)
		if err != nil {
			return err
		}
		if have, err = uploadedSHA256(id, version, name); err != nil {
			return err
		}
	}
	if have != sum {
		return fmt.Errorf("the %s on GitLab has sha256 %q, but yours has %q. "+
			"Delete the %s package under Deploy > Package registry, then run this again", name, have, sum, version)
	}
	fmt.Println("Uploaded:", name)
	return nil
}

func createRelease(id int, version, sha, notes, zipName string) error {
	body, err := json.Marshal(map[string]any{
		"tag_name":    version,
		"ref":         sha,
		"name":        version,
		"description": notes,
		"assets": map[string]any{"links": []map[string]string{{
			"name": zipName,
			"url":  fmt.Sprintf("https://%s/api/v4/%s", gitlabHost, packageFile(id, version, zipName)),
			// This makes the /-/releases/<version>/downloads/<zip> address
			// that the Homebrew cask uses.
			"direct_asset_path": "/" + zipName,
			"link_type":         "package",
		}}},
	})
	if err != nil {
		return err
	}
	f, err := os.CreateTemp("", "release-*.json")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	if _, err := f.Write(body); err != nil {
		return err
	}
	if err := f.Close(); err != nil {
		return err
	}

	var created release
	err = api(&created, fmt.Sprintf("projects/%d/releases", id),
		"-X", "POST", "-H", "Content-Type: application/json", "--input", f.Name())
	if err != nil {
		return err
	}
	if created.TagName != version {
		return errors.New("GitLab did not confirm the release")
	}
	return nil
}

// checkDownload fetches the zip without signing in, as Homebrew does.
func checkDownload(version, zipName, sum string) error {
	url := fmt.Sprintf("%s/%s/-/releases/%s/downloads/%s", webURL, projectPath, version, zipName)
	client := &http.Client{Timeout: 2 * time.Minute}
	resp, err := client.Get(url)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("%s answered %s", url, resp.Status)
	}
	got, err := readerSHA256(resp.Body)
	if err != nil {
		return err
	}
	if got != sum {
		return fmt.Errorf("%s has sha256 %s, expected %s", url, got, sum)
	}
	return nil
}

// api calls GitLab through glab, which holds the login, and decodes the JSON
// answer into out unless out is nil.
func api(out any, endpoint string, args ...string) error {
	args = append([]string{"api", "--hostname", gitlabHost, endpoint}, args...)
	answer, err := output("glab", args...)
	if err != nil {
		return err
	}
	if out == nil {
		return nil
	}
	if err := json.Unmarshal([]byte(answer), out); err != nil {
		return fmt.Errorf("unexpected answer from GitLab for %s: %w", endpoint, err)
	}
	return nil
}

// output runs a command and returns what it printed, without the last newline.
func output(name string, args ...string) (string, error) {
	var stdout, stderr bytes.Buffer
	cmd := exec.Command(name, args...)
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	if err := cmd.Run(); err != nil {
		detail := strings.TrimSpace(stderr.String())
		if detail == "" {
			detail = err.Error()
		}
		return "", fmt.Errorf("%s %s: %s", name, args[0], detail)
	}
	return strings.TrimRight(stdout.String(), "\r\n"), nil
}
