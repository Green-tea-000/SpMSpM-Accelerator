#include "util.h"

int main(int argc, char *argv[]) {
    if (argc != 2) {
        std::cout << "usage: " << argv[0] << " <benchmark matrix name>\n";
        std::cout << "    benchmark matrices:\n";
        std::cout << "        poisson3Da\n"
                  << "        raefsky1\n"
                  << "        crystk01\n"
                  << "        s3rmt3m3\n"
                  << "        t2dah_a\n"
                  << "        nasa2910\n"
                  << "        bcsstk24\n"
                  << "        cavity26\n"
                  << "        ex9\n"
                  << "        af23560\n";
        exit(EXIT_FAILURE);
    }

    std::string benchmark_name(argv[1]);
    std::string filepath_ptr = "spmdata/" + benchmark_name + "_ptr.csv";
    std::string filepath_idxval = "spmdata/" + benchmark_name + "_idxval.csv";
    spm::SparseMatrixFormat format = spm::kCSR;
    spm::SparseMatrix m;
    spm::LoadSparseMatrixFromCSV(filepath_ptr, filepath_idxval, format, m);

    int n_pmcus = 8;
    int n_muls = 4;
    std::vector<spm::SparseMatrix> partial;
    spm::SparseMatrix product;
    spm::SparseMatrixMul(m, m, n_pmcus, n_muls, partial, product);
    for (int i = 0; i < n_pmcus; i++) {
        spm::PrintSparseMatrixToCSVFormatCOO(partial[i], "spmdata/" + benchmark_name + "_partial" + std::to_string(i));
    }
    spm::PrintSparseMatrixToCSV(product, "spmdata/" + benchmark_name + "_product");
    spm::PrintSparseMatrixToCSVFormatCOO(product, "spmdata/" + benchmark_name + "_product");

    exit(EXIT_SUCCESS);
}
