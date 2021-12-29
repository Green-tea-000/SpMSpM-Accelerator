#ifndef __MERGE_NODE__
#define __MERGE_NODE__

#include <deque>
#include <cassert>
#include "data_type.h"
#include "spmm_config.h"
#include "merge_fifo.h"
#include "merge_network.h"

namespace spmm {

    enum MergeNodeFIFOType {
        kMergeNodeFIFOInA,
        kMergeNodeFIFOInB,
        kMergeNodeFIFOOut
    };

    class MergeNode {
    private:
        std::vector<MergeFIFO *> input_fifos_a_;
        std::vector<MergeFIFO *> input_fifos_b_;
        std::vector<MergeFIFO *> output_fifos_;

        std::vector<COOTuple *> regs_a_;
        std::vector<COOTuple *> regs_b_;
        std::vector<COOTuple *> regs_min_;

        MergeNetwork *merge_network_;

        int finish_counter_;

        // number of tuples that can be output each cycle
        int n_tuples_per_cycle_;

        // e.g. n_tuples_per_cycle_ = 8
        //   dequeue_[i].second = 0...7  => input_fifos_a_
        //   dequeue_[i].second = 8...15 => input_fifos_b_
        std::deque<std::pair<ClkCycleType, int>> dequeue_;

        // e.g. n_tuples_per_cycle_ = 8
        //   updated_regs[i].second.first = 0...7   => regs_a_
        //   updated_regs[i].second.first = 8...15  => regs_b_
        //   updated_regs[i].second.first = 16...23 => regs_min_
        std::deque<std::pair<ClkCycleType,
                             std::pair<int, COOTuple*>>> updated_regs_;

        std::deque<std::pair<ClkCycleType, int>> updated_finish_counter_;

        ClkCycle *clk_cycle_;

    public:
        MergeNode(int tpc, ClkCycle *c);
        ~MergeNode();

        void AddFIFO(MergeFIFO *fifo, MergeNodeFIFOType ftype);
        void ConstructMergeNode();

        void Evaluate();
        void Update();
    };

} // name space spmm

#endif // !__MERGE_NODE__
