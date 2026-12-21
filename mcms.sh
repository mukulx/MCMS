#!/bin/bash

# ═══════════════════════════════════════════════════════════════════
# MCMS - Minecraft Mobile Server
# https://github.com/mukulx/MCMS
# 
# One-command Minecraft server setup for Android (Termux, with or
# without proot-distro) and regular Debian/Ubuntu Linux
# Supports: Paper, Purpur, Folia, Geyser, Floodgate, playit.gg
# ═══════════════════════════════════════════════════════════════════

set -e

# Version
MCMS_VERSION="2.1.0"
MCMS_REPO="https://github.com/mukulx/MCMS"
MCMS_RAW="https://raw.githubusercontent.com/mukulx/MCMS/main/mcms.sh"

# ─────────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SERVER_DIR="$SCRIPT_DIR/minecraft-server"

# APIs
# PaperMC shut down its old v2 API; the Fill v3 API wants a User-Agent
FILL_API="https://fill.papermc.io/v3"
PURPUR_API="https://api.purpurmc.org/v2/purpur"
USER_AGENT="MCMS/$MCMS_VERSION (+https://github.com/mukulx/MCMS)"
GEYSER_API="https://download.geysermc.org/v2/projects/geyser/versions/latest/builds/latest/downloads/spigot"
FLOODGATE_API="https://download.geysermc.org/v2/projects/floodgate/versions/latest/builds/latest/downloads/spigot"

# Defaults
SERVER_TYPE="paper"
SELECTED_VERSION=""
RAM_SETTING="auto"
GAMEMODE="survival"
DIFFICULTY="normal"
JAVA_VERSION=""
JAVA_BIN=""
ENABLE_GEYSER=false
ENABLE_PLAYIT=false
PLAYIT_CONFIGURED=false
JAVA_PORT=25565
BEDROCK_PORT=19132
ONLINE_MODE=false
WORLD_TYPE="default"
LEVEL_TYPE="minecraft:normal"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# ─────────────────────────────────────────────────────────────────────
# Utility Functions
# ─────────────────────────────────────────────────────────────────────

print_banner() {
    clear
    echo -e "${GREEN}${BOLD}"
    echo "   ███╗   ███╗ ██████╗███╗   ███╗███████╗"
    echo "   ████╗ ████║██╔════╝████╗ ████║██╔════╝"
    echo "   ██╔████╔██║██║     ██╔████╔██║███████╗"
    echo "   ██║╚██╔╝██║██║     ██║╚██╔╝██║╚════██║"
    echo "   ██║ ╚═╝ ██║╚██████╗██║ ╚═╝ ██║███████║"
    echo "   ╚═╝     ╚═╝ ╚═════╝╚═╝     ╚═╝╚══════╝"
    echo -e "${NC}${DIM}   Minecraft Mobile Server  ·  v${MCMS_VERSION}  ·  $(env_name)${NC}"
    local latest
    latest=$(cached_latest_version)
    if [ -n "$latest" ] && version_newer "$latest" "$MCMS_VERSION"; then
        echo -e "   ${YELLOW}${BOLD}★ Update available: v$MCMS_VERSION → v$latest${NC}${YELLOW}  (press U)${NC}"
    fi
    echo ""
}

log_info()    { echo -e "  ${BLUE}›${NC} $1"; }
log_success() { echo -e "  ${GREEN}✓${NC} $1"; }
log_warn()    { echo -e "  ${YELLOW}!${NC} $1"; }
log_error()   { echo -e "  ${RED}✗${NC} $1"; }
log_step()    { echo -e "\n${MAGENTA}${BOLD}▸ $1${NC}"; }

separator() {
    echo -e "${DIM}  ──────────────────────────────────────────────${NC}"
}

# Header for a menu section
section() {
    echo ""
    echo -e "  ${CYAN}${BOLD}$1${NC}"
    separator
}

# Menu entry: key, label, optional hint
menu_item() {
    printf "  ${GREEN}${BOLD}%3s${NC}  %-28b ${DIM}%s${NC}\n" "$1" "$2" "$3"
}

pause() {
    echo ""
    read -rp "  Press Enter to continue..." _
}

# spin "message" command... - runs a quiet command with a spinner
spin() {
    local msg=$1; shift
    local log="$SCRIPT_DIR/.mcms-cache/last-command.log"
    mkdir -p "$SCRIPT_DIR/.mcms-cache"
    if [ ! -t 1 ]; then
        "$@" >"$log" 2>&1; return $?
    fi
    "$@" >"$log" 2>&1 &
    local pid=$! i=0 frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    while kill -0 "$pid" 2>/dev/null; do
        printf "\r  ${CYAN}%s${NC} %s" "${frames:i++%${#frames}:1}" "$msg"
        sleep 0.1
    done
    wait "$pid"; local rc=$?
    if [ $rc -eq 0 ]; then
        printf "\r  ${GREEN}✓${NC} %s\033[K\n" "$msg"
    else
        printf "\r  ${RED}✗${NC} %s ${DIM}(see %s)${NC}\033[K\n" "$msg" "$log"
    fi
    return $rc
}

# version_newer A B -> true if A > B
version_newer() {
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]
}

# Latest MCMS version, checked at most every 12h, never blocks for long
cached_latest_version() {
    local cache="$SCRIPT_DIR/.mcms-cache/latest-version"
    local now; now=$(date +%s)
    if [ -f "$cache" ] && [ $((now - $(stat -c %Y "$cache" 2>/dev/null || echo 0))) -lt 43200 ]; then
        cat "$cache"; return
    fi
    mkdir -p "$SCRIPT_DIR/.mcms-cache"
    local v
    v=$(curl -fsL -m 3 "$MCMS_RAW" 2>/dev/null | grep -m1 '^MCMS_VERSION=' | cut -d'"' -f2)
    # Cache even a failed check so offline menus stay instant
    echo "$v" > "$cache"
    echo "$v"
}

show_changelog() {
    section "What's new in MCMS"
    echo -e "  ${GREEN}${BOLD}v2.1.0${NC}"
    echo -e "   • Plugin installer: popular picks + search all of Modrinth, update, remove"
    echo -e "   • One-tap ViaVersion + ViaBackwards so any version can join"
    echo -e "   • Settings menu: MOTD, max players, whitelist, game mode, PvP, distances..."
    echo -e "   • Players menu: op, kick, ban, whitelist, /say, any command"
    echo -e "   • Live stats: TPS, players, server RAM/CPU, phone RAM, battery & temperature"
    echo ""
    echo -e "  ${GREEN}${BOLD}v2.0.2${NC}"
    echo -e "   • Fixed 'Hash check failed for mojang_*.jar' on first start"
    echo -e "   • Downloads resume and retry on flaky mobile data"
    echo ""
    echo -e "  ${GREEN}${BOLD}v2.0.1${NC}"
    echo -e "   • Fixed playit failing in Termux with 'Failed to bind to socket'"
    echo ""
    echo -e "  ${GREEN}${BOLD}v2.0.0${NC}"
    echo -e "   • Works again: moved to PaperMC's new download API (old one was shut down)"
    echo -e "   • Supports 1.21.11 and the new 26.x versions (26.1 → 26.4.1 and newer)"
    echo -e "   • Experimental builds for brand new versions, or stable builds only"
    echo -e "   • Picks and installs the right Java automatically (17 / 21 / 25)"
    echo -e "   • Runs straight in Termux, no proot needed (proot + normal Linux still work)"
    echo -e "   • Downloads are checksum-verified, no more broken half-downloaded jars"
    echo -e "   • playit.gg updated, also works in plain Termux"
    echo -e "   • New menu: start in background, console, stop, world backups"
    echo -e "   • Update notice on the main screen"
}

confirm() {
    read -p "$1 (y/n) [default: $2]: " response
    response=${response:-$2}
    [[ "$response" =~ ^[Yy]$ ]]
}

# Where are we running?
#   termux - plain Termux on Android (no proot), uses pkg
#   apt    - Ubuntu/Debian: proot-distro on Android, or a normal Linux box
IS_TERMUX=false
if [ ! -f /etc/os-release ] && { [ -n "$TERMUX_VERSION" ] || [[ "$PREFIX" == *com.termux* ]]; }; then
    IS_TERMUX=true
fi

SUDO=""
if [ "$IS_TERMUX" = false ] && [ "$(id -u)" -ne 0 ] && command -v sudo &>/dev/null; then
    SUDO="sudo"
fi

env_name() {
    if [ "$IS_TERMUX" = true ]; then
        echo "Termux (native)"
    elif [ -d /data/data/com.termux ] || [ -n "$PROOT_DISTRO" ] || grep -qi proot /proc/self/status 2>/dev/null; then
        echo "$(. /etc/os-release; echo "$PRETTY_NAME") (proot)"
    elif [ -f /etc/os-release ]; then
        echo "$(. /etc/os-release; echo "$PRETTY_NAME")"
    else
        uname -s
    fi
}

check_environment() {
    if [ "$IS_TERMUX" = true ]; then
        return 0
    fi
    if ! command -v apt-get &>/dev/null; then
        log_error "Unsupported system: MCMS needs Termux or a Debian/Ubuntu (apt) system"
        log_info "On Android: run it straight in Termux, or inside 'proot-distro login ubuntu'"
        exit 1
    fi
    if [ "$(id -u)" -ne 0 ] && [ -z "$SUDO" ]; then
        log_error "Run as root or install sudo"
        exit 1
    fi
    # Ask for the sudo password up front, not hidden behind a spinner
    [ -n "$SUDO" ] && { sudo -v || exit 1; }
}

pkg_update() {
    # Once per run is enough
    [ "$PKG_UPDATED" = true ] && return 0
    PKG_UPDATED=true
    if [ "$IS_TERMUX" = true ]; then
        spin "Refreshing package lists" bash -c 'yes | pkg update -y'
    else
        spin "Refreshing package lists" $SUDO apt-get update -y
    fi
}

pkg_install() {
    if [ "$IS_TERMUX" = true ]; then
        pkg install -y "$@"
    else
        DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y "$@"
    fi
}

# curl with the User-Agent the APIs ask for
api_get() {
    curl -fsSL --connect-timeout 15 -A "$USER_AGENT" "$1"
}

# file_hash_ok <file> <sha1 or sha256>
file_hash_ok() {
    local f=$1 want=$2 got
    [ -f "$f" ] || return 1
    case ${#want} in
        40) got=$(sha1sum "$f" 2>/dev/null | cut -d' ' -f1) ;;
        64) got=$(sha256sum "$f" 2>/dev/null | cut -d' ' -f1) ;;
        *)  return 0 ;;
    esac
    [ "$got" = "$want" ]
}

# download <url> <dest> [sha1|sha256]
# Resumes and retries, so flaky mobile data doesn't leave a broken file
download_file() {
    local url=$1 dest=$2 sha=$3 attempt
    rm -f "$dest.part"
    for attempt in 1 2 3 4 5; do
        curl -fL -C - --connect-timeout 15 --speed-limit 1024 --speed-time 30 \
            -A "$USER_AGENT" --progress-bar -o "$dest.part" "$url" && break
        [ $attempt -eq 5 ] && { rm -f "$dest.part"; return 1; }
        log_warn "Download interrupted, retrying ($attempt/5)..."
        sleep 2
    done
    if [ -n "$sha" ] && ! file_hash_ok "$dest.part" "$sha"; then
        log_error "Checksum mismatch for $(basename "$dest") (corrupted download)"
        rm -f "$dest.part"; return 1
    fi
    mv "$dest.part" "$dest"
}

