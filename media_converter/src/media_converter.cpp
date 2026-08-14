/*
 * SPDX-FileCopyrightText: NVIDIA CORPORATION & AFFILIATES
 * Copyright (c) 2025-2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
 * SPDX-License-Identifier: Apache-2.0
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
*/

#include <cstring>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <iostream>
#include <string>
#include <memory>

using std::string;

#define CONVERTER_VER "1.0.5"

#define FHD_WIDTH (1920)
#define FHD_HEIGHT (1080)
#define FHD_SIZE (FHD_WIDTH * FHD_HEIGHT)

#define UHD_WIDTH (3840)
#define UHD_HEIGHT (2160)
#define UHD_SIZE (UHD_WIDTH * UHD_HEIGHT)

constexpr size_t YCBCR_OUTPUT_BUFFER_SIZE = 10020;
constexpr size_t RGB_OUTPUT_BUFFER_SIZE = 10080;

constexpr const char* UHD_STR = "UHD";
constexpr const char* FHD_STR = "FHD";

struct FrameParams {
    int bit_depth;
    string resolution;
    string sample_type;
    uint32_t frame_size;

    FrameParams() : bit_depth(0), frame_size(0) {}
};

struct ConversionParams {
    string input_file;
    FILE *input_fp;
    size_t file_size;
    string output_file;
    FILE *output_fp;
    FrameParams frame_params;
    std::unique_ptr<uint16_t[]> frame_array;

    ConversionParams()
        : input_fp(nullptr), file_size(0), output_fp(nullptr) {}
};

enum class Status {
    Ok,
    Error
};

// ================================================================
// Bit-packing helper functions for SMPTE 2110 pixel group formats
// ================================================================

/**
 * @brief Pack four 10-bit samples into 5 bytes (40 bits)
 *
 * Layout: [v0:9-2][v0:1-0,v1:9-4][v1:3-0,v2:9-6][v2:5-0,v3:9-8][v3:7-0]
 *
 * @param [out] dst - the destination buffer
 * @param [in] v0 - First 10-bit sample
 * @param [in] v1 - Second 10-bit sample
 * @param [in] v2 - Third 10-bit sample
 * @param [in] v3 - Fourth 10-bit sample
 */
inline void pack_10bit_4samples(uint8_t* dst, uint16_t v0, uint16_t v1, uint16_t v2, uint16_t v3) {
    dst[0] = v0 >> 2;
    dst[1] = ((v0 << 6) & 0xc0) | ((v1 >> 4) & 0x3f);
    dst[2] = ((v1 << 4) & 0xf0) | ((v2 >> 6) & 0x0f);
    dst[3] = ((v2 << 2) & 0xfc) | ((v3 >> 8) & 0x03);
    dst[4] = v3 & 0xff;
}

/**
 * @brief Pack two 12-bit samples into 3 bytes (24 bits)
 *
 * Layout: [v0:11-4][v0:3-0,v1:11-8][v1:7-0]
 *
 * @param [out] dst - the destination buffer
 * @param [in] v0 - First 12-bit sample
 * @param [in] v1 - Second 12-bit sample
 */
inline void pack_12bit_2samples(uint8_t* dst, uint16_t v0, uint16_t v1) {
    dst[0] = v0 >> 4;
    dst[1] = ((v0 << 4) & 0xf0) | ((v1 >> 8) & 0x0f);
    dst[2] = v1 & 0xff;
}

// ================================================================
// File opening and closing helper functions
// ================================================================
/**
 * @brief Opens the input file
 *
 * @param [in] input_file - the name of the input file
 * @param [out] fp - the file pointer
 * @param [out] FileSize - the size of the file
 */
void open_input_file(string input_file, FILE*& fp, size_t *FileSize) {
    fp = fopen(input_file.c_str(), "rb");
    if (fp) {
        fseek(fp, 0, SEEK_END);
        *FileSize = ftell(fp);
        fseek(fp, 0, SEEK_SET);
    } else {
        std::cerr << "ERROR: Failed to open input file '" << input_file << "'\n";
        exit(1);
    }
}

/**
 * @brief Closes the file
 *
 * @param [in] fp - the file pointer
 */
void close_file(FILE* fp) {
    if (!fp) {
        std::cerr << "WARNING: Attempting to close NULL file pointer\n";
        return;
    }

    int ret = fclose(fp);
    if (ret == EOF) {
        std::cerr << "ERROR: Failed to close file - " << strerror(errno) << " (errno: " << errno << ")\n";
    }
}

