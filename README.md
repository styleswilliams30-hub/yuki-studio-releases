# Yuki Studio for Windows

This repository hosts [Yuki Studio releases](https://github.com/styleswilliams30-hub/yuki-studio-releases/releases) for 64-bit Windows 10 and 11. Yuki Studio is a free broadcasting application with a bundled OBS engine.

## 0.9.0 developer preview

**This preview is unsigned.** Windows cannot verify its publisher. Check the download origin and compare the installer checksum before deciding whether to use it. Keep Windows security protections enabled.

The installer is named `YukiStudio-Setup.exe`. Close Studio and back up your settings and Spaces before upgrading. Check your devices and make a local test recording before broadcasting.

In PowerShell, run the following in your download folder.

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath .\YukiStudio-Setup.exe
```

The 0.9.0 installer is 123,848,979 bytes. Its SHA-256 digest is `6362715b280942446472b084d1189aa4dea72ed605bf86430104b6e4eddec1fc`.

## Source and licenses

Use the named release assets for the matching source. To build your own installer, also download the [0.9.0 packaging tools](https://github.com/styleswilliams30-hub/yuki-studio-releases/archive/refs/tags/v0.9.0-build-tools.zip) and follow the [packaging instructions](build-tools/README.md). Copy the two subfolders from build-tools into the extracted desktop source. This adds the required dependency audit and the optional installer checks.

- `YukiStudio-0.9.0-Source.zip` contains the desktop application source, build instructions, installer scripts and notices.
- `YukiStudio-0.9.0-Dependencies.zip` contains upstream source materials and provenance for the bundled dependencies.
- `SHA256SUMS.txt` lists the SHA-256 hashes of all three downloads.

The desktop application is offered under the GNU General Public License version 3. Bundled third-party components retain their respective licenses. Yuki Studio is an independent project.