# Paper/Purpur/Folia download Mojang's server jar on first start and fail
# with "Hash check failed" when that download gets cut off. Fetch it here
# instead, into the cache/ folder where the launcher looks for it.
prefetch_mojang_jar() {
    local version=$1
    [ -z "$version" ] && return 0
    command -v jq &>/dev/null || return 0
    local dest="$SERVER_DIR/cache/mojang_$version.jar"
    local meta_url info url sha
    meta_url=$(api_get "https://piston-meta.mojang.com/mc/game/version_manifest_v2.json" \
        | jq -r --arg v "$version" '.versions[] | select(.id == $v) | .url' 2>/dev/null)
    [ -z "$meta_url" ] && return 0
    info=$(api_get "$meta_url") || return 0
    url=$(echo "$info" | jq -r '.downloads.server.url // empty')
    sha=$(echo "$info" | jq -r '.downloads.server.sha1 // empty')
    [ -z "$url" ] && return 0
    file_hash_ok "$dest" "$sha" && return 0

    mkdir -p "$SERVER_DIR/cache"
    log_step "Downloading Minecraft $version server files from Mojang..."
    download_file "$url" "$dest" "$sha" && log_success "Mojang server jar verified" || {
        log_error "Could not download the Mojang jar - check your connection and try again"
        return 1
    }
}

# Run before every start: make sure the Mojang jar is there and intact
prepare_start() {
    [ -f "$SERVER_DIR/.mcms-server" ] || return 0
    local version
    version=$(awk '{print $2}' "$SERVER_DIR/.mcms-server")
    # Checks the hash of an existing jar too (a bad one gets replaced);
    # skips quietly when offline
    prefetch_mojang_jar "$version"
}

check_internet() {
    if ! curl -s --head --connect-timeout 8 https://fill.papermc.io > /dev/null && \
       ! curl -s --head --connect-timeout 8 https://github.com > /dev/null; then
        log_error "No internet connection!"
        exit 1
    fi
}

check_mcms_update() {
    log_info "Checking for MCMS updates..."
    
    local remote_version=$(curl -sL "$MCMS_RAW" 2>/dev/null | grep '^MCMS_VERSION=' | head -1 | cut -d'"' -f2)
    
    if [ -z "$remote_version" ]; then
        log_warn "Could not check for updates"
        return 1
    fi
    
    if [ "$remote_version" != "$MCMS_VERSION" ]; then
        echo ""
        echo -e "${GREEN}═══════════════════════════════════════════════${NC}"
        echo -e "${GREEN}  New MCMS version available: ${YELLOW}v$remote_version${NC}"
        echo -e "${GREEN}  Current version: v$MCMS_VERSION${NC}"
        echo -e "${GREEN}═══════════════════════════════════════════════${NC}"
        echo ""
        echo -e "  Update with:"
        echo -e "  ${CYAN}curl -sL $MCMS_RAW -o mcms.sh && chmod +x mcms.sh${NC}"
        echo ""
        echo -e "  Or visit: ${CYAN}$MCMS_REPO${NC}"
        echo ""
        return 0
    else
        log_success "MCMS is up to date (v$MCMS_VERSION)"
        return 1
    fi
}

update_mcms() {
    print_banner
    log_step "Updating MCMS..."
    separator
    
    check_internet
    
    local script_path="$0"
    local backup_path="${script_path}.backup"
    
    # Backup current script
    cp "$script_path" "$backup_path"
    log_info "Backup created: $backup_path"
    
    # Download new version
    if curl -fsL "$MCMS_RAW" -o "$script_path.new"; then
        # Verify download
        if grep -q "MCMS_VERSION" "$script_path.new" && bash -n "$script_path.new"; then
            mv "$script_path.new" "$script_path"
            chmod +x "$script_path"
            rm -f "$SCRIPT_DIR/.mcms-cache/latest-version"
            log_success "MCMS updated successfully!"
            bash "$script_path" --changelog
            echo ""
            echo -e "${YELLOW}Please restart MCMS to use the new version${NC}"
            echo ""
            exit 0
        else
            rm -f "$script_path.new"
            log_error "Download verification failed"
            return 1
        fi
    else
        log_error "Download failed"
        return 1
    fi
}


# ─────────────────────────────────────────────────────────────────────
# Java Management
# ─────────────────────────────────────────────────────────────────────

# Major version of a java binary (default: java on PATH), or "none"
java_major() {
    local bin=${1:-java}
    command -v "$bin" &>/dev/null || [ -x "$bin" ] || { echo "none"; return; }
    local v
    v=$("$bin" -version 2>&1 | grep -m1 -oE 'version "[^"]+"' | cut -d'"' -f2)
    [ -z "$v" ] && { echo "none"; return; }
    case "$v" in
        1.*) echo "$v" | cut -d. -f2 ;;
        *)   echo "$v" | cut -d. -f1 | cut -d- -f1 | cut -d+ -f1 ;;
    esac
}

check_java() { java_major java; }