// ================================================================
// Conversion parameters helper functions
// ================================================================
/**
 * @brief Calculate the frame size based on the parameters
 *
 * @param [in] params - Parameters for the conversion
 *
 * @return Frame size in bytes
 */
uint32_t calculate_frame_size(const FrameParams& params) {
    const uint32_t width = (params.resolution == UHD_STR) ? UHD_WIDTH : FHD_WIDTH;
    const uint32_t height = (params.resolution == UHD_STR) ? UHD_HEIGHT : FHD_HEIGHT;
    const uint32_t pixels = width * height;

    // Note - For 10 / 12 bit depth, each color channel is saved in 2 bytes
    if (params.sample_type == "YUV422") {
        // YUV422 format - 2 * (2 Y + 1 Cb + 1 Cr) for 2 pixels
        // 4 bytes per pixel
        return pixels * 4;
    } else if (params.sample_type == "YUV420") {
        // YUV420 format - 2 * (4 Y + Cb + Cr) for 4 pixels
        // 3 bytes per pixel
        return pixels * 3;
    } else if (params.sample_type == "GBR") {
        // GBR format - 2 * (2 G + 2 B + 2 R) for 2 pixels
        // 6 bytes per pixel
        return pixels * 6;
    }
    return 0;
}

/**
 * @brief Initializes the parameters for the conversion
 *
 * @param [out] params - Parameters for the conversion
 */
void initialize_params(ConversionParams& params) {
    // open input file
    open_input_file(params.input_file, params.input_fp, &params.file_size);

    // open output file
    params.output_fp = fopen(params.output_file.c_str(), "wb");
    if (!params.output_fp) {
        std::cerr << "ERROR: Failed to open output file '" << params.output_file << "'\n";
        close_file(params.input_fp);
        exit(1);
    }

    params.frame_params.frame_size = calculate_frame_size(params.frame_params);

    std::cout << "Input file: " << params.input_file << "\n";
    std::cout << "Output file: " << params.output_file << "\n";
    std::cout << "Format: " << params.frame_params.resolution << " "
              << params.frame_params.bit_depth << "bit "
              << params.frame_params.sample_type << "\n";

    std::cout << "\nFile Information:\n";
    std::cout << "----------------\n";
    std::cout << "Total file size: " << params.file_size << " bytes\n";
    std::cout << "Frame size: " << params.frame_params.frame_size << " bytes\n";
    std::cout << "Number of frames: " << params.file_size / params.frame_params.frame_size << "\n\n";

    // Allocate memory for frame array
    params.frame_array = std::make_unique<uint16_t[]>(params.frame_params.frame_size / sizeof(uint16_t));

}

// ================================================================
// Conversion functions
// ================================================================
/**
 * @brief Converts YUV420 Planar to YCbCr Packed
 *
 * @param [in] params - Parameters for the conversion
 *
 * @return Status::Ok on success, Status::Error on failure
 */
