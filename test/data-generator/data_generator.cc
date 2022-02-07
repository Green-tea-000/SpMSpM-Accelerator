#include "data_generator.h"

namespace sparse_matrix {

    std::string DataGenerator::FixedPointToBinaryString(float fixed_point_number,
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

    std::string DataGenerator::BinaryStringToVerilogHex(std::string binary_string,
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

    std::string DataGenerator::PointerToVerilogHex(int pointer, int bit_width) {
        std::string binary_string = FixedPointToBinaryString((float)pointer, bit_width, 0);
        std::string verilog_hex = BinaryStringToVerilogHex(binary_string, false, false);
        return verilog_hex;
    }

    std::string DataGenerator::ValueIndexToVerilogHex(ValueIndex value_index,
                                                      int value_bit_width,
                                                      int index_bit_width) {
        int value = value_index.value;
        int index = value_index.index;
        std::string binary_string;
        binary_string = FixedPointToBinaryString((float)index, index_bit_width, 0);
        binary_string += FixedPointToBinaryString((float)value, value_bit_width, 0);
        std::string verilog_hex = BinaryStringToVerilogHex(binary_string, false, false);
        return verilog_hex;
    }

    std::string DataGenerator::GetSparseMatrixFormatName(SparseMatrixFormat format) {
        switch (format) {
        case kCSR:
            return "CSR";
        case kCSC:
            return "CSC";
        default:
            return "unknown format";
        }
    }

    void DataGenerator::SparseVectorAddition(std::vector<ValueIndex>& vector_a,
                                             std::vector<ValueIndex>& vector_b,
                                             std::vector<ValueIndex>& vector_sum) {
        int length_a, length_b;
        int i_a, i_b;
        int value;
        int index;

        length_a = vector_a.size();
        length_b = vector_b.size();

        i_a = 0;
        i_b = 0;

        while (i_a < length_a || i_b < length_b) {
            if (i_a == length_a) {
                vector_sum.push_back(vector_b[i_b]);
                i_b++;
            } else if (i_b == length_b) {
                vector_sum.push_back(vector_a[i_a]);
                i_a++;
            } else {
                if (vector_a[i_a].index == vector_b[i_b].index) {
                    value = vector_a[i_a].value + vector_b[i_b].value;
                    index = vector_a[i_a].index;
                    i_a++;
                    i_b++;
                } else if (vector_a[i_a].index < vector_b[i_b].index) {
                    value = vector_a[i_a].value;
                    index = vector_a[i_a].index;
                    i_a++;
                } else {
                    value = vector_b[i_b].value;
                    index = vector_b[i_b].index;
                    i_b++;
                }
                vector_sum.push_back({value, index});
            }
        }
    }

    void DataGenerator::PrintSparseMatrix(SparseMatrix matrix) {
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
    
    void DataGenerator::GenerateSparseMatrix(int n_rows, int n_cols, float sparsity_ratio,
                                             int value_bit_width, SparseMatrixFormat format,
                                             int rand_seed,
                                             SparseMatrix& matrix,
                                             std::string data_dir,
                                             std::string matrix_name) {
        std::vector<int>& pointer_array = matrix.pointer_array;
        std::vector<std::vector<ValueIndex>>& value_index_array = matrix.value_index_array;
        int n1, n2;
        std::mt19937_64 rand_value_generator;
        uint64_t rand_value;
        int row_bit_width, col_bit_width;
        int index_bit_width;
        int n_nonzeros;
        int pointer_bit_width;

        matrix.n_rows = n_rows;
        matrix.n_cols = n_cols;
        matrix.format = format;

        row_bit_width = std::log2(n_rows - 1) + 1;
        col_bit_width = std::log2(n_cols - 1) + 1;
        
        switch (format) {
        case kCSR:
            n1 = n_rows;
            n2 = n_cols;
            index_bit_width = col_bit_width;
            break;
        case kCSC:
            n1 = n_cols;
            n2 = n_rows;
            index_bit_width = row_bit_width;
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
                if (((std::rand() * 1.0) / RAND_MAX) <= (1 - sparsity_ratio)) {
                    n_nonzeros++;
                    rand_value = rand_value_generator() % (1UL << value_bit_width);
                    value_index_array[i].push_back({(int)rand_value, j});
                }
            }
        }

        pointer_array.push_back(n_nonzeros);

        assert(n_nonzeros > 0);
        pointer_bit_width = std::log2(n_nonzeros) + 1;

        std::string pointer_sim_file_name = data_dir + "/" + matrix_name + "_pointer.sim";
        std::string value_index_sim_file_name = data_dir + "/" + matrix_name + "_value_index.sim";

        std::ofstream pointer_sim_file;
        std::ofstream value_index_sim_file;

        pointer_sim_file.open(pointer_sim_file_name, std::ios::out | std::ios::trunc);
        value_index_sim_file.open(value_index_sim_file_name, std::ios::out | std::ios::trunc);

        if (!pointer_sim_file.is_open()) {
            std::cout << "file open error: " << pointer_sim_file_name << "\n";
            return;
        }
        if (!value_index_sim_file.is_open()) {
            std::cout << "file open error: " << value_index_sim_file_name << "\n";
            return;
        }

        std::string verilog_hex;
        
        for (int i = 0; i < (int)(pointer_array.size()); i++) {
            verilog_hex = PointerToVerilogHex(pointer_array[i], pointer_bit_width);
            pointer_sim_file << verilog_hex << "\n";
        }

        for (int i = 0; i < (int)(value_index_array.size()); i++) {
            for (int j = 0; j < (int)(value_index_array[i].size()); j++) {
                verilog_hex = ValueIndexToVerilogHex(value_index_array[i][j],
                                                     value_bit_width,
                                                     index_bit_width);
                value_index_sim_file << verilog_hex << "\n";
            }
        }

        pointer_sim_file.close();
        value_index_sim_file.close();
    }

    void DataGenerator::SparseMatrixAddition(SparseMatrix& matrix_a,
                                             SparseMatrix& matrix_b,
                                             SparseMatrix& matrix_sum) {
        assert(matrix_a.n_rows == matrix_b.n_rows);
        assert(matrix_a.n_cols == matrix_b.n_cols);
        assert(matrix_a.format == matrix_b.format);

        matrix_sum.n_rows = matrix_a.n_rows;
        matrix_sum.n_cols = matrix_a.n_cols;
        matrix_sum.format = matrix_a.format;

        matrix_sum.value_index_array.resize(matrix_sum.n_rows);

        for (int i = 0; i < matrix_sum.n_rows; i++) {
            SparseVectorAddition(matrix_a.value_index_array[i],
                                 matrix_b.value_index_array[i],
                                 matrix_sum.value_index_array[i]);
        }

        int n_nonzeros = 0;
        for (int i = 0; i < matrix_sum.n_rows; i++) {
            matrix_sum.pointer_array.push_back(n_nonzeros);
            n_nonzeros += matrix_sum.value_index_array[i].size();
        }
        matrix_sum.pointer_array.push_back(n_nonzeros);
    }
}