# Every java binary we know about, one per line
list_java_bins() {
    {
        command -v java 2>/dev/null
        ls -d /usr/lib/jvm/*/bin/java 2>/dev/null
        [ -n "$PREFIX" ] && ls -d "$PREFIX"/lib/jvm/*/bin/java "$PREFIX"/opt/openjdk*/bin/java 2>/dev/null
        ls -d "$SCRIPT_DIR"/java/*/bin/java 2>/dev/null
    } | awk 'NF && !seen[$0]++'
}

# Path of an installed java >= $1, preferring the exact version
find_java_bin() {
    local want=$1 bin major best="" best_major=999
    while read -r bin; do
        major=$(java_major "$bin")
        [ "$major" = "none" ] && continue
        [ "$major" -eq "$want" ] && { echo "$bin"; return 0; }
        if [ "$major" -gt "$want" ] && [ "$major" -lt "$best_major" ]; then
            best="$bin"; best_major=$major
        fi
    done < <(list_java_bins)
    [ -n "$best" ] && { echo "$best"; return 0; }
    return 1
}

# Java needed by a Minecraft version (fallback when the API doesn't say)
java_for_mc() {
    local v=$1 major minor patch
    if [[ "$v" =~ ^1\.([0-9]+)(\.([0-9]+))? ]]; then
        minor=${BASH_REMATCH[1]}; patch=${BASH_REMATCH[3]:-0}
        if [ "$minor" -ge 21 ] || { [ "$minor" -eq 20 ] && [ "$patch" -ge 5 ]; }; then echo 21
        elif [ "$minor" -ge 17 ]; then echo 17
        elif [ "$minor" -ge 13 ]; then echo 11
        else echo 8
        fi
    elif [[ "$v" =~ ^([0-9]+)\. ]]; then
        # New year-based versions (26.1 and later) need Java 25
        major=${BASH_REMATCH[1]}
        [ "$major" -ge 26 ] && echo 25 || echo 21
    else
        echo 25
    fi
}

# Java the selected server type + version needs
required_java() {
    local version=$1 need=""
    case "$SERVER_TYPE" in
        paper|folia)
            need=$(api_get "$FILL_API/projects/$SERVER_TYPE/versions/$version" 2>/dev/null \
                | jq -r '.version.java.version.minimum // empty' 2>/dev/null)
            ;;
    esac
    [[ "$need" =~ ^[0-9]+$ ]] || need=$(java_for_mc "$version")
    echo "$need"
}

# Download Eclipse Temurin into $SCRIPT_DIR/java/<version> (glibc systems only)
install_temurin() {
    local version=$1 arch
    case "$(uname -m)" in
        aarch64|arm64) arch="aarch64" ;;
        x86_64|amd64)  arch="x64" ;;
        armv7l|armv8l) arch="arm" ;;
        *) return 1 ;;
    esac
    local dest="$SCRIPT_DIR/java/$version"
    local tmp="$SCRIPT_DIR/java/temurin-$version.tar.gz"
    mkdir -p "$SCRIPT_DIR/java"
    log_info "Downloading Eclipse Temurin $version ($arch)..."
    local type
    for type in jre jdk; do
        if download_file "https://api.adoptium.net/v3/binary/latest/$version/ga/linux/$arch/$type/hotspot/normal/eclipse" "$tmp"; then
            rm -rf "$dest"; mkdir -p "$dest"
            tar -xzf "$tmp" -C "$dest" --strip-components=1 && rm -f "$tmp" && return 0
        fi
    done
    rm -f "$tmp"
    return 1
}

install_java() {
    local version=${1:-25}
    log_step "Installing Java $version..."

    local have
    if have=$(find_java_bin "$version") && [ "$(java_major "$have")" -eq "$version" ]; then
        log_success "Java $version already installed"
        return 0
    fi

    pkg_update
    if [ "$IS_TERMUX" = true ]; then
        # Termux ships its own Android builds of OpenJDK
        spin "Installing openjdk-$version" pkg_install "openjdk-$version" || {
            log_error "openjdk-$version is not in the Termux repos"
            log_info "Try 'pkg search openjdk', or use proot-distro (Ubuntu) for other Java versions"
            return 1
        }
    else
        spin "Installing openjdk-$version" pkg_install "openjdk-$version-jre-headless" || \
        spin "Installing openjdk-$version (JDK)" pkg_install "openjdk-$version-jdk-headless" || {
            log_warn "openjdk-$version not in apt, using Eclipse Temurin instead"
            install_temurin "$version" || { log_error "Could not install Java $version"; return 1; }
        }
    fi

    find_java_bin "$version" &>/dev/null || { log_error "Java $version install failed"; return 1; }
    log_success "Java $version installed!"
}

# Make sure a suitable java exists for $1 (MC version); sets JAVA_BIN/JAVA_VERSION
ensure_java_for() {
    local version=$1 need bin
    need=$(required_java "$version")
    if ! bin=$(find_java_bin "$need"); then
        log_info "${SERVER_TYPE^} $version needs Java $need, installing..."
        install_java "$need" || exit 1
        bin=$(find_java_bin "$need") || exit 1
    fi
    JAVA_BIN="$bin"
    JAVA_VERSION=$(java_major "$bin")
    log_info "Using Java $JAVA_VERSION ($JAVA_BIN)"
}

select_java() {
    local current=$(check_java)

    echo ""
    echo -e "${CYAN}Install Java:${NC}"
    separator
    if [ "$current" = "none" ]; then
        echo -e "  Default java: ${RED}Not installed${NC}"
    else
        echo -e "  Default java: ${GREEN}Java $current${NC}"
    fi
    echo -e "  ${YELLOW}(MCMS also picks the right Java for your server version automatically)${NC}"
    echo ""
    echo -e "  ${GREEN}1${NC}) Java 25 (MC 26.1+) ${YELLOW}[recommended]${NC}"
    echo -e "  ${GREEN}2${NC}) Java 21 (MC 1.20.5 - 1.21.11)"
    echo -e "  ${GREEN}3${NC}) Java 17 (MC 1.17 - 1.20.4)"
    echo -e "  ${GREEN}4${NC}) Skip"
    echo ""
    read -p "Select [default: 1]: " choice

    case $choice in
        2) install_java 21 ;;
        3) install_java 17 ;;
        4) ;;
        *) install_java 25 ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────
# Dependencies
# ─────────────────────────────────────────────────────────────────────

install_dependencies() {
    log_step "Checking dependencies"
    local pkgs="curl jq screen unzip tar procps ca-certificates"
    [ "$IS_TERMUX" = true ] && pkgs="curl jq screen unzip tar procps coreutils"
    local need=false c
    for c in curl jq screen tar free; do command -v $c &>/dev/null || need=true; done
    if [ "$need" = true ]; then
        pkg_update
        spin "Installing tools ($pkgs)" pkg_install $pkgs
    fi
    local missing=""
    for c in curl jq screen tar; do command -v $c &>/dev/null || missing="$missing $c"; done
    [ -n "$missing" ] && { log_error "Missing tools:$missing"; exit 1; }
    log_success "Dependencies ready!"
}

# ─────────────────────────────────────────────────────────────────────
# Server Download Functions
# ─────────────────────────────────────────────────────────────────────

# Paper & Folia come from PaperMC's Fill v3 API.
# Versions print oldest -> newest (last line = latest), releases only;
# pre-releases/RCs can still be typed in by hand.
fill_versions() {
    api_get "$FILL_API/projects/$1" | jq -r '
        [.versions | to_entries[] | .value[]]
        | map(select(test("^[0-9]+(\\.[0-9]+)+$")))
        | reverse | .[]' 2>/dev/null | tail -12
}

# Latest build id. Includes experimental (ALPHA/BETA) builds unless
# STABLE_ONLY=true, since brand new versions often only have those.
fill_build() {
    local project=$1 v=$2 builds
    builds=$(api_get "$FILL_API/projects/$project/versions/$v/builds") || return 1
    if [ "$STABLE_ONLY" = true ]; then
        echo "$builds" | jq -r '[.[] | select(.channel == "STABLE")][0].id // empty' 2>/dev/null
    else
        echo "$builds" | jq -r '.[0].id // empty' 2>/dev/null
    fi
}

fill_download() {
    local project=$1 version=$2 build=$3 info url sha channel
    info=$(api_get "$FILL_API/projects/$project/versions/$version/builds/$build") || return 1
    url=$(echo "$info" | jq -r '.downloads["server:default"].url // empty')
    sha=$(echo "$info" | jq -r '.downloads["server:default"].checksums.sha256 // empty')
    channel=$(echo "$info" | jq -r '.channel // "STABLE"')
    [ -z "$url" ] && return 1

    log_step "Downloading ${project^} $version (build $build, $channel)..."
    [ "$channel" != "STABLE" ] && log_warn "This is an experimental $channel build - back up your world!"
    download_file "$url" "$SERVER_DIR/server.jar" "$sha" || return 1
    log_success "${project^} downloaded!"
}

get_paper_versions() { fill_versions paper; }
get_paper_build()    { fill_build paper "$1"; }
download_paper()     { fill_download paper "$1" "$2"; }

get_folia_versions() { fill_versions folia; }
get_folia_build()    { fill_build folia "$1"; }
download_folia()     { fill_download folia "$1" "$2"; }

get_purpur_versions() {
    api_get "$PURPUR_API" | jq -r '.versions[]' 2>/dev/null \
        | grep -E '^[0-9]+(\.[0-9]+)+$' | tail -12
}

get_purpur_build() {
    api_get "$PURPUR_API/$1" | jq -r '.builds.latest // empty' 2>/dev/null
}

download_purpur() {
    local version=$1 build=$2 sha
    sha=$(api_get "$PURPUR_API/$version/$build" | jq -r '.sha256 // empty' 2>/dev/null)
    log_step "Downloading Purpur $version (build $build)..."
    download_file "$PURPUR_API/$version/$build/download" "$SERVER_DIR/server.jar" "$sha" || return 1
    log_success "Purpur downloaded!"
}

get_versions() {
    case "$SERVER_TYPE" in
        purpur) get_purpur_versions ;;
        folia) get_folia_versions ;;
        *) get_paper_versions ;;
    esac
}

get_build() {
    case "$SERVER_TYPE" in
        purpur) get_purpur_build "$1" ;;
        folia) get_folia_build "$1" ;;
        *) get_paper_build "$1" ;;
    esac
}

download_server_jar() {
    local version=$1 build=$2
    mkdir -p "$SERVER_DIR"
    ensure_java_for "$version"
    echo "$JAVA_BIN" > "$SERVER_DIR/.mcms-java"
    case "$SERVER_TYPE" in
        purpur) download_purpur "$version" "$build" ;;
        folia) download_folia "$version" "$build" ;;
        *) download_paper "$version" "$build" ;;
    esac || { log_error "Download failed!"; exit 1; }
    echo "$SERVER_TYPE $version $build" > "$SERVER_DIR/.mcms-server"
    prefetch_mojang_jar "$version"
}

# ─────────────────────────────────────────────────────────────────────
# Geyser & Floodgate (Bedrock Support)
# ─────────────────────────────────────────────────────────────────────

download_geyser() {
    log_step "Downloading Geyser (Bedrock support)..."
    mkdir -p "$SERVER_DIR/plugins"
    download_file "$GEYSER_API" "$SERVER_DIR/plugins/Geyser-Spigot.jar" || {
        log_error "Geyser download failed!"
        return 1
    }
    log_success "Geyser downloaded!"
}

download_floodgate() {
    log_step "Downloading Floodgate (Bedrock auth)..."
    mkdir -p "$SERVER_DIR/plugins"
    download_file "$FLOODGATE_API" "$SERVER_DIR/plugins/floodgate-spigot.jar" || {
        log_error "Floodgate download failed!"
        return 1
    }
    log_success "Floodgate downloaded!"
}

configure_geyser() {
    mkdir -p "$SERVER_DIR/plugins/Geyser-Spigot"
    
    cat > "$SERVER_DIR/plugins/Geyser-Spigot/config.yml" << EOF
bedrock:
  address: 0.0.0.0
  port: $BEDROCK_PORT
  clone-remote-port: false
  motd1: "Mobile Minecraft Server"
  motd2: "Geyser Enabled"
  server-name: "Mobile Server"
remote:
  address: 127.0.0.1
  port: $JAVA_PORT
  auth-type: floodgate
passthrough-motd: true
passthrough-player-counts: true
command-suggestions: true
show-cooldown: title
emote-offhand-workaround: disabled
EOF
    log_success "Geyser configured!"
}

configure_floodgate() {
    mkdir -p "$SERVER_DIR/plugins/floodgate"
    
    cat > "$SERVER_DIR/plugins/floodgate/config.yml" << 'EOF'
username-prefix: "."
replace-spaces: true
disconnect:
  invalid-prefix: "Please remove the prefix from your name!"
  invalid-username: "Invalid username!"
player-link:
  enabled: true
  require-link: false
  allowed-link-type: any
EOF
    log_success "Floodgate configured!"
}

setup_geyser_floodgate() {
    download_geyser
    download_floodgate
    configure_geyser
    configure_floodgate
    ENABLE_GEYSER=true
}

select_geyser() {
    echo ""
    echo -e "${CYAN}Bedrock Support (Geyser + Floodgate):${NC}"
    separator
    echo -e "  Allows Bedrock players (PE, Console, Win10) to join!"
    echo ""
    echo -e "  ${GREEN}1${NC}) Enable Geyser + Floodgate ${YELLOW}[recommended]${NC}"
    echo -e "  ${GREEN}2${NC}) Skip (Java only)"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) ENABLE_GEYSER=false ;;
        *) ENABLE_GEYSER=true ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────
# Port Forwarding - playit.gg
# ─────────────────────────────────────────────────────────────────────

PLAYIT_TOMLS='$HOME/.config/playit_gg/playit.toml $HOME/.config/playit/playit.toml /etc/playit/playit.toml /var/lib/playit/playit.toml'

install_playit() {
    log_step "Installing playit.gg..."

    local base="https://github.com/playit-cloud/playit-agent/releases/latest/download"
    local playit_url=""
    case "$(uname -m)" in
        aarch64|arm64)         playit_url="$base/playit-linux-aarch64" ;;
        armv7l|armv8l|armhf)   playit_url="$base/playit-linux-armv7" ;;
        x86_64|amd64)          playit_url="$base/playit-linux-amd64" ;;
        i686|i386)             playit_url="$base/playit-linux-i686" ;;
        *) log_error "Unsupported arch: $(uname -m)"; return 1 ;;
    esac

    local bin_dir="/usr/local/bin"
    [ "$IS_TERMUX" = true ] && bin_dir="$PREFIX/bin"
    download_file "$playit_url" "$SCRIPT_DIR/playit.download" || { log_error "playit download failed"; return 1; }
    $SUDO install -m 755 "$SCRIPT_DIR/playit.download" "$bin_dir/playit" && rm -f "$SCRIPT_DIR/playit.download"

    # playit is a static Linux binary: on plain Termux it can't find
    # /etc/resolv.conf, so it runs under proot with Termux's one bound in
    [ "$IS_TERMUX" = true ] && pkg_install proot &>/dev/null

    log_success "playit.gg installed!"
}

check_playit_configured() {
    local f
    for f in $(eval echo "$PLAYIT_TOMLS"); do
        [ -f "$f" ] && return 0
    done
    return 1
}

# Wrapper the other scripts use to launch playit on any setup
create_playit_runner() {
    mkdir -p "$SERVER_DIR"
    cat > "$SERVER_DIR/playit-run.sh" << 'PLAYITRUN'
#!/bin/bash
# playit 2.x runs a daemon that needs /etc/resolv.conf and a writable
# /run/playit for its control socket (playitd.sock)
if [ ! -f /etc/os-release ] && [ -n "$PREFIX" ] && command -v proot &>/dev/null; then
    # Native Termux has neither: fake both with proot binds
    RUN_DIR="$HOME/.config/playit_gg/run"
    mkdir -p "$RUN_DIR"
    exec proot -b "$PREFIX/etc/resolv.conf:/etc/resolv.conf" -b "$RUN_DIR:/run/playit" playit "$@"
fi
if [ ! -w /run/playit ]; then
    { mkdir -p /run/playit 2>/dev/null && [ -w /run/playit ]; } || \
        { sudo mkdir -p /run/playit && sudo chown "$(id -u):$(id -g)" /run/playit; }
fi
exec playit "$@"
PLAYITRUN
    chmod +x "$SERVER_DIR/playit-run.sh"
}

setup_playit() {
    if ! command -v playit &>/dev/null; then
        install_playit || return 1
    fi
    create_playit_runner
    
    # Ensure server directory exists
    mkdir -p "$SERVER_DIR"
    
    echo ""
    echo -e "${CYAN}playit.gg Setup:${NC}"
    separator
    echo -e "  ${GREEN}playit.gg${NC} is FREE and supports both Java & Bedrock!"
    echo ""
    echo -e "  ${YELLOW}How it works:${NC}"
    echo -e "  1. Run playit setup (first time only)"
    echo -e "  2. Open the link shown in browser"
    echo -e "  3. Create account and claim your agent"
    echo -e "  4. Add tunnels in the web dashboard:"
    echo -e "     - Java: TCP port ${GREEN}$JAVA_PORT${NC}"
    [ "$ENABLE_GEYSER" = true ] && echo -e "     - Bedrock: UDP port ${GREEN}$BEDROCK_PORT${NC}"
    echo ""
    echo -e "  ${YELLOW}After setup, playit will auto-start with server!${NC}"
    echo ""
    
    # Create playit start script
    log_step "Creating playit scripts..."
    
    cat > "$SERVER_DIR/start-playit.sh" << 'PLAYITSCRIPT'
#!/bin/bash
cd "$(dirname "$0")"

echo ""
echo "════════════════════════════════════════════"
echo "  Starting playit.gg tunnel"
echo "════════════════════════════════════════════"
echo ""
echo "If this is your first time:"
echo "  1. A link will appear - open it in browser"
echo "  2. Create account / login"
echo "  3. Claim this agent"
echo "  4. Add tunnels in dashboard:"
echo "     - Minecraft Java: TCP port 25565"
echo "     - Minecraft Bedrock: UDP port 19132"
echo ""
echo "Your public address will show in the playit.gg dashboard!"
echo ""
echo "Press Ctrl+C to stop"
echo ""

"$(dirname "$0")/playit-run.sh"
PLAYITSCRIPT

    chmod +x "$SERVER_DIR/start-playit.sh"
    
    # Create background playit script with screen
    cat > "$SERVER_DIR/start-playit-background.sh" << 'PLAYITBG'
#!/bin/bash
cd "$(dirname "$0")"

# Check if already running
if screen -list | grep -q "\.playit"; then
    echo "playit is already running!"
    echo "Attach with: screen -r playit"
    exit 0
fi

echo "Starting playit.gg in background..."
screen -dmS playit ./playit-run.sh

sleep 2

if screen -list | grep -q "\.playit"; then
    echo ""
    echo "════════════════════════════════════════════"
    echo "  playit.gg started in background!"
    echo "════════════════════════════════════════════"
    echo ""
    echo "Commands:"
    echo "  Attach:  screen -r playit"
    echo "  Detach:  Ctrl+A then D"
    echo "  Stop:    Ctrl+C in attached screen"
    echo ""
    echo "Your public IP is in the playit.gg dashboard!"
    echo ""
else
    echo "Failed to start playit. Run ./start-playit.sh to see errors."
    exit 1
fi
PLAYITBG

    chmod +x "$SERVER_DIR/start-playit-background.sh"
    log_success "Created playit scripts"
    
    ENABLE_PLAYIT=true
    
    # Check if already configured
    if check_playit_configured; then
        log_info "playit.gg already configured!"
        PLAYIT_CONFIGURED=true
    else
        echo ""
        read -p "Run playit setup now? (y/n) [default: y]: " run_now
        run_now=${run_now:-y}
        
        if [[ "$run_now" =~ ^[Yy]$ ]]; then
            echo ""
            log_info "Starting playit... Follow the instructions!"
            log_info "After setup, press Ctrl+C to continue"
            echo ""
            "$SERVER_DIR/playit-run.sh"
            
            # Check if configured after running
            if check_playit_configured; then
                PLAYIT_CONFIGURED=true
                log_success "playit.gg configured successfully!"
            else
                log_warn "playit may not be fully configured. Run ./start-playit.sh to complete setup."
            fi
        else
            echo ""
            log_info "Run './start-playit.sh' to setup tunnels later"
        fi
    fi
}

# ─────────────────────────────────────────────────────────────────────
# Port Forwarding Menu
# ─────────────────────────────────────────────────────────────────────

select_port_forwarding() {
    echo ""
    echo -e "${CYAN}Port Forwarding (Play from anywhere):${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) None (LAN only)"
    echo -e "  ${GREEN}2${NC}) playit.gg (free, unlimited) ${YELLOW}[recommended]${NC}"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) setup_playit ;;
        *) log_info "LAN only mode" ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────
# Server Configuration
# ─────────────────────────────────────────────────────────────────────

setup_server_files() {
    log_step "Creating server directory..."
    mkdir -p "$SERVER_DIR/plugins"
    cd "$SERVER_DIR"
    
    # EULA
    echo "eula=true" > eula.txt
    log_success "EULA accepted"
    
    # Convert boolean to string for properties
    local online_mode_str="false"
    [ "$ONLINE_MODE" = true ] && online_mode_str="true"
    
    # server.properties
    cat > server.properties << EOF
# Server Settings - Generated by Minecraft Server Setup
server-port=$JAVA_PORT
gamemode=$GAMEMODE
difficulty=$DIFFICULTY
max-players=10
view-distance=8
simulation-distance=6
spawn-protection=0
online-mode=$online_mode_str
enable-command-block=true
motd=\u00A7b\u00A7lMobile Server \u00A77| \u00A7a${SERVER_TYPE^}
allow-flight=true
white-list=false
pvp=true
enable-status=true
level-type=$LEVEL_TYPE
generate-structures=true
level-name=world
EOF
    log_success "server.properties created"
}

create_start_script() {
    cat > "$SERVER_DIR/start.sh" << 'STARTSCRIPT'
#!/bin/bash
cd "$(dirname "$0")"

# ═══════════════════════════════════════════════════════════════
# Minecraft Server Start Script with Aikar's Flags
# ═══════════════════════════════════════════════════════════════

# Auto RAM detection
TOTAL_MEM=$(free -m 2>/dev/null | awk '/^Mem:/{print $2}')
TOTAL_MEM=${TOTAL_MEM:-2000}

if [ "$TOTAL_MEM" -gt 4000 ] 2>/dev/null; then
    XMX="2G"
    XMS="1G"
elif [ "$TOTAL_MEM" -gt 2000 ] 2>/dev/null; then
    XMX="1G"
    XMS="512M"
else
    XMX="512M"
    XMS="256M"
fi

echo ""
echo "════════════════════════════════════════════════"
echo "  Minecraft Server Starting"
echo "  Memory: ${XMS} min / ${XMX} max"
echo "  Using Aikar's optimized flags"
echo "════════════════════════════════════════════════"
echo ""

# Java picked by MCMS for this server version
JAVA=java
[ -f .mcms-java ] && [ -x "$(cat .mcms-java)" ] && JAVA=$(cat .mcms-java)
EXTRA_FLAGS=""
JAVA_MAJOR=$("$JAVA" -version 2>&1 | grep -m1 -oE 'version "[0-9]+' | grep -oE '[0-9]+$')
# Compact object headers save memory on Java 25+ (Paper recommends them)
[ "${JAVA_MAJOR:-0}" -ge 25 ] 2>/dev/null && EXTRA_FLAGS="-XX:+UseCompactObjectHeaders"

# Aikar's Flags - optimized for Minecraft servers
# https://docs.papermc.io/paper/aikars-flags
"$JAVA" $EXTRA_FLAGS \
    -Xms${XMS} \
    -Xmx${XMX} \
    -XX:+UseG1GC \
    -XX:+ParallelRefProcEnabled \
    -XX:MaxGCPauseMillis=200 \
    -XX:+UnlockExperimentalVMOptions \
    -XX:+DisableExplicitGC \
    -XX:+AlwaysPreTouch \
    -XX:G1NewSizePercent=30 \
    -XX:G1MaxNewSizePercent=40 \
    -XX:G1HeapRegionSize=8M \
    -XX:G1ReservePercent=20 \
    -XX:G1HeapWastePercent=5 \
    -XX:G1MixedGCCountTarget=4 \
    -XX:InitiatingHeapOccupancyPercent=15 \
    -XX:G1MixedGCLiveThresholdPercent=90 \
    -XX:G1RSetUpdatingPauseTimePercent=5 \
    -XX:SurvivorRatio=32 \
    -XX:+PerfDisableSharedMem \
    -XX:MaxTenuringThreshold=1 \
    -Dusing.aikars.flags=https://mcflags.emc.gs \
    -Daikars.new.flags=true \
    -jar server.jar nogui
STARTSCRIPT
    chmod +x "$SERVER_DIR/start.sh"
    
    # Background script with playit support
    cat > "$SERVER_DIR/start-background.sh" << 'BGSCRIPT'
#!/bin/bash
cd "$(dirname "$0")"

# Check if screen is installed
if ! command -v screen &>/dev/null; then
    echo "Error: screen is not installed!"
    echo "Install with: pkg install screen  (Termux)  or  apt install screen"
    exit 1
fi

# Check if server already running
if screen -list | grep -q "\.minecraft"; then
    echo ""
    echo "Server is already running!"
    echo "Attach with: screen -r minecraft"
    echo ""
else
    # Start server in screen session
    echo "Starting Minecraft server..."
    screen -dmS minecraft bash -c './start.sh; exec bash'
    sleep 2
    
    if screen -list | grep -q "\.minecraft"; then
        echo "Server started! (screen: minecraft)"
    else
        echo "Error: Failed to start server!"
        echo "Try running ./start.sh directly to see errors."
        exit 1
    fi
fi

# Check if playit is configured and start it
PLAYIT_CONFIGURED=false
for f in "$HOME/.config/playit_gg/playit.toml" "$HOME/.config/playit/playit.toml" \
         /etc/playit/playit.toml /var/lib/playit/playit.toml; do
    [ -f "$f" ] && PLAYIT_CONFIGURED=true
done

if [ "$PLAYIT_CONFIGURED" = true ] && [ -x ./playit-run.sh ] && command -v playit &>/dev/null; then
    if screen -list | grep -q "\.playit"; then
        echo "playit already running! (screen: playit)"
    else
        echo "Starting playit.gg tunnel..."
        screen -dmS playit ./playit-run.sh
        sleep 2
        
        if screen -list | grep -q "\.playit"; then
            echo "playit started! (screen: playit)"
        else
            echo "Warning: Failed to start playit"
        fi
    fi
fi

echo ""
echo "════════════════════════════════════════════════"
echo "  Services Running:"
echo "════════════════════════════════════════════════"
echo ""
screen -list | grep -E "\.(minecraft|playit)" || echo "  No screens found"
echo ""
echo "Commands:"
echo "  Server console:  screen -r minecraft"
echo "  playit console:  screen -r playit"
echo "  Detach:          Ctrl+A then D"
echo "  List screens:    screen -ls"
echo ""
BGSCRIPT
    chmod +x "$SERVER_DIR/start-background.sh"
    
    log_success "Start scripts created"
}

optimize_mobile() {
    mkdir -p "$SERVER_DIR/config"
    
    cat > "$SERVER_DIR/config/paper-global.yml" << 'EOF'
chunk-loading-basic:
  autoconfig-send-distance: true
  player-max-chunk-load-rate: 50.0
  player-max-concurrent-chunk-loads: 4.0
chunk-system:
  gen-parallelism: default
  io-threads: 2
  worker-threads: 2
EOF
    log_success "Mobile optimizations applied"
}


# ─────────────────────────────────────────────────────────────────────
# Selection Menus
# ─────────────────────────────────────────────────────────────────────

select_server_type() {
    echo ""
    echo -e "${CYAN}Server Software:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Paper - Fast & optimized ${YELLOW}[recommended]${NC}"
    echo -e "  ${GREEN}2${NC}) Purpur - More features & customization"
    echo -e "  ${GREEN}3${NC}) Folia - Multi-threaded (experimental)"
    echo ""
    echo -e "  ${YELLOW}Note: Folia requires plugins with Folia support${NC}"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) SERVER_TYPE="purpur" ;;
        3) SERVER_TYPE="folia" ;;
        *) SERVER_TYPE="paper" ;;
    esac
    log_info "Selected: ${SERVER_TYPE^}"
}

select_version() {
    echo ""
    echo -e "${CYAN}Version Selection Method:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Select from list ${YELLOW}[recommended]${NC}"
    echo -e "  ${GREEN}2${NC}) Enter version manually (e.g., 1.21.11, 26.4.1, 26.4-rc-2)"
    echo -e "  ${GREEN}3${NC}) Select from list, stable builds only (no experimental)"
    echo ""
    read -p "Select [default: 1]: " method
    
    if [ "$method" = "2" ]; then
        echo ""
        read -p "Enter Minecraft version (e.g., 1.21.11, 26.4.1): " manual_version
        if [ -n "$manual_version" ]; then
            SELECTED_VERSION="$manual_version"
            log_info "Using version: $SELECTED_VERSION"
            return
        fi
    fi
    
    [ "$method" = "3" ] && STABLE_ONLY=true
    log_info "Fetching ${SERVER_TYPE^} versions..."
    
    local versions_list=$(get_versions)
    [ -z "$versions_list" ] && { log_error "Failed to fetch versions"; exit 1; }
    
    readarray -t versions <<< "$versions_list"
    local count=${#versions[@]}
    
    echo ""
    echo -e "${CYAN}Minecraft Version:${NC}"
    separator
    echo -e "  ${YELLOW}(1 = latest, higher numbers = older versions)${NC}"
    echo ""
    
    for i in "${!versions[@]}"; do
        local num=$((count - i))
        local ver="${versions[$i]}"
        [ $num -eq 1 ] && echo -e "  ${GREEN}${num}${NC}) $ver ${YELLOW}[latest]${NC}" || echo -e "  ${GREEN}${num}${NC}) $ver"
    done
    
    echo ""
    read -p "Select (1-$count) [default: 1]: " choice
    
    [ -z "$choice" ] || [ "$choice" -lt 1 ] 2>/dev/null || [ "$choice" -gt "$count" ] 2>/dev/null && choice=1
    
    local idx=$((count - choice))
    SELECTED_VERSION="${versions[$idx]}"
    log_info "Selected: $SELECTED_VERSION"
}

select_ram() {
    echo ""
    echo -e "${CYAN}RAM Allocation:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Auto-detect ${YELLOW}[recommended]${NC}"
    echo -e "  ${GREEN}2${NC}) 512MB"
    echo -e "  ${GREEN}3${NC}) 1GB"
    echo -e "  ${GREEN}4${NC}) 2GB"
    echo -e "  ${GREEN}5${NC}) 3GB"
    echo -e "  ${GREEN}6${NC}) 4GB"
    echo -e "  ${GREEN}7${NC}) Custom (enter value like 6G)"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) RAM_SETTING="512M" ;;
        3) RAM_SETTING="1G" ;;
        4) RAM_SETTING="2G" ;;
        5) RAM_SETTING="3G" ;;
        6) RAM_SETTING="4G" ;;
        7)
            echo ""
            read -p "Enter RAM (e.g., 4G, 6G, 8G): " custom_ram
            # Validate format
            if [[ "$custom_ram" =~ ^[0-9]+[GMgm]$ ]]; then
                RAM_SETTING=$(echo "$custom_ram" | tr '[:lower:]' '[:upper:]')
            else
                log_warn "Invalid format, using auto-detect"
                RAM_SETTING="auto"
            fi
            ;;
        *) RAM_SETTING="auto" ;;
    esac
    
    [ "$RAM_SETTING" != "auto" ] && log_info "RAM: $RAM_SETTING"
}

select_online_mode() {
    echo ""
    echo -e "${CYAN}Online Mode (Account Verification):${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Offline (cracked/no verification) ${YELLOW}[recommended for Geyser]${NC}"
    echo -e "  ${GREEN}2${NC}) Online (requires Mojang account)"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) ONLINE_MODE=true; log_info "Online mode: ON" ;;
        *) ONLINE_MODE=false; log_info "Online mode: OFF" ;;
    esac
}

select_world_type() {
    echo ""
    echo -e "${CYAN}World Type:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Normal (default terrain)"
    echo -e "  ${GREEN}2${NC}) Flat (superflat)"
    echo -e "  ${GREEN}3${NC}) Large Biomes"
    echo -e "  ${GREEN}4${NC}) Amplified (extreme terrain)"
    echo -e "  ${GREEN}5${NC}) Single Biome"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) 
            LEVEL_TYPE="minecraft:flat"
            WORLD_TYPE="flat"
            ;;
        3) 
            LEVEL_TYPE="minecraft:large_biomes"
            WORLD_TYPE="large_biomes"
            ;;
        4) 
            LEVEL_TYPE="minecraft:amplified"
            WORLD_TYPE="amplified"
            ;;
        5) 
            LEVEL_TYPE="minecraft:single_biome_surface"
            WORLD_TYPE="single_biome"
            ;;
        *) 
            LEVEL_TYPE="minecraft:normal"
            WORLD_TYPE="normal"
            ;;
    esac
    log_info "World type: $WORLD_TYPE"
}

select_gamemode() {
    echo ""
    echo -e "${CYAN}Default Gamemode:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Survival"
    echo -e "  ${GREEN}2${NC}) Creative"
    echo -e "  ${GREEN}3${NC}) Adventure"
    echo -e "  ${GREEN}4${NC}) Spectator"
    echo ""
    read -p "Select [default: 1]: " choice
    
    case $choice in
        2) GAMEMODE="creative" ;;
        3) GAMEMODE="adventure" ;;
        4) GAMEMODE="spectator" ;;
        *) GAMEMODE="survival" ;;
    esac
}

select_difficulty() {
    echo ""
    echo -e "${CYAN}Difficulty:${NC}"
    separator
    echo -e "  ${GREEN}1${NC}) Peaceful"
    echo -e "  ${GREEN}2${NC}) Easy"
    echo -e "  ${GREEN}3${NC}) Normal"
    echo -e "  ${GREEN}4${NC}) Hard"
    echo ""
    read -p "Select [default: 3]: " choice
    
    case $choice in
        1) DIFFICULTY="peaceful" ;;
        2) DIFFICULTY="easy" ;;
        4) DIFFICULTY="hard" ;;
        *) DIFFICULTY="normal" ;;
    esac
}

# ─────────────────────────────────────────────────────────────────────
# Setup Flows
# ─────────────────────────────────────────────────────────────────────

show_completion() {
    cd "$SERVER_DIR"
    local online_str="off (cracked)"
    [ "$ONLINE_MODE" = true ] && online_str="on (premium)"
    local ram_str="auto"
    [ "$RAM_SETTING" != "auto" ] && [ -n "$RAM_SETTING" ] && ram_str="$RAM_SETTING"
    local ip; ip=$(lan_ip)

    echo ""
    echo -e "  ${GREEN}${BOLD}✓ Server ready!${NC}"
    section "Server"
    status_row "Software" "${GREEN}${SERVER_TYPE^} $SELECTED_VERSION${NC}"
    status_row "Java" "${GREEN}$JAVA_VERSION${NC}"
    status_row "RAM" "$ram_str"
    status_row "World" "$WORLD_TYPE · $GAMEMODE · $DIFFICULTY"
    status_row "Online" "$online_str"
    status_row "Folder" "$SERVER_DIR"

    section "Connect"
    status_row "This phone" "${GREEN}localhost:$JAVA_PORT${NC}"
    [ -n "$ip" ] && status_row "Same WiFi" "${GREEN}$ip:$JAVA_PORT${NC}"
    [ "$ENABLE_GEYSER" = true ] && status_row "Bedrock" "${GREEN}${ip:-localhost}  port $BEDROCK_PORT${NC}"
    if [ "$ENABLE_PLAYIT" = true ]; then
        if check_playit_configured; then
            status_row "Internet" "${GREEN}your playit.gg address${NC} ${DIM}(playit.gg dashboard)${NC}"
        else
            status_row "Internet" "${YELLOW}run ./start-playit.sh once to link playit${NC}"
        fi
    fi

    section "Run it"
    echo -e "  ${GREEN}./mcms.sh${NC}            menu: start, stop, console, backup"
    echo -e "  ${GREEN}./mcms.sh -b${NC}         start in background ${DIM}(+ playit)${NC}"
    echo -e "  ${GREEN}./mcms.sh -c${NC}         console ${DIM}(Ctrl+A then D to leave)${NC}"
    echo -e "  ${GREEN}./mcms.sh -x${NC}         stop safely"
    echo -e "  ${DIM}or inside $SERVER_DIR: ./start.sh${NC}"
    if [ "$IS_TERMUX" = true ] || [ -d /data/data/com.termux ]; then
        echo ""
        echo -e "  ${YELLOW}Tip:${NC} run ${GREEN}termux-wake-lock${NC} in Termux so Android doesn't kill the server"
    fi
}

quick_setup() {
    print_banner
    log_step "Quick Setup - Paper with defaults"
    separator
    
    check_internet
    
    # Set defaults
    SERVER_TYPE="paper"
    GAMEMODE="survival"
    DIFFICULTY="normal"
    ONLINE_MODE=false
    WORLD_TYPE="normal"
    LEVEL_TYPE="minecraft:normal"
    RAM_SETTING="auto"
    
    log_info "Fetching latest Paper version..."
    local versions=$(get_versions)
    SELECTED_VERSION=$(echo "$versions" | tail -1)
    [ -z "$SELECTED_VERSION" ] && { log_error "Failed to get version"; exit 1; }
    
    log_info "Version: $SELECTED_VERSION"
    
    local build=$(get_build "$SELECTED_VERSION")
    [ -z "$build" ] || [ "$build" = "null" ] && { log_error "No build found for $SELECTED_VERSION${STABLE_ONLY:+ (no stable build yet, try without stable-only)}"; exit 1; }
    log_info "Build: $build"
    
    setup_server_files
    download_server_jar "$SELECTED_VERSION" "$build"
    create_start_script
    optimize_mobile
    
    show_completion
}

custom_setup() {
    print_banner
    log_step "Custom Setup"
    separator
    
    check_internet
    select_server_type
    select_version
    select_ram
    select_gamemode
    select_difficulty
    select_world_type
    select_online_mode
    select_geyser
    select_port_forwarding
    
    echo ""
    log_step "Downloading and configuring..."
    separator
    
    local build=$(get_build "$SELECTED_VERSION")
    [ -z "$build" ] || [ "$build" = "null" ] && { log_error "No build found for $SELECTED_VERSION${STABLE_ONLY:+ (no stable build yet, try without stable-only)}"; exit 1; }
    
    setup_server_files
    download_server_jar "$SELECTED_VERSION" "$build"
    create_start_script
    optimize_mobile
    
    [ "$ENABLE_GEYSER" = true ] && setup_geyser_floodgate
    
    # Update RAM if not auto
    if [ "$RAM_SETTING" != "auto" ]; then
        # Update both XMX and XMS in start.sh
        sed -i "s/XMX=\"[^\"]*\"/XMX=\"$RAM_SETTING\"/" "$SERVER_DIR/start.sh"
        # Set XMS to half of XMX or same if small
        local xms_val
        case $RAM_SETTING in
            512M) xms_val="256M" ;;
            1G) xms_val="512M" ;;
            2G) xms_val="1G" ;;
            3G) xms_val="1G" ;;
            4G) xms_val="2G" ;;
            *) xms_val="1G" ;;
        esac
        sed -i "s/XMS=\"[^\"]*\"/XMS=\"$xms_val\"/" "$SERVER_DIR/start.sh"
    fi
    
    show_completion
}


# ─────────────────────────────────────────────────────────────────────
# Additional Setup Functions
# ─────────────────────────────────────────────────────────────────────

update_server() {
    print_banner
    
    [ ! -d "$SERVER_DIR" ] && { log_error "No server at $SERVER_DIR"; exit 1; }
    
    log_step "Update Server"
    separator
    
    select_server_type
    select_version
    
    local build=$(get_build "$SELECTED_VERSION")
    [ -z "$build" ] || [ "$build" = "null" ] && { log_error "No build found for $SELECTED_VERSION${STABLE_ONLY:+ (no stable build yet, try without stable-only)}"; exit 1; }
    
    # Backup
    [ -f "$SERVER_DIR/server.jar" ] && cp "$SERVER_DIR/server.jar" "$SERVER_DIR/server.jar.backup"
    
    download_server_jar "$SELECTED_VERSION" "$build"
    log_success "Updated to ${SERVER_TYPE^} $SELECTED_VERSION (build $build)"
}

add_geyser() {
    print_banner
    
    [ ! -d "$SERVER_DIR" ] && { log_error "No server at $SERVER_DIR"; exit 1; }
    
    log_step "Adding Geyser + Floodgate"
    separator
    
    setup_geyser_floodgate
    log_success "Geyser & Floodgate installed!"
    echo ""
    echo -e "${YELLOW}Restart your server to activate!${NC}"
}

setup_tunnels() {
    print_banner
    log_step "playit.gg Setup"
    separator
    
    # Ensure server directory exists
    mkdir -p "$SERVER_DIR"
    
    # Check if geyser is enabled
    [ -f "$SERVER_DIR/plugins/Geyser-Spigot.jar" ] && ENABLE_GEYSER=true
    
    echo -e "${CYAN}Scripts will be created in:${NC} $SERVER_DIR"
    echo ""
    
    setup_playit
    
    echo ""
    if [ "$ENABLE_PLAYIT" = true ]; then
        echo -e "${GREEN}Scripts created:${NC}"
        [ -f "$SERVER_DIR/start-playit.sh" ] && echo -e "  - ${GREEN}$SERVER_DIR/start-playit.sh${NC}"
        [ -f "$SERVER_DIR/start-playit-background.sh" ] && echo -e "  - ${GREEN}$SERVER_DIR/start-playit-background.sh${NC}"
        echo ""
    fi
}

lan_ip() {
    local ip
    ip=$(ip -4 -o addr show 2>/dev/null | awk '$2 != "lo" {print $4}' | cut -d/ -f1 | head -1)
    [ -z "$ip" ] && ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    [ -z "$ip" ] && ip=$(ifconfig 2>/dev/null | awk '/inet / && $2 != "127.0.0.1" {print $2; exit}')
    echo "$ip"
}

is_running() { command -v screen &>/dev/null && screen -list 2>/dev/null | grep -q "\.$1[[:space:]]"; }

status_row() { printf "  ${DIM}%-10s${NC} %b\n" "$1" "$2"; }

show_status() {
    local java_ver
    java_ver=$(check_java)

    section "Status"
    if [ -f "$SERVER_DIR/server.jar" ]; then
        local info="installed"
        [ -f "$SERVER_DIR/.mcms-server" ] && info=$(awk '{printf "%s %s (build %s)", toupper(substr($1,1,1)) substr($1,2), $2, $3}' "$SERVER_DIR/.mcms-server")
        status_row "Server" "${GREEN}$info${NC}"
        if is_running minecraft; then
            local ip; ip=$(lan_ip)
            status_row "State" "${GREEN}● running${NC}${ip:+  ${DIM}LAN: $ip:$JAVA_PORT${NC}}"
        else
            status_row "State" "${DIM}○ stopped${NC}"
        fi
        local java_used=""
        [ -f "$SERVER_DIR/.mcms-java" ] && java_used=$(java_major "$(cat "$SERVER_DIR/.mcms-java")")
        status_row "Java" "${GREEN}${java_used:-$java_ver}${NC}"
        local extras=""
        [ -f "$SERVER_DIR/plugins/Geyser-Spigot.jar" ] && extras="Geyser "
        [ -f "$SERVER_DIR/plugins/floodgate-spigot.jar" ] && extras="${extras}Floodgate "
        status_row "Bedrock" "$([ -n "$extras" ] && echo "${GREEN}$extras${NC}" || echo "${DIM}off${NC}")"
    else
        status_row "Server" "${YELLOW}not installed${NC} ${DIM}- start with Quick Setup${NC}"
        status_row "Java" "$([ "$java_ver" = none ] && echo "${DIM}not installed${NC}" || echo "${GREEN}$java_ver${NC}")"
    fi
    if command -v playit &>/dev/null; then
        if is_running playit; then status_row "playit" "${GREEN}● running${NC}"
        elif check_playit_configured; then status_row "playit" "${GREEN}configured${NC}"
        else status_row "playit" "${YELLOW}installed, not set up${NC}"
        fi
    else
        status_row "playit" "${DIM}not installed${NC}"
    fi
}

server_installed() {
    [ -f "$SERVER_DIR/start.sh" ] || { log_error "No server yet - run Quick Setup first"; return 1; }
}

start_background() {
    server_installed || return 1
    prepare_start || return 1
    command -v termux-wake-lock &>/dev/null && termux-wake-lock
    (cd "$SERVER_DIR" && ./start-background.sh)
}

open_console() {
    server_installed || return 1
    if is_running minecraft; then
        echo -e "  ${DIM}Detach (leave it running) with Ctrl+A then D${NC}"
        sleep 1
        screen -r minecraft
    else
        log_warn "Server is not running in the background"
    fi
}

stop_server() {
    if ! is_running minecraft; then
        log_info "Server is not running"
    else
        log_step "Stopping server"
        server_cmd "stop"
        local i
        for i in $(seq 1 60); do
            is_running minecraft || break
            # the screen keeps a shell open after the server exits
            pgrep -f "server.jar" &>/dev/null || { screen -S minecraft -X quit; break; }
            sleep 1
        done
        is_running minecraft && log_warn "Still shutting down, check with: screen -r minecraft" || log_success "Server stopped (world saved)"
    fi
    if is_running playit; then
        screen -S playit -X quit && log_success "playit stopped"
    fi
}

backup_world() {
    server_installed || return 1
    log_step "Backing up server"
    if is_running minecraft; then
        server_cmd "save-all flush"
        sleep 3
    fi
    local dest="$SERVER_DIR/backups/backup-$(date +%Y-%m-%d_%H-%M).tar.gz"
    mkdir -p "$SERVER_DIR/backups"
    spin "Compressing worlds, plugins and configs" tar -czf "$dest" -C "$SERVER_DIR" \
        --exclude=./backups --exclude=./cache --exclude=./libraries --exclude=./versions \
        --exclude=./logs --exclude='./*.jar' --exclude='./*.backup' . || { rm -f "$dest"; return 1; }
    log_success "Saved $(du -h "$dest" | cut -f1) → $dest"
    # keep the 5 newest
    ls -1t "$SERVER_DIR"/backups/backup-*.tar.gz 2>/dev/null | tail -n +6 | xargs -r rm -f
}

do_mcms_update() {
    check_internet
    if check_mcms_update; then
        read -rp "  Update now? (Y/n): " do_update
        [[ "${do_update:-y}" =~ ^[Yy]$ ]] && update_mcms
    fi
}

# ─────────────────────────────────────────────────────────────────────
# Main Menu
# ─────────────────────────────────────────────────────────────────────

# ─────────────────────────────────────────────────────────────────────
# Console helpers
# ─────────────────────────────────────────────────────────────────────

LOG_FILE_REL="logs/latest.log"

# Type a command into the running server console
server_cmd() {
    is_running minecraft || return 1
    screen -S minecraft -p 0 -X stuff "$*$(printf '\r')"
}

# Run a console command and print what the server answered
server_cmd_output() {
    local cmd=$1 wait=${2:-1.5} log="$SERVER_DIR/$LOG_FILE_REL" before=0
    [ -f "$log" ] && before=$(wc -l < "$log")
    server_cmd "$cmd" || { log_error "Server is not running"; return 1; }
    sleep "$wait"
    tail -n +"$((before + 1))" "$log" 2>/dev/null \
        | sed -E 's/\x1b\[[0-9;]*m//g; s/§.//g; s/^\[[^]]*\] *(\[[^]]*\])?:? *//' \
        | grep -v '^$' | sed 's/^/    /'
}

require_running() {
    is_running minecraft && return 0
    log_warn "Start the server first (s or b in the main menu)"
    return 1
}

restart_server() {
    server_installed || return 1
    stop_server
    sleep 1
    start_background
}

# Ask to restart when a change needs it
offer_restart() {
    if is_running minecraft; then
        read -rp "  Restart the server now to apply? (y/N): " r
        [[ "$r" =~ ^[Yy]$ ]] && restart_server
    else
        log_info "Changes apply next time you start the server"
    fi
}

server_version() { awk '{print $2}' "$SERVER_DIR/.mcms-server" 2>/dev/null; }
server_software() { awk '{print $1}' "$SERVER_DIR/.mcms-server" 2>/dev/null; }

# ─────────────────────────────────────────────────────────────────────
# Plugins (Modrinth)
# ─────────────────────────────────────────────────────────────────────

MODRINTH_API="https://api.modrinth.com/v2"
PLUGIN_DB_REL="plugins/.mcms-plugins"   # lines: "<project id> <slug> <file>"

# slug|name|what it does
POPULAR_PLUGINS=(
    "essentialsx|EssentialsX|/home, /tpa, /warp, /spawn, kits"
    "luckperms|LuckPerms|ranks and permissions"
    "worldedit|WorldEdit|fast building tools"
    "worldguard|WorldGuard|protect spawn and areas"
    "coreprotect|CoreProtect|see and undo griefing"
    "griefprevention|GriefPrevention|players claim their land"
    "chunky|Chunky|pre-generate the world (less lag)"
    "skinsrestorer|SkinsRestorer|skins on offline-mode servers"
    "tab-was-taken|TAB|custom tab list and name tags"
    "multiverse-core|Multiverse-Core|multiple worlds"
    "simple-voice-chat|Simple Voice Chat|proximity voice chat"
)

plugin_loaders() {
    if [ "$(server_software)" = "folia" ]; then echo '["folia"]'
    else echo '["paper","spigot","bukkit","purpur"]'
    fi
}

uri() { jq -rn --arg v "$1" '$v|@uri'; }

# plugin_install <slug or project id> [depth]
plugin_install() {
    local project=$1 depth=${2:-0}
    local version loaders db="$SERVER_DIR/$PLUGIN_DB_REL"
    version=$(server_version)
    [ -z "$version" ] && { log_error "Install a server first"; return 1; }
    loaders=$(plugin_loaders)
    mkdir -p "$SERVER_DIR/plugins"; touch "$db"

    local info id slug title
    info=$(api_get "$MODRINTH_API/project/$project") || { log_error "Plugin '$project' not found"; return 1; }
    id=$(echo "$info" | jq -r .id); slug=$(echo "$info" | jq -r .slug); title=$(echo "$info" | jq -r .title)
    # Dependencies that are already installed are skipped
    [ "$depth" -gt 0 ] && grep -q "^$id " "$db" && return 0

    local base="$MODRINTH_API/project/$id/version?loaders=$(uri "$loaders")"
    local pick_q='(map(select(.version_type == "release"))[0]) // .[0] // empty'
    local pick
    pick=$(api_get "$base&game_versions=$(uri "[\"$version\"]")" | jq -c "$pick_q" 2>/dev/null)
    if [ -z "$pick" ]; then
        pick=$(api_get "$base" | jq -c "$pick_q" 2>/dev/null)
        [ -z "$pick" ] && { log_error "$title has no build for ${SERVER_TYPE:-this server}"; return 1; }
        log_warn "$title doesn't list $version yet, using its newest build (may not work)"
    fi

    local file url name sha vnum
    file=$(echo "$pick" | jq -c '(.files | map(select(.primary))[0]) // .files[0]')
    url=$(echo "$file" | jq -r .url); name=$(echo "$file" | jq -r .filename)
    sha=$(echo "$file" | jq -r '.hashes.sha1 // empty'); vnum=$(echo "$pick" | jq -r .version_number)

    # Required dependencies first (e.g. ViaBackwards needs ViaVersion)
    local dep
    if [ "$depth" -lt 3 ]; then
        for dep in $(echo "$pick" | jq -r '.dependencies[]? | select(.dependency_type == "required") | .project_id // empty'); do
            plugin_install "$dep" $((depth + 1))
        done
    fi

    # Remove the old jar when updating
    local old
    old=$(awk -v id="$id" '$1 == id {print $3}' "$db")
    [ -n "$old" ] && [ "$old" != "$name" ] && rm -f "$SERVER_DIR/plugins/$old"

    printf "  ${CYAN}↓${NC} %s ${DIM}%s${NC}\n" "$title" "$vnum"
    download_file "$url" "$SERVER_DIR/plugins/$name" "$sha" || { log_error "$title download failed"; return 1; }
    { grep -v "^$id " "$db"; echo "$id $slug $name"; } > "$db.tmp" && mv "$db.tmp" "$db"
    log_success "$title installed"
}

plugin_list_installed() {
    local db="$SERVER_DIR/$PLUGIN_DB_REL" f n=0
    for f in "$SERVER_DIR"/plugins/*.jar; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        printf "  ${DIM}%2d${NC}  %s\n" "$n" "$(basename "$f")"
    done
    [ $n -eq 0 ] && echo -e "  ${DIM}No plugins yet${NC}"
}

plugin_remove() {
    local jars=() f
    for f in "$SERVER_DIR"/plugins/*.jar; do [ -f "$f" ] && jars+=("$f"); done
    [ ${#jars[@]} -eq 0 ] && { log_info "No plugins installed"; return; }
    section "Remove a plugin"
    plugin_list_installed
    echo ""
    read -rp "  Number to remove (Enter to cancel): " n
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#jars[@]} ] || return
    local jar=${jars[$((n - 1))]} name
    name=$(basename "$jar")
    rm -f "$jar"
    local db="$SERVER_DIR/$PLUGIN_DB_REL"
    [ -f "$db" ] && awk -v f="$name" '$3 != f' "$db" > "$db.tmp" && mv "$db.tmp" "$db"
    log_success "Removed $name ${DIM}(its config folder was kept)${NC}"
}

plugin_update_all() {
    local db="$SERVER_DIR/$PLUGIN_DB_REL" id slug file
    [ -s "$db" ] || { log_info "No plugins installed through MCMS"; return; }
    log_step "Updating plugins"
    while read -r id slug file; do
        plugin_install "$id"
    done < <(cat "$db")
}

plugin_search() {
    local q version hits
    read -rp "  Search Modrinth for: " q
    [ -z "$q" ] && return
    version=$(server_version)
    local cat="paper"; [ "$(server_software)" = "folia" ] && cat="folia"
    local facets="[[\"project_type:plugin\"],[\"categories:$cat\"],[\"versions:$version\"]]"
    hits=$(api_get "$MODRINTH_API/search?limit=10&query=$(uri "$q")&facets=$(uri "$facets")") || { log_error "Search failed"; return; }
    local count
    count=$(echo "$hits" | jq '.hits | length')
    [ "$count" -eq 0 ] && { log_warn "Nothing found for '$q' on $version"; return; }
    section "Results for '$q'"
    echo "$hits" | jq -r '.hits | to_entries[] | "\(.key + 1)\t\(.value.title)\t\(.value.description[0:45])\t\(.value.downloads)"' \
        | while IFS=$'\t' read -r i t d dl; do
            printf "  ${GREEN}${BOLD}%2s${NC}  %-24s ${DIM}%s${NC}\n" "$i" "${t:0:24}" "$d"
        done
    echo ""
    read -rp "  Install which? (number, Enter to cancel): " n
    [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le "$count" ] || return
    plugin_install "$(echo "$hits" | jq -r ".hits[$((n - 1))].project_id")"
}

plugins_menu() {
    server_installed || return 1
    [ -n "$(server_version)" ] || { log_error "Reinstall the server with MCMS 2.x to use the plugin installer"; return 1; }
    local changed=false
    while true; do
        print_banner
        section "Installed plugins  ${DIM}($(server_software) $(server_version))${NC}"
        plugin_list_installed
        section "Popular"
        local i=1 entry slug name desc
        for entry in "${POPULAR_PLUGINS[@]}"; do
            IFS='|' read -r slug name desc <<< "$entry"
            local mark=""
            grep -q " $slug " "$SERVER_DIR/$PLUGIN_DB_REL" 2>/dev/null && mark=" ${GREEN}✓${NC}"
            printf "  ${GREEN}${BOLD}%3s${NC}  %-28b ${DIM}%s${NC}\n" "$i" "$name$mark" "$desc"
            i=$((i + 1))
        done
        section "Actions"
        menu_item f "Search all plugins" "Modrinth"
        menu_item u "Update all" ""
        menu_item d "Remove a plugin" ""
        menu_item 0 "Back" ""
        echo ""
        read -rp "  Select › " c
        case ${c,,} in
            0|q|"") break ;;
            f) plugin_search && changed=true; pause ;;
            u) plugin_update_all && changed=true; pause ;;
            d) plugin_remove && changed=true; pause ;;
            *)
                if [[ "$c" =~ ^[0-9]+$ ]] && [ "$c" -ge 1 ] && [ "$c" -le ${#POPULAR_PLUGINS[@]} ]; then
                    IFS='|' read -r slug name desc <<< "${POPULAR_PLUGINS[$((c - 1))]}"
                    plugin_install "$slug" && changed=true
                    [ "$slug" = "simple-voice-chat" ] && log_info "Voice chat uses UDP port 24454 (add it in playit too)"
                    pause
                fi
                ;;
        esac
    done
    [ "$changed" = true ] && offer_restart
}

# Let players on other Minecraft versions join
install_via() {
    server_installed || return 1
    log_step "Installing ViaVersion + ViaBackwards"
    echo -e "  ${DIM}Newer clients can join with ViaVersion, older ones with ViaBackwards${NC}"
    plugin_install viaversion && plugin_install viabackwards && offer_restart
}

# ─────────────────────────────────────────────────────────────────────
# Settings (server.properties)
# ─────────────────────────────────────────────────────────────────────

prop_get() {
    grep -m1 "^$1=" "$SERVER_DIR/server.properties" 2>/dev/null | cut -d= -f2-
}

prop_set() {
    local f="$SERVER_DIR/server.properties"
    touch "$f"
    K="$1" V="$2" awk -F= '
        $1 == ENVIRON["K"] { print ENVIRON["K"] "=" ENVIRON["V"]; done = 1; next }
        { print }
        END { if (!done) print ENVIRON["K"] "=" ENVIRON["V"] }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}

# MOTD as plain text, without color codes
motd_plain() { prop_get motd | sed -E 's/\\u00[aA]7.//g; s/§.//g'; }

on_off() { [ "$1" = true ] && echo "${GREEN}on${NC}" || echo "${DIM}off${NC}"; }

settings_menu() {
    server_installed || return 1
    local changed=false
    while true; do
        print_banner
        section "Server settings"
        menu_item 1  "MOTD"              "$(motd_plain)"
        menu_item 2  "Max players"       "$(prop_get max-players)"
        menu_item 3  "Game mode"         "$(prop_get gamemode)"
        menu_item 4  "Difficulty"        "$(prop_get difficulty)"
        menu_item 5  "Whitelist"         "$(prop_get white-list)"
        menu_item 6  "Online mode"       "$(prop_get online-mode)  (true = premium accounts only)"
        menu_item 7  "PvP"               "$(prop_get pvp)"
        menu_item 8  "View distance"     "$(prop_get view-distance) chunks"
        menu_item 9  "Simulation dist."  "$(prop_get simulation-distance) chunks"
        menu_item 10 "World seed"        "$(prop_get level-seed) (new worlds only)"
        echo ""
        menu_item r "Restart server now" ""
        menu_item 0 "Back" ""
        echo ""
        read -rp "  Select › " c
        local v
        case ${c,,} in
            0|q|"") break ;;
            r) restart_server; changed=false; pause ;;
            1)
                echo -e "  ${DIM}Color codes allowed: &a green, &b aqua, &e yellow, &c red, &l bold${NC}"
                read -rp "  New MOTD: " v
                [ -n "$v" ] && { prop_set motd "$(echo "$v" | sed 's/&\([0-9a-fk-or]\)/\\u00A7\1/g')"; changed=true; }
                ;;
            2) read -rp "  Max players: " v
               [[ "$v" =~ ^[0-9]+$ ]] && { prop_set max-players "$v"; changed=true; } ;;
            3) echo -e "  ${GREEN}1${NC} survival  ${GREEN}2${NC} creative  ${GREEN}3${NC} adventure  ${GREEN}4${NC} spectator"
               read -rp "  Game mode: " v
               case $v in 1) v=survival;; 2) v=creative;; 3) v=adventure;; 4) v=spectator;; *) v="";; esac
               [ -n "$v" ] && { prop_set gamemode "$v"; server_cmd "defaultgamemode $v"; changed=true; } ;;
            4) echo -e "  ${GREEN}1${NC} peaceful  ${GREEN}2${NC} easy  ${GREEN}3${NC} normal  ${GREEN}4${NC} hard"
               read -rp "  Difficulty: " v
               case $v in 1) v=peaceful;; 2) v=easy;; 3) v=normal;; 4) v=hard;; *) v="";; esac
               # Applies live, no restart needed
               [ -n "$v" ] && { prop_set difficulty "$v"; server_cmd "difficulty $v"; log_success "Difficulty: $v"; sleep 1; } ;;
            5) if [ "$(prop_get white-list)" = true ]; then v=false; else v=true; fi
               prop_set white-list "$v"; prop_set enforce-whitelist "$v"
               server_cmd "whitelist $([ "$v" = true ] && echo on || echo off)"
               log_success "Whitelist: $v"
               [ "$v" = true ] && log_info "Add players under Players → Whitelist add"
               sleep 1 ;;
            6) if [ "$(prop_get online-mode)" = true ]; then v=false; else v=true; fi
               prop_set online-mode "$v"; changed=true
               [ "$v" = false ] && log_warn "Offline mode: anyone can join with any name - use a whitelist or AuthMe"
               sleep 1 ;;
            7) if [ "$(prop_get pvp)" = false ]; then v=true; else v=false; fi
               prop_set pvp "$v"; changed=true ;;
            8) read -rp "  View distance (2-32, phones: 6-10): " v
               [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -ge 2 ] && [ "$v" -le 32 ] && { prop_set view-distance "$v"; changed=true; } ;;
            9) read -rp "  Simulation distance (2-32, phones: 4-6): " v
               [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -ge 2 ] && [ "$v" -le 32 ] && { prop_set simulation-distance "$v"; changed=true; } ;;
            10) read -rp "  Seed (blank = random): " v
                prop_set level-seed "$v"
                log_info "The seed is used when a new world is made (delete the world folders to regenerate)"
                sleep 2 ;;
        esac
    done
    [ "$changed" = true ] && offer_restart
}

# ─────────────────────────────────────────────────────────────────────
# Players
# ─────────────────────────────────────────────────────────────────────

json_names() {
    [ -s "$1" ] && jq -r '.[].name' "$1" 2>/dev/null | paste -sd, - | sed 's/,/, /g'
}

players_menu() {
    server_installed || return 1
    while true; do
        print_banner
        section "Players"
        local ops wl
        ops=$(json_names "$SERVER_DIR/ops.json"); wl=$(json_names "$SERVER_DIR/whitelist.json")
        status_row "Ops" "${ops:-${DIM}none${NC}}"
        status_row "Whitelist" "${wl:-${DIM}none${NC}} ${DIM}($(prop_get white-list | sed 's/true/on/;s/false/off/'))${NC}"
        if is_running minecraft; then
            echo ""
            server_cmd_output "list" 1
        else
            echo -e "\n  ${YELLOW}!${NC} Server is stopped - start it to manage players"
        fi
        section "Actions"
        menu_item 1 "Op (admin)" ""
        menu_item 2 "De-op" ""
        menu_item 3 "Whitelist add" ""
        menu_item 4 "Whitelist remove" ""
        menu_item 5 "Kick" ""
        menu_item 6 "Ban" ""
        menu_item 7 "Unban" ""
        menu_item 8 "Message everyone" "/say"
        menu_item 9 "Run a command" "any console command"
        menu_item 0 "Back" ""
        echo ""
        read -rp "  Select › " c
        local cmd="" p
        case ${c,,} in
            0|q|"") break ;;
            1|2|3|4|5|6|7)
                require_running || { pause; continue; }
                read -rp "  Player name: " p
                [[ "$p" =~ ^[A-Za-z0-9_.]{2,16}$ ]] || { log_error "Invalid name"; pause; continue; }
                case $c in
                    1) cmd="op $p" ;;            2) cmd="deop $p" ;;
                    3) cmd="whitelist add $p" ;; 4) cmd="whitelist remove $p" ;;
                    5) read -rp "  Reason (optional): " r; cmd="kick $p $r" ;;
                    6) read -rp "  Reason (optional): " r; cmd="ban $p $r" ;;
                    7) cmd="pardon $p" ;;
                esac ;;
            8) require_running || { pause; continue; }
               read -rp "  Message: " p; [ -n "$p" ] && cmd="say $p" ;;
            9) require_running || { pause; continue; }
               read -rp "  Command (no /): " p; cmd="${p#/}" ;;
        esac
        if [ -n "$cmd" ]; then
            echo ""
            server_cmd_output "$cmd" 1.5
            pause
        fi
    done
}

# ─────────────────────────────────────────────────────────────────────
# Live stats
# ─────────────────────────────────────────────────────────────────────

server_pid() { pgrep -f -- '-jar server.jar' 2>/dev/null | head -1; }

# CPU ticks used by a process so far
proc_ticks() { awk '{print $14 + $15}' "/proc/$1/stat" 2>/dev/null; }

battery_info() {
    local b=/sys/class/power_supply/battery cap temp out=""
    cap=$(cat $b/capacity 2>/dev/null)
    temp=$(cat $b/temp 2>/dev/null)
    [ -n "$cap" ] && out="$cap%"
    [ -n "$temp" ] && out="$out  $(awk -v t="$temp" 'BEGIN{printf "%.1f°C", t/10}')"
    if [ -z "$temp" ]; then
        temp=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
        [ -n "$temp" ] && out="$out  CPU $(awk -v t="$temp" 'BEGIN{printf "%.0f°C", (t > 1000 ? t/1000 : t)}')"
    fi
    echo "${out:-n/a (Android hides it)}"
}

bar() {
    # bar <percent> - small usage bar
    local p=${1%.*} w=20 i out="" color=$GREEN
    [[ "$p" =~ ^[0-9]+$ ]] || p=0
    [ "$p" -gt 100 ] && p=100
    [ "$p" -ge 70 ] && color=$YELLOW
    [ "$p" -ge 90 ] && color=$RED
    local fill=$((p * w / 100))
    out="$color"
    for ((i = 0; i < w; i++)); do
        [ $i -eq $fill ] && out="$out$DIM"
        [ $i -lt $fill ] && out="$out█" || out="$out░"
    done
    printf "%b" "$out$NC"
}

live_stats() {
    server_installed || return 1
    local log="$SERVER_DIR/$LOG_FILE_REL" hz cores prev_ticks="" prev_time="" world_size disk
    hz=$(getconf CLK_TCK 2>/dev/null || echo 100)
    cores=$(nproc 2>/dev/null || echo 1)
    world_size=$(du -sh "$SERVER_DIR"/world* 2>/dev/null | awk '{print $1}' | paste -sd+ - )
    disk=$(df -h "$SERVER_DIR" 2>/dev/null | awk 'NR==2 {print $4 " free of " $2}')

    while true; do
        local pid tps="" players="" cpu="" ram="" up=""
        pid=$(server_pid)
        if [ -n "$pid" ] && is_running minecraft; then
            server_cmd "tps"; server_cmd "list"
            sleep 1
            tps=$(grep -a "TPS from last" "$log" 2>/dev/null | tail -1 | sed -E 's/\x1b\[[0-9;]*m//g; s/§.//g; s/.*: *//; s/\*//g')
            players=$(grep -aE "There are [0-9]+ (of a max of|/)" "$log" 2>/dev/null | tail -1 \
                | sed -E 's/\x1b\[[0-9;]*m//g; s/§.//g; s/^\[[^]]*\] *(\[[^]]*\])?:? *//')
            ram=$(ps -o rss= -p "$pid" 2>/dev/null | awk '{printf "%d", $1/1024}')
            up=$(ps -o etime= -p "$pid" 2>/dev/null | tr -d ' ')
            local ticks now
            ticks=$(proc_ticks "$pid"); now=$(date +%s.%N)
            if [ -n "$prev_ticks" ] && [ -n "$ticks" ]; then
                cpu=$(awk -v t="$ticks" -v pt="$prev_ticks" -v n="$now" -v pn="$prev_time" -v hz="$hz" -v c="$cores" \
                    'BEGIN { d = n - pn; if (d > 0) printf "%.0f", (t - pt) / hz / d / c * 100; else print 0 }')
            fi
            prev_ticks=$ticks; prev_time=$now
        fi

        local mem_total mem_used mem_pct
        read -r mem_total mem_used < <(free -m 2>/dev/null | awk '/^Mem:/ {print $2, $3}')
        mem_pct=$(( ${mem_used:-0} * 100 / ${mem_total:-1} ))

        clear
        echo -e "\n  ${GREEN}${BOLD}MCMS Live Stats${NC}  ${DIM}$(date +%H:%M:%S) · refreshes every few seconds · any key to exit${NC}"
        section "Server"
        if [ -n "$pid" ]; then
            status_row "State" "${GREEN}● running${NC}  ${DIM}up ${up:-?}${NC}"
            status_row "Software" "$(server_software) $(server_version)"
            status_row "TPS" "${tps:-${DIM}waiting...${NC}}  ${DIM}(20 = perfect)${NC}"
            status_row "Players" "${players:-${DIM}waiting...${NC}}"
            status_row "Server RAM" "${ram:-?} MB"
            if [ -n "$cpu" ]; then status_row "Server CPU" "$(bar "$cpu") ${cpu}%"
            else status_row "Server CPU" "${DIM}measuring...${NC}"; fi
        else
            status_row "State" "${DIM}○ stopped${NC}"
        fi
        section "Phone"
        status_row "RAM" "$(bar "$mem_pct") ${mem_used:-?} / ${mem_total:-?} MB"
        status_row "Battery" "$(battery_info)"
        status_row "Storage" "${disk:-?}"
        status_row "Worlds" "${world_size:-none yet}"
        echo ""
        read -rsn1 -t 3 _ && break
    done
}

main_menu() {
    while true; do
        print_banner
        show_status

        section "Setup"
        menu_item 1 "Quick Setup" "Paper, latest version, defaults"
        menu_item 2 "Custom Setup" "pick software, version, world..."
        menu_item 3 "Add Bedrock support" "Geyser + Floodgate"
        menu_item 4 "Play with friends online" "playit.gg tunnel"
        menu_item 5 "Let any version join" "ViaVersion + ViaBackwards"

        section "Server"
        if is_running minecraft; then
            menu_item c "Open console" "Ctrl+A, D to leave"
            menu_item x "Stop server" ""
        else
            menu_item s "Start (this screen)" ""
            menu_item b "Start in background" "keeps running"
        fi
        menu_item i "Live stats" "TPS, RAM, CPU, battery"
        menu_item v "Change version / update" ""
        menu_item k "Back up worlds" "keeps last 5"

        section "Manage"
        menu_item p "Plugins" "install from Modrinth"
        menu_item e "Settings" "MOTD, players, whitelist..."
        menu_item o "Players" "op, kick, ban, whitelist"

        section "More"
        menu_item j "Install Java" ""
        menu_item u "Update MCMS" ""
        menu_item n "What's new" ""
        menu_item r "Remove server" ""
        menu_item q "Quit" ""
        echo ""
        read -rp "  Select › " choice

        case ${choice,,} in
            1) check_environment; install_dependencies; quick_setup; pause ;;
            2) check_environment; install_dependencies; custom_setup; pause ;;
            3) check_environment; install_dependencies; add_geyser; pause ;;
            4) check_environment; install_dependencies; setup_tunnels; pause ;;
            j) check_environment; select_java; pause ;;
            5) check_environment; install_dependencies; install_via; pause ;;
            i) live_stats ;;
            p) install_dependencies; plugins_menu ;;
            e) settings_menu ;;
            o) install_dependencies; players_menu ;;
            v|6) check_environment; install_dependencies; update_server; pause ;;
            s|7) server_installed && prepare_start && (cd "$SERVER_DIR" && ./start.sh); pause ;;
            b) start_background; pause ;;
            c) open_console ;;
            x) stop_server; pause ;;
            k) backup_world; pause ;;
            u|8) do_mcms_update; pause ;;
            n) show_changelog; pause ;;
            r|9)
                echo ""
                read -rp "  Delete ALL server data in $SERVER_DIR? (type 'yes'): " confirm_del
                if [ "$confirm_del" = "yes" ]; then
                    stop_server &>/dev/null
                    rm -rf "$SERVER_DIR"; log_success "Uninstalled"
                else
                    log_info "Cancelled"
                fi
                pause
                ;;
            0|q) echo -e "\n  ${GREEN}Bye!${NC}\n"; exit 0 ;;
        esac
    done
}

