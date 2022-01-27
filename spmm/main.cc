#include "config.h"
#include "spmm_config.h"
#include "data_type.h"
#include "clk_cycle.h"
#include "merge_fifo.h"
#include "merge_tree.h"
#include <algorithm> // for debugging
#include <random> // for debugging
#include <fstream> // for debugging

int main(int argc, char **argv) {
    spmm::SpMMConfiguration cf;

    if (argc < 2) {
        std::cout << "usage: " << argv[0] << " <configuration file>" << "\n";
        exit(EXIT_FAILURE);
    }
    
    std::string cf_filename(argv[1]);
    cf.ParseFile(cf_filename);
    cf.Print();

    // ============================
    int n_rows = cf.GetInt("n_rows");
    int n_cols = cf.GetInt("n_cols");
    int n_sorted_sequences = cf.GetInt("n_tuples_per_cycle");
    int mfifo_size = cf.GetInt("merge_fifo_size");
    
    spmm::ClkCycle clk;
    std::vector<spmm::MergeFIFO *> ififos;
    std::vector<spmm::MergeFIFO *> ofifos;
    int icredit = 0;
    std::vector<int> ocredit;

    for (int i = 0; i < n_sorted_sequences * 2; i++) {
        spmm::MergeFIFO *fin = new(std::nothrow) spmm::MergeFIFO(cf);
        spmm::MergeFIFO *fout = new(std::nothrow) spmm::MergeFIFO(cf);

        assert(fin != nullptr);
        assert(fout != nullptr);

        ififos.push_back(fin);
        ofifos.push_back(fout);
    }

    for (int i = 0; i < n_sorted_sequences; i++) {
        ocredit.push_back(0);
    }

    spmm::MergeTree mtree(cf, &clk);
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
        
                            spmm::COOTuple *tuple = new(std::nothrow) spmm::COOTuple(rindex, cindex,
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
                    
                    spmm::COOTuple *tuple = ofifos[i]->Pop();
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
