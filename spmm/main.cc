#include "config.h"
#include "spmm_config.h"
#include "data_type.h"
#include "clk_cycle.h"
#include "merge_fifo.h"
#include "merge_network.h"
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
    spmm::ClkCycle clk;
    std::vector<spmm::COOTuple *> iregs;
    std::vector<spmm::MergeFIFO *> ofifos;
    int tpc = 8;
    int n_rows = 10;
    int n_cols = 10;
    std::vector<int> rows;
    std::vector<int> cols;
    std::vector<int> coo1;
    std::vector<int> coo2;

    std::srand(2021);
    for (int i = 0; i < tpc/2; i++) {
        int x = std::rand() % (n_rows * n_cols);
        coo1.push_back(x);
    }
    for (int i = 0; i < tpc/2; i++) {
        int x = std::rand() % (n_rows * n_cols);
        coo2.push_back(x);
    }

    std::sort(coo1.begin(), coo1.end()); // ascending order
    std::sort(coo2.begin(), coo2.end(), std::greater()); // descending order

    for (int i = 0; i < tpc; i++) {
        int index;
        if (i < tpc/2) {
            index = coo1[i];
        } else {
            index = coo2[i - tpc/2];
        }
        int rindex = index / n_rows;
        int cindex = index % n_rows;
        int value = (n_rows * n_cols) + (std::rand() % (n_rows * n_cols));
        std::cout << "(" << rindex << ", " << cindex << ", " << value << ")  ";
        spmm::COOTuple *tuple = new(std::nothrow) spmm::COOTuple(rindex, cindex, value, true, true);
        assert(tuple != nullptr);
        iregs.push_back(tuple);
    }
    std::cout << "\n";

    for (int i = 0; i < tpc; i++) {
        spmm::MergeFIFO *fifo = new(std::nothrow) spmm::MergeFIFO(cf);
        assert(fifo != nullptr);
        ofifos.push_back(fifo);
    }

    spmm::MergeNetwork mnet(tpc, &clk);
    for (int i = 0; i < tpc; i++) {
        mnet.AddInputReg(&iregs[i]);
        mnet.AddOutputFIFO(ofifos[i]);
    }

    mnet.ConstructMergeNetwork();

    bool sim_finished = false;
    bool status[tpc];
    for (int i = 0; i < tpc; i++) {
        status[i] = false;
    }
    
    while (!sim_finished) {
        mnet.Evaluate();
        mnet.Update();
        clk.Tick();
        for (int i = 0; i < tpc; i++) {
            if (!ofifos[i]->IsEmpty()) {
                spmm::COOTuple *tuple = ofifos[i]->Pop();
                // if (!status[i] && tuple->IsValid() && tuple->IsTail()) {
                if (tuple->IsValid() && tuple->IsTail()) {
                    status[i] = true;
                    std::cout << "ofifo[" << i << "]: ("
                              << tuple->GetRowIndex() << ", "
                              << tuple->GetColIndex() << ", "
                              << tuple->GetValue() << ")\n";
                    std::cout << "tick = " << clk.GetCurrentCycle() << "\n";
                }
            }
        }

        sim_finished = true;
        for (int i = 0; i < tpc; i++) {
            if (!status[i]) {
                sim_finished = false;
                break;
            }
        }
    }

    std::cout << "number of simulation cycles = " << clk.GetCurrentCycle() << "\n";

    exit(EXIT_SUCCESS);
}
