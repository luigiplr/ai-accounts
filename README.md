<p align="center">
  <img src="screenshots/icon.png" width="128" height="128" alt="">
</p>

<h1 align="center">AI Accounts</h1>

<p align="center">
  Run several Claude accounts on one Mac at the same time.<br>
  Each gets its own sign-in and its own icon, with the company's logo as a badge.
</p>

<p align="center">
  <a href="https://github.com/luigiplr/ai-accounts/releases/latest"><strong>Download for Mac</strong></a>
  &nbsp;·&nbsp; <a href="https://aiaccounts.app">Website</a>
  &nbsp;·&nbsp; macOS 14 or later &nbsp;·&nbsp; Free and open source
</p>

<p align="center">
  <img src="screenshots/accounts.png" width="700" alt="AI Accounts' main window: a stack of app icons wearing company badges, a list of accounts each with an Open button, and the Dock options.">
</p>

## Why

Claude Desktop signs in to one account at a time. With a personal account and a work one, switching means signing out and back in, and you can't have both open.

This app gives each account its own copy of Claude Desktop, with its own sign-in, chats, settings and connectors. They can all be open together, and the logo on each icon tells you which is which, in the Dock and in Spotlight.

## Adding an account

Click **Add Account**, pick the app it's for, and type a name. For a company, the app looks for its logo on the company's website while you type. Pick one of those, initials in one of three styles, a symbol (home, work, company, side project), or drop, paste or choose an image.

<p align="center">
  <img src="screenshots/add-account.png" width="640" alt="The New account sheet: a preview of the Claude icon with a green badge, a name field reading Fieldwork, a website field, and a row of logo choices: the Fieldwork logo, initials in three styles, four symbols, and Choose">
</p>

Then click **Open** and sign in.

## Changing an account

Choose **Edit…** from an account's **⋯** menu to change its name, logo or website, the first account's included. The first account starts out as **Personal**; call it Work if that's what it is. A new name moves only the launcher, so the Dock, Finder and Spotlight show it; the data folder and the sign-in stay where they were.

The first account can have a logo too. It then runs from its own copy of the app, still on the usual data folder, so the Dock shows the badge while it's open. Pick **No logo** to go back to the plain app.

## Sign-in links

Signing in through the browser (with Google, say) ends with a link (`claude://`, `codex://`, `kimi://`) that hands the login back to the app. When an app has more than one account, every copy is the same app, so macOS can't tell which one the link is for. AI Accounts takes that app's links and passes them on: straight to the account when only one is open, or with a quick "Open link in…" picker when there's more than one, the most recently opened at the top. While an app has just one account, its links go straight to it as usual.

## Reaching your accounts

- **The menu bar.** The two-cards icon lists your accounts by app, with a green dot on the open ones. Click one to open it or bring it forward. While the icon is on, AI Accounts keeps running after you close its window, without a Dock icon.
- **⌥Space.** A quick switcher: type part of an account's or app's name, then Return. You can change the shortcut in Settings.
- **The Dock.** Right-click AI Accounts' own Dock icon for the same list.
- **Shortcuts, Siri and Spotlight.** An Open Account action, and phrases like "Open Northwind in AI Accounts".
- **At login.** Settings can open AI Accounts at login, and each account's **⋯** menu has **Open at Login**.

Turn the menu bar icon or the shortcut off in Settings (⌘,).

## First run

Setup takes a minute. It checks that Claude Desktop is installed, asks for one permission, helps you add accounts, and then sets up the Dock with them.

<p align="center">
  <img src="screenshots/welcome.png" width="400" alt="Setup, step one: Your AI accounts, side by side">
  &nbsp;
  <img src="screenshots/setup.png" width="400" alt="Setup, step two: One permission, with a copy of the System Settings switch to turn on">
</p>

The permission is **App Management**, under System Settings → Privacy & Security. It lets the app put each account's logo on that account's copy of Claude, so the logo shows in the Dock while the account is open. Setup tests it for real and opens the right page in System Settings if it's off. Without it everything still works, and open accounts show the plain Claude icon.

That's the only permission. The app doesn't need Accessibility or Full Disk Access, has no account of its own, and only goes online to look for a logo on the website of an account you name.

## The Dock

**In the Dock** pins every account on the left of the Dock. **Folder by Downloads** adds them as a stack on the right, next to Downloads, one stack for each app. Setup offers both after you add accounts, and so does adding an account later when one of them is off. To change them any time, click the Dock button at the top of the main window, or choose **View → Dock Options…**.

