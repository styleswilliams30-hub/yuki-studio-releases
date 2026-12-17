# Yuki Studio for Windows

This repository hosts [Yuki Studio releases](https://github.com/styleswilliams30-hub/yuki-studio-releases/releases) for 64-bit Windows 10 and 11. Yuki Studio is a free broadcasting application with a bundled broadcast engine.

## [0.9.3 developer preview](https://github.com/styleswilliams30-hub/yuki-studio-releases/releases/tag/v0.9.3)

This update fixes local 404 errors in installed Spaces. Reopen your existing Space after upgrading. Keep your installed packs.

For new packs, open **Marketplace → Animated Overlays**. Choose **Install** and open your new Space in **Manage Spaces**. Seven free collections include five scenes and two transitions each. New compatible listings appear automatically. Downloads require an internet connection. The installed browser scenes use WebView2 and work offline. Existing Spaces stay intact.

**This preview is unsigned.** Windows cannot verify its publisher. Check the download origin and compare the installer checksum before deciding whether to use it. Keep Windows security protections enabled.

The installer is named `YukiStudio-Setup.exe`. Close Studio and back up your settings and Spaces before upgrading. Check your devices and make a local test recording before broadcasting.

In PowerShell, run the following in your download folder.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\YukiStudio-Setup.exe
```

The 0.9.3 installer is 123,932,042 bytes. Its SHA-256 digest is `d5caeb6534699f35ad459bad640baa7addcf8936d7262de125fcb86f865fbcf2`.

## Source and licenses

The matching source archive includes the installer tools and dependency audit. Follow REBUILD.md. The older build-tools tag is only for 0.9.0.

- `YukiStudio-0.9.3-Source.zip` contains the desktop application source, build instructions, installer scripts and notices.
- `YukiStudio-0.9.3-Dependencies.zip` contains upstream source materials and provenance for the bundled dependencies.
- `SHA256SUMS.txt` lists the SHA-256 hashes of all three downloads.

The desktop application is offered under the GNU General Public License version 3. Bundled third-party components retain their respective licenses. Yuki Studio is an independent project.