Status convert_yuv420_to_ycbcr(ConversionParams& params) {
    std::cout << "\n=== Starting YUV420 Planar to YCbCr Packed Conversion ===\n";

    int32_t ret;
    uint16_t output_buffer_offset = 0;
    uint8_t output_buffer[YCBCR_OUTPUT_BUFFER_SIZE];
    uint16_t *cb, *y00, *cr;
    const uint32_t width = (params.frame_params.resolution == UHD_STR) ? UHD_WIDTH : FHD_WIDTH;

    std::cout << "\nProcessing frames:\n";
    std::cout << "-----------------\n";

    size_t bytes_count = 0;
    while (bytes_count < params.file_size) {
        if (!(bytes_count % params.frame_params.frame_size)) {
            int frame_num = bytes_count / params.frame_params.frame_size;
            std::cout << "\rProcessing frame " << (frame_num + 1) << " of " << (params.file_size/params.frame_params.frame_size) << std::flush;

            ret = fread(&params.frame_array[0], params.frame_params.frame_size, 1, params.input_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to read frame " << frame_num << "\n";
                return Status::Error;
            }

            y00 = &params.frame_array[0];
            // YUV420
            // Note - frame_array is 16 bit array, so we need to divide by 2 to get the correct offset
            cb = &params.frame_array[params.frame_params.frame_size / 4];
            cr = &params.frame_array[params.frame_params.frame_size / 4 + params.frame_params.frame_size / 16];
        }

        bytes_count += 24;

        if (params.frame_params.bit_depth == 10) {
            // YCbCr 4:2:0 10-bit: 8 pixels packed into 15 bytes
            // 2x2 block structure: Y00 Y01 Y10 Y11 share Cb00 Cr00
            uint16_t* y01 = y00 + 1;
            uint16_t* y10 = y00 + width;
            uint16_t* y11 = y10 + 1;

            // Pack first 2x2 block: Y00, Y01, Y10, Y11 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset], *y00, *y01, *y10, *y11);
            y00++;
            y01++;
            y10++;
            y11++;

            // Pack Cb00, Cr00, Y02, Y03 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset + 5], *cb, *cr, *y00, *y01);
            cb++;
            cr++;
            y00++;

            // Pack Y12, Y13, Cb01, Cr01 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset + 10], *y10, *y11, *cb, *cr);

            // Move to the next 2x2 block
            size_t current_x = (y00 - &params.frame_array[0]) % width;
            if (current_x == 0) {
                y00 = y00 + width;
            }

            output_buffer_offset += 15;
        } else {
            std::cerr << "\nERROR: Unsupported bit depth " << params.frame_params.bit_depth << "\n";
            return Status::Error;
        }

        ++cb;
        ++cr;

        if (!(output_buffer_offset % YCBCR_OUTPUT_BUFFER_SIZE)) {
            ret = fwrite(output_buffer, YCBCR_OUTPUT_BUFFER_SIZE, 1, params.output_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to write output buffer\n";
                return Status::Error;
            }
            output_buffer_offset = 0;
        }
    }

    ret = fwrite(output_buffer, output_buffer_offset, 1, params.output_fp);
    if (ret != 1) {
        std::cerr << "\nERROR: Failed to write output buffer\n";
        return Status::Error;
    }
    return Status::Ok;
}

/**
 * @brief Converts YUV422 Planar to YCbCr Packed
 *
 * @param [in] params - Parameters for the conversion
 *
 * @return Status::Ok on success, Status::Error on failure
 */
Status convert_yuv422_to_ycbcr(ConversionParams& params) {
    std::cout << "\n=== Starting YUV422 Planar to YCbCr Packed Conversion ===\n";

    int32_t ret;
    uint16_t output_buffer_offset = 0;
    uint8_t output_buffer[YCBCR_OUTPUT_BUFFER_SIZE];
    uint16_t *cb, *y0, *cr;

    std::cout << "\nProcessing frames:\n";
    std::cout << "----------------\n";

    size_t bytes_count = 0;
    while (bytes_count < params.file_size) {
        if (!(bytes_count % params.frame_params.frame_size)) {
            int frame_num = bytes_count / params.frame_params.frame_size;
            std::cout << "\rProcessing frame " << (frame_num + 1) << " of " << (params.file_size/params.frame_params.frame_size) << std::flush;

            ret = fread(&params.frame_array[0], params.frame_params.frame_size, 1, params.input_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to read frame " << frame_num << "\n";
                return Status::Error;
            }

            y0 = &params.frame_array[0];
            // YUV422
            // Note - frame_array is 16 bit array, so we need to divide by 2 to get the correct offset
            cb = &params.frame_array[params.frame_params.frame_size / 4];
            cr = &params.frame_array[params.frame_params.frame_size / 4 + params.frame_params.frame_size / 8];
        }

        if (params.frame_params.bit_depth == 10) {
            // YCbCr 4:2:2 10-bit: Pack Cb, Y0, Cr, Y1 into 5 bytes
            pack_10bit_4samples(&output_buffer[output_buffer_offset], *cb, *y0, *cr, *(y0 + 1));
            ++y0;
            output_buffer_offset += 5;
            bytes_count += 8;
        } else if (params.frame_params.bit_depth == 12) {
            // YCbCr 4:2:2 12-bit: Pack Cb, Y0 into 3 bytes, then Cr, Y1 into 3 bytes
            pack_12bit_2samples(&output_buffer[output_buffer_offset], *cb, *y0);
            ++y0;
            pack_12bit_2samples(&output_buffer[output_buffer_offset + 3], *cr, *y0);
            output_buffer_offset += 6;
            bytes_count += 8;
        } else {
            std::cerr << "\nERROR: Unsupported bit depth " << params.frame_params.bit_depth << "\n";
            return Status::Error;
        }

        ++y0;
        ++cb;
        ++cr;

        if (!(output_buffer_offset % YCBCR_OUTPUT_BUFFER_SIZE)) {
            ret = fwrite(output_buffer, YCBCR_OUTPUT_BUFFER_SIZE, 1, params.output_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to write output buffer\n";
                return Status::Error;
            }
            output_buffer_offset = 0;
        }
    }

    ret = fwrite(output_buffer, output_buffer_offset, 1, params.output_fp);
    if (ret != 1) {
        std::cerr << "\nERROR: Failed to write output buffer\n";
        return Status::Error;
    }
    return Status::Ok;
}

