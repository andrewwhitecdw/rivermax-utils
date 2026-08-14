#!/bin/bash
# SPDX-FileCopyrightText: Copyright (c) 2025-2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Function to get video duration in seconds
get_video_duration() {
    local input_file="$1"
    duration=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$input_file")
    echo "$duration"
}

# Script version
VERSION="1.0.0"

# Color codes (using $'...' for proper escape interpretation)
BOLD=$'\033[1m'
DIM=$'\033[2m'
C=$'\033[36m'    # Cyan for parameters/values
G=$'\033[32m'    # Green for formats/valid options
Y=$'\033[33m'    # Yellow for section headers
W=$'\033[97m'    # White/bright for emphasis
R=$'\033[0m'     # Reset

# Function to display brief usage (like rmx_perf -h)
usage() {
    cat << EOF
${Y}NAME${R}
    $(basename "$0") - convert MP4 files to SMPTE ST 2110-20 uncompressed raw media formats

${Y}SYNOPSIS${R}
    $(basename "$0") ${C}-i${R} FILE ${C}-o${R} FILE ${C}-f${R} FORMAT [${C}-r${R} RES] [${C}-b${R} DEPTH] [<OPTIONS>]
    $(basename "$0") ${C}-h${R} | ${C}--help${R}

${Y}DESCRIPTION${R}
    Media File Generator ${VERSION} for NVIDIA Rivermax

    Convert MP4 video files to raw packed formats for SMPTE ST 2110-20 streaming.

    ffmpeg outputs ${W}planar${R} formats (color planes stored separately), but
    SMPTE ST 2110-20 requires ${W}packed${R} formats (pixels interleaved).
    The media_converter performs this planar-to-packed conversion.

    For RGB 8-bit, ffmpeg outputs packed rgb24 directly (no converter needed).

    Use ${C}--help${R} for detailed format information.

${Y}OPTIONS${R}

  ${W}Required Options${R}
    ${C}-i${R}, ${C}--input${R} <FILE>         Input MP4 file to convert
    ${C}-o${R}, ${C}--output${R} <FILE>        Output file name (e.g., output.ycbcr)
    ${C}-f${R}, ${C}--format${R} <FORMAT>      Pixel format: ${G}ycbcr422${R}, ${G}ycbcr420${R}, ${G}rgb${R}

  ${W}Video Options${R}
    ${C}-r${R}, ${C}--resolution${R} <RES>     Resolution: ${G}FHD${R}, ${G}UHD${R} [default: ${G}FHD${R}]
    ${C}-b${R}, ${C}--bit-depth${R} <DEPTH>    Bit depth: ${G}8${R}, ${G}10${R}, ${G}12${R} (8 only for rgb) [default: ${G}10${R}]
    ${C}-p${R}, ${C}--frame-rate${R} <FPS>     Frame rate in frames per second [default: ${G}50${R}]

  ${W}Extraction Options${R}
    ${C}-d${R}, ${C}--duration${R} <SECS>      Duration in seconds to extract [default: ${G}3${R}]
    ${C}-s${R}, ${C}--start${R} <SECS>         Start time offset in seconds [default: ${G}0${R}]

  ${W}General Options${R}
    ${C}-h${R}                         Show brief help and exit
    ${C}--help${R}                     Show full help with format details and exit
    ${C}--build${R}                    Check build dependencies (make, g++) and build media_converter if missing

${Y}EXAMPLES${R}
    ${DIM}\$${R} $(basename "$0") -i video.mp4 -o out.ycbcr -f ycbcr422
    ${DIM}\$${R} $(basename "$0") -i video.mp4 -o out.rgb -f rgb -b 8 -d 5
    ${DIM}\$${R} $(basename "$0") -i video.mp4 -o out.ycbcr -f ycbcr420 -r UHD -s 30

Run '$(basename "$0") ${C}--help${R}' for full documentation including format details.
EOF
    exit 1
}

