# Accounts for Claude Desktop

A small Mac app that lets you use several Claude accounts at once: say a personal one and a work one. Each account gets its own Claude Desktop, signed in separately, with its own chats and settings, and they can all be open side by side.

Each account gets a launcher with the Claude icon and that company's logo as a badge, so you can tell them apart in the Dock, Spotlight and Launchpad, including while they're running.

## Install

You need macOS 14 or later and [Claude Desktop](https://claude.ai/download). Download `accounts-for-claude-desktop-mac.zip` from the [latest release](https://github.com/luigiplr/accounts-for-claude-desktop/releases/latest), unzip it, and move the app to Applications.

The first time it opens, a short setup checks for Claude Desktop, asks for App Management, and sets up the Dock. App Management (System Settings → Privacy & Security) lets the app put each account's logo on its own copy of Claude, so the logo shows on the Dock icon while the account is open. Without it, everything else still works, and running accounts show the plain Claude icon.

To build from source instead, you need Apple's Command Line Tools (`xcode-select --install`):

```sh
git clone https://github.com/luigiplr/accounts-for-claude-desktop
cd accounts-for-claude-desktop
sh scripts/build.sh
open "build/Accounts for Claude Desktop.app"
```

## Use

Click **+**, give the account a name, and add a logo: type the company's website and click **Get**, choose an image, or drop or paste one onto the preview. Then click **Open** next to the account and sign in.

Sign in to a new account with your other Claude windows closed. A browser sign-in (Google, for example) hands the login back to Claude with a `claude://` link, and with several open it can land in the wrong one. You only need to do this once per account.

Under **Dock** you can keep every account in the Dock, and put the folder of launchers next to Downloads as a stack.

The launchers live in `~/Applications/Claude Accounts` and keep working without this app open, or even installed. **Personal** is Claude's normal data folder, so if you were already signed in, you still are.

## How it works

- Claude Desktop stores everything in a data folder. Each account here gets its own (`~/Library/Application Support/Claude-<name>`), passed to Claude with Electron's `--user-data-dir`.
- Claude doesn't stop two copies from opening the same data folder, which could damage it. So a launcher brings an account that's already open to the front instead of starting it again.
- The Dock shows a running app's own icon. For the badge to show there, each extra account runs from its own copy of Claude.app in `~/Applications/Claude Accounts/.instances`, with the badge set as its Finder icon. The copies are APFS clones, so they take almost no extra space, and nothing inside Claude's signed app is changed. When Claude updates, the launcher makes a fresh copy the next time you open that account.

## Limits

- Claude turns off its local pairing feature for any data folder but the default, so that feature works only in Personal.
- All the copies share Claude's app ID, so a `claude://` link from your browser may open in any of them. That's the reason for the sign-in tip above.
- macOS only. On Windows, Claude Desktop stores its data elsewhere and this approach doesn't apply as is.

## Remove

Remove an account from its **⋯** menu. You can keep its data, so adding it back with the same name finds you still signed in, or move the data to the Trash. To remove everything, delete this app, `~/Applications/Claude Accounts`, and the `Claude-<name>` folders in `~/Library/Application Support`.

## Releasing

Bump `VERSION`, commit, and push a matching `v<version>` tag. The release workflow (`.github/workflows/release.yml`) builds the universal app, signs it with the Developer ID, notarizes and staples it, and publishes `accounts-for-claude-desktop-mac.zip` with its checksum. The certificate and the App Store Connect key are repository secrets, listed at the top of the workflow.

`swift scripts/make-icon.swift` redraws `assets/AppIcon.icns`.

## License

MIT. Accounts for Claude Desktop isn't made by or affiliated with Anthropic. Claude is a trademark of Anthropic, PBC. The app draws each account's icon from the Claude Desktop installed on your Mac and doesn't include Claude's artwork.