/**
 * @brief Converts GBR Planar to RGB Packed
 *
 * @param [in] params - Parameters for the conversion
 *
 * @return Status::Ok on success, Status::Error on failure
 */
Status convert_gbr_to_rgb(ConversionParams& params) {
    std::cout << "\n=== Starting GBR Planar to RGB Packed Conversion ===\n";

    uint16_t *r, *g, *b;
    uint8_t output_buffer[RGB_OUTPUT_BUFFER_SIZE];
    uint16_t output_buffer_offset = 0;
    // Note - Divide by 6 because each pixel is 6 bytes (2 G + 2 B + 2 R) and frame_size is 16 bits
    uint32_t ColorSpaceSize = params.frame_params.frame_size / 6;
    int32_t ret;

    std::cout << "\nProcessing frames:\n";
    std::cout << "-----------------\n";

    size_t bytes_count = 0;
    while (bytes_count < params.file_size) {
        if (bytes_count % params.frame_params.frame_size == 0) {
            int frame_num = bytes_count / params.frame_params.frame_size;
            std::cout << "\rProcessing frame " << (frame_num + 1) << " of " << (params.file_size/params.frame_params.frame_size) << std::flush;

            ret=fread(&params.frame_array[0], params.frame_params.frame_size, 1, params.input_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to read frame " << frame_num << "\n";
                return Status::Error;
            }

            g = &params.frame_array[0];
            b = &params.frame_array[ColorSpaceSize];
            r = &params.frame_array[ColorSpaceSize * 2];
        }

        if (params.frame_params.bit_depth == 12) {
            // RGB 12-bit: 2 pixels packed into 9 bytes (36 bits per pixel)
            // Pixel 0: R0, G0, B0 -> 4.5 bytes
            // Pixel 1: R1, G1, B1 -> 4.5 bytes
            pack_12bit_2samples(&output_buffer[output_buffer_offset], *r, *g);
            pack_12bit_2samples(&output_buffer[output_buffer_offset + 3], *b, *(r + 1));
            ++r;
            ++g;
            ++b;
            pack_12bit_2samples(&output_buffer[output_buffer_offset + 6], *g, *b);
            bytes_count += 12;
            output_buffer_offset += 9;
        } else if (params.frame_params.bit_depth == 10) {
            // RGB 10-bit: 4 pixels packed into 15 bytes (30 bits per pixel)
            // Pack R0, G0, B0, R1 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset], *r, *g, *b, *(r + 1));
            r++;
            g++;
            b++;
            // Pack G1, B1, R2, G2 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset + 5], *g, *b, *(r + 1), *(g + 1));
            r++;
            g++;
            b++;
            // Pack B2, R3, G3, B3 (5 bytes)
            pack_10bit_4samples(&output_buffer[output_buffer_offset + 10], *b, *(r + 1), *(g + 1), *(b + 1));
            bytes_count += 24;
            output_buffer_offset += 15;

        } else {
            std::cerr << "\nERROR: Unsupported bit depth " << params.frame_params.bit_depth << "\n";
            return Status::Error;
        }

        ++g;
        ++b;
        ++r;

        if (!(output_buffer_offset % RGB_OUTPUT_BUFFER_SIZE)) {
            ret = fwrite(output_buffer, RGB_OUTPUT_BUFFER_SIZE, 1, params.output_fp);
            if (ret != 1) {
                std::cerr << "\nERROR: Failed to write output buffer\n";
                return Status::Error;
            }
            output_buffer_offset = 0;
        }
    }

    ret = fwrite(output_buffer, output_buffer_offset, 1, params.output_fp);
    if (ret != 1) {
        std::cerr << "\nERROR: Failed to write output buffer\n";
        return Status::Error;
    }
    return Status::Ok;
}

// ================================================================
// Main conversion function
// ================================================================
/**
 * @brief Converts the media file to the desired format
 *
 * @param [in] params - Parameters for the conversion
 */
