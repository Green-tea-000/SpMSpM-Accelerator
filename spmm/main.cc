#include "config.h"
#include "spmm_config.h"
#include "data_type.h"
#include "clk_cycle.h"
#include "merge_fifo.h"
#include "merge_node.h"
#include <algorithm> // for debugging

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
        spmm::MergeFIFO *of = new(std::nothrow) spmm::MergeFIFO(cf);

        assert(ifa != nullptr);
        assert(ifb != nullptr);
        assert(of != nullptr);

        ififos_a.push_back(ifa);
        ififos_b.push_back(ifb);
        ofifos.push_back(of);
    }

    std::vector<int> coo1;
    std::vector<int> coo2;

    std::srand(2021);
    for (int i = 0; i < tpc * (mfifo_size - 1); i++) {
        int x = std::rand() % (n_rows * n_cols);
        coo1.push_back(x);
    }
    for (int i = 0; i < tpc * (mfifo_size - 1); i++) {
        int x = std::rand() % (n_rows * n_cols);
        coo2.push_back(x);
    }

    std::sort(coo1.begin(), coo1.end()); // ascending order
    std::sort(coo2.begin(), coo2.end()); // ascending order

    for (int i = 0; i < (tpc * mfifo_size); i++) {
        int fid = i % tpc;
        bool is_tail = (i >= tpc * (mfifo_size - 1))? true : false;
        bool is_valid = true;
        
        int index_a = (is_tail)? 0 : coo1[i];
        int index_b = (is_tail)? 0 : coo2[i];

        int rindex_a = index_a / n_rows;
        int cindex_a = index_a % n_rows;
        int value_a = (is_tail)? 0 : (n_rows * n_cols) + (std::rand() % (n_rows * n_cols));

        int rindex_b = index_b / n_rows;
        int cindex_b = index_b % n_rows;
        int value_b = (is_tail)? 0 : (n_rows * n_cols) + (std::rand() % (n_rows * n_cols));
        
        spmm::COOTuple *tuple_a = new(std::nothrow) spmm::COOTuple(rindex_a, cindex_a,
                                                                   value_a, is_valid, is_tail);
        assert(tuple_a != nullptr);
        ififos_a[fid]->Push(tuple_a);

        spmm::COOTuple *tuple_b = new(std::nothrow) spmm::COOTuple(rindex_b, cindex_b,
                                                                   value_b, is_valid, is_tail);
        assert(tuple_b != nullptr);
        ififos_b[fid]->Push(tuple_b);
    }

    spmm::MergeNode mnode(tpc, &clk);
    for (int i = 0; i < tpc; i++) {
        mnode.AddFIFO(ififos_a[i], spmm::kMergeNodeFIFOInA);
        mnode.AddFIFO(ififos_b[i], spmm::kMergeNodeFIFOInB);
        mnode.AddFIFO(ofifos[i], spmm::kMergeNodeFIFOOut);
    }
    mnode.ConstructMergeNode();

    bool sim_finished = false;
    int n_tuples = 0;
    int n_tail_tuples = 0;
    
    while (!sim_finished) {
        mnode.Evaluate();
        mnode.Update();
        clk.Tick();
        for (int i = 0; i < tpc; i++) {
            if (!ofifos[i]->IsEmpty()) {
                spmm::COOTuple *tuple = ofifos[i]->Pop();
                if (tuple->IsValid()) {
                    std::cout << "*** [" << n_tuples << "] tail: " << tuple->IsTail() << "\n";
                    std::cout << "ofifos[" << i << "]: ("
                              << tuple->GetRowIndex() << ", "
                              << tuple->GetColIndex() << ", "
                              << tuple->GetValue() << ")\n";
                    std::cout << "tick = " << clk.GetCurrentCycle() << "\n";
                }
                n_tuples++;
                if (tuple->IsTail()) {
                    n_tail_tuples++;
                }
            }
        }

        sim_finished = (n_tail_tuples >= tpc)? true : false;
    }

    std::cout << "number of simulation cycles = " << clk.GetCurrentCycle() << "\n";

    exit(EXIT_SUCCESS);
}
