# RigPilot Mobile App (Flutter)

Native Android & iOS companion app for **[RigPilot Server](https://github.com/Cloutchann/local-api-server)** — your home GPU & PC agent, in your pocket.

## Highlights
- **True Native Gboard Clipboard Image Paste** — Uses Flutter's `ContentInsertionConfiguration` (`InputConnection.commitContent`) so tapping screenshots inside Gboard's Clipboard tray pastes straight into the composer (no Chrome limitation!).
- **Enter = New Line** — Multi-line composer with `TextInputAction.newline` and dedicated circular blue `↑` Send button.
- **Full `+` Agent Menu** — `Photos`, `Camera`, `Files` (PDF + code/text extraction), `Browser` (URL attachment), `Mentions` (`@` tools, workspace files, memories, smart home), and `Actions` (one-tap PC stats, desktop capture, backups, news).
- **Live LM Studio Model Switcher** — Switch loaded models right from the composer pill.
- **Human-in-the-Loop Approvals** — One-tap **Approve / Reject** cards when your PC agent proposes a sensitive edit, shell command, or external write.
- **Flexible Auth** — Connects over LAN/Tailscale (`None`), `MOBILE_API_TOKEN` (`Bearer`), or Cloudflare Access Service Tokens.

## Build Android APK
```bash
flutter pub get
flutter test
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```
