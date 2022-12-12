#include "config.h"
#include "spmspm_config.h"
#include "data_type.h"
#include "clk_cycle.h"
#include "merge_fifo.h"
#include "merge_tree.h"
// #include "input_controller_a.h"
#include <algorithm> // for debugging
#include <random> // for debugging
#include <fstream> // for debugging

int main(int argc, char **argv) {
    spmspm::SpMSpMConfiguration cf;

    if (argc < 2) {
        std::cout << "usage: " << argv[0] << " <configuration file>" << "\n";
        exit(EXIT_FAILURE);
    }
    
    std::string cf_filename(argv[1]);
    cf.ParseFile(cf_filename);
    cf.Print();

    int n_rows = cf.GetInt("n_rows");
    int n_cols = cf.GetInt("n_cols");

    spmspm::ClkCycle clk;

    
    // ///// start of testing input port controllers (on-going)
    
    // int dram_bus_width = cf.GetInt("dram_bus_width");
    // int rptr_width = cf.GetInt("row_pointer_width");
    // int cind_width = cf.GetInt("col_index_width");
    // int val_width = cf.GetInt("value_width");
    // int rptr_bundle_size = dram_bus_width / rptr_width;
    // int cindval_bundle_size = dram_bus_width / (cind_width + val_width);
    
    // spmspm::FIFO<spmspm::DataBundle<int> *> ififo_rpointer(64);
    // spmspm::FIFO<spmspm::DataBundle<spmspm::IndexValue *> *> ififo_cindval(64);

    // std::vector<spmspm::FIFO<int> *> ofifos_rindex;
    // std::vector<spmspm::FIFO<spmspm::IndexValue *> *> ofifos_cindval;

    // int n_ways_merge_tree = cf.GetInt("n_ways_merge_tree");

    // for (int i = 0; i < n_ways_merge_tree; i++) {
    //     spmspm::FIFO<int> *frow = new(std::nothrow) spmspm::FIFO<int>(64);
    //     spmspm::FIFO<spmspm::IndexValue *> *fcindval = new(std::nothrow) spmspm::FIFO<spmspm::IndexValue *>(64);

    //     assert(frow != nullptr);
    //     assert(fcindval != nullptr);

    //     ofifos_rindex.push_back(frow);
    //     ofifos_cindval.push_back(fcindval);
    // }

    // bool oflowctrl_rpointer;
    // bool oflowctrl_cindval;
    
    // spmspm::InputControllerA ipca(cf, &clk);
    // ipca.AddInputFIFORowPointer(&ififo_rpointer);
    // ipca.AddInputFIFOColIndexValue(&ififo_cindval);
    // for (int i = 0; i < n_ways_merge_tree; i++) {
    //     ipca.AddOutputFIFORowIndex(ofifos_rindex[i]);
    //     ipca.AddOutputFIFOColIndexValue(ofifos_cindval[i]);
    // }
    // ipca.AddOutputFlowCtrlRowPointer(&oflowctrl_rpointer);
    // ipca.AddOutputFlowCtrlColIndexValue(&oflowctrl_cindval);
    // ipca.InitCheck();

    // int nnz_per_row_max = n_rows / 3;
    // std::vector<int> csr_rpointer;
    // std::vector<std::pair<int, int>> csr_cindval;

    // std::mt19937 rptr_rand;
    // std::mt19937 cindval_rand;
    // rptr_rand.seed(2003);
    // cindval_rand.seed(2007);

    // // create a random sparse matrix stored in CSR format
    // int rptr = 0;
    // for (int i = 0; i <= n_rows; i++) {
    //     csr_rpointer.push_back(rptr);
    //     if (i < n_rows) {
    //         int nnz = rptr_rand() % nnz_per_row_max;
    //         rptr += nnz;

    //         if (nnz > 0) {
    //             std::vector<int> cind;
    //             for (int j = 0; j < nnz; j++) {
    //                 int c = cindval_rand() % n_cols;
    //                 cind.push_back(c);
    //             }
    //             std::sort(cind.begin(), cind.end()); // ascending order
    //             for (int j = 0; j < nnz; j++) {
    //                 int val = cindval_rand() % (n_rows + n_cols);
    //                 csr_cindval.push_back(std::make_pair(cind[j], val));
    //             }
    //         }
    //     }
    // }
    // std::cout << "generated a sparse matrix with " << rptr << " elements\n";
    // std::cout << "  rowptr: ";
    // for (int i = 0; i <= n_rows; i++) {
    //     std::cout << csr_rpointer[i] << " ";
    // }
    // std::cout << "\n";
    // std::cout << "  colindval: ";
    // for (int i = 0; i < rptr; i++) {
    //     std::cout << "(" << csr_cindval[i].first << ", " << csr_cindval[i].second << ") ";
    // }
    // std::cout << "\n";

    // int rptr_counter = 0;
    // int cindval_counter = 0;
    
    // int rptr_fcredit_counter = 64;
    // int cindval_fcredit_counter = 64;

    // while (1) {
    //     ipca.Evaluate();
    //     ipca.Update();
    //     clk.Tick();

    //     if (rptr_fcredit_counter > 0) {

    //     }
    // }

    // exit(EXIT_SUCCESS);
    
    // ///// end of testing input port controllers (on-going)
    
    
    int n_sorted_sequences = cf.GetInt("n_ways_merge_tree");
    int mfifo_size = cf.GetInt("merge_fifo_size");
    
    std::vector<spmspm::MergeFIFO *> ififos;
    std::vector<spmspm::MergeFIFO *> ofifos;
    int icredit = 0;
    std::vector<int> ocredit;

    for (int i = 0; i < n_sorted_sequences * 2; i++) {
        spmspm::MergeFIFO *fin = new(std::nothrow) spmspm::MergeFIFO(cf);
        spmspm::MergeFIFO *fout = new(std::nothrow) spmspm::MergeFIFO(cf);

        assert(fin != nullptr);
        assert(fout != nullptr);

        ififos.push_back(fin);
        ofifos.push_back(fout);
    }

    for (int i = 0; i < n_sorted_sequences; i++) {
        ocredit.push_back(0);
    }

    spmspm::MergeTree mtree(cf, &clk);
    for (int i = 0; i < n_sorted_sequences * 2; i++) {
        mtree.AddInputFIFO(ififos[i]);
        mtree.AddOutputFIFO(ofifos[i]);
    }
    for (int i = 0; i < n_sorted_sequences; i++) {
        mtree.AddCreditOut(&ocredit[i]);
    }
    mtree.AddCreditIn(&icredit);

    mtree.ConstructMergeTree();

    std::vector<std::mt19937> gen_rand;
    std::vector<std::mt19937> index_rand;
    std::vector<std::mt19937> data_rand;
    std::vector<std::vector<int>> coo;
    std::vector<int> bundle_counter;
    std::vector<int> n_bundles;
    std::mt19937 get_odata_rand;
    std::vector<int> credit_counter;

    gen_rand.resize(n_sorted_sequences);
    index_rand.resize(n_sorted_sequences);
    data_rand.resize(n_sorted_sequences);
    coo.resize(n_sorted_sequences);
    bundle_counter.resize(n_sorted_sequences);
    n_bundles.resize(n_sorted_sequences);
    credit_counter.resize(n_sorted_sequences);

    for (int i = 0; i < n_sorted_sequences; i++) {
        gen_rand[i].seed(1994 + 1989 * i);
        index_rand[i].seed(2022 + 2021 * i);
        data_rand[i].seed(94 + 89 * i);
        bundle_counter[i] = 0;
        n_bundles[i] = 10000;
        credit_counter[i] = 2 * mfifo_size;
    }

    get_odata_rand.seed(19941989);

    for (int i = 0; i < n_sorted_sequences; i++) {
        for (int j = 0; j < 2 * (n_bundles[i] - 1); j++) {
            int x = index_rand[i]() % (n_rows * n_cols);
            coo[i].push_back(x);
        }
    }

    for (int i = 0; i < n_sorted_sequences; i++) {
        std::sort(coo[i].begin(), coo[i].end()); // ascending order
    }

    std::ofstream log_file;
    log_file.open("log_tree.txt", std::ios::out);

    for (int iter = 0; iter < 10; iter++) {
        std::cout << "===============================\n";
        log_file << "===============================\n";
        
        // reset bundle counters
        for (int i = 0; i < n_sorted_sequences; i++) {
            bundle_counter[i] = 0;
        }

        bool sim_finished = false;
        int n_tuples = 0;
        int n_tail_tuples = 0;
        int last_index = 0;

        while (!sim_finished) {
            mtree.Evaluate();
            mtree.Update();
            clk.Tick();

            for (int i = 0; i < n_sorted_sequences; i++) {
                if (credit_counter[i] >= 2) {
                    int rand_num = gen_rand[i]() % 100;
                    int threshold = (2 * (i + 1) < 100)? 2 * (i + 1) : 100; // between 1 and 100

                    if (bundle_counter[i] < n_bundles[i] && rand_num < threshold) {
                        credit_counter[i] -= 2;
                        bool is_tail = (bundle_counter[i] == n_bundles[i] - 1)? true : false;
                        bool is_valid = true;
                        for (int j = 0; j < 2; j++) {
                            // more complex test pattern
                            is_tail = (bundle_counter[i] == n_bundles[i] - 2 && j == 1)? !is_tail : is_tail;
                            
                            int index = (is_tail)? 0 : coo[i][bundle_counter[i] * 2 + j];
                            int rindex = index / n_rows;
                            int cindex = index % n_rows;
                            
                            int value = (is_tail)? 0 : (data_rand[i]() % (n_rows + n_cols));
        
                            spmspm::COOTuple *tuple = new(std::nothrow) spmspm::COOTuple(rindex, cindex,
                                                                                     value, is_valid,
                                                                                     is_tail);
                            assert(tuple != nullptr);
                            ififos[2*i + j]->Push(tuple);
                        }
                        bundle_counter[i]++;
                    }
                }

                credit_counter[i] += ocredit[i];
            }

            bool odata_ok = true;
            for (int i = 0; i < n_sorted_sequences * 2; i++) {
                if (ofifos[i]->IsEmpty()) {
                    odata_ok = false;
                }
            }
            if (!ofifos[0]->IsEmpty()) {
                if (ofifos[0]->Peek()->IsTail()) {
                    odata_ok = true;
                }
            }
            if (!ofifos[n_sorted_sequences]->IsEmpty()) {
                if (ofifos[n_sorted_sequences]->Peek()->IsTail()) {
                    odata_ok = true;
                }
            }

            int rand_num = get_odata_rand() % 100;
            int threshold = 5; // between 1 and 100
            icredit = 0;
            if ((rand_num < threshold || sim_finished) && odata_ok) {
                std::cout << "[cycle = " << clk.GetCurrentCycle() << "]\n";
                log_file << "[cycle = " << clk.GetCurrentCycle() << "]\n";
                for (int i = 0; i < n_sorted_sequences * 2; i++) {
                    if (ofifos[i]->IsEmpty()) {
                        continue;
                    }
                    icredit++;
                    
                    spmspm::COOTuple *tuple = ofifos[i]->Pop();
                    int tuple_row = tuple->GetRowIndex();
                    int tuple_col = tuple->GetColIndex();
                    int tuple_index = tuple_row * n_rows + tuple_col;
                    int tuple_value = tuple->GetValue();
                    std::string tuple_type = (tuple->IsTail())? "T" : "B";

                    std::cout << "  [" << n_tuples << "] ofifos[" << i << "]: ("
                              << tuple_row << ", "
                              << tuple_col << ", "
                              << tuple_value << ", "
                              << tuple_type << ")\n";
                    log_file << "  [" << n_tuples << "] ofifos[" << i << "]: ("
                             << tuple_row << ", "
                             << tuple_col << ", "
                             << tuple_value << ", "
                             << tuple_type << ")\n";
                
                    n_tuples++;
                    if (tuple->IsTail()) {
                        n_tail_tuples++;
                    } else {
                        assert(tuple_index >= last_index);
                        last_index = tuple_index;
                    }
                }
            }

            // number of output tail tuples is between
            // (2 * n_sorted_sequences + 1) and (3 * n_sorted_sequences)
            sim_finished = (n_tail_tuples > 2 * n_sorted_sequences)? true : false;

            if (sim_finished) {
                // drain merge tree
                mtree.Evaluate();
                mtree.Update();
                clk.Tick();
                icredit = 0;
                
                std::cout << "[cycle = " << clk.GetCurrentCycle() << "]\n";
                log_file << "[cycle = " << clk.GetCurrentCycle() << "]\n";
                for (int i = 0; i < n_sorted_sequences; i++) {
                    std::cout << "  credit_counter[" << i << "] = " << credit_counter[i] << "\n";
                    log_file << "  credit_counter[" << i << "] = " << credit_counter[i] << "\n";
                }
                std::cout << "  [iteration " << iter << "] simulation finished\n";
                log_file << "  [iteration " << iter << "] simulation finished\n";
            }
        }
    }

    log_file.close();

    exit(EXIT_SUCCESS);
}
