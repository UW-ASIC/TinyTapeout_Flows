#!/usr/bin/env bash
set -e

IMAGE_NAME="eda-env"
CONTAINER_NAME="eda-shell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Type Argument Handling (analog/digital/mixed) ---
TYPE_ARG=""
if [ -n "$1" ]; then
    TYPE_ARG="--argstr type $1"
    echo "📦 Using environment type: $1"
else
    # Auto-detection logic (same as env.sh and linux_shell.sh)
    HAS_ANALOG=0
    HAS_DIGITAL=0

    if [ -d "analog" ]; then HAS_ANALOG=1; fi
    if [ -d "digital" ]; then HAS_DIGITAL=1; fi

    if [ "$HAS_ANALOG" -eq 1 ] && [ "$HAS_DIGITAL" -eq 1 ]; then
        echo "🔍 Auto-detected project type: mixed"
        TYPE_ARG="--argstr type mixed"
    elif [ "$HAS_ANALOG" -eq 1 ]; then
        echo "🔍 Auto-detected project type: analog"
        TYPE_ARG="--argstr type analog"
    elif [ "$HAS_DIGITAL" -eq 1 ]; then
        echo "🔍 Auto-detected project type: digital"
        TYPE_ARG="--argstr type digital"
    else
        echo "🔍 No project structure found. Defaulting to: mixed"
        TYPE_ARG="--argstr type mixed"
    fi
fi

# --- PDK Argument (sky130A/asap7; default: project.cfg, else sky130A) ---
PDK_ARG=""
if [ -n "$2" ]; then PDK_ARG="--argstr pdk $2"; fi

# --- Helper Function ---
install_with_brew() {
    local pkg="$1"
    if ! brew list --cask "$pkg" >/dev/null 2>&1 && ! brew list "$pkg" >/dev/null 2>&1; then
        echo "🔹 Installing $pkg via Homebrew..."
        brew install --cask "$pkg" || brew install "$pkg"
    else
        echo "✅ $pkg already installed."
    fi
}
# Force amd64 container on macOS (Apple Silicon)
DOCKER_PLATFORM=""
DOCKER_SECURITY_OPT=""
if [[ "$(uname -s)" == "Darwin" ]]; then
    DOCKER_PLATFORM="--platform=linux/amd64"
    echo "🍎 macOS detected — using linux/amd64 container"
    DOCKER_SECURITY_OPT="--security-opt seccomp=unconfined"
fi

# --- Fast Path: Check if Already Set Up ---
SETUP_COMPLETE=false
if command -v docker >/dev/null 2>&1 && \
   docker info >/dev/null 2>&1 && \
   [ -d "/Applications/Utilities/XQuartz.app" ] && \
   [[ "$(docker images -q $IMAGE_NAME 2>/dev/null)" != "" ]]; then
    SETUP_COMPLETE=true
fi

# --- Setup Phase (only if needed) ---
if [ "$SETUP_COMPLETE" = false ]; then
    echo "🔧 Running first-time setup..."

    # 1. Install Homebrew if Missing
    if ! command -v brew >/dev/null 2>&1; then
        echo "🍺 Homebrew not found. Installing Homebrew..."
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

        # Add Homebrew to PATH for Apple Silicon Macs
        if [[ $(uname -m) == 'arm64' ]]; then
            echo "🔹 Configuring Homebrew for Apple Silicon..."
            echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
            eval "$(/opt/homebrew/bin/brew shellenv)"
        else
            # Intel Macs
            echo 'eval "$(/usr/local/bin/brew shellenv)"' >> ~/.zprofile
            eval "$(/usr/local/bin/brew shellenv)"
        fi

        echo "✅ Homebrew installed successfully!"
    else
        echo "✅ Homebrew already installed."
    fi

    # 2. Install XQuartz if Missing
    if ! [ -d "/Applications/Utilities/XQuartz.app" ]; then
        install_with_brew "xquartz"
        echo "⚠️  XQuartz installed. Please log out and log back in, then run this script again."
        exit 0
    fi

    # 3. Ensure Docker is Installed
    if ! command -v docker >/dev/null 2>&1; then
        install_with_brew "docker"
        echo "⚠️  Docker installed. Please start Docker Desktop and run this script again."
        exit 0
    fi

    # 4. Ensure Docker Daemon is Running
    if ! docker info >/dev/null 2>&1; then
        echo "🔹 Starting Docker..."
        open -a Docker
        echo "⏳ Waiting for Docker to start..."
        for i in {1..30}; do
            if docker info >/dev/null 2>&1; then
                break
            fi
            sleep 2
            if [ $i -eq 30 ]; then
                echo "❌ Docker failed to start. Please start Docker Desktop manually."
                exit 1
            fi
        done
    fi

    echo "✅ Setup complete!"
fi

# Build the image, or update it when the files in .flows/env change (about a second when
# nothing changed). This comes after the setup phase, which installs and starts Docker.
if [[ "$(docker images -q $IMAGE_NAME 2>/dev/null)" == "" ]]; then
    echo "🐳 Building Docker image '$IMAGE_NAME'..."
fi
docker build $DOCKER_PLATFORM -t $IMAGE_NAME "$SCRIPT_DIR"

# Start XQuartz if not running
if ! pgrep -q XQuartz; then
    open -a XQuartz &
fi

# The container draws its windows on XQuartz over TCP (DISPLAY=<ip>:0), which XQuartz only
# accepts with "Allow connections from network clients" switched on (off by default).
if [ "$(defaults read org.xquartz.X11 nolisten_tcp 2>/dev/null)" != "0" ]; then
    echo "⚠️  GUI tools (xschem, magic, klayout) need XQuartz → Settings → Security →"
    echo "   \"Allow connections from network clients\". Turn it on, quit XQuartz, then run ./env.sh again."
fi

# Get local IP for DISPLAY
IP=$(ifconfig en0 | grep inet | awk '$1=="inet" {print $2}' 2>/dev/null)
[ -z "$IP" ] && IP=$(ifconfig | grep 'inet ' | grep -v '127.0.0.1' | awk 'NR==1{print $2}')

# Allow X11 connections
xhost +$IP >/dev/null 2>&1 || true

# Enter container
echo "🚀 Entering EDA environment..."
docker run $DOCKER_PLATFORM $DOCKER_SECURITY_OPT -it --rm \
    -e DISPLAY=$IP:0 \
    -v /tmp/.X11-unix:/tmp/.X11-unix \
    -v "$(pwd):/workspace" \
    -v "$HOME/.cache/nix:/root/.cache/nix" \
    -v "$HOME/.volare:/root/.volare" \
    --name $CONTAINER_NAME \
    $IMAGE_NAME nix-shell .flows/env/shell.nix $TYPE_ARG $PDK_ARG --extra-experimental-features flakes