# Function to display full/detailed usage (like rmx_perf --help)
full_usage() {
    cat << EOF
${Y}NAME${R}
    $(basename "$0") - convert MP4 files to SMPTE ST 2110-20 uncompressed raw media formats

${Y}SYNOPSIS${R}

    $(basename "$0") ${C}-i${R} FILE ${C}-o${R} FILE ${C}-f${R} FORMAT [${C}-r${R} RES] [${C}-b${R} DEPTH] [<OPTIONS>]
    $(basename "$0") ${C}-h${R} | ${C}--help${R}

${Y}DESCRIPTION${R}

    Media File Generator ${VERSION} for NVIDIA Rivermax

    Convert MP4 video files to raw packed formats suitable for use with
    NVIDIA Rivermax SDK and SMPTE ST 2110-20 uncompressed video streaming workflows.

    ${W}Why is conversion needed?${R}

    ffmpeg outputs video in ${W}planar${R} format, where each color component
    (Y, Cb, Cr or R, G, B) is stored in a separate continuous plane:

        Planar:  YYYY... CbCbCb... CrCrCr...  (separate planes)

    SMPTE ST 2110-20 uncompressed raw media formats requires ${W}packed${R} format,
    where color components are interleaved per pixel group:

        Packed:  Cb Y Cr Y Cb Y Cr Y...       (interleaved samples)

    The ${C}media_converter${R} performs this planar-to-packed conversion
    and handles the bit-packing for 10-bit and 12-bit depths.

    ${W}Exception:${R} For RGB 8-bit, ffmpeg outputs packed rgb24 directly,
    so no converter is needed.

${Y}OPTIONS${R}

  ${W}Required Options${R}
    ${C}-i${R}, ${C}--input${R} <FILE>         Input MP4 file to convert

    ${C}-o${R}, ${C}--output${R} <FILE>        Output file name (e.g., output.ycbcr, output.rgb)

    ${C}-f${R}, ${C}--format${R} <FORMAT>      Pixel format (see FORMATS section below)

  ${W}Video Options${R}
    ${C}-r${R}, ${C}--resolution${R} <RES>     Video resolution [default: ${G}FHD${R}]
                               ${G}FHD${R} = 1920x1080
                               ${G}UHD${R} = 3840x2160

    ${C}-b${R}, ${C}--bit-depth${R} <DEPTH>    Color bit depth [default: ${G}10${R}]
                               ${G}8${R}  = 8-bit  (rgb only)
                               ${G}10${R} = 10-bit
                               ${G}12${R} = 12-bit

    ${C}-p${R}, ${C}--frame-rate${R} <FPS>     Output frame rate in fps [default: ${G}50${R}]

  ${W}Extraction Options${R}
    ${C}-d${R}, ${C}--duration${R} <SECS>      Duration in seconds to extract [default: ${G}3${R}]

    ${C}-s${R}, ${C}--start${R} <SECS>         Start time offset in seconds [default: ${G}0${R}]

  ${W}General Options${R}
    ${C}-h${R}                         Show brief help and exit

    ${C}--help${R}                     Show full help and exit

    ${C}--build${R}                    Check build dependencies (make, g++) and build media_converter if missing

${Y}FORMATS${R}

  ${G}ycbcr422${R} (YCbCr 4:2:2)
    Bit depths:   ${G}10${R}, ${G}12${R}
    Resolutions:  ${G}FHD${R}, ${G}UHD${R}
    ffmpeg fmt:   yuv422p10le, yuv422p12le

  ${G}ycbcr420${R} (YCbCr 4:2:0)
    Bit depths:   ${G}10${R} only (12-bit NOT supported)
    Resolutions:  ${G}FHD${R}, ${G}UHD${R}
    ffmpeg fmt:   yuv420p10le

  ${G}rgb${R} (RGB)
    Bit depths:   ${G}8${R}, ${G}10${R}, ${G}12${R}
    Resolutions:  ${G}FHD${R}, ${G}UHD${R}
    ffmpeg fmt:   rgb24, gbrp10le, gbrp12le
    Note:         8-bit skips converter (direct ffmpeg output)

${Y}VALID COMBINATIONS${R}

    Format      FHD/8   FHD/10  FHD/12  UHD/8   UHD/10  UHD/12
    ─────────────────────────────────────────────────────────
    ycbcr422      ✗       ${G}✓${R}       ${G}✓${R}       ✗       ${G}✓${R}       ${G}✓${R}
    ycbcr420      ✗       ${G}✓${R}       ✗       ✗       ${G}✓${R}       ✗
    rgb           ${G}✓${R}       ${G}✓${R}       ${G}✓${R}       ${G}✓${R}       ${G}✓${R}       ${G}✓${R}

${Y}EXAMPLES${R}

    ${DIM}# Basic YCbCr 4:2:2 10-bit FHD conversion${R}
        ${DIM}\$${R} ./generate_media_file.sh -i input.mp4 -o output.ycbcr -f ycbcr422

    ${DIM}# YCbCr 4:2:2 12-bit UHD, first 10 seconds${R}
        ${DIM}\$${R} ./generate_media_file.sh -i input.mp4 -o output.ycbcr -f ycbcr422 -r UHD -b 12 -d 10

    ${DIM}# YCbCr 4:2:0 10-bit, starting at 30 seconds${R}
        ${DIM}\$${R} $(basename "$0") -i input.mp4 -o output.ycbcr -f ycbcr420 -s 30

    ${DIM}# RGB 8-bit FHD (fast, no converter needed)${R}
        ${DIM}\$${R} $(basename "$0") -i input.mp4 -o output.rgb -f rgb -b 8

    ${DIM}# RGB 12-bit at 60fps${R}
        ${DIM}\$${R} $(basename "$0") -i input.mp4 -o output.rgb -f rgb -b 12 -p 60

${Y}DEPENDENCIES${R}

    ${C}ffmpeg${R}                     Video processing (required; install via your package manager)
    ${C}make${R}, ${C}g++${R}                  Build tools (required to build converter; install via your package manager)
    ${C}media_converter${R}   Format conversion (build: ${C}make -C src media_converter${R}; or ${C}--build${R})

${Y}SEE ALSO${R}

    NVIDIA Rivermax SDK Documentation
    SMPTE ST 2110-20: Professional Media Over Managed IP Networks: Uncompressed Active Video Specification
EOF
    exit 0
}

