# Building the Yuki Studio 0.9.0 installer

These three PowerShell files accompany YukiStudio-0.9.0-Source.zip. They come from the same desktop installer revision, 46434f0d1b163abd7db13209fd1b23587b474fb7, and use the same GNU GPL v3 license as the desktop sources. See LICENSE in the source archive.

1. Extract YukiStudio-0.9.0-Source.zip. Open the extracted folder containing build.ps1.
2. Copy this folder's tests and installer subfolders there, merging with the existing folders. Setup packaging requires tests/dependency_audit.ps1. The other two scripts support optional isolated verification. Keep the other existing files in both folders.
3. Follow REBUILD.md for prerequisites and local speech and inference caches. Use the build and packaging commands below in PowerShell 7. Use fresh output paths for a new build.

~~~powershell
.\build.ps1
.\package.ps1 -Destination "$PWD\dist"
~~~

The output is dist\YukiStudio-Setup.exe. This uses NSIS 3.13 to build the optional camera helper, audits Windows dependencies, and builds the installer. Packaging does not launch the installer. Keep the original notices with the application.

For a fresh build, these instructions replace the two commands in the Packaging and installation section of REBUILD.md. The separate stage-marketplace.ps1 script audits a pre-existing release, including the exact original camera helper digest. Rebuilt executables may differ.