void convert_media_file(ConversionParams& params) {
    Status ret = Status::Ok;
    initialize_params(params);

    if (params.frame_params.sample_type == "YUV422") {
        ret = convert_yuv422_to_ycbcr(params);
    } else if (params.frame_params.sample_type == "YUV420") {
        ret = convert_yuv420_to_ycbcr(params);
    } else if (params.frame_params.sample_type == "GBR") {
        ret = convert_gbr_to_rgb(params);
    } else {
        std::cerr << "ERROR: Unknown sampling type " << params.frame_params.sample_type << "\n";
        exit(1);
    }

    close_file(params.input_fp);
    close_file(params.output_fp);

    if (ret == Status::Ok) {
        std::cout << "\n\nConversion completed successfully!\n";
    } else {
        std::cout << "\n\nConversion failed!\n";
    }
}

/**
 * @brief Parses the flags from the command line
 *
 * @param [in] argc - the number of arguments
 * @param [in] argv - the arguments
 *
 * @return Parameters for the conversion
 */
ConversionParams parse_flags(int argc, char* argv[]) {
    ConversionParams params;
    for (int i = 1; i < argc; ++i) {
        string arg = argv[i];
        if (arg == "-h" || arg == "--help") {
            std::cout << "USAGE:\n";
            std::cout << "  media_converter -i <input> -o <output> --vbd <depth> --vr <res> --vst <type>\n\n";
            
            std::cout << "PARAMETERS:\n";
            std::cout << "  -i, --input <file>     Input planar file (YUV/GBR)\n";
            std::cout << "  -o, --output <file>    Output packed file (YCbCr/RGB)\n";
            std::cout << "  --vbd <bit_depth>      10 or 12 (Note: YUV420 only supports 10-bit)\n";
            std::cout << "  --vr <resolution>      FHD (1920x1080) or UHD (3840x2160)\n";
            std::cout << "  --vst <sample_type>    YUV422, YUV420, or GBR\n";
            std::cout << "  -h, --help             Show this help message\n\n";
            
            std::cout << "WORKFLOW:\n";
            std::cout << "  1. Convert MP4 to planar format using ffmpeg:\n";
            std::cout << "     ffmpeg -i input.mp4 -f rawvideo -pix_fmt yuv422p10le -s 1920x1080 output.yuv\n";
            std::cout << "     ffmpeg -i input.mp4 -f rawvideo -pix_fmt gbrp12le -s 1920x1080 output.gbr\n\n";
            std::cout << "  2. Convert to packed format using this tool:\n";
            std::cout << "     ./media_converter -i output.yuv -o output.ycbcr --vbd 10 --vr FHD --vst YUV422\n";
            std::cout << "     ./media_converter -i output.gbr -o output.rgb --vbd 12 --vr FHD --vst GBR\n";
            std::exit(0);
        } else if ((arg == "-i" || arg == "--input") && i + 1 < argc) {
            params.input_file = argv[++i];
        } else if ((arg == "-o" || arg == "--output") && i + 1 < argc) {
            params.output_file = argv[++i];
        } else if (arg == "--vbd" && i + 1 < argc) {
            params.frame_params.bit_depth = std::stoi(argv[++i]);
        } else if (arg == "--vr" && i + 1 < argc) {
            params.frame_params.resolution = argv[++i];
        } else if (arg == "--vst" && i + 1 < argc) {
            params.frame_params.sample_type = argv[++i];
        } else {
            std::cerr << "ERROR: Unknown or incomplete argument: " << arg << "\n";
            std::exit(1);
        }
    }
    // Check required arguments
    if (params.input_file.empty() || params.output_file.empty() ||
        params.frame_params.resolution.empty() || params.frame_params.sample_type.empty() || params.frame_params.bit_depth == 0) {
        std::cerr << "Usage: media_converter -i <input_file> -o <output_file> --vbd <bit_depth> --vr <resolution> --vst <sample_type>\n";
        std::cerr << "Run 'media_converter -h' for help.\n";
        std::exit(1);
    }
    return params;
}

/**
 * @brief Main function
 *
 * @param [in] argc - the number of arguments
 * @param [in] argv - the arguments
 */
int main(int argc, char *argv[])
{
    std::cout << "\n============================================\n";
    std::cout << "Rivermax SMPTE 2110 Media Files Converter\n";
    std::cout << "Version: " << CONVERTER_VER << "\n";
    std::cout << "============================================\n\n";

    ConversionParams params = parse_flags(argc, argv);

    convert_media_file(params);
    return 0;
}
