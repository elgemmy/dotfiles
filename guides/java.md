# Java Setup & Customization Guide

This repository installs the distro-supported default JDK on demand rather than pinning hardcoded architecture-specific `/usr/lib/jvm/...` paths in tracked dotfiles.

---

## 1. Install Default JDK

Use the generic software installer dispatcher:

```sh
# Preview first
./installers/install-software.sh java --plan

# Install distro JDK package (e.g., default-jdk on Debian/Ubuntu)
./installers/install-software.sh java
```

On distros without a `java.txt` package list yet, install the native JDK directly:
- **Debian / Ubuntu:** `sudo apt-get install -y default-jdk`
- **Arch Linux:** `sudo pacman -S --needed jdk-openjdk`
- **Fedora:** `sudo dnf install -y java-latest-openjdk-devel`
- **Void Linux:** `sudo xbps-install -Sy openjdk21`

---

## 2. Custom or Vendor JDK Overrides

For a manually installed vendor JDK (e.g., Temurin, GraalVM, or SDKMAN), set `JAVA_HOME` in your untracked host-local `~/.zshrc.local`:

```bash
# ~/.zshrc.local
export JAVA_HOME=/opt/java/current
export PATH="$JAVA_HOME/bin:$PATH"
```

Machine-specific JDK paths belong strictly in `~/.zshrc.local` and are never tracked in this repository.

---

## Verify

```sh
command -v java javac
java -version
javac -version
echo "JAVA_HOME=${JAVA_HOME:-(unset; using system default)}"
```