# ─────────────────────────────────────────────────────────────────────
# Command Line Interface
# ─────────────────────────────────────────────────────────────────────

show_help() {
    echo "MCMS - Minecraft Mobile Server v$MCMS_VERSION"
    echo "$MCMS_REPO"
    echo ""
    echo "Usage: $0 [command]"
    echo ""
    echo "Commands:"
    echo "  --quick, -q        Quick setup (Paper, latest, LAN only)"
    echo "  --purpur, -p       Quick setup with Purpur"
    echo "  --folia, -f        Quick setup with Folia"
    echo "  --geyser, -g       Add Geyser + Floodgate"
    echo "  --playit           Setup playit.gg tunneling"
    echo "  --java [17|21|25]  Install Java version"
    echo "  --start, -s        Start server"
    echo "  --background, -b   Start in background"
    echo "  --stop, -x         Stop server (and playit)"
    echo "  --console, -c      Open the server console"
    echo "  --backup, -k       Back up worlds/plugins/configs"
    echo "  --plugins          Install/remove plugins"
    echo "  --via              Add ViaVersion + ViaBackwards"
    echo "  --settings         Edit server settings"
    echo "  --players          Op, kick, ban, whitelist"
    echo "  --stats, -i        Live stats (TPS, RAM, CPU)"
    echo "  --cmd <command>    Run a console command"
    echo "  --status           Show status"
    echo "  --changelog        What's new"
    echo "  --update           Check for MCMS updates"
    echo "  --help, -h         Show this help"
    echo ""
    echo "Run without arguments for interactive menu"
}

