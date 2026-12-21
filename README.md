# MCMS - Minecraft Mobile Server

Run a Minecraft server on your Android phone.

## Installation

### Option A: One command (Termux)

```bash
curl -sL https://raw.githubusercontent.com/mukulx/MCMS/main/install.sh -o install.sh && bash install.sh
```

This will:
- Update Termux
- Let you pick how to run the server:
  - **Termux directly** (no proot, recommended)
  - **Ubuntu** or **Debian** through proot-distro
- Download MCMS to `~/mcms` and start it

### Option B: Manual (Termux, proot-distro, or any Debian/Ubuntu Linux)

```bash
mkdir -p ~/mcms && cd ~/mcms
curl -sL https://raw.githubusercontent.com/mukulx/MCMS/main/mcms.sh -o mcms.sh
chmod +x mcms.sh
./mcms.sh
```

## Run Again

If you used the installer, just type this in Termux (it logs into proot for you if needed):

```bash
mcms
```

Otherwise: `cd ~/mcms && ./mcms.sh` (after `proot-distro login ubuntu` if you use proot).

Tip: run `termux-wake-lock` so Android doesn't kill the server in the background.

## Update MCMS

```bash
cd ~/mcms && ./mcms.sh --update
```

## Supported Versions

Every version on the PaperMC and Purpur download APIs, including the latest:

- **1.21.x** (1.21.11) - Java 21
- **26.x** (26.1, 26.2, 26.3, 26.4.1 ...) - Java 25
- Older versions back to 1.8.8 (enter them manually)

MCMS installs the right Java for the version you pick. New versions often
only have experimental builds at first: MCMS uses them and warns you. To
use only stable builds, choose "stable builds only" when picking a version.

## Features

- **Paper, Purpur, Folia** - Choose your server software
- **Geyser + Floodgate** - Bedrock player support
- **playit.gg** - Free remote access
- **Auto Java** - Picks and installs Java 17/21/25 for your version
- **No proot needed** - Runs straight in Termux, or in proot-distro / normal Linux
- **Mobile Optimized** - Aikar's flags + compact object headers on Java 25
- **Easy controls** - Start, stop, console and world backups from the menu
- **Plugin installer** - Popular plugins or search all of Modrinth; right version picked, dependencies included
- **Any version can join** - One-tap ViaVersion + ViaBackwards
- **Settings & players menus** - MOTD, whitelist, game mode, PvP... and op, kick, ban without the console
- **Live stats** - TPS, players, server RAM/CPU, phone RAM, battery and temperature
- **Safe downloads** - Checksum-verified jars, update notice on the main screen

## Commands

| Command | Description |
|---------|-------------|
| `./mcms.sh` | Interactive menu |
| `./mcms.sh --quick` | Quick Paper setup |
| `./mcms.sh --purpur` | Purpur setup |
| `./mcms.sh --folia` | Folia setup |
| `./mcms.sh --geyser` | Add Bedrock support |
| `./mcms.sh --playit` | Setup playit.gg |
| `./mcms.sh --start` | Start server |
| `./mcms.sh --background` | Start in background (+ playit) |
| `./mcms.sh --console` | Open the server console |
| `./mcms.sh --stop` | Stop the server safely |
| `./mcms.sh --backup` | Back up worlds, plugins, configs |
| `./mcms.sh --plugins` | Install/remove plugins |
| `./mcms.sh --via` | Add ViaVersion + ViaBackwards |
| `./mcms.sh --settings` | Edit server settings |
| `./mcms.sh --players` | Op, kick, ban, whitelist |
| `./mcms.sh --stats` | Live stats |
| `./mcms.sh --cmd "say hi"` | Run a console command |
| `./mcms.sh --changelog` | What's new |
| `./mcms.sh --java 25` | Install a Java version |
| `./mcms.sh --status` | Show status |
| `./mcms.sh --update` | Update MCMS |

## Requirements

- Android (aarch64 or armv7) with [Termux](https://f-droid.org/packages/com.termux/) from F-Droid,
  or any Debian/Ubuntu Linux
- 2GB+ RAM

## Ports

- Java: `25565` (TCP)
- Bedrock: `19132` (UDP)
