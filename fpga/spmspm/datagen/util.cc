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

    
    std::string PointerToVerilogHex(int pointer, int bit_width) {
        std::string binary_string = FixedPointToBinaryString((double)pointer, bit_width, 0);
        std::string verilog_hex = BinaryStringToVerilogHex(binary_string, false, false);
        return verilog_hex;
    }

    
    std::string ValueIndexToVerilogHex(ValueIndex value_index,
                                       int value_bit_width,
                                       int index_bit_width) {
        int value = value_index.value;
        int index = value_index.index;
        std::string binary_string;
        binary_string = FixedPointToBinaryString((double)index, index_bit_width, 0);
        binary_string += FixedPointToBinaryString((double)value, value_bit_width, 0);
        std::string verilog_hex = BinaryStringToVerilogHex(binary_string, false, false);
        return verilog_hex;
    }

    
    std::string GetSparseMatrixFormatName(SparseMatrixFormat format) {
        switch (format) {
        case kCSR:
            return "CSR";
        case kCSC:
            return "CSC";
        default:
            return "unknown format";
        }
    }

    
    void PrintSparseMatrix(SparseMatrix& matrix) {
        std::string indent_x1 = "    ";
        std::string indent_x2 = "        ";
        
        std::cout << indent_x1 << "number of rows: " << matrix.n_rows << "\n";
        std::cout << indent_x1 << "number of columns: " << matrix.n_cols << "\n";
        std::cout << indent_x1 << "format: "
                  << GetSparseMatrixFormatName(matrix.format) << "\n";
        
        std::cout << indent_x1 << "pointer: ";
        for (int i = 0; i < (int)(matrix.pointer_array.size()); i++) {
            std::cout << matrix.pointer_array[i];
            if (i == (int)(matrix.pointer_array.size()) - 1) {
                std::cout << "\n";
            } else {
                std::cout << "  ";
            }
        }

        std::cout << indent_x1 << "(index, value): ";
        for (int i = 0; i < (int)(matrix.value_index_array.size()); i++) {
            for (int j = 0; j < (int)(matrix.value_index_array[i].size()); j++) {
                std::cout << "(" << matrix.value_index_array[i][j].index << ", "
                          << matrix.value_index_array[i][j].value << ")  ";
            }

            if (i == (int)(matrix.value_index_array.size()) - 1) {
                std::cout << "\n";
            }
        }
    }


    void PrintValueIndexArray(SparseMatrix& matrix) {
        std::string s;
        int n;
        switch (matrix.format) {
        case kCSR:
            s = "row";
            n = matrix.n_rows;
            break;
        case kCSC:
            s = "column";
            n = matrix.n_cols;
            break;
        default:
            std::cout << "unknown matrix format\n";
            return;
        }

        for (int i = 0; i < n; i++) {
            std::cout << s << " " << i << ":";
            for (int j = 0; j < (int) matrix.value_index_array[i].size(); j++) {
                std::cout << " (" << matrix.value_index_array[i][j].index
                          << ", " << matrix.value_index_array[i][j].value << ")";
            }
            std::cout << "\n";
        }
    }


    void PrintSparseMatrixToCSV(SparseMatrix& matrix, std::string filepath) {
        std::string ptr_file_name = filepath + "_ptr.csv";
        std::string idxval_file_name = filepath + "_idxval.csv";
        std::ofstream ptr_file;
        std::ofstream idxval_file;

        ptr_file.open(ptr_file_name, std::ios::out | std::ios::trunc);
        idxval_file.open(idxval_file_name, std::ios::out | std::ios::trunc);

        if (!ptr_file.is_open() || !idxval_file.is_open()) {
            std::cout << "file open error\n";
            return;
        }

        for (int i = 0; i < (int) matrix.pointer_array.size(); i++) {
            ptr_file << matrix.pointer_array[i] << "\n";
        }

        for (int i = 0; i < (int) matrix.value_index_array.size(); i++) {
            for (int j = 0; j < (int) matrix.value_index_array[i].size(); j++) {
                idxval_file << matrix.value_index_array[i][j].index << ","
                            << matrix.value_index_array[i][j].value << "\n";
            }
        }

        ptr_file.close();
        idxval_file.close();
    }


    void GenerateSparseMatrix(int n_rows, int n_cols, double density,
                              int value_max, SparseMatrixFormat format,
                              int rand_seed,
                              SparseMatrix& matrix) {
        std::vector<int>& pointer_array = matrix.pointer_array;
        std::vector<std::vector<ValueIndex>>& value_index_array = matrix.value_index_array;
        int n1, n2;
        std::mt19937_64 rand_value_generator;
        uint64_t rand_value;
        int n_nonzeros;

        matrix.n_rows = n_rows;
        matrix.n_cols = n_cols;
        matrix.format = format;
        
        switch (format) {
        case kCSR:
            n1 = n_rows;
            n2 = n_cols;
            break;
        case kCSC:
            n1 = n_cols;
            n2 = n_rows;
            break;
        default:
            std::cout << "invalid sparse matrix format\n";
            return;
        }

        n_nonzeros = 0;

        std::srand(rand_seed);
        rand_value_generator.seed(rand_seed);

        value_index_array.resize(n1);

        for (int i = 0; i < n1; i++) {
            pointer_array.push_back(n_nonzeros);
            for (int j = 0; j < n2; j++) {
                if (((std::rand() * 1.0) / RAND_MAX) <= density) {
                    n_nonzeros++;
                    rand_value = rand_value_generator() % value_max;
                    value_index_array[i].push_back({(int)rand_value, j});
                }
            }
        }

        pointer_array.push_back(n_nonzeros);
    }


    void SplitSparseMatrix(SparseMatrix& matrix_in, int n_memory_channels,
                           std::vector<SparseMatrix>& matrix_out) {
        matrix_out.clear();
        matrix_out.resize(n_memory_channels);

        std::vector<int> row_counter;
        row_counter.resize(n_memory_channels);

        std::vector<int> nnz_counter;
        nnz_counter.resize(n_memory_channels);

        for (int i = 0; i < n_memory_channels; i++) {
            matrix_out[i].n_cols = matrix_in.n_cols;
            matrix_out[i].format = matrix_in.format;
            row_counter[i] = 0;
            nnz_counter[i] = 0;
        }

        for (int i = 0; i < matrix_in.n_rows; i++) {
            int mem_chnl = i % n_memory_channels;
            matrix_out[mem_chnl].pointer_array.push_back(nnz_counter[mem_chnl]);
            matrix_out[mem_chnl].value_index_array.push_back(matrix_in.value_index_array[i]);
            row_counter[mem_chnl]++;
            nnz_counter[mem_chnl] += matrix_in.value_index_array[i].size();
        }

        for (int i = 0; i < n_memory_channels; i++) {
            matrix_out[i].n_rows = row_counter[i];
            matrix_out[i].pointer_array.push_back(nnz_counter[i]);
        }
    }

} // namespace spm
