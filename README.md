# Mac Server Connect

Mac Server Connect is a macOS menu bar app for opening saved SMB and VNC server addresses by name. This is a local pre-release: the initial arm64 build was verified on macOS 27.2. The bundle targets macOS 14 and later; other configurations have not been verified.

## Build and launch

With Xcode and its command-line tools selected, run from the checkout:

```sh
swift test
scripts/build-app.sh /tmp/mac-server-connect-build
open "/tmp/mac-server-connect-build/Mac Server Connect.app"
```

The build script creates an ad hoc signed app in the output directory. Running it again moves an existing app at that output path to Trash before replacing it. Launching the app adds a server icon to the menu bar.

## Save and open servers

Click the menu bar icon and choose **Manage Servers…**. The list starts empty when no saved data exists.

- Choose **Import Finder Favorites…** to preview your current Finder server favorites. Edit the suggested names, then confirm to save. Existing destinations use their saved names; deliberate name changes update them. Duplicate destinations appear once. The app reports skipped unreadable, unsupported or credential-bearing entries and the result of the save. If the Finder list is empty or unavailable, add addresses manually.
- Choose **Add Server…**, enter a display name and an SMB or VNC URL, and save. For example, `smb://server.local/share` or `vnc://server.local`. Hostnames, IP addresses, bracketed IPv6 addresses, share paths and explicit ports are supported. Names cannot be blank; addresses cannot contain credentials, query strings or fragments. An already saved destination cannot be added again.
- Choose **Rename…** beside a saved connection to change its display name. Its address remains unchanged. **Cancel** or Escape discards the current draft; **Done** returns to the menu.

The menu groups connections by host and shows a resolved IP beside a hostname when available. Select a named connection to hand its original address to macOS. The menu closes when macOS accepts the request; an error appears if it rejects it. Finder or Screen Sharing handles authentication and opens the remote session. Choose **Quit Mac Server Connect** in the menu to exit.

## Open at login

Click the menu bar icon, choose **Settings…**, and turn on **Open at Login** to show Mac Server Connect in the menu bar when you sign in. The setting applies to the current account on this Mac. Turn it off to stop opening the app at login. Close Settings with its close button, Escape, or Command-W.

If macOS requires approval, the switch is unavailable. Choose **Open System Settings** and allow Mac Server Connect in Login Items, then return to the app. You can also remove the item in System Settings. If a change fails, the switch shows the state reported by macOS. Try the switch again.

## Local data and limits

Names and original addresses are stored locally in `~/Library/Application Support/Mac Server Connect/servers.json`. If that file is unreadable or invalid, the app reports the problem instead of replacing it. If another running copy changes the file, quit and reopen the app before retrying a save.

Finder import is an on-demand, read-only snapshot using a legacy macOS interface. Import again to review later changes to your Finder favorites.

Last updated: 2026-12-03