The launchers live in `~/Applications/AI Accounts`, in a folder for each app (`Claude`), so Spotlight and Launchpad find them too. They work without this app open. Launchers from an older version move into the `Claude` folder the first time this one opens, and their Dock tiles move with them.

## Install

Download `ai-accounts-mac.dmg` from the [latest release](https://github.com/luigiplr/ai-accounts/releases/latest), open it, and drag **AI Accounts** to Applications. The same app comes as `ai-accounts-mac.zip` too. Releases are signed with a Developer ID and notarized by Apple. You also need [Claude Desktop](https://claude.ai/download).

The first account, **Personal** until you rename it, uses Claude's usual data folder, so if you're signed in already, you stay signed in.

To build it yourself, you need Apple's Command Line Tools (`xcode-select --install`). The Shortcuts actions also need Xcode, for its App Intents metadata step; without it the app builds and works, with no actions in Shortcuts.

```sh
git clone https://github.com/luigiplr/ai-accounts
cd ai-accounts
sh scripts/build.sh
open "build/AI Accounts.app"
```

## How it works

Claude Desktop keeps everything in one data folder. Each extra account gets its own, `~/Library/Application Support/Claude-<name>` after the name it was added with (renaming it later doesn't move it), which the app passes to Claude with Electron's `--user-data-dir`.

ChatGPT works the same way, with one more folder. Its sign-in lives in its Codex home (`~/.codex` normally), so each extra account gets `~/Library/Application Support/Codex-<name>` for the app and a `codex-home` folder inside it for the sign-in.

Claude doesn't stop two copies from opening the same data folder, and that can damage it. So opening an account that's already open brings its window forward.

The Dock shows a running app's own icon, so each extra account runs from its own copy of Claude.app in `~/Applications/AI Accounts/.instances`, with the badge as that copy's icon. The copies are APFS clones and take almost no disk space. After Claude updates, the app makes a fresh copy the next time you open the account. Claude's own app is never changed.

## Limits

- ChatGPT means OpenAI's current Mac app, with ChatGPT and Codex in one. The older app, now called ChatGPT Classic, keeps one sign-in per Mac user, so it isn't supported.
- ChatGPT accounts share a few things that belong to the Mac's user: the app's settings, its logs, and its computer-use service. Sign in to one account at a time, since signing in waits on one local port.
- Claude turns off its local pairing feature for any data folder but the default, so it only works in the first account.
- Claude makes itself the handler for `claude://` links each time it starts. The launchers take the links back a few seconds later. If you open Claude some other way, links go to that Claude until you next use a launcher or open this app.
- Mac only.

## Remove

Remove an account from its **⋯** menu. Its launcher, Dock icon and copy of the app go with it, and an app left with no accounts loses its folder and Dock stack. Keep the data and you can add the account back later under the name it was first added with, still signed in, or move it to the Trash. The first account can't be removed.

To remove everything, choose **Uninstall AI Accounts…** from the app menu. It takes away every launcher, copy, Dock icon and stack, gives sign-in links back to the apps, and, if you choose, moves the extra accounts' data to the Trash. Then drag AI Accounts to the Trash.

## Development

| | |
|---|---|
| `sh scripts/build.sh` | builds the universal app into `build/` |
| `sh scripts/screenshots.sh` | retakes the screenshots and the site's hero from made-up accounts in a throwaway home folder |
| `swift scripts/make-icon.swift` | redraws `assets/AppIcon.icns` |
| `sh scripts/make-dmg.sh "build/AI Accounts.app" build/ai-accounts-mac.dmg` | packs the app into the drag-to-install disk image (needs Python 3.11 or later) |
| `swift scripts/make-dmg-background.swift` | redraws the disk image's background, `assets/dmg-background.tiff` |
| `sh scripts/deploy-site.sh` | deploys the landing page in `site/` to Cloudflare Workers |

To release, bump `VERSION`, commit, and push a matching `v<version>` tag. The release workflow builds the app, signs and notarizes it, and publishes the zip with its checksum, then the disk image made from that signed app, itself signed and notarized. It needs the repository secrets listed at the top of `.github/workflows/release.yml`.

## License

MIT © Luigi Poole

Not made by or affiliated with Anthropic. Claude is a trademark of Anthropic, PBC. The app draws each account's icon from the Claude Desktop on your Mac and ships none of Claude's artwork. The accounts and logos in the screenshots are made up.
