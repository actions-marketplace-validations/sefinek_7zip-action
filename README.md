# 📦 Pack with 7-Zip
A small GitHub Action that creates ZIP and 7z archives with [7-Zip](https://github.com/ip7z/7zip) and can publish them in a GitHub release.

- Works on GitHub-hosted Linux, Windows and macOS runners (x64 and ARM64).
- Comes with 7-Zip included, so it downloads nothing at run time and does not depend on what is installed on the runner. The current version is in [bin/version.txt](bin/version.txt).
- The 7-Zip files come from the official release. The tests check that they are identical to it.
- Has no npm dependencies. A few short [PowerShell scripts](scripts) do the work.
- Tests every archive it creates. An empty archive or a 7-Zip warning, such as a missing file, fails the step.


## 🚀 Usage
```yaml
- uses: actions/checkout@v7

- name: Pack
  id: pack
  uses: sefinek/7zip-action@v1
  with:
    source: public/resources
    destination: resources.zip

- run: echo "${{ steps.pack.outputs.sha256 }}"
```

Only selected files, without debug symbols:
```yaml
- uses: sefinek/7zip-action@v1
  with:
    source: build
    destination: artifacts/app.7z
    format: 7z
    files: |
      app.exe
      locales
    exclude: |
      *.pdb
```

Encrypted archive with additional 7-Zip switches:
```yaml
- uses: sefinek/7zip-action@v1
  with:
    source: build
    destination: app.7z
    format: 7z
    password: ${{ secrets.ARCHIVE_PASSWORD }}
    args: |
      -mmt=2
      -md=128m
```

A complete workflow that packs a folder and creates a release after a tag is pushed:
```yaml
name: Release

on:
  push:
    tags:
      - 'v*'

permissions:
  contents: write

jobs:
  release:
    runs-on: ubuntu-latest

    steps:
      - uses: actions/checkout@v7

      - name: Pack and release
        uses: sefinek/7zip-action@v1
        with:
          source: public/resources
          destination: resources.zip
          release: true
```


## ⚙️ Inputs
| Name          | Default  | Description                                                                          |
|---------------|----------|--------------------------------------------------------------------------------------|
| `destination` | required | Path of the archive. An existing file is replaced.                                   |
| `source`      | `.`      | Folder whose contents are packed. The folder itself is not added to the archive.     |
| `files`       | `.`      | Files, folders or wildcards inside `source`, one per line. `.` means everything.     |
| `exclude`     |          | Names or wildcards to skip in every subfolder, one per line.                         |
| `format`      | `zip`    | `zip` or `7z`.                                                                       |
| `create-7z`   | `true`   | Also creates a 7z archive next to a ZIP archive, for example `app.7z` for `app.zip`. |
| `level`       | `7`      | Compression level from `0` (none) to `9` (best).                                     |
| `password`    |          | Encrypts the archive with AES-256. Printable ASCII characters only.                  |
| `args`        |          | Additional 7-Zip switches, one per line.                                             |

Paths are relative to the workspace (`GITHUB_WORKSPACE`). Hidden files are packed too, so exclude `.git` when you pack a whole repository.

### Additional 7z archive
With the default `zip` format, the action also creates a smaller 7z archive with the same name and content, and attaches it to the release. An existing file with that name is replaced. Set `create-7z` to `false` if you need only the ZIP archive.

The `password`, `level`, `exclude` and `args` inputs apply to both archives. If a switch in `args` works only with ZIP, set `create-7z` to `false`. If it works only with 7z, such as `-md=128m` or `-ms=off`, set `format` to `7z`.

### Password
- The password is sent to 7-Zip through standard input, so it does not appear in the process list.
- Always pass the password from a secret. GitHub prints action inputs in the log before the action starts, so a password written directly in the workflow is visible there.
- 7z archives hide file names too. In ZIP archives, file names stay visible.
- Some programs cannot open ZIP archives encrypted with AES-256. 7-Zip can.
- An empty password, for example from a missing secret, creates an unencrypted archive. The log says whether the archive is encrypted.

### Additional switches
`args` accepts [7-Zip switches](https://7-zip.opensource.jp/chm/cmdline/switches/index.htm) and is applied last, so it can override the defaults. Some useful ones:

| Switch     | Effect                                                                                     |
|------------|--------------------------------------------------------------------------------------------|
| `-mmt=2`   | Limits the number of CPU threads. By default, 7-Zip chooses it automatically.              |
| `-md=128m` | Only with `format: 7z`. Uses a larger dictionary. Packing and unpacking need more memory.  |
| `-ms=off`  | Only with `format: 7z`. Single files unpack faster, but the archive is larger.             |
| `-snl`     | Stores symbolic links as links instead of the files they point to.                         |
| `-stl`     | Sets the archive date to the date of the newest file.                                      |

Switches that change the archive path, format or number of files are rejected: `-t`, `-v`, `-u`, `-ai`, `-an`, `-ax`, `-sa`, `-si`, `-so`, `-sfx` and `-seml`. `-sdel` is rejected too, because it deletes the source files before the archive is tested. Use the `password` input instead of `-p`.


## 📤 Outputs
| Name          | Description                                   |
|---------------|-----------------------------------------------|
| `path`        | Absolute path of the archive.                 |
| `size`        | Size of the archive in bytes.                 |
| `sha256`      | SHA-256 checksum of the archive in lowercase. |
| `path-7z`     | Absolute path of the additional 7z archive.   |
| `size-7z`     | Size of the additional 7z archive in bytes.   |
| `sha256-7z`   | SHA-256 checksum of the additional archive.   |
| `release-tag` | Tag of the created release.                   |
| `release-url` | URL of the created release.                   |

The outputs with the `-7z` suffix are empty when the additional archive is not created.


## 🏷️ Creating a release
Set `release` to `true` to create a GitHub release with the archive attached. The job needs the `contents: write` permission. Release notes are always generated by GitHub.

| Name                 | Default        | Description                                                                       |
|----------------------|----------------|-----------------------------------------------------------------------------------|
| `release`            | `false`        | Creates a release.                                                                |
| `release-tag`        | see below      | Tag of the release. If it does not exist, it is created on the current commit.    |
| `release-title`      |                | Title of the release. Generated by GitHub when empty.                             |
| `release-banner`     |                | Markdown text shown as a GitHub alert at the top of the notes.                    |
| `release-banner-type`| `note`         | Type of the alert: `note`, `tip`, `important`, `warning` or `caution`.            |
| `release-changelog`  |                | Changelog whose section for the released version is added to the notes.            |
| `release-notes-file` |                | File whose whole text is added to the notes. Cannot be used with a changelog.     |
| `release-files`      |                | Additional files or wildcards to attach, relative to the workspace, one per line. |
| `release-checksums`  | `true`         | Adds a table with SHA-256 checksums of all attached files to the notes.           |
| `release-draft`      | `false`        | Saves the release as a draft.                                                     |
| `release-prerelease` | see below      | Marks the release as a prerelease, `true` or `false`.                             |
| `token`              | `github.token` | Token used to create the release.                                                 |

Without `release-tag`, the action uses the tag that started the workflow. If there is none, it takes the newest version from `release-changelog`.

Without `release-prerelease`, versions with a suffix, such as `v1.2.0-rc.1`, are marked as prereleases.

If the tag already has a release, the step fails and the existing release is not changed. Drafts are created without this check.

GitHub replaces spaces and special characters in the names of attached files, for example `my app.zip` becomes `my.app.zip`. The table with checksums shows the original names, so use simple file names.

### Banner
```yaml
release: true
release-banner-type: warning
release-banner: |
  **This is an example banner.**
  It supports Markdown, such as `code` and links.
```

The action turns the text into a [GitHub alert](https://docs.github.com/en/get-started/writing-on-github/getting-started-with-writing-and-formatting-on-github/basic-writing-and-formatting-syntax#alerts). The example above looks like this in the release notes:
> [!WARNING]
> **This is an example banner.**
> It supports Markdown, such as `code` and links.

### Changelog
```yaml
release: true
release-changelog: CHANGELOG.md
```

The action finds the `##` heading with the version from the tag and adds the text below it, up to the next `##` heading, before the generated notes. The `v` prefix does not matter. The first version number in the heading counts and dates are skipped, so all of these work for the `v1.2.0` tag:
```markdown
## [1.2.0] - 2026-12-28
## 1.2.0
## v1.2.0 (28.12.2026)
## 📥・v1.2.0 (28.12.2026)
## Version 1.2.0 from 28.12.2026
```

If the changelog has no notes for the version, the step fails and no release is created.

You can also release without pushing a tag. In a workflow started with `workflow_dispatch`, the action takes the first version from the top of the changelog and creates the tag, for example `v1.2.0`. Headings without a version, such as `## [Unreleased]`, are skipped.

### Author
GitHub shows the owner of the token as the author of the release, which is `github-actions` by default. To publish releases as yourself, create a [fine-grained personal access token](https://github.com/settings/personal-access-tokens/new) with the **Contents: Read and write** permission for the repository, save it as a secret and pass it in `token`:
```yaml
token: ${{ secrets.RELEASE_TOKEN || github.token }}
```

Without the secret, the release is still created by `github-actions`. Unlike the default token, a personal token also starts other workflows that react to the new release or tag.


## 🖥️ Self-hosted runners and containers
The action requires PowerShell 7.6 or newer (`pwsh`). GitHub-hosted runners already have it. On your own runner or in a container, you may need to install it. Creating a release also requires [GitHub CLI](https://cli.github.com) (`gh`).


## 🔄 7-Zip updates
Once a week, the [Update 7-Zip](.github/workflows/update-7zip.yml) workflow checks for a new version. If the release is at least 7 days old, the workflow downloads it, verifies the SHA-256 checksums, replaces the files in `bin`, opens a pull request and runs the tests on all systems.

Projects that use `@v1` get the new version only after the pull request is merged and a new version is released. To release a version, add it at the top of [CHANGELOG.md](CHANGELOG.md) and run the [Release](.github/workflows/release.yml) workflow. It creates the tag and the release, and moves the `v1` tag, except for prereleases. If the version already has a tag, the workflow fails.

The workflow requires **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests** to be enabled.


## 📑 License
The code of this action is available under the [MIT License](LICENSE).

The `bin` folder contains unmodified files of [7-Zip](https://www.7-zip.org), a separate program by Igor Pavlov. They are covered by other licenses:
- [Linux and macOS](licenses/7-Zip.txt): GNU LGPL, partly with the unRAR restriction, and BSD.
- [Windows](licenses/7-Zip-Extra.txt): GNU LGPL and BSD.
- [Full text of the GNU LGPL 2.1](licenses/LGPL-2.1.txt).

The 7-Zip source code is available in the [official releases](https://github.com/ip7z/7zip/releases), in the `7z<version>-src.tar.xz` file.
