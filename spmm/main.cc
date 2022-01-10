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
    int mfifo_size = cf.GetInt("merge_fifo_size");
    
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

    spmm::MergeNode mnode(cf, tpc, &clk);
    for (int i = 0; i < tpc; i++) {
        mnode.AddFIFO(ififos_a[i], spmm::kMergeNodeFIFOInA);
        mnode.AddFIFO(ififos_b[i], spmm::kMergeNodeFIFOInB);
    }
    for (int i = 0; i < tpc * 2; i++) {
        mnode.AddFIFO(ofifos[i], spmm::kMergeNodeFIFOOut);
    }

    int mnode_credit_in = 0, mnode_credit_out_a = 0, mnode_credit_out_b = 0;
    mnode.AddCreditIn(&mnode_credit_in);
    mnode.AddCreditOutA(&mnode_credit_out_a);
    mnode.AddCreditOutB(&mnode_credit_out_b);
    
    mnode.ConstructMergeNode();

    std::mt19937 gen_rand_a, gen_rand_b, get_odata_rand;
    int counter_a = 0, counter_b = 0;
    int n_bundles_a, n_bundles_b;

    gen_rand_a.seed(1994);
    gen_rand_b.seed(1989);
    get_odata_rand.seed(19941989);
    n_bundles_a = 10000;
    n_bundles_b = 10000;

    std::vector<int> coo1;
    std::vector<int> coo2;

    std::mt19937 index_rand;
    std::mt19937 data_rand_a;
    std::mt19937 data_rand_b;
    index_rand.seed(2021);
    data_rand_a.seed(94);
    data_rand_b.seed(89);
    for (int i = 0; i < tpc * (n_bundles_a - 1); i++) {
        int x = index_rand() % (n_rows * n_cols);
        coo1.push_back(x);
    }
    for (int i = 0; i < tpc * (n_bundles_b - 1); i++) {
        int x = index_rand() % (n_rows * n_cols);
        coo2.push_back(x);
    }

    std::sort(coo1.begin(), coo1.end()); // ascending order
    std::sort(coo2.begin(), coo2.end()); // ascending order

    bool sim_finished = false;
    int drain_counter = 0;
    int n_tuples = 0;
    int n_tail_tuples = 0;

    int credit_counter_a, credit_counter_b;
    credit_counter_a = tpc * mfifo_size;
    credit_counter_b = tpc * mfifo_size;

    std::ofstream log_file;
    log_file.open("log_credit.txt", std::ios::out);
    
    while (!sim_finished || drain_counter < 5) {
        if (sim_finished) {
            drain_counter++;
        }
        
        mnode.Evaluate();
        mnode.Update();
        clk.Tick();

        if (credit_counter_a >= tpc) {
            int rand_num_a = gen_rand_a() % 100;

            if (counter_a < n_bundles_a && rand_num_a < 100) {
                credit_counter_a -= tpc;
                bool is_tail = (counter_a == n_bundles_a - 1)? true : false;
                bool is_valid = true;
                for (int i = 0; i < tpc; i++) {
                    int index_a = (is_tail)? 0 : coo1[counter_a * tpc + i];

                    int rindex_a = index_a / n_rows;
                    int cindex_a = index_a % n_rows;
                    int value_a = (is_tail)? 0 : (data_rand_a() % (n_rows + n_cols));
        
                    spmm::COOTuple *tuple_a = new(std::nothrow) spmm::COOTuple(rindex_a, cindex_a,
                                                                               value_a, is_valid, is_tail);
                    assert(tuple_a != nullptr);
                    ififos_a[i]->Push(tuple_a);
                }
                counter_a++;
            }
        }

        if (credit_counter_b >= tpc) {
            int rand_num_b = gen_rand_b() % 100;
            
            if (counter_b < n_bundles_b && rand_num_b < 500) {
                credit_counter_b -= tpc;
                bool is_tail = (counter_b == n_bundles_b - 1)? true : false;
                bool is_valid = true;
                for (int i = 0; i < tpc; i++) {
                    int index_b = (is_tail)? 0 : coo2[counter_b * tpc + i];

                    int rindex_b = index_b / n_rows;
                    int cindex_b = index_b % n_rows;
                    int value_b = (is_tail)? 0 : (data_rand_b() % (n_rows + n_cols));
        
                    spmm::COOTuple *tuple_b = new(std::nothrow) spmm::COOTuple(rindex_b, cindex_b,
                                                                               value_b, is_valid, is_tail);
                    assert(tuple_b != nullptr);
                    ififos_b[i]->Push(tuple_b);
                }
                counter_b++;
            }
        }

        credit_counter_a += mnode_credit_out_a;
        credit_counter_b += mnode_credit_out_b;

        bool odata_ok = true;
        for (int i = 0; i < tpc * 2; i++) {
            if (ofifos[i]->IsEmpty()) {
                odata_ok = false;
            }
        }
        if (!ofifos[0]->IsEmpty()) {
            if (ofifos[0]->Peek()->IsTail()) {
                odata_ok = true;
            }
        }

        int rand_num = get_odata_rand() % 100;
        mnode_credit_in = 0;
        if (rand_num < 5 && odata_ok) {
            for (int i = 0; i < tpc * 2; i++) {
                if (ofifos[i]->IsEmpty()) {
                    break;
                }
                mnode_credit_in++;
                spmm::COOTuple *tuple = ofifos[i]->Pop();
                std::cout << "*** [" << n_tuples << "] tail: " << tuple->IsTail() << "\n";
                std::cout << "ofifos[" << i << "]: ("
                          << tuple->GetRowIndex() << ", "
                          << tuple->GetColIndex() << ", "
                          << tuple->GetValue() << ")\n";
                std::cout << "tick = " << clk.GetCurrentCycle() << "\n";
                log_file << "ofifos[" << i << "]: ("
                         << tuple->GetRowIndex() << ", "
                         << tuple->GetColIndex() << ", "
                         << tuple->GetValue() << ")\n";
                n_tuples++;
                if (tuple->IsTail()) {
                    n_tail_tuples++;
                }
            }
        }

        sim_finished = (n_tail_tuples >= 2 * tpc)? true : false;

        if (drain_counter == 5) {
            std::cout << "credit a = " << credit_counter_a << "\n";
            std::cout << "credit b = " << credit_counter_b << "\n";
        }
    }

    log_file.close();

    std::cout << "number of simulation cycles = " << clk.GetCurrentCycle() << "\n";

    exit(EXIT_SUCCESS);
}
