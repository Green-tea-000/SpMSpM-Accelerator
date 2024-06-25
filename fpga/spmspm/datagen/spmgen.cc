#include "util.h"

int main() {
    // int n_rows = 10;
    // int n_cols = 10;
    // double density = 0.3;
    int n_rows = 100;
    int n_cols = 100;
    double density = 0.3;
    float value_max = 30;
    spm::SparseMatrixFormat format = spm::kCSR;
    int rand_seed = 123456;
    spm::SparseMatrix m;
    std::vector<spm::SparseMatrix> pm;
    int n_memory_channels = 4;

    spm::GenerateSparseMatrix(n_rows, n_cols, density, value_max, format, rand_seed, m);
    spm::PrintSparseMatrixToCSV(m, "spmdata/randmat");
    spm::PrintSparseMatrixToCSVFormatCOO(m, "spmdata/randmat");

    std::cout << "========================\n";

    spm::SplitSparseMatrix(m, n_memory_channels, pm);
    for (int i = 0; i < n_memory_channels; i++) {
        std::cout << "memory channel " << i << " ... ";
        spm::PrintSparseMatrixToCSV(pm[i], "spmdata/randmat" + std::to_string(i));
        spm::PrintSparseMatrixToCSVFormatCOO(pm[i], "spmdata/randmat" + std::to_string(i));
        std::cout << "done\n";
    }

    std::cout << "========================\n";

    int n_pmcus = 8;
    int n_muls = 4;
    std::vector<spm::SparseMatrix> partial;
    spm::SparseMatrix product;
    spm::SparseMatrixMul(m, m, n_pmcus, n_muls, partial, product);
    for (int i = 0; i < n_pmcus; i++) {
        spm::PrintSparseMatrixToCSVFormatCOO(partial[i], "spmdata/partial" + std::to_string(i));
    }
    spm::PrintSparseMatrixToCSV(product, "spmdata/product");
    spm::PrintSparseMatrixToCSVFormatCOO(product, "spmdata/product");

    exit(EXIT_SUCCESS);
}
