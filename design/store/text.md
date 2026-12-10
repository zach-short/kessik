# App Store text drafts

Drafts for Zach to read, edit and paste into App Store Connect. Nothing here is entered or submitted. Each field shows its Apple length limit and the count of the draft. Every claim matches the public app in this repository today. The public app has no Assistant, no jobs and no home-agent paths (design section 8.1), so none of that appears here.

## Name and subtitle

- App name (30 characters at most): `Kessik`
- Subtitle (30 characters at most): `Claude Code from your iPhone` (28)
- Promotional text (170 characters at most, editable without a new build):
  `Open Claude Code on your Mac over SSH. Sessions run in tmux, so a locked phone or a dead zone changes nothing. No server, no account, nothing collected.` (153)

## Description

Kessik opens Claude Code on your Mac over SSH. Every session starts inside tmux, so it keeps running when your phone locks, loses signal or closes the app. Come back later and carry on.

The phone only watches. Claude runs on your Mac. Kessik has no server of its own, no account and no analytics, and it connects only to the Macs you choose.

BUILT FOR A PHONE
- A key bar with esc, ctrl, Tab, Shift-Tab and the arrows, plus the shell symbols you pick
- One button for each option when Claude Code shows a numbered menu, such as a permission prompt
- A text box for a long or dictated prompt, sent as one paste so a new line does not send it early
- One-tap replies and saved snippets, with JSON export and import
- Search the last 10,000 lines of the tmux session

YOUR MACS
- Save several Macs, each with its own name, start command and terminal colors
- Paste an ssh line and Kessik fills in the host, user and port
- Reach a Mac through a jump host, with a host key check for every hop
- Find Macs on your Wi-Fi with Bonjour, or connect through Tailscale away from home

PHOTOS AND FILES
- Send a photo or any file to the Mac for a prompt. Kessik types the path for you.
- Preview a dev server port from the Mac on your phone

YOUR KEYS STAY ON THE PHONE
- Make an ed25519 key in the app, import your own, or use a Secure Enclave key that never leaves the chip and asks for Face ID at each login
- Saved passwords live in the iPhone Keychain, on this device only

WHAT THE MAC NEEDS
Remote Login turned on, tmux installed, and Claude Code signed in once. Four guides inside the app walk through each step. Tailscale is optional.

Kessik is an independent app. It is not made by or endorsed by Anthropic.

## Keywords (100 characters at most, comma separated, no spaces)

`ssh,terminal,tmux,code,mosh,shell,remote,mac,developer,prompt` (61)

Guideline 2.3.7 bars trademarks that the developer does not own in keywords. `claude` and `tailscale` are other companies' names, so they were removed on 2026-12-10. Reversal: put them back.

## Release notes for version 1.0.0

The first version of Kessik. It opens Claude Code on a Mac over SSH and starts every session inside tmux, so the session keeps running when the phone locks.

## URLs

- Support URL: the `/support/` page of the site.
- Marketing URL: the site root.
- Privacy policy URL: the `/privacy/` page of the site (guideline 5.1.1(i)). Zach publishes it with `./scripts/kessik deploy` and then enters the URL (design 8.7 step 6).

## App Privacy answer

"No, we do not collect data from this app." This is true only while Kessik sends nothing to the developer or partners. SSH traffic goes to the user's own computers. Crash reporting, analytics or a feedback path would change the answer. Re-check at submission (design 8.7 step 7).

## Encryption answer

Open question, decided by Zach (design 8.3 and 8.7 step 5). Kessik uses SSH through Citadel and CryptoKit. The repository keeps `ITSAppUsesNonExemptEncryption: NO` in `project.yml`. Do not treat that value as settled until Zach has answered the App Store Connect questions and decided on France.

## App Review notes (draft)

Kessik is an SSH client for the user's own computers. To review it, a reviewer needs a Mac with Remote Login on, so the plan is an in-app demo mode that needs no network. Under guideline 2.1(a) a built-in demo mode needs Apple's prior approval, so ask App Review before the first submission. The demo mode is design row 26 and is not built yet. If it is not ready, write the steps for a reviewer to reach a Mac of their own instead.

- Remote control (guideline 4.2.7): Kessik Remote is a separate Mac helper that is not part of the App Store submission. Kessik connects only to a user-owned computer.
- SSH away from home is an SSH client feature, not screen mirroring.
- Executable code (guideline 2.5.2): the terminal runs commands on the remote host. The app downloads and runs no code on the device.
- The app has no account, no sign-in and no in-app purchase.

## Screenshot captions

The ten captions live in `board.html`, and `raw/README.md` says what each capture must show. Do not repeat them here. A caption is a claim, so each capture has to show it.