# Show usage if no arguments
if [ $# -eq 0 ]; then
    usage
fi

# Check for -h or --help
if [ "$1" = "-h" ]; then
    usage
fi

if [ "$1" = "--help" ]; then
    full_usage
fi

# Build media_converter (requires make and g++ already on the system).
build_converter() {
    echo "Building media_converter..."
    if [ -f "$SCRIPT_DIR/src/Makefile" ]; then
        (cd "$SCRIPT_DIR/src" && make media_converter)
        if [ $? -ne 0 ]; then
            echo "Error: Failed to build media_converter."
            return 1
        fi
    else
        echo "Error: Makefile not found in src/ directory."
        return 1
    fi
}

# Check build tools (make, g++) are present. Exits if not found.
check_build_tools() {
    if command -v make &> /dev/null && command -v g++ &> /dev/null; then
        echo "[✓] build tools (make, g++): present"
    else
        echo "[✗] build tools (make, g++): not found"
        echo "    Install manually: e.g. build-essential (Debian/Ubuntu), or Development Tools (RHEL/Fedora)"
        exit 1
    fi
}

# Handle --build: check build tools and build media_converter if missing
if [ "$1" = "--build" ]; then
    if [ $# -ne 1 ]; then
        echo "Error: --build takes no other arguments"
        echo "Usage: $(basename "$0") --build"
        exit 1
    fi
    echo "=== Checking build dependencies ==="
    echo ""
    check_build_tools
    if [ -f "$SCRIPT_DIR/src/media_converter" ]; then
        echo "[✓] media_converter: already built"
    else
        echo "[✗] media_converter: not built"
        echo "    Building..."
        if build_converter; then
            echo "[✓] media_converter: built successfully"
        else
            echo "    Build failed. Try manually: make -C src media_converter"
            exit 1
        fi
    fi
    echo ""
    echo "=== Build successful ==="
    exit 0
fi

for arg in "$@"; do
    if [ "$arg" = "--build" ]; then
        echo "Error: --build cannot be combined with conversion options"
        echo "Usage: $(basename "$0") --build"
        exit 1
    fi
done

# Before conversion: check required dependencies.
check_ffmpeg() {
    if ! command -v ffmpeg &> /dev/null; then
        echo "Error: ffmpeg is not installed (required for conversion)."
        echo "  Install manually: e.g. apt-get install ffmpeg, or yum install ffmpeg"
        echo "  Then run conversion again."
        exit 1
    fi
}

check_converter() {
    if [ ! -f "$SCRIPT_DIR/src/media_converter" ]; then
        echo "Error: media_converter is not built (required for this format)."
        echo "  Build manually: make -C src media_converter (requires make and g++)"
        echo "  Or run: $(basename "$0") --build"
        echo "  Then run conversion again."
        exit 1
    fi
}

# Initialize variables
INPUT_FILE=""
OUTPUT_FILE=""
FORMAT=""
RESOLUTION="FHD"
BIT_DEPTH="10"
TEMP_DIR=""
DURATION=3
START_TIME=0
FRAME_RATE=50

# Parse command line arguments (supports both short and long options)
while [[ $# -gt 0 ]]; do
    case $1 in
        -i|--input)
            INPUT_FILE="$2"
            shift 2
            ;;
        -o|--output)
            OUTPUT_FILE="$2"
            shift 2
            ;;
        -f|--format)
            FORMAT="$2"
            shift 2
            ;;
        -r|--resolution)
            RESOLUTION="$2"
            shift 2
            ;;
        -b|--bit-depth)
            BIT_DEPTH="$2"
            shift 2
            ;;
        -d|--duration)
            DURATION="$2"
            shift 2
            ;;
        -s|--start)
            START_TIME="$2"
            shift 2
            ;;
        -p|--frame-rate)
            FRAME_RATE="$2"
            shift 2
            ;;
        -h)
            usage
            ;;
        *)
            echo "Error: Unknown option: $1"
            usage
            ;;
    esac
