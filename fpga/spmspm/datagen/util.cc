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
        float value = value_index.value;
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
                idxval_file << matrix.value_index_array[i][j].index << ",";
                idxval_file << std::scientific << std::setprecision(FP_PRECISION)
                            << matrix.value_index_array[i][j].value << "\n";
            }
        }

        ptr_file.close();
        idxval_file.close();
    }


    void PrintSparseMatrixToCSVFormatCOO(SparseMatrix& matrix, std::string filepath) {
        std::string coo_file_name = filepath + "_coo.csv";
        std::ofstream coo_file;

        coo_file.open(coo_file_name, std::ios::out | std::ios::trunc);

        if (!coo_file.is_open()) {
            std::cout << "file open error\n";
            return;
        }

        for (int i = 0; i < (int) matrix.value_index_array.size(); i++) {
            for (int j = 0; j < (int) matrix.value_index_array[i].size(); j++) {
                coo_file << i << ","
                         << matrix.value_index_array[i][j].index << ",";
                coo_file << std::scientific << std::setprecision(FP_PRECISION)
                         << matrix.value_index_array[i][j].value << "\n";
            }
        }

        coo_file.close();
    }


    void GenerateSparseMatrix(int n_rows, int n_cols, double density,
                              float value_max, SparseMatrixFormat format,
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
            exit(EXIT_FAILURE);
        }

        n_nonzeros = 0;

        std::srand(rand_seed);
        rand_value_generator.seed(rand_seed);

        pointer_array.clear();
        value_index_array.clear();
        value_index_array.resize(n1);

        for (int i = 0; i < n1; i++) {
            pointer_array.push_back(n_nonzeros);
            for (int j = 0; j < n2; j++) {
                if (((std::rand() * 1.0) / RAND_MAX) <= density) {
                    n_nonzeros++;
                    rand_value = 0;
                    while (rand_value == 0) {
                        rand_value = rand_value_generator() % ((uint64_t) (value_max));
                    }
                    value_index_array[i].push_back({(float)rand_value, j});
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


    void SparseMatrixInit(SparseMatrix& matrix, int n_rows, int n_cols, SparseMatrixFormat format) {
        matrix.n_rows = n_rows;
        matrix.n_cols = n_cols;
        matrix.format = format;

        matrix.pointer_array.clear();
        matrix.value_index_array.clear();

        switch (format) {
        case kCSR:
            matrix.value_index_array.resize(n_rows);
            break;
        case kCSC:
            matrix.value_index_array.resize(n_cols);
            break;
        default:
            std::cout << "invalid sparse matrix format\n";
            exit(EXIT_FAILURE);
        }
    }


    void SparseVectorScale(std::vector<ValueIndex>& v, float f, std::vector<ValueIndex>& v_scaled) {
        v_scaled.clear();

        for (int i = 0; i < (int) v.size(); i++) {
            ValueIndex e = v[i];
            e.value = FloatMul(f, e.value);
            v_scaled.push_back(e);
        }
    }


    void SparseVectorAdd(std::vector<ValueIndex>& vector_a,
                         std::vector<ValueIndex>& vector_b,
                         std::vector<ValueIndex>& vector_sum) {
        int length_a, length_b;
        int i_a, i_b;
        float value;
        int index;

        vector_sum.clear();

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
                    value = FloatAdd(vector_a[i_a].value, vector_b[i_b].value);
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


    void SparseVectorAcc(std::vector<std::vector<ValueIndex>>& vector_ins,
                         std::vector<ValueIndex>& vector_out) {
        int n = vector_ins.size();

        vector_out.clear();

        for (int i = 0; i < n; i++) {
            std::vector<ValueIndex> vector_sum;
            SparseVectorAdd(vector_out, vector_ins[i], vector_sum);
            vector_out = vector_sum;
        }

        vector_ins.clear();
    }


    void ZeroElimination(SparseMatrix& matrix) {
        for (int i = 0; i < (int) matrix.value_index_array.size(); i++) {
            for (auto ip = matrix.value_index_array[i].begin(); ip != matrix.value_index_array[i].end(); ip++) {
                if ((*ip).value == 0) {
                    matrix.value_index_array[i].erase(ip);
                }
            }
        }
    }


    void PointerArrayCalc(SparseMatrix& matrix) {
        matrix.pointer_array.clear();

        int n_nonzeros = 0;
        for (int i = 0; i < (int) matrix.value_index_array.size(); i++) {
            matrix.pointer_array.push_back(n_nonzeros);
            n_nonzeros += matrix.value_index_array[i].size();
        }
        matrix.pointer_array.push_back(n_nonzeros);
    }


    void SparseMatrixAdd(SparseMatrix& matrix_a,
                         SparseMatrix& matrix_b,
                         SparseMatrix& matrix_sum) {
        assert(matrix_a.n_rows == matrix_b.n_rows);
        assert(matrix_a.n_cols == matrix_b.n_cols);
        assert(matrix_a.format == matrix_b.format);

        SparseMatrixInit(matrix_sum, matrix_a.n_rows, matrix_a.n_cols, matrix_a.format);

        for (int i = 0; i < (int) matrix_a.value_index_array.size(); i++) {
            SparseVectorAdd(matrix_a.value_index_array[i],
                            matrix_b.value_index_array[i],
                            matrix_sum.value_index_array[i]);
        }

        PointerArrayCalc(matrix_sum);
    }


    void SparseMatrixMul(SparseMatrix& matrix_a,
                         SparseMatrix& matrix_b,
                         int n_pmcus,
                         int n_muls,
                         std::vector<SparseMatrix>& matrix_partial,
                         SparseMatrix& matrix_product) {
        assert(matrix_a.format == kCSR && matrix_b.format == kCSR);
        assert(matrix_a.n_cols == matrix_b.n_rows);

        matrix_partial.clear();
        matrix_partial.resize(n_pmcus);
        for (int i = 0; i < n_pmcus; i++) {
            SparseMatrixInit(matrix_partial[i], matrix_a.n_rows, matrix_b.n_cols, kCSR);
        }

        SparseMatrixInit(matrix_product, matrix_a.n_rows, matrix_b.n_cols, kCSR);

        int acc_counter[n_pmcus];
        int counter = 0;
        std::vector<std::vector<ValueIndex>> pmcu_mdata[n_pmcus];

        for (int i = 0; i < matrix_a.n_rows; i++) {
            for (int j = 0; j < n_pmcus; j++) {
                acc_counter[j] = 0;
            }

            for (int j = 0; j < (int) matrix_a.value_index_array[i].size(); j++) {
                int way = counter % n_pmcus;
                counter++;

                int row_a = i;
                int col_a = matrix_a.value_index_array[i][j].index;
                float val_a = matrix_a.value_index_array[i][j].value;

                int row_b = col_a;
                std::vector<ValueIndex> v1;
                SparseVectorScale(matrix_b.value_index_array[row_b], val_a, v1);

                pmcu_mdata[way].push_back(v1);

                acc_counter[way]++;
                int k = (acc_counter[way] - n_muls) % (n_muls - 1);
                bool do_acc = false;

                if (acc_counter[way] == n_muls) {
                    do_acc = true;
                } else if ((acc_counter[way] > n_muls) && (k == 0)) {
                    do_acc = true;
                    pmcu_mdata[way].push_back(matrix_partial[way].value_index_array[row_a]);
                } else if (j + n_pmcus >= (int) matrix_a.value_index_array[i].size()) {
                    do_acc = true;
                    if (acc_counter[way] > n_muls) {
                        pmcu_mdata[way].push_back(matrix_partial[way].value_index_array[row_a]);
                    }
                }

                if (do_acc) {
                    std::vector<ValueIndex> v2;
                    SparseVectorAcc(pmcu_mdata[way], v2);
                    matrix_partial[way].value_index_array[row_a] = v2;
                }
            }
        }

        for (int i = 0; i < n_pmcus; i++) {
            // zero elements are kept in partial matrices
            // to be able to compare the execution result with hardware;
            // to remove zero elements from partial matrices, call ZeroElimination(matrix_partial[i])
            PointerArrayCalc(matrix_partial[i]);

            SparseMatrix m;
            SparseMatrixAdd(matrix_product, matrix_partial[i], m);
            matrix_product = m;
        }

        ZeroElimination(matrix_product);
        PointerArrayCalc(matrix_product);
    }


    void LoadSparseMatrixFromCSV(std::string filepath_ptr, std::string filepath_idxval,
                                 SparseMatrixFormat format, SparseMatrix& matrix) {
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

        matrix.format = format;

        matrix.pointer_array.clear();
        matrix.value_index_array.clear();

        // read pointer file
        while (std::getline(ptr_file, str_ptr)) {
            if (str_ptr.length() > 0) {
                ptr = (int) std::stod(str_ptr);
                matrix.pointer_array.push_back(ptr);
            }
        }

        // assume a square matrix
        int n = matrix.pointer_array.size() - 1;
        matrix.n_rows = n;
        matrix.n_cols = n;

        matrix.value_index_array.resize(n);

        int counter = 0;
        int i = 0;

        // read value-index file
        while (std::getline(idxval_file, str_idxval)) {
            if (str_idxval.length() > 0) {
                std::stringstream ss(str_idxval);

                std::getline(ss, str_idx, ',');
                idx = (int) std::stod(str_idx);

                std::getline(ss, str_val, ',');
                val = (float) std::stod(str_val);
                double chk_val = std::abs(std::stod(str_val));
                double chk_fmax = std::numeric_limits<float>::max();
                double chk_fmin = std::numeric_limits<float>::min();
                if (chk_val > chk_fmax) {
                    std::cout << "input overflow: " << chk_val << "\n";
                    exit(EXIT_FAILURE);
                }
                if (chk_val < chk_fmin) {
                    std::cout << "input underflow: " << chk_val << "\n";
                    exit(EXIT_FAILURE);
                }

                ValueIndex idxval;
                idxval.value = val;
                idxval.index = idx;

                while ((i < n) && (matrix.pointer_array[i + 1] == counter)) {
                    i++;
                }
                assert(i < n);

                matrix.value_index_array[i].push_back(idxval);

                counter++;
            }
        }

        assert(counter == matrix.pointer_array[n]);

        ptr_file.close();
        idxval_file.close();
    }


    bool CheckOverflowFloatMul(float a, float b) {
        double a_d = std::abs(a);
        double b_d = std::abs(b);
        double m_max = std::numeric_limits<float>::max();
        double m = a_d * b_d;

        if (m > m_max) {
            return true;
        } else {
            return false;
        }
    }


    bool CheckOverflowFloatAdd(float a, float b) {
        if (((a > 0.0) && (b < 0.0)) || ((a < 0.0) && (b > 0.0))) {
            return false;
        }

        double a_d = std::abs(a);
        double b_d = std::abs(b);
        double s_max = std::numeric_limits<float>::max();
        double s = a_d + b_d;

        if (s > s_max) {
            return true;
        } else {
            return false;
        }
    }


    bool CheckUnderflowFloatMul(float a, float b) {
        double a_d = std::abs(a);
        double b_d = std::abs(b);
        double m_min = std::numeric_limits<float>::min();
        double m = a_d * b_d;

        if ((m > 0.0) && (m < m_min)) {
            return true;
        } else {
            return false;
        }
    }


    bool CheckUnderflowFloatAdd(float a, float b) {
        if (((a > 0.0) && (b > 0.0)) || ((a < 0.0) && (b < 0.0))) {
            return false;
        }

        double a_d = std::abs(a);
        double b_d = std::abs(b);
        double s_min = std::numeric_limits<float>::min();
        double s = std::abs(a_d - b_d);

        if ((s > 0.0) && (s < s_min)) {
            return true;
        } else {
            return false;
        }
    }


    float FloatMul(float a, float b) {
        float p = a * b;

        return p;
    }


    float FloatAdd(float a, float b) {
        float s = a + b;

        return s;
    }

} // namespace spm