quick_purpur() {
    print_banner
    log_step "Quick Setup - Purpur"
    separator
    
    check_internet
    
    # Set defaults
    SERVER_TYPE="purpur"
    GAMEMODE="survival"
    DIFFICULTY="normal"
    ONLINE_MODE=false
    WORLD_TYPE="normal"
    LEVEL_TYPE="minecraft:normal"
    RAM_SETTING="auto"
    
    log_info "Fetching latest Purpur version..."
    local versions=$(get_purpur_versions)
    SELECTED_VERSION=$(echo "$versions" | tail -1)
    [ -z "$SELECTED_VERSION" ] && { log_error "Failed to get version"; exit 1; }
    
    local build=$(get_purpur_build "$SELECTED_VERSION")
    [ -z "$build" ] || [ "$build" = "null" ] && { log_error "No build found for $SELECTED_VERSION${STABLE_ONLY:+ (no stable build yet, try without stable-only)}"; exit 1; }
    
    setup_server_files
    download_server_jar "$SELECTED_VERSION" "$build"
    create_start_script
    optimize_mobile
    
    show_completion
}

quick_folia() {
    print_banner
    log_step "Quick Setup - Folia (Multi-threaded)"
    separator
    
    echo -e "${YELLOW}Note: Folia is experimental and requires Folia-compatible plugins!${NC}"
    echo ""
    
    check_internet
    
    # Set defaults
    SERVER_TYPE="folia"
    GAMEMODE="survival"
    DIFFICULTY="normal"
    ONLINE_MODE=false
    WORLD_TYPE="normal"
    LEVEL_TYPE="minecraft:normal"
    RAM_SETTING="auto"
    
    log_info "Fetching latest Folia version..."
    local versions=$(get_folia_versions)
    SELECTED_VERSION=$(echo "$versions" | tail -1)
    [ -z "$SELECTED_VERSION" ] && { log_error "Failed to get version"; exit 1; }
    
    local build=$(get_folia_build "$SELECTED_VERSION")
    [ -z "$build" ] || [ "$build" = "null" ] && { log_error "No build found for $SELECTED_VERSION${STABLE_ONLY:+ (no stable build yet, try without stable-only)}"; exit 1; }
    
    setup_server_files
    download_server_jar "$SELECTED_VERSION" "$build"
    create_start_script
    optimize_mobile
    
    show_completion
}

