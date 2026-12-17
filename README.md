# Yuki Studio for Windows

This repository hosts [Yuki Studio releases](https://github.com/styleswilliams30-hub/yuki-studio-releases/releases) for 64-bit Windows 10 and 11. Yuki Studio is a free broadcasting application with a bundled broadcast engine.

## 0.9.1 developer preview

**This preview is unsigned.** Windows cannot verify its publisher. Check the download origin and compare the installer checksum before deciding whether to use it. Keep Windows security protections enabled.

The installer is named `YukiStudio-Setup.exe`. Close Studio and back up your settings and Spaces before upgrading. Check your devices and make a local test recording before broadcasting.

In PowerShell, run the following in your download folder.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\YukiStudio-Setup.exe
```

The 0.9.1 installer is 123,883,310 bytes. Its SHA-256 digest is `029ec3c1e5b8771331917e58b205d99ef54802f9964b4b61999d82e1eb945572`.

## Source and licenses

The matching source archive includes the installer tools and dependency audit. Follow REBUILD.md. The older build-tools tag is only for 0.9.0.

- `YukiStudio-0.9.1-Source.zip` contains the desktop application source, build instructions, installer scripts and notices.
- `YukiStudio-0.9.1-Dependencies.zip` contains upstream source materials and provenance for the bundled dependencies.
- `SHA256SUMS.txt` lists the SHA-256 hashes of all three downloads.

The desktop application is offered under the GNU General Public License version 3. Bundled third-party components retain their respective licenses. Yuki Studio is an independent project.
