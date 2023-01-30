#ifndef __UTIL__
#define __UTIL__

#include <cassert>
#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <bitset>
#include <cmath>
#include <iomanip>


std::string FixedPointToBinaryString(double fixed_point_number,
                                     int n_total_bits,
                                     int n_fractional_bits) {
    assert(n_total_bits <= 62);
    assert(n_fractional_bits <= n_total_bits);
        
    int64_t scaled_number = std::round(fixed_point_number * (1 << n_fractional_bits));
    if (scaled_number < 0) {
        scaled_number += (1 << n_total_bits);
    }

    std::bitset<64> binary_bitset(scaled_number);
    std::string binary_string_64b = binary_bitset.to_string();
    std::string binary_string = binary_string_64b.substr(64 - n_total_bits, n_total_bits);

    return binary_string;
}


std::string BinaryStringToVerilogHex(std::string binary_string,
                                     bool with_bit_width,
                                     bool zero_padding) {
    int n_bits;
    int remainder;
    uint64_t value;
    std::stringstream value_hex_stream;
    std::string verilog_hex;
    int n_hex_numbers;

    verilog_hex = "";
    value_hex_stream.str("");
        
    n_bits = binary_string.length();
    value = 0;
        
    for (int i = 0; i < n_bits; i++) {
        remainder = i % 64;
        if (binary_string.compare(n_bits - i - 1, 1, "1") == 0) {
            value |= ((uint64_t)1 << remainder);
        }
        if ((remainder == 63) && (i != n_bits - 1)) {
            // 64-bit => 16 hex characters
            value_hex_stream << std::setfill('0') << std::setw(16) << std::hex << value;
            verilog_hex = value_hex_stream.str() + verilog_hex;
            value = 0;
            value_hex_stream.str("");
        } else if (i == n_bits - 1) {
            if (zero_padding) {
                n_hex_numbers = (int)((remainder + 4) / 4);
                value_hex_stream << std::setfill('0')
                                 << std::setw(n_hex_numbers) << std::hex << value;
            } else {
                value_hex_stream  << std::hex << value;
            }
            verilog_hex = value_hex_stream.str() + verilog_hex;
            value = 0;
            value_hex_stream.str("");
        }
    }

    if (with_bit_width) {
        verilog_hex = std::to_string(n_bits) + "\'h" + verilog_hex;
    }

    return verilog_hex;
}


std::vector<uint8_t> HexStringToUInt8Vector(std::string hex_string) {
    std::vector<uint8_t> result;
    int n = hex_string.size();
    int left_pos, r;
    std::string s;
    uint8_t value;

    result.clear();

    for (int i = 0; i < n; i++) {
        r = i % 2;
        if (r == 1 || i == n - 1) {
            left_pos = n - i - 1;
            s = hex_string.substr(left_pos, r + 1);
            value = (uint8_t)(strtoul(s.c_str(), NULL, 16));
            result.push_back(value);
        }
    }

    return result;
}


void HexStringToUInt8Vector(std::string hex_string, std::vector<uint8_t>& result) {
    int n = hex_string.size();
    int left_pos, r;
    std::string s;
    uint8_t value;

    result.clear();

    for (int i = 0; i < n; i++) {
        r = i % 2;
        if (r == 1 || i == n - 1) {
            left_pos = n - i - 1;
            s = hex_string.substr(left_pos, r + 1);
            value = (uint8_t)(strtoul(s.c_str(), NULL, 16));
            result.push_back(value);
        }
    }
}

#endif
