#!/bin/bash
# (c) J~Net
# Resumable native ARM64 build & setup script for GTA Vice City (reVC)

set -e
export GIT_TERMINAL_PROMPT=0

WINE_GAME_DIR="$HOME/.wine-gtavc-wow64/drive_c/Program Files (x86)/Rockstar Games/Grand Theft Auto Vice City"
NATIVE_GAME_DIR="$HOME/games/vice-city"
BUILD_DIR="$HOME/src/reVC-build"
REPO_URL="https://github.com/Ogstra/reVC.git"
BRANCH="miami"

APT_PKGS=(
    git cmake build-essential pkg-config
    libopenal-dev libglfw3-dev libglew-dev
    libsndfile1-dev libmpg123-dev
)

echo "=== 1. Checking existing Wine game files ==="
if [ ! -d "$WINE_GAME_DIR/data" ] || [ ! -d "$WINE_GAME_DIR/models" ]; then
    echo "Error: Could not find Vice City data/models in:"
    echo "  $WINE_GAME_DIR"
    exit 1
fi

echo "=== 2. Checking / installing premake5 ==="
if command -v premake5 >/dev/null 2>&1; then
    echo "premake5 already installed ($(premake5 --version | head -n 1)), skipping."
else
    if [ -d "/tmp/premake-core" ]; then
        /usr/bin/rm -rf "/tmp/premake-core"
    fi
    git clone --depth 1 --branch v5.0.0-beta2 https://github.com/premake/premake-core.git /tmp/premake-core
    sed -i '1i #include <unistd.h>' /tmp/premake-core/contrib/libzip/*.c
    make -C /tmp/premake-core -f Bootstrap.mak linux -j"$(nproc)"
    sudo cp /tmp/premake-core/bin/release/premake5 /usr/local/bin/
    /usr/bin/rm -rf /tmp/premake-core
fi

echo "=== 3. Checking / installing build dependencies ==="
MISSING_PKGS=()
for pkg in "${APT_PKGS[@]}"; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
        MISSING_PKGS+=("$pkg")
    fi
done

if [ "${#MISSING_PKGS[@]}" -eq 0 ]; then
    echo "All required apt packages are already installed, skipping apt update/install."
else
    sudo apt update
    sudo apt install -y "${MISSING_PKGS[@]}"
fi

echo "=== 4. Checking / cloning reVC ($BRANCH branch) ==="
mkdir -p "$(dirname "$BUILD_DIR")"
if [ -d "$BUILD_DIR/.git" ]; then
    echo "reVC source already cloned at $BUILD_DIR, ensuring submodules are ready..."
    cd "$BUILD_DIR"
    git submodule update --init --recursive
else
    /usr/bin/rm -rf "$BUILD_DIR"
    git clone --recursive -b "$BRANCH" "$REPO_URL" "$BUILD_DIR"
    cd "$BUILD_DIR"
fi

echo "=== 5. Configuring and compiling reVC for ARM64 ==="
if [ -f "CMakeLists.txt" ]; then
    mkdir -p "$BUILD_DIR/build"
    cd "$BUILD_DIR/build"
    cmake .. \
        -DCMAKE_BUILD_TYPE=Release \
        -DLIBRW_PLATFORM=GL3 \
        -DLIBRW_GL3_GFXLIB=GLFW
    make -j"$(nproc)"
else
    premake5 gmake2
    make -C build config=release_linux-arm64 -j"$(nproc)" || make -C build config=release -j"$(nproc)"
fi

echo "=== 6. Copying game assets and native binary ==="
mkdir -p "$NATIVE_GAME_DIR"

for folder in anim Audio data models movies mp3 skins TEXT txd; do
    if [ -d "$WINE_GAME_DIR/$folder" ]; then
        echo "Syncing $folder..."
        cp -rn "$WINE_GAME_DIR/$folder" "$NATIVE_GAME_DIR/"
    fi
done

BIN_PATH=$(find "$BUILD_DIR/build" -maxdepth 4 -type f -name "reVC" | head -n 1)
if [ -z "$BIN_PATH" ]; then
    echo "Error: Compiled reVC binary not found under $BUILD_DIR/build!"
    exit 1
fi

cp -f "$BIN_PATH" "$NATIVE_GAME_DIR/reVC"
chmod +x "$NATIVE_GAME_DIR/reVC"

if [ -d "$BUILD_DIR/gamefiles" ]; then
    cp -rn "$BUILD_DIR/gamefiles/"* "$NATIVE_GAME_DIR/" 2>/dev/null || true
fi

if [ ! -f "$NATIVE_GAME_DIR/run.sh" ]; then
    cat << 'EOF' > "$NATIVE_GAME_DIR/run.sh"
#!/bin/bash
cd "$(dirname "$0")"
./reVC
EOF
    chmod +x "$NATIVE_GAME_DIR/run.sh"
fi

echo "=== Done! ==="
file "$NATIVE_GAME_DIR/reVC"
echo "Launch with: $NATIVE_GAME_DIR/run.sh"
