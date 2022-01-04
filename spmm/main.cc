#include "config.h"
#include "spmm_config.h"
#include "data_type.h"
#include "clk_cycle.h"
#include "merge_fifo.h"
#include "merge_node.h"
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
    int tpc = cf.GetInt("n_tuples_per_cycle");
    
    spmm::ClkCycle clk;
    std::vector<spmm::MergeFIFO *> ififos_a;
    std::vector<spmm::MergeFIFO *> ififos_b;
    std::vector<spmm::MergeFIFO *> ofifos;

    for (int i = 0; i < tpc; i++) {
        spmm::MergeFIFO *ifa = new(std::nothrow) spmm::MergeFIFO(cf);
        spmm::MergeFIFO *ifb = new(std::nothrow) spmm::MergeFIFO(cf);

        assert(ifa != nullptr);
        assert(ifb != nullptr);

        ififos_a.push_back(ifa);
        ififos_b.push_back(ifb);
    }

    for (int i = 0; i < tpc * 2; i++) {
        spmm::MergeFIFO *of = new(std::nothrow) spmm::MergeFIFO(cf);
        assert(of != nullptr);
        ofifos.push_back(of);
    }

    spmm::MergeNode mnode(tpc, &clk);
    for (int i = 0; i < tpc; i++) {
        mnode.AddFIFO(ififos_a[i], spmm::kMergeNodeFIFOInA);
        mnode.AddFIFO(ififos_b[i], spmm::kMergeNodeFIFOInB);
    }
    for (int i = 0; i < tpc * 2; i++) {
        mnode.AddFIFO(ofifos[i], spmm::kMergeNodeFIFOOut);
    }
    
    mnode.ConstructMergeNode();

    std::mt19937 gen_rand_a, gen_rand_b;
    int counter_a = 0, counter_b = 0;
    int n_bundles_a, n_bundles_b;

    gen_rand_a.seed(1994);
    gen_rand_b.seed(1989);
    n_bundles_a = 10000;
    n_bundles_b = 10000;

    std::vector<int> coo1;
    std::vector<int> coo2;

    std::mt19937 data_rand;
    data_rand.seed(2021);
    for (int i = 0; i < tpc * (n_bundles_a - 1); i++) {
        int x = data_rand() % (n_rows * n_cols);
        coo1.push_back(x);
    }
    for (int i = 0; i < tpc * (n_bundles_b - 1); i++) {
        int x = data_rand() % (n_rows * n_cols);
        coo2.push_back(x);
    }

    std::sort(coo1.begin(), coo1.end()); // ascending order
    std::sort(coo2.begin(), coo2.end()); // ascending order

    bool sim_finished = false;
    bool check_upper_ofifos = true;
    int n_tuples = 0;
    int n_tail_tuples = 0;

    std::ofstream log_file;
    log_file.open("log.txt", std::ios::out);
    
    while (!sim_finished) {
        mnode.Evaluate();
        mnode.Update();
        clk.Tick();

        bool is_full_a = false, is_full_b = false;
        for (int i = 0; i < tpc; i++) {
            if (ififos_a[i]->IsFull()) {
                is_full_a = true;
            }
            if (ififos_b[i]->IsFull()) {
                is_full_b = true;
            }
        }

        if (!is_full_a) {
            int rand_num_a = gen_rand_a() % 100;

            if (counter_a < n_bundles_a && rand_num_a < 10) {
                bool is_tail = (counter_a == n_bundles_a - 1)? true : false;
                bool is_valid = true;
                for (int i = 0; i < tpc; i++) {
                    int index_a = (is_tail)? 0 : coo1[counter_a * tpc + i];

                    int rindex_a = index_a / n_rows;
                    int cindex_a = index_a % n_rows;
                    int value_a = (is_tail)? 0 : (data_rand() % (n_rows + n_cols));
        
                    spmm::COOTuple *tuple_a = new(std::nothrow) spmm::COOTuple(rindex_a, cindex_a,
                                                                               value_a, is_valid, is_tail);
                    assert(tuple_a != nullptr);
                    ififos_a[i]->Push(tuple_a);
                }
                counter_a++;
            }
        }

        if (!is_full_b) {
            int rand_num_b = gen_rand_b() % 100;
            
            if (counter_b < n_bundles_b && rand_num_b < 50) {
                bool is_tail = (counter_b == n_bundles_b - 1)? true : false;
                bool is_valid = true;
                for (int i = 0; i < tpc; i++) {
                    int index_b = (is_tail)? 0 : coo2[counter_b * tpc + i];

                    int rindex_b = index_b / n_rows;
                    int cindex_b = index_b % n_rows;
                    int value_b = (is_tail)? 0 : (data_rand() % (n_rows + n_cols));
        
                    spmm::COOTuple *tuple_b = new(std::nothrow) spmm::COOTuple(rindex_b, cindex_b,
                                                                               value_b, is_valid, is_tail);
                    assert(tuple_b != nullptr);
                    ififos_b[i]->Push(tuple_b);
                }
                counter_b++;
            }
        }

        int offset = (check_upper_ofifos)? 0 : tpc;
        bool toggle_flag = false;
        for (int i = 0; i < tpc; i++) {
            if (!ofifos[offset + i]->IsEmpty()) {
                spmm::COOTuple *tuple = ofifos[offset + i]->Pop();
                // if (tuple->IsValid()) {
                std::cout << "*** [" << n_tuples << "] tail: " << tuple->IsTail() << "\n";
                std::cout << "ofifos[" << (offset + i) << "]: ("
                          << tuple->GetRowIndex() << ", "
                          << tuple->GetColIndex() << ", "
                          << tuple->GetValue() << ")\n";
                std::cout << "tick = " << clk.GetCurrentCycle() << "\n";
                log_file << "ofifos[" << (offset + i) << "]: ("
                         << tuple->GetRowIndex() << ", "
                         << tuple->GetColIndex() << ", "
                         << tuple->GetValue() << ")\n";
                // }
                n_tuples++;
                if (tuple->IsTail()) {
                    n_tail_tuples++;
                }
                toggle_flag = true;
            }
        }
        
        if (toggle_flag) {
            check_upper_ofifos = !check_upper_ofifos;
        }

        sim_finished = (n_tail_tuples >= 2 * tpc)? true : false;
    }

    log_file.close();

    std::cout << "number of simulation cycles = " << clk.GetCurrentCycle() << "\n";

    exit(EXIT_SUCCESS);
}