done

# Validate required parameters
if [ -z "$INPUT_FILE" ] || [ -z "$OUTPUT_FILE" ] || [ -z "$FORMAT" ]; then
    echo "Error: Missing required parameters"
    usage
fi

# Check required dependencies before conversion (ffmpeg required; media_converter for non-RGB-8-bit)
echo "Checking required dependencies..."
check_ffmpeg
# rgb 8-bit format doesn't need the converter - only ffmpeg
if [ "$FORMAT" != "rgb" ] || [ "$BIT_DEPTH" != "8" ]; then
    check_converter
fi

# Check if input file exists
if [ ! -f "$INPUT_FILE" ]; then
    echo "Error: Input file '$INPUT_FILE' does not exist"
    exit 1
fi

# Get video duration
VIDEO_DURATION=$(get_video_duration "$INPUT_FILE")
if [ -z "$VIDEO_DURATION" ]; then
    echo "Error: Could not get video duration"
    exit 1
fi

# Validate start time and duration
if (( $(echo "$START_TIME >= $VIDEO_DURATION" | bc -l) )); then
    echo "Error: Start time ($START_TIME) is beyond video duration ($VIDEO_DURATION)"
    exit 1
fi

if (( $(echo "$START_TIME + $DURATION > $VIDEO_DURATION" | bc -l) )); then
    echo "Warning: Requested duration exceeds available video length"
    echo "Adjusting duration from $DURATION to $(echo "$VIDEO_DURATION - $START_TIME" | bc -l) seconds"
    DURATION=$(echo "$VIDEO_DURATION - $START_TIME" | bc -l)
fi

# Validate format
case $FORMAT in
    ycbcr422|ycbcr420|rgb) ;;
    *) echo "Error: Invalid format. Must be ycbcr422, ycbcr420, or rgb"; usage;;
esac

# Validate resolution
case $RESOLUTION in
    FHD) RESOLUTION_STR="1920x1080";;
    UHD) RESOLUTION_STR="3840x2160";;
    *) echo "Error: Invalid resolution. Must be FHD or UHD"; usage;;
esac

# Validate bit depth (rgb supports 8-bit, others only 10/12)
if [ "$FORMAT" = "rgb" ]; then
    case $BIT_DEPTH in
        8|10|12) ;;
        *) echo "Error: Invalid bit depth for rgb. Must be 8, 10, or 12"; usage;;
    esac
else
    case $BIT_DEPTH in
        10|12) ;;
        *) echo "Error: Invalid bit depth. Must be 10 or 12"; usage;;
    esac
fi

# Validate YUV420 12-bit combination
if [ "$FORMAT" = "ycbcr420" ] && [ "$BIT_DEPTH" = "12" ]; then
    echo "Error: YUV420 format only supports 10-bit depth"
    usage
