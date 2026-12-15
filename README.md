<p align="center">
  <img src="screenshots/icon.png" width="128" height="128" alt="">
</p>

<h1 align="center">Accounts for Claude Desktop</h1>

<p align="center">
  Use several Claude accounts on one Mac, side by side.<br>
  Each one signs in on its own and gets its own icon, with the company's logo as a badge.
</p>

<p align="center">
  <a href="https://github.com/luigiplr/accounts-for-claude-desktop/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; macOS 14 or later &nbsp;·&nbsp; Free and open source
</p>

<p align="center">
  <img src="screenshots/accounts.png" width="760" alt="The main window: a fanned stack of Claude icons with company badges on the left, and a list of accounts (Personal, Lumen Studio, Northwind), each with an Open button, on the right">
</p>

## Why

Claude Desktop signs in to one account at a time. If you have a personal account and a work one, or one per client, switching means signing out and back in, and you can't have two open at once.

This app gives each account its own copy of Claude Desktop with its own sign-in, chats, settings and connectors. They can all be open at the same time, and the logo on each icon tells you which is which, in the Dock, in Spotlight and while they're running.

## Adding an account

Click **Add Account** and type a name. If it's a company, the app looks up its logo on the company's website and shows what it finds. Pick one, or use a set of initials, or drop, paste or choose any image.

<p align="center">
  <img src="screenshots/add-account.png" width="680" alt="The New account sheet: a preview of the Claude icon with a green leaf badge, a name field reading Fieldwork, a website field, and a row of logo choices: the leaf logo, initials in five colours, and Choose">
</p>

Then click **Open** and sign in. Sign in to a new account with your other Claude windows closed. A browser sign-in (Google, for example) hands the login back to Claude, and with several open it can land in the wrong one. You only need to do this once per account.

## First run

A short setup explains what the app does, checks that Claude Desktop is installed, and asks for one permission.

<p align="center">
  <img src="screenshots/welcome.png" width="400" alt="Setup, step one: Claude accounts, side by side">
  &nbsp;
  <img src="screenshots/setup.png" width="400" alt="Setup, step two: Claude Desktop found and App Management allowed">
</p>

**App Management** (System Settings → Privacy & Security) lets the app put each account's logo on its own copy of Claude, so the logo shows on the Dock icon while the account is open. Setup checks it with a real test rather than guessing. Without it everything else still works, and open accounts show the plain Claude icon.

The app asks for nothing else. It doesn't need Accessibility, Full Disk Access or an account of any kind, and it only goes online to look for a logo on the website of the account you name.

## The Dock

Turn on **In the Dock** to pin every account on the left of the Dock, and **Folder by Downloads** to add a stack of them on the right, like Downloads. Both are in setup and at the bottom of the main window.

The launchers live in `~/Applications/Claude Accounts`, so they also show up in Spotlight and Launchpad. They keep working when this app is closed, or deleted.

## Install

Download `accounts-for-claude-desktop-mac.zip` from the [latest release](https://github.com/luigiplr/accounts-for-claude-desktop/releases/latest), unzip it, and move **Accounts for Claude Desktop** to Applications. Releases are signed with a Developer ID and notarized by Apple. You also need [Claude Desktop](https://claude.ai/download).

**Personal** is Claude's normal data folder, so if you were already signed in, you still are.

To build from source, you need Apple's Command Line Tools (`xcode-select --install`):

```sh
git clone https://github.com/luigiplr/accounts-for-claude-desktop
cd accounts-for-claude-desktop
sh scripts/build.sh
open "build/Accounts for Claude Desktop.app"
```

## How it works

- **Separate data.** Claude Desktop keeps everything in one data folder. Each extra account gets its own, `~/Library/Application Support/Claude-<name>`, passed to Claude with Electron's `--user-data-dir`.
- **No duplicates.** Claude doesn't stop two copies from opening the same data folder, which could damage it. If an account is already open, its launcher brings that window forward instead of starting another.
- **Badges while running.** The Dock shows a running app's own icon. So each extra account runs from its own copy of Claude.app in `~/Applications/Claude Accounts/.instances`, with the badge set as that copy's icon. The copies are APFS clones, so they take almost no extra disk space. When Claude updates, the launcher makes a fresh copy the next time you open that account. Nothing inside Claude's signed app is changed.

## Limits

- Claude turns off its local pairing feature for any data folder but the default, so that feature works only in Personal.
- The copies share Claude's app ID, so a `claude://` link from the browser can open in any of them. That's the reason for the sign-in tip above.
- Mac only. Claude Desktop on Windows keeps its data elsewhere.

## Remove

Remove an account from its **⋯** menu. You can keep its data, so adding it back with the same name finds you still signed in, or move the data to the Trash.

To remove everything, delete the app, `~/Applications/Claude Accounts`, and the `Claude-<name>` folders in `~/Library/Application Support`.

## Development

| | |
|---|---|
| `sh scripts/build.sh` | builds the universal app into `build/` |
| `sh scripts/screenshots.sh` | retakes the screenshots above from demo accounts in a throwaway home folder |
| `swift scripts/make-icon.swift` | redraws `assets/AppIcon.icns` |

Releases: bump `VERSION`, commit, and push a matching `v<version>` tag. The release workflow builds the app, signs it with a Developer ID, notarizes and staples it, and publishes the zip with its checksum. The certificate and App Store Connect key are repository secrets, listed at the top of `.github/workflows/release.yml`.

## License

MIT © Luigi Poole

Accounts for Claude Desktop isn't made by or affiliated with Anthropic. Claude is a trademark of Anthropic, PBC. The app draws each account's icon from the Claude Desktop installed on your Mac and doesn't include Claude's artwork. The demo accounts and logos in the screenshots are made up.
