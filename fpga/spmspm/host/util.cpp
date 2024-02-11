#include "util.h"

namespace spm {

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


    void LoadSparseMatrixFromCSV(std::string filepath_ptr, std::string filepath_idxval,
                                 SparseMatrix& matrix) {
        std::ifstream ptr_file;
        std::ifstream idxval_file;
        std::string str_ptr;
        std::string str_idxval;
        std::string str_idx;
        std::string str_val;
        int ptr;
        int idx;
        float val;

        ptr_file.open(filepath_ptr, std::ios::in);
        idxval_file.open(filepath_idxval, std::ios::in);

        if (!ptr_file.is_open() || !idxval_file.is_open()) {
            std::cout << "file open error\n";
            exit(EXIT_FAILURE);
        }

        matrix.pointer_array.clear();
        matrix.value_index_array.clear();

        // read pointer file
        while (std::getline(ptr_file, str_ptr)) {
            if (str_ptr.length() > 0) {
                ptr = (int) std::stod(str_ptr);
                matrix.pointer_array.push_back(ptr);
            }
        }

        // read value-index file
        while (std::getline(idxval_file, str_idxval)) {
            if (str_idxval.length() > 0) {
                std::stringstream ss(str_idxval);

                std::getline(ss, str_idx, ',');
                idx = (int) std::stod(str_idx);

                std::getline(ss, str_val, ',');
                val = (float) std::stod(str_val);

                ValueIndex idxval;
                idxval.value = val;
                idxval.index = idx;
                matrix.value_index_array.push_back(idxval);
            }
        }

        ptr_file.close();
        idxval_file.close();
    }


    void ConvertSparseMatrixToBinary(SparseMatrix& matrix,
                                     std::vector<uint8_t>& ptr_bin,
                                     std::vector<uint8_t>& idxval_bin) {
        ptr_bin.clear();
        idxval_bin.clear();

        // convert pointer array
        int ptr_num = matrix.pointer_array.size();
        int ptr_padding_num = RPTR_BLK_SIZE - (ptr_num % RPTR_BLK_SIZE);
        for (int i = 0; i < ptr_num; i++) {
            int p = matrix.pointer_array[i];
            for (int j = 0; j < (RPTR_WIDTH/8); j++) {
                uint8_t b = p & 0xFF;
                p = p >> 8;
                ptr_bin.push_back(b);
            }
        }
        for (int i = 0; i < (ptr_padding_num*(RPTR_WIDTH/8)); i++) {
            ptr_bin.push_back(0x00);
        }

        // convert value-index array
        int idxval_num = matrix.value_index_array.size();
        int idxval_padding_num = (idxval_num % CV_BLK_SIZE == 0)? 0 : (CV_BLK_SIZE - (idxval_num % CV_BLK_SIZE));
        for (int i = 0; i < idxval_num; i++) {
            float v = matrix.value_index_array[i].value;
            uint8_t* v_bytes = reinterpret_cast<uint8_t*>(&v);
            for (int j = 0; j < (VAL_WIDTH/8); j++) {
                idxval_bin.push_back(v_bytes[j]);
            }

            int c = matrix.value_index_array[i].index;
            for (int j = 0; j < (COL_WIDTH/8); j++) {
                uint8_t b = c & 0xFF;
                c = c >> 8;
                idxval_bin.push_back(b);
            }
        }
        for (int i = 0; i < idxval_padding_num*((COL_WIDTH+VAL_WIDTH)/8); i++) {
            idxval_bin.push_back(0x00);
        }
    }

} // namespace spm