# ─────────────────────────────────────────────────────────────────────
# Entry Point
# ─────────────────────────────────────────────────────────────────────

case "$1" in
    --quick|-q)
        check_environment
        install_dependencies
        quick_setup
        ;;
    --purpur|-p)
        check_environment
        install_dependencies
        quick_purpur
        ;;
    --folia|-f)
        check_environment
        install_dependencies
        quick_folia
        ;;
    --geyser|-g)
        check_environment
        add_geyser
        ;;
    --playit)
        check_environment
        install_dependencies
        [ -f "$SERVER_DIR/plugins/Geyser-Spigot.jar" ] && ENABLE_GEYSER=true
        setup_playit
        ;;
    --java)
        check_environment
        if [ -n "$2" ]; then install_java "$2"; else select_java; fi
        ;;
    --start|-s)
        server_installed && prepare_start && { cd "$SERVER_DIR"; ./start.sh; }
        ;;
    --background|-b)
        start_background
        ;;
    --status)
        show_status
        echo ""
        ;;
    --stop|-x)
        stop_server
        ;;
    --console|-c)
        open_console
        ;;
    --backup|-k)
        backup_world
        ;;
    --plugins)
        check_environment; install_dependencies; plugins_menu
        ;;
    --via)
        check_environment; install_dependencies; install_via
        ;;
    --settings)
        settings_menu
        ;;
    --players)
        players_menu
        ;;
    --stats|-i)
        live_stats
        ;;
    --cmd)
        shift; server_cmd_output "$*"
        ;;
    --changelog|--whats-new)
        show_changelog
        echo ""
        ;;
    --update|-u)
        do_mcms_update
        ;;
    --version|-v)
        echo "MCMS v$MCMS_VERSION"
        echo "$MCMS_REPO"
        ;;
    --help|-h)
        show_help
        ;;
    "")
        main_menu
        ;;
    *)
        log_error "Unknown: $1"
        show_help
        exit 1
        ;;
esac
