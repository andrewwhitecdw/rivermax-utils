#!/bin/bash
# Regression test: ensure a failing ffmpeg is reported, not silently swallowed by set -e.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Fake ffmpeg that always fails.
cat > "$TMP_DIR/ffmpeg" <<'EOF'
#!/bin/bash
echo "ffmpeg: simulated failure" >&2
exit 1
EOF
chmod +x "$TMP_DIR/ffmpeg"

# Fake ffprobe so the duration check succeeds.
cat > "$TMP_DIR/ffprobe" <<'EOF'
#!/bin/bash
echo "10.0"
EOF
chmod +x "$TMP_DIR/ffprobe"

# Minimal input file to pass existence check.
touch "$TMP_DIR/input.mp4"

# Run with rgb 8-bit so media_converter is not required.
output=$(
    PATH="$TMP_DIR:$PATH" \
    bash "$SCRIPT_DIR/generate_media_file.sh" \
        -i "$TMP_DIR/input.mp4" \
        -o "$TMP_DIR/output.rgb" \
        -f rgb \
        -b 8 \
        -d 1 \
        -s 0 \
        -p 50 \
        -r FHD 2>&1
)
status=$?

if [ "$status" -ne 1 ]; then
    echo "FAILED: expected exit status 1, got $status"
    echo "$output"
    exit 1
fi

if ! echo "$output" | grep -q "Error: ffmpeg conversion failed"; then
    echo "FAILED: expected 'Error: ffmpeg conversion failed' in output"
