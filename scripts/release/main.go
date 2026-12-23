package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

const project = "projects/90618676" // gitlab.com/dmurtari/ManyTime

func main() {
	log.SetFlags(0)
	if len(os.Args) != 3 {
		log.Fatal(`Usage: go run scripts/release/main.go path/to/ManyTime.app "release notes"`)
	}
	app, notes := filepath.Clean(os.Args[1]), os.Args[2]

	if out, err := exec.Command("xcrun", "stapler", "validate", app).CombinedOutput(); err != nil {
		log.Fatalf("%s is not notarized:\n%s", app, out)
	}

	version := run(nil, "plutil", "-extract", "CFBundleShortVersionString", "raw", filepath.Join(app, "Contents/Info.plist"))
	commit := run(nil, "git", "rev-parse", "HEAD")

	if exec.Command("glab", "api", project+"/releases/"+version).Run() == nil {
		log.Fatalf("%s is already released", version)
	}

	name := "ManyTime-" + version + ".zip"
	zip := filepath.Join(filepath.Dir(app), name)
	run(nil, "ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", app, zip)

	file := project + "/packages/generic/ManyTime/" + version + "/" + name
	run(nil, "glab", "api", file, "-X", "PUT", "-H", "Content-Type: application/octet-stream", "--input", zip)

	release, err := json.Marshal(map[string]any{
		"tag_name":    version,
		"ref":         commit,
		"description": notes,
		"assets": map[string]any{"links": []map[string]string{{
			"name":              name,
			"url":               "https://gitlab.com/api/v4/" + file,
			"direct_asset_path": "/" + name, // the address the Homebrew cask downloads from
			"link_type":         "package",
		}}},
	})
	if err != nil {
		log.Fatal(err)
	}
	run(bytes.NewReader(release), "glab", "api", project+"/releases", "-X", "POST", "-H", "Content-Type: application/json", "--input", "-")

	data, err := os.ReadFile(zip)
	if err != nil {
		log.Fatal(err)
	}
	fmt.Printf("Released https://gitlab.com/dmurtari/ManyTime/-/releases/%s\n\n", version)
	fmt.Printf("  version %q\n  sha256 \"%x\"\n", version, sha256.Sum256(data))
}

func run(stdin io.Reader, name string, args ...string) string {
	cmd := exec.Command(name, args...)
	cmd.Stdin, cmd.Stderr = stdin, os.Stderr
	out, err := cmd.Output()
	if err != nil {
		log.Fatalf("%s failed: %v", name, err)
	}
	return strings.TrimSpace(string(out))
}