fi

# Determine whether the C++ converter is required
needs_converter() {
    [ "$FORMAT" != "rgb" ] || [ "$BIT_DEPTH" != "8" ]
}

# Create temporary directory only when the converter is needed
if needs_converter; then
    TEMP_DIR=$(mktemp -d /tmp/media_conversion.XXXXXX)
    TEMP_FILE="$TEMP_DIR/temp_$(basename "$OUTPUT_FILE")"
    cleanup_temp() {
        if [ -n "$TEMP_DIR" ] && [ -d "$TEMP_DIR" ]; then
            rm -rf "$TEMP_DIR"
        fi
    }
    trap cleanup_temp EXIT
else
    # rgb 8-bit outputs directly to final file (no converter needed)
    TEMP_FILE="$OUTPUT_FILE"
fi

# Set ffmpeg pixel format based on format and bit depth
case $FORMAT in
    ycbcr422)
        if [ "$BIT_DEPTH" = "10" ]; then
            PIX_FMT="yuv422p10le"
        else
            PIX_FMT="yuv422p12le"
        fi
        ;;
    ycbcr420)
        PIX_FMT="yuv420p10le"
        ;;
    rgb)
        if [ "$BIT_DEPTH" = "8" ]; then
            PIX_FMT="rgb24"
        elif [ "$BIT_DEPTH" = "10" ]; then
            PIX_FMT="gbrp10le"
        else
            PIX_FMT="gbrp12le"
        fi
        ;;
esac

echo "=== Starting Media Conversion ==="
echo "Input: $INPUT_FILE"
echo "Output: $OUTPUT_FILE"
echo "Format: $FORMAT"
echo "Resolution: $RESOLUTION ($RESOLUTION_STR)"
echo "Bit Depth: $BIT_DEPTH"
echo "Start Time: $START_TIME seconds"
echo "Duration: $DURATION seconds"
echo "Total Video Length: $VIDEO_DURATION seconds"
echo ""

# Step 1: Convert MP4 to raw format using ffmpeg
if [ "$FORMAT" = "rgb" ] && [ "$BIT_DEPTH" = "8" ]; then
    echo "Converting MP4 to RGB 8-bit packed format (direct output)..."
else
    echo "Step 1: Converting MP4 to raw format..."
fi
ffmpeg -y -ss "$START_TIME" -t "$DURATION" -i "$INPUT_FILE" -f rawvideo -vcodec rawvideo -pix_fmt "$PIX_FMT" -s "$RESOLUTION_STR" -r "$FRAME_RATE" "$TEMP_FILE"
if [ $? -ne 0 ]; then
    echo "Error: ffmpeg conversion failed"
    if [ "$FORMAT" != "rgb" ] || [ "$BIT_DEPTH" != "8" ]; then
        rm -f "$TEMP_FILE"
    fi
    exit 1
fi

# Step 2: Convert raw format to final format using media_converter (skip for rgb 8-bit)
if [ "$FORMAT" != "rgb" ] || [ "$BIT_DEPTH" != "8" ]; then
    echo "Step 2: Converting to final format..."
    case $FORMAT in
        ycbcr422)
            "$SCRIPT_DIR/src/media_converter" -i "$TEMP_FILE" -o "$OUTPUT_FILE" --vbd "$BIT_DEPTH" --vr "$RESOLUTION" --vst YUV422
            ;;
        ycbcr420)
            "$SCRIPT_DIR/src/media_converter" -i "$TEMP_FILE" -o "$OUTPUT_FILE" --vbd "$BIT_DEPTH" --vr "$RESOLUTION" --vst YUV420
            ;;
        rgb)
            "$SCRIPT_DIR/src/media_converter" -i "$TEMP_FILE" -o "$OUTPUT_FILE" --vbd "$BIT_DEPTH" --vr "$RESOLUTION" --vst GBR
            ;;
    esac

    if [ $? -ne 0 ]; then
        echo "Error: media_converter conversion failed"
        rm -f "$TEMP_FILE"
        exit 1
    fi

    # Cleanup temp file
    rm -f "$TEMP_FILE"
fi
echo "=== Generated $OUTPUT_FILE Successfully ==="
